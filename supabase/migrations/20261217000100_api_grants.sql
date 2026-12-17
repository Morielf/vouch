-- Newer Supabase projects don't grant table access to the API roles automatically.
-- The app (anon) reads; edge functions (service_role) write. Row level security still applies to anon.
grant usage on schema public to anon, authenticated, service_role;
grant select on all tables in schema public to anon, authenticated;
grant all on all tables in schema public to service_role;
grant execute on all functions in schema public to anon, authenticated, service_role;
grant usage, select on all sequences in schema public to service_role;
