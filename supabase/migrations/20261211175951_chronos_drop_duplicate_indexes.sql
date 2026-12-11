-- Chronos - remove indices identicos em public.leads_rise_hub (advisor duplicate_index).
-- Fica um de cada par; nenhuma consulta muda.
drop index if exists public.idx_leads_rise_hub_created;  -- = idx_leads_created
drop index if exists public.idx_leads_rise_hub_email;    -- = idx_leads_email (e ha o unico idx_leads_rise_hub_unique_email)
drop index if exists public.idx_leads_rise_hub_entry;    -- = idx_leads_entry_point
drop index if exists public.idx_leads_rise_hub_score;    -- = idx_leads_score
drop index if exists public.idx_leads_rise_hub_status;   -- = idx_leads_status
