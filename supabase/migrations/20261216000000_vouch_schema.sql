-- Vouch schema v1
-- Tables: categories, products, source_comments, product_insights, vouch_reviews, stores, product_offers.
-- No accounts: nothing here belongs to a person. Saves, likes and the person's own reviews stay on the phone.
-- The app reads through the RPC functions at the bottom, which return camelCase JSON.
-- Writes (search, photos, prices) go through edge functions using the service role.

create extension if not exists pg_trgm;

-- ---------- Catalogue ----------
create table public.categories (
  slug text primary key,
  name text not null,
  symbol text not null default 'square.grid.2x2',
  parent_slug text references public.categories(slug) on delete set null,
  sort int not null default 0
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null,
  name text not null,
  brand text,
  category_slug text references public.categories(slug) on delete set null,
  image_url text,
  -- Price shown as a range, e.g. EUR 50-60. Source: 'catalogue' (sample), 'amazon', 'google_shopping'.
  price_min numeric,
  price_max numeric,
  currency text not null default 'EUR',
  price_source text not null default 'catalogue',
  price_checked_at timestamptz,
  amazon_asin text,
  comments_fetched_at timestamptz,
  created_at timestamptz not null default now()
);
create index products_name_trgm on public.products using gin (name gin_trgm_ops);
create index products_category on public.products (category_slug);

-- ---------- Comments from platforms ----------
-- platform: youtube | bluesky | stackexchange | hackernews
-- metric_kind: likes | votes | points (shown with each platform's own word)
create table public.source_comments (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  platform text not null check (platform in ('youtube','bluesky','stackexchange','hackernews')),
  external_id text not null,
  author text not null,
  author_url text,
  body text not null,
  metric int not null default 0,
  metric_kind text not null default 'likes',
  url text not null,
  context text,
  published_at timestamptz,
  sentiment text check (sentiment in ('positive','negative','mixed')),
  fetched_at timestamptz not null default now(),
  unique (product_id, platform, external_id)
);
create index source_comments_product on public.source_comments (product_id, platform, metric desc);

-- ---------- AI output, one row per product ----------
-- keywords: [{id, label, polarity: positive|negative, count, likes, commentIds: [uuid]}]
create table public.product_insights (
  product_id uuid primary key references public.products(id) on delete cascade,
  summary text not null,
  summary_cites int[] not null default '{}',
  comments_read int not null,
  keywords jsonb not null default '[]',
  model text not null,
  input_hash text,
  updated_at timestamptz not null default now()
);

-- ---------- Vouch reviews ----------
-- Not written by the app in the TestFlight version (reviews stay on the phone). Kept so the read
-- model and AI analysis are ready for shared reviews later. status: visible | hidden.
create table public.vouch_reviews (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  author text,
  body text not null check (char_length(body) between 20 and 2000),
  ownership text not null check (ownership in ('owns','owned','tried')),
  sentiment text check (sentiment in ('positive','negative','mixed')),
  helpful_count int not null default 0,
  status text not null default 'visible' check (status in ('visible','hidden')),
  moderation jsonb not null default '{}',
  created_at timestamptz not null default now()
);

-- ---------- Stores ----------
-- search_url uses {q} for the product name. Affiliate tags are added by the app from its config.
create table public.stores (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null,
  name text not null,
  search_url text not null,
  affiliate boolean not null default false
);

-- Direct product links per store, filled later by a price provider (Amazon Creators API, Google Shopping).
create table public.product_offers (
  product_id uuid references public.products(id) on delete cascade,
  store_slug text references public.stores(slug) on delete cascade,
  url text not null,
  price_min numeric,
  price_max numeric,
  checked_at timestamptz not null default now(),
  primary key (product_id, store_slug)
);

-- ---------- Row level security ----------
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.source_comments enable row level security;
alter table public.product_insights enable row level security;
alter table public.vouch_reviews enable row level security;
alter table public.stores enable row level security;
alter table public.product_offers enable row level security;

create policy "read catalogue" on public.categories for select using (true);
create policy "read products" on public.products for select using (true);
create policy "read comments" on public.source_comments for select using (true);
create policy "read insights" on public.product_insights for select using (true);
create policy "read stores" on public.stores for select using (true);
create policy "read offers" on public.product_offers for select using (true);
create policy "read visible reviews" on public.vouch_reviews for select using (status = 'visible');
-- No insert, update or delete policies anywhere: only edge functions (service role) write.

-- ---------- Read model ----------
-- Likes split counts YouTube, Bluesky and Stack Exchange (Hacker News has no comment scores)
-- plus Vouch reviews' helpful votes, which are also shown as their own row.
create or replace view public.product_stats with (security_invoker = true) as
with c as (
  select product_id, platform, sentiment, metric as likes, body, id::text as cid
    from public.source_comments
   where platform in ('youtube','bluesky','stackexchange') and sentiment is not null
  union all
  select product_id, 'vouch', sentiment, helpful_count, body, id::text
    from public.vouch_reviews
   where status = 'visible' and sentiment is not null
)
select p.id as product_id,
  coalesce(sum(c.likes) filter (where c.sentiment = 'positive'), 0)::int as positive,
  coalesce(sum(c.likes) filter (where c.sentiment = 'negative'), 0)::int as negative,
  coalesce(sum(c.likes) filter (where c.sentiment = 'mixed'), 0)::int as mixed,
  (select jsonb_build_object('text', x.body, 'likes', x.likes, 'platform', x.platform)
     from c x where x.product_id = p.id and x.sentiment = 'positive' order by x.likes desc limit 1) as top_praise,
  (select jsonb_build_object('text', x.body, 'likes', x.likes, 'platform', x.platform)
     from c x where x.product_id = p.id and x.sentiment = 'negative' order by x.likes desc limit 1) as top_complaint
from public.products p
left join c on c.product_id = p.id
group by p.id;

create or replace function public.product_summary_json(p public.products, s public.product_stats)
returns jsonb language sql stable as $$
  select jsonb_build_object(
    'id', p.id, 'name', p.name, 'brand', p.brand, 'categoryId', p.category_slug, 'imageURL', p.image_url,
    'price', case when p.price_min is null then null else jsonb_build_object(
      'min', p.price_min, 'max', p.price_max, 'currency', p.currency,
      'source', p.price_source, 'checkedAt', p.price_checked_at) end,
    'likes', jsonb_build_object('positive', coalesce(s.positive,0), 'negative', coalesce(s.negative,0), 'mixed', coalesce(s.mixed,0)),
    'topPraise', s.top_praise,
    'topComplaint', s.top_complaint
  )
$$;

create or replace function public.list_categories() returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', slug, 'slug', slug, 'name', name, 'symbol', symbol, 'parentId', parent_slug) order by sort), '[]')
    from public.categories
$$;

create or replace function public.list_stores() returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', slug, 'slug', slug, 'name', name, 'searchURL', search_url, 'affiliate', affiliate) order by name), '[]')
    from public.stores
$$;

-- Products in a category and its subcategories, most liked praise first.
create or replace function public.category_products(p_category text) returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(public.product_summary_json(p, s) order by s.positive desc nulls last, p.name), '[]')
    from public.products p
    left join public.product_stats s on s.product_id = p.id
   where p.category_slug = p_category
      or p.category_slug in (select slug from public.categories where parent_slug = p_category)
$$;

create or replace function public.search_products(p_query text) returns jsonb
language sql stable as $$
  select coalesce(jsonb_agg(public.product_summary_json(p, s) order by similarity(p.name, p_query) desc), '[]')
    from public.products p
    left join public.product_stats s on s.product_id = p.id
   where p.id in (select id from public.products
                   where name ilike '%' || p_query || '%' or similarity(name, p_query) > 0.25
                   order by similarity(name, p_query) desc limit 8)
$$;

create or replace function public.product_page(p_id uuid) returns jsonb
language sql stable as $$
  select jsonb_build_object(
    'product', public.product_summary_json(p, s),
    'insight', (select jsonb_build_object(
        'summary', i.summary, 'summaryCites', to_jsonb(i.summary_cites), 'commentsRead', i.comments_read,
        'keywords', i.keywords, 'model', i.model, 'updatedAt', i.updated_at,
        'split', jsonb_build_object(
          'total', jsonb_build_object('positive', s.positive, 'negative', s.negative, 'mixed', s.mixed),
          'platforms', (select coalesce(jsonb_agg(jsonb_build_object('platform', platform, 'positive', pos, 'negative', neg, 'mixed', mix)), '[]') from (
              select platform,
                coalesce(sum(metric) filter (where sentiment = 'positive'),0) pos,
                coalesce(sum(metric) filter (where sentiment = 'negative'),0) neg,
                coalesce(sum(metric) filter (where sentiment = 'mixed'),0) mix
                from public.source_comments
               where product_id = p.id and platform in ('youtube','bluesky','stackexchange') and sentiment is not null
               group by platform
              union all
              select 'vouch',
                coalesce(sum(helpful_count) filter (where sentiment = 'positive'),0),
                coalesce(sum(helpful_count) filter (where sentiment = 'negative'),0),
                coalesce(sum(helpful_count) filter (where sentiment = 'mixed'),0)
                from public.vouch_reviews where product_id = p.id and status = 'visible' and sentiment is not null
              having count(*) > 0) pl)))
      from public.product_insights i where i.product_id = p.id),
    'comments', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', c.id, 'platform', c.platform, 'author', c.author, 'authorURL', c.author_url, 'text', c.body,
        'metric', c.metric, 'metricKind', c.metric_kind, 'url', c.url, 'context', c.context,
        'publishedAt', c.published_at, 'sentiment', c.sentiment) order by c.platform, c.metric desc), '[]')
      from (select *, row_number() over (partition by platform order by metric desc) rn
              from public.source_comments where product_id = p.id) c where c.rn <= 10),
    'reviews', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', r.id, 'author', r.author, 'text', r.body, 'ownership', r.ownership,
        'helpful', r.helpful_count, 'sentiment', r.sentiment, 'createdAt', r.created_at,
        'isMine', false) order by r.helpful_count desc, r.created_at desc), '[]')
      from public.vouch_reviews r
      where r.product_id = p.id and r.status = 'visible'),
    'offers', (select coalesce(jsonb_agg(jsonb_build_object('storeId', o.store_slug, 'url', o.url,
        'priceMin', o.price_min, 'priceMax', o.price_max)), '[]')
      from public.product_offers o where o.product_id = p.id)
  )
  from public.products p left join public.product_stats s on s.product_id = p.id
  where p.id = p_id
$$;
