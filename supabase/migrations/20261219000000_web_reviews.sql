-- AI summary of web reviews, one row per product, written by the review-summary edge function.
-- Separate from product_insights, which is built from comments.
--   summary: [{text, sources: [source id]}]
--   points:  [{id, label, polarity: positive|negative, evidence: [{source, quote}]}]
--   sources: [{id, url, site, title}]
-- Empty points = looked, but the web didn't have enough reviews.
create table if not exists public.product_web_reviews (
  product_id uuid primary key references public.products(id) on delete cascade,
  summary jsonb not null default '[]',
  points jsonb not null default '[]',
  sources jsonb not null default '[]',
  model text not null,
  updated_at timestamptz not null default now()
);

-- The app gets this through the edge function, so only the service role needs the table.
alter table public.product_web_reviews enable row level security;
revoke all on public.product_web_reviews from anon, authenticated;
grant all on public.product_web_reviews to service_role;
