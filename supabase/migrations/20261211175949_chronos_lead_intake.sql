-- Chronos (CRM Rise Hub) - entrada unificada de leads.
-- Copia para public.leads_rise_hub os leads que hoje caem fora do CRM:
--   rise_hub.leads              (site institucional)        -> entry_point 'site_institucional'
--   paginas_premium.briefings   (briefing Paginas Premium)  -> entry_point 'paginas_premium_briefing'
--   ops.risehub_leads           (formulario instantaneo Meta)-> entry_point 'meta_lead_form'
-- Sem coluna nova e sem renomear nada. Dedup: mesmo e-mail (qualquer data, por causa
-- do indice unico em email) ou mesmo telefone nos ultimos 30 dias => nao cria lead
-- novo, registra uma nota na linha do tempo do lead existente.
-- As funcoes nao sao expostas via API (EXECUTE revogado de anon/authenticated).

-- 1) Chave de telefone: DDD + 8 ultimos digitos (ignora +55, mascara e o 9o digito)
create or replace function public.crm_phone_key(p text)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select case when length(d2) >= 10 then left(d2, 2) || right(d2, 8) end
  from (
    select case when length(d) in (12, 13) and left(d, 2) = '55' then substr(d, 3) else d end as d2
    from (select regexp_replace(coalesce(p, ''), '\D', '', 'g') as d) a
  ) b;
$$;

create index if not exists idx_leads_rise_hub_phone_key
  on public.leads_rise_hub (public.crm_phone_key(whatsapp));
create index if not exists idx_leads_rise_hub_email_lower
  on public.leads_rise_hub (lower(email));

-- 2) Nucleo: insere o lead ou, se ja existir, anota o novo contato
create or replace function public.crm_ingest_lead(p jsonb, p_label text, p_ref text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  c_janela constant interval := interval '30 days';
  v_email  text := nullif(btrim(p->>'email'), '');
  v_key    text := public.crm_phone_key(p->>'whatsapp');
  v_id     uuid;
  v_novo   boolean := false;
begin
  select l.id into v_id
    from public.leads_rise_hub l
   where (v_email is not null and lower(l.email) = lower(v_email))
      or (v_key is not null
          and public.crm_phone_key(l.whatsapp) = v_key
          and l.created_at > now() - c_janela)
   order by l.created_at desc
   limit 1;

  if v_id is null then
    begin
      insert into public.leads_rise_hub (
        nome, whatsapp, email, nome_clinica, cidade, segmento, instagram,
        faturamento_mensal, autonomia_decisao, servicos_desejados, observacao,
        utm_source, utm_medium, utm_campaign, utm_term, utm_content,
        entry_point, id_origem, status, created_at
      ) values (
        nullif(btrim(p->>'nome'), ''),
        nullif(btrim(p->>'whatsapp'), ''),
        v_email,
        nullif(btrim(p->>'nome_clinica'), ''),
        nullif(btrim(p->>'cidade'), ''),
        nullif(btrim(p->>'segmento'), ''),
        nullif(btrim(p->>'instagram'), ''),
        nullif(p->>'faturamento_mensal', ''),
        nullif(p->>'autonomia_decisao', ''),
        nullif(p->>'servicos_desejados', ''),
        nullif(btrim(concat_ws(E'\n', nullif(p->>'observacao', ''), '[ref ' || p_ref || ']')), ''),
        nullif(p->>'utm_source', ''),
        nullif(p->>'utm_medium', ''),
        nullif(p->>'utm_campaign', ''),
        nullif(p->>'utm_term', ''),
        nullif(p->>'utm_content', ''),
        p->>'entry_point',
        p->>'id_origem',
        'novo',
        coalesce((p->>'created_at')::timestamptz, now())
      )
      returning id into v_id;
      v_novo := true;
    exception when unique_violation then
      -- corrida: o mesmo e-mail entrou por outro formulario no mesmo instante
      select l.id into v_id from public.leads_rise_hub l
       where lower(l.email) = lower(v_email)
       order by l.created_at desc limit 1;
    end;
  end if;

  if not v_novo and v_id is not null then
    insert into public.crm_atividades (lead_id, user_id, tipo, descricao, metadata)
    values (
      v_id, null, 'nota',
      left('Novo contato via ' || p_label || ' (lead já estava no CRM).'
           || coalesce(E'\n' || nullif(p->>'observacao', ''), ''), 2000),
      jsonb_build_object('auto', true, 'origem', p->>'entry_point', 'ref', p_ref,
                         'utm_source', p->>'utm_source', 'utm_campaign', p->>'utm_campaign')
    );
  end if;

  return v_id;
end;
$$;

-- 3) Mapeamentos por origem ------------------------------------------------
create or replace function public.crm_ingest_site_lead(r rise_hub.leads)
returns uuid
language sql
security definer
set search_path = ''
as $$
  select public.crm_ingest_lead(
    jsonb_build_object(
      'nome', r.nome,
      'whatsapp', r.whatsapp,
      'nome_clinica', r.empresa,
      'faturamento_mensal', case r.faturamento
        when 'ate_30k'    then 'Até R$ 30 mil'
        when '30k_100k'   then 'R$ 30 mil a R$ 100 mil'
        when '100k_300k'  then 'R$ 100 mil a R$ 300 mil'
        when 'acima_300k' then 'Acima de R$ 300 mil'
        else r.faturamento end,
      'autonomia_decisao', case r.decisor
        when 'sim'       then 'Decide sozinho(a)'
        when 'com_socio' then 'Decide com sócio'
        when 'nao'       then 'Não é o decisor'
        else r.decisor end,
      'observacao', concat_ws(' · ',
        'Leads/mês: ' || case r.leads_mes
          when 'menos_30' then 'menos de 30'
          when '30_100'   then '30 a 100'
          when '100_300'  then '100 a 300'
          when 'mais_300' then 'mais de 300'
          when 'nao_sei'  then 'não sabe'
          else r.leads_mes end,
        'Leitura: ' || nullif(r.leitura, '')),
      'utm_source', coalesce(nullif(r.utm_source, ''), 'site-institucional'),
      'utm_medium', r.utm_medium,
      'utm_campaign', r.utm_campaign,
      'entry_point', 'site_institucional',
      'id_origem', 'SITE-RISE',
      'created_at', r.created_at
    ),
    'site institucional',
    'rise_hub.leads:' || r.id
  );
$$;

create or replace function public.crm_ingest_paginas_briefing(r paginas_premium.briefings)
returns uuid
language sql
security definer
set search_path = ''
as $$
  select public.crm_ingest_lead(
    jsonb_build_object(
      'nome', r.responsavel_nome,
      'whatsapp', r.whatsapp,
      'email', r.email,
      'nome_clinica', r.empresa_nome,
      'cidade', r.cidade_uf,
      'segmento', r.segmento,
      'instagram', r.instagram,
      'servicos_desejados', 'Páginas Premium',
      'observacao', 'Briefing de Páginas Premium enviado.',
      'utm_source', 'paginas-premium',
      'utm_medium', 'briefing',
      'entry_point', 'paginas_premium_briefing',
      'id_origem', 'PAGINAS-PREMIUM',
      'created_at', r.created_at
    ),
    'briefing de Páginas Premium',
    'paginas_premium.briefings:' || r.id
  );
$$;

create or replace function public.crm_ingest_meta_lead(r ops.risehub_leads)
returns uuid
language sql
security definer
set search_path = ''
as $$
  select public.crm_ingest_lead(
    jsonb_build_object(
      'nome', r.nome,
      'whatsapp', r.telefone,
      'email', r.email,
      'nome_clinica', r.empresa,
      'servicos_desejados', r.servico,
      'observacao', left(concat_ws(E'\n',
        'Formulário instantâneo da Meta (form ' || r.form_id || ').',
        case
          when r.respostas is null then null
          when jsonb_typeof(r.respostas) = 'object' then
            (select string_agg(e.key || ': ' || e.value, E'\n') from jsonb_each_text(r.respostas) e)
          else r.respostas::text
        end), 1800),
      'utm_source', 'meta',
      'utm_medium', 'lead_form',
      'utm_campaign', r.servico,
      'utm_content', r.ad_name,
      'utm_term', r.form_id,
      'entry_point', 'meta_lead_form',
      'id_origem', 'META-FORM',
      'created_at', r.created_time
    ),
    'formulário da Meta',
    'meta_leadgen:' || r.leadgen_id
  );
$$;

-- 4) Triggers: nunca derrubam o insert de origem ---------------------------
create or replace function public.crm_trg_site_lead()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.crm_ingest_site_lead(new);
  return null;
exception when others then
  raise warning 'chronos: falha ao copiar rise_hub.leads % para o CRM: %', new.id, sqlerrm;
  return null;
end;
$$;

create or replace function public.crm_trg_paginas_briefing()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.crm_ingest_paginas_briefing(new);
  return null;
exception when others then
  raise warning 'chronos: falha ao copiar paginas_premium.briefings % para o CRM: %', new.id, sqlerrm;
  return null;
end;
$$;

create or replace function public.crm_trg_meta_lead()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.crm_ingest_meta_lead(new);
  return null;
exception when others then
  raise warning 'chronos: falha ao copiar ops.risehub_leads % para o CRM: %', new.leadgen_id, sqlerrm;
  return null;
end;
$$;

drop trigger if exists chronos_copia_lead on rise_hub.leads;
create trigger chronos_copia_lead
  after insert on rise_hub.leads
  for each row execute function public.crm_trg_site_lead();

drop trigger if exists chronos_copia_lead on paginas_premium.briefings;
create trigger chronos_copia_lead
  after insert on paginas_premium.briefings
  for each row execute function public.crm_trg_paginas_briefing();

drop trigger if exists chronos_copia_lead on ops.risehub_leads;
create trigger chronos_copia_lead
  after insert on ops.risehub_leads
  for each row execute function public.crm_trg_meta_lead();

-- 5) Nada disso e chamavel pela API ----------------------------------------
-- crm_phone_key fica executavel por todos de proposito: ela e usada no indice de
-- leads_rise_hub e o INSERT anonimo dos formularios precisa avalia-la.
grant execute on function public.crm_phone_key(text) to anon, authenticated, service_role;
revoke all on function public.crm_ingest_lead(jsonb, text, text)               from public, anon, authenticated;
revoke all on function public.crm_ingest_site_lead(rise_hub.leads)             from public, anon, authenticated;
revoke all on function public.crm_ingest_paginas_briefing(paginas_premium.briefings) from public, anon, authenticated;
revoke all on function public.crm_ingest_meta_lead(ops.risehub_leads)          from public, anon, authenticated;
revoke all on function public.crm_trg_site_lead()                              from public, anon, authenticated;
revoke all on function public.crm_trg_paginas_briefing()                       from public, anon, authenticated;
revoke all on function public.crm_trg_meta_lead()                              from public, anon, authenticated;

-- 6) Backfill unico do que ja existia (as tres tabelas estavam vazias em 11/12/2026)
do $$
begin
  perform public.crm_ingest_site_lead(l)        from rise_hub.leads l            order by l.created_at;
  perform public.crm_ingest_paginas_briefing(b) from paginas_premium.briefings b order by b.created_at;
  perform public.crm_ingest_meta_lead(m)        from ops.risehub_leads m         order by m.created_time;
end;
$$;
