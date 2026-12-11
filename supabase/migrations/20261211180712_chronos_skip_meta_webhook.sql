-- Leads do formulário instantâneo da Meta já são avisados no grupo pelo workflow "Rise Hub — Leads Meta → Corporate".
-- Evita aviso duplicado: o webhook de lead novo não dispara para entry_point = 'meta_lead_form'.
drop trigger if exists atualizasupabaserise on public.leads_rise_hub;
create trigger atualizasupabaserise
  after insert on public.leads_rise_hub
  for each row
  when (new.entry_point is distinct from 'meta_lead_form')
  execute function supabase_functions.http_request(
    'https://n8n-n8n.008beq.easypanel.host/webhook/atualizasupabaserise',
    'POST', '{"Content-type":"application/json"}', '{}', '5000');
