-- Live product search for anything that isn't in the catalogue yet.
-- The find-products edge function asks a shop catalogue (SerpApi Google Shopping today, Amazon later),
-- creates product rows for what it finds, and remembers the answer per query so repeat searches cost nothing.

alter table public.products
  add column if not exists added_by text not null default 'catalogue',  -- catalogue | find:<provider>
  add column if not exists shopping_token text,           -- Google catalogue page, for the big photo
  add column if not exists photo_upgraded_at timestamptz; -- big photo fetched (or tried) once

-- One row per normalised query ("iphone 18"). Empty product_ids = the shops had nothing.
create table if not exists public.search_cache (
  query_key text primary key,
  provider text not null,
  product_ids uuid[] not null default '{}',
  fetched_at timestamptz not null default now()
);

-- Every paid call, so the function can stay inside the monthly free allowance.
create table if not exists public.provider_calls (
  id bigint generated always as identity primary key,
  provider text not null,
  query text not null,
  ok boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists provider_calls_month on public.provider_calls (provider, created_at);

-- Only edge functions (service role) read or write these two tables.
alter table public.search_cache enable row level security;
alter table public.provider_calls enable row level security;
revoke all on public.search_cache, public.provider_calls from anon, authenticated;
grant all on public.search_cache, public.provider_calls to service_role;
grant usage, select on all sequences in schema public to service_role;

-- Product cards for a list of ids, in that order.
create or replace function public.products_by_ids(p_ids uuid[]) returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(public.product_summary_json(p, s) order by array_position(p_ids, p.id)), '[]')
    from public.products p
    left join public.product_stats s on s.product_id = p.id
   where p.id = any(p_ids)
$$;
grant execute on function public.products_by_ids(uuid[]) to anon, authenticated, service_role;
