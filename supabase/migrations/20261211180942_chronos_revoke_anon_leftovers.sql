-- Formulários só fazem INSERT (return=minimal); SELECT/UPDATE de anon já eram negados por RLS.
revoke select, update on public.leads_rise_hub from anon;
revoke select, update on public.bookings_rise_hub from anon;
