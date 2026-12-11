-- Lead que já existe no CRM e preenche um formulário de novo:
--  * nunca é perdido (antes, o índice único de e-mail rejeitava o insert do /form, /lp e /lp2);
--  * se estava perdido/parcial/pausado, volta como 'novo' e o grupo é avisado ("Lead voltou");
--  * se estava em andamento/convertido, ganha só uma nota na timeline.
-- O id gerado pelo formulário vira um alias do lead existente, para as RPCs seguintes
-- (update_lead_qualification / mark_lead_scheduled) continuarem funcionando.

create table if not exists public.crm_lead_alias (
  alias_id   uuid primary key,
  lead_id    uuid not null references public.leads_rise_hub(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.crm_lead_alias enable row level security;
revoke all on public.crm_lead_alias from anon, authenticated;

create or replace function public.crm_resolve_lead_id(p_id uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select coalesce((select a.lead_id from public.crm_lead_alias a where a.alias_id = p_id), p_id) $$;
revoke all on function public.crm_resolve_lead_id(uuid) from public, anon, authenticated;

create or replace function public.crm_trg_lead_que_volta()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_email  text := nullif(btrim(new.email), '');
  v_key    text := public.crm_phone_key(new.whatsapp);
  v_old    public.leads_rise_hub%rowtype;
  v_reabre boolean;
  v_via    text;
  v_row    jsonb;
begin
  if v_email is null and v_key is null then
    return new;
  end if;

  select l.* into v_old
    from public.leads_rise_hub l
   where (v_email is not null and lower(l.email) = lower(v_email))
      or (v_key is not null and public.crm_phone_key(l.whatsapp) = v_key)
   order by (v_email is not null and lower(l.email) = lower(v_email)) desc, l.created_at desc
   limit 1;

  if not found then
    return new;
  end if;

  new.id := coalesce(new.id, gen_random_uuid());
  insert into public.crm_lead_alias (alias_id, lead_id) values (new.id, v_old.id)
  on conflict (alias_id) do nothing;

  v_reabre := v_old.status in ('perdido', 'parcial', 'pausado', 'pausou');
  v_via := coalesce(new.entry_point, 'formulário')
           || coalesce(' / ' || nullif(concat_ws(' / ', new.utm_source, new.utm_campaign, new.utm_content), ''), '');

  update public.leads_rise_hub l set
    status       = case when v_reabre then 'novo' else l.status end,
    whatsapp     = coalesce(l.whatsapp, new.whatsapp),
    nome         = coalesce(nullif(btrim(l.nome), ''), new.nome),
    nome_clinica = coalesce(nullif(btrim(l.nome_clinica), ''), new.nome_clinica),
    cidade       = coalesce(nullif(btrim(l.cidade), ''), new.cidade),
    utm_source   = coalesce(new.utm_source, l.utm_source),
    utm_medium   = coalesce(new.utm_medium, l.utm_medium),
    utm_campaign = coalesce(new.utm_campaign, l.utm_campaign),
    utm_term     = coalesce(new.utm_term, l.utm_term),
    utm_content  = coalesce(new.utm_content, l.utm_content),
    fbclid       = coalesce(new.fbclid, l.fbclid),
    gclid        = coalesce(new.gclid, l.gclid),
    entry_point  = coalesce(new.entry_point, l.entry_point),
    id_origem    = coalesce(new.id_origem, l.id_origem)
  where l.id = v_old.id;

  insert into public.crm_atividades (lead_id, user_id, tipo, descricao, metadata)
  values (
    v_old.id, null,
    case when v_reabre then 'mudanca_status' else 'nota' end,
    left(case when v_reabre
              then 'Lead voltou via ' || v_via || '. Reaberto: "' || v_old.status || '" → "novo".'
              else 'Lead preencheu de novo via ' || v_via || ' (já estava em "' || v_old.status || '").' end
         || coalesce(E'\n' || nullif(new.observacao, ''), ''), 2000),
    jsonb_build_object('auto', true, 'origem', 'lead_voltou', 'de', v_old.status,
                       'para', case when v_reabre then 'novo' else v_old.status end,
                       'entry_point', new.entry_point, 'utm_source', new.utm_source,
                       'utm_campaign', new.utm_campaign, 'utm_content', new.utm_content,
                       'alias_id', new.id)
  );

  if v_reabre and new.entry_point is distinct from 'meta_lead_form' then
    select to_jsonb(l) into v_row from public.leads_rise_hub l where l.id = v_old.id;
    perform net.http_post(
      url  := 'https://n8n-n8n.008beq.easypanel.host/webhook/atualizasupabaserise',
      body := jsonb_build_object('type', 'INSERT', 'schema', 'public', 'table', 'leads_rise_hub',
                'record', v_row || jsonb_build_object('reaberto', true, 'status_anterior', v_old.status))
    );
  end if;

  return null; -- não cria duplicata: o lead existente foi atualizado
end;
$$;
revoke all on function public.crm_trg_lead_que_volta() from public, anon, authenticated;

drop trigger if exists chronos_lead_que_volta on public.leads_rise_hub;
create trigger chronos_lead_que_volta
  before insert on public.leads_rise_hub
  for each row execute function public.crm_trg_lead_que_volta();

-- crm_ingest_lead (site institucional, Páginas Premium, Meta) passa a delegar o dedup ao trigger.
create or replace function public.crm_ingest_lead(p jsonb, p_label text, p_ref text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_new uuid := gen_random_uuid();
begin
  insert into public.leads_rise_hub (
    id, nome, whatsapp, email, nome_clinica, cidade, segmento, instagram,
    faturamento_mensal, autonomia_decisao, servicos_desejados, observacao,
    utm_source, utm_medium, utm_campaign, utm_term, utm_content,
    entry_point, id_origem, status, created_at
  ) values (
    v_new,
    nullif(btrim(p->>'nome'), ''),
    nullif(btrim(p->>'whatsapp'), ''),
    nullif(btrim(p->>'email'), ''),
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
  );
  return public.crm_resolve_lead_id(v_new);
end;
$$;
revoke all on function public.crm_ingest_lead(jsonb, text, text) from public, anon, authenticated;

-- RPCs dos formulários resolvem o alias.
create or replace function public.update_lead_qualification(p_lead_id uuid, p_faturamento text default null, p_orcamento text default null, p_compromisso text default null, p_lead_score integer default null, p_lead_classification text default null, p_observacao text default null)
returns integer language plpgsql security definer set search_path to 'public', 'pg_temp'
as $$
declare
  n integer;
  v_id uuid := public.crm_resolve_lead_id(p_lead_id);
begin
  update public.leads_rise_hub
     set faturamento         = coalesce(p_faturamento, faturamento),
         orcamento           = coalesce(p_orcamento, orcamento),
         compromisso         = coalesce(p_compromisso, compromisso),
         lead_score          = coalesce(p_lead_score, lead_score),
         lead_classification = coalesce(p_lead_classification, lead_classification),
         observacao          = coalesce(p_observacao, observacao),
         status              = case when status = 'parcial' then 'novo' else status end
   where id = v_id;
  get diagnostics n = row_count;
  return n;
end;
$$;

create or replace function public.mark_lead_scheduled(p_notas text, p_lead_id uuid default null, p_email text default null)
returns integer language plpgsql security definer set search_path to 'public', 'pg_temp'
as $$
declare
  n integer;
  v_id uuid := case when p_lead_id is null then null else public.crm_resolve_lead_id(p_lead_id) end;
begin
  update public.leads_rise_hub
     set status = 'agendado',
         notas_internas = p_notas
   where (v_id is not null and id = v_id)
      or (p_email is not null and p_email <> '' and lower(email) = lower(p_email));
  get diagnostics n = row_count;
  return n;
end;
$$;
