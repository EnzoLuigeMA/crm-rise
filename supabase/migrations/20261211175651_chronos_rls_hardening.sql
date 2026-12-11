-- Chronos (CRM Rise Hub) - endurecimento de RLS, grants e funcoes.
-- Banco compartilhado (Forms Rise Hub): tudo aqui toca apenas objetos da Rise Hub.
-- Nenhum dado e alterado.

-- 1) Membro/admin do CRM passam a exigir usuario ATIVO --------------------
create or replace function public.is_crm_member()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.crm_users
    where id = (select auth.uid()) and coalesce(ativo, true)
  );
$$;

create or replace function public.is_crm_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.crm_users
    where id = (select auth.uid()) and role = 'admin' and coalesce(ativo, true)
  );
$$;

revoke all on function public.is_crm_member() from public, anon;
revoke all on function public.is_crm_admin()  from public, anon;
grant execute on function public.is_crm_member() to authenticated, service_role;
grant execute on function public.is_crm_admin()  to authenticated, service_role;

-- 2) leads_rise_hub -------------------------------------------------------
drop policy if exists "authenticated_all_leads" on public.leads_rise_hub;
drop policy if exists "crm_members_all_leads"   on public.leads_rise_hub;
create policy "crm_members_all_leads" on public.leads_rise_hub
  for all to authenticated
  using ((select public.is_crm_member()))
  with check ((select public.is_crm_member()));
-- mantidas: anon_insert_leads (INSERT anon, usada pelos formularios) e
-- crm_members_only (RESTRICTIVE).

-- 3) bookings_rise_hub ----------------------------------------------------
drop policy if exists "authenticated_all_bookings" on public.bookings_rise_hub;
drop policy if exists "crm_members_all_bookings"   on public.bookings_rise_hub;
create policy "crm_members_all_bookings" on public.bookings_rise_hub
  for all to authenticated
  using ((select public.is_crm_member()))
  with check ((select public.is_crm_member()));

-- 4) crm_atividades (6 policies permissivas -> 1) --------------------------
drop policy if exists "Authenticated users can insert atividades"   on public.crm_atividades;
drop policy if exists "Authenticated users can read all atividades" on public.crm_atividades;
drop policy if exists "auth delete atividades" on public.crm_atividades;
drop policy if exists "auth insert atividades" on public.crm_atividades;
drop policy if exists "auth read atividades"   on public.crm_atividades;
drop policy if exists "auth update atividades" on public.crm_atividades;
drop policy if exists "crm_members_all_atividades" on public.crm_atividades;
create policy "crm_members_all_atividades" on public.crm_atividades
  for all to authenticated
  using ((select public.is_crm_member()))
  with check ((select public.is_crm_member()));

-- 5) crm_tarefas (12 policies permissivas duplicadas -> 1) -----------------
drop policy if exists "Auth delete tarefas" on public.crm_tarefas;
drop policy if exists "Auth insert tarefas" on public.crm_tarefas;
drop policy if exists "Auth read tarefas"   on public.crm_tarefas;
drop policy if exists "Auth update tarefas" on public.crm_tarefas;
drop policy if exists "Auth users can delete tarefas"   on public.crm_tarefas;
drop policy if exists "Auth users can insert tarefas"   on public.crm_tarefas;
drop policy if exists "Auth users can read all tarefas" on public.crm_tarefas;
drop policy if exists "Auth users can update tarefas"   on public.crm_tarefas;
drop policy if exists "auth delete tarefas" on public.crm_tarefas;
drop policy if exists "auth insert tarefas" on public.crm_tarefas;
drop policy if exists "auth read tarefas"   on public.crm_tarefas;
drop policy if exists "auth update tarefas" on public.crm_tarefas;
drop policy if exists "crm_members_all_tarefas" on public.crm_tarefas;
create policy "crm_members_all_tarefas" on public.crm_tarefas
  for all to authenticated
  using ((select public.is_crm_member()))
  with check ((select public.is_crm_member()));

-- 6) crm_users ------------------------------------------------------------
-- leitura: membros; edicao do proprio perfil sem poder se promover a admin;
-- gestao completa: admins.
drop policy if exists "Users can read all profiles"  on public.crm_users;
drop policy if exists "auth read users"              on public.crm_users;
drop policy if exists "Users can update own profile" on public.crm_users;
drop policy if exists "auth update own"              on public.crm_users;
drop policy if exists "Admins can manage all users"  on public.crm_users;
drop policy if exists "crm_members_read_users"       on public.crm_users;
drop policy if exists "crm_user_update_own"          on public.crm_users;
drop policy if exists "crm_admins_manage_users"      on public.crm_users;

create policy "crm_members_read_users" on public.crm_users
  for select to authenticated
  using ((select public.is_crm_member()));

create policy "crm_user_update_own" on public.crm_users
  for update to authenticated
  using (id = (select auth.uid()))
  with check (
    id = (select auth.uid())
    and (role = 'vendedor' or (select public.is_crm_admin()))
  );

create policy "crm_admins_manage_users" on public.crm_users
  for all to authenticated
  using ((select public.is_crm_admin()))
  with check ((select public.is_crm_admin()));

-- 7) Grants ---------------------------------------------------------------
-- TRUNCATE nao passa por RLS; REFERENCES/TRIGGER nao tem uso via API.
revoke truncate, references, trigger
  on public.leads_rise_hub, public.bookings_rise_hub,
     public.crm_atividades, public.crm_tarefas, public.crm_users
  from anon, authenticated;
-- anon so precisa inserir lead/agendamento (os formularios usam return=minimal).
revoke delete on public.leads_rise_hub, public.bookings_rise_hub from anon;
revoke all on public.crm_atividades, public.crm_tarefas, public.crm_users from anon;

-- 8) Funcoes com search_path mutavel / execucao indevida --------------------
alter function public.update_atendido_em()  set search_path = '';
alter function public.handle_new_crm_user() set search_path = '';
revoke all on function public.handle_new_crm_user() from public, anon, authenticated;
