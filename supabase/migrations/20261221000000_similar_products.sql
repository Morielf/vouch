-- Alternatives for Compare: products close in price in the same category, and "people also looked at".
--
-- product_views keeps one row per product opened, under a random id the app makes per install
-- (not tied to a person; erasing data in the app makes a new one; off with Settings > Share anonymous views).
-- The app can't read the table: it only calls log_product_view and similar_products.
-- A co-viewed product is only shown once at least 2 other installs opened both within 2 days of each other.
-- Rows older than 180 days are deleted.

create table if not exists public.product_views (
  id bigint generated always as identity primary key,
  product_id uuid not null references public.products(id) on delete cascade,
  viewer uuid not null,
  viewed_at timestamptz not null default now()
);
create index if not exists product_views_product on public.product_views (product_id, viewed_at desc);
create index if not exists product_views_viewer on public.product_views (viewer, viewed_at desc);

alter table public.product_views enable row level security;
revoke all on public.product_views from anon, authenticated;
grant all on public.product_views to service_role;

-- One view per install and product per hour, at most 200 a day per install.
create or replace function public.log_product_view(p_id uuid, p_viewer uuid) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  if p_id is null or p_viewer is null then return; end if;
  if not exists (select 1 from public.products where id = p_id) then return; end if;
  if exists (select 1 from public.product_views
              where viewer = p_viewer and product_id = p_id and viewed_at > now() - interval '1 hour') then
    return;
  end if;
  if (select count(*) from public.product_views
       where viewer = p_viewer and viewed_at > now() - interval '1 day') >= 200 then
    return;
  end if;
  insert into public.product_views (product_id, viewer) values (p_id, p_viewer);
  if random() < 0.01 then
    delete from public.product_views where viewed_at < now() - interval '180 days';
  end if;
end $$;

-- { closePrice: [card], alsoViewed: [card] }
-- closePrice: same category first, then the same top category; middle of the price range within 25%
-- (40% when that finds fewer than 3), closest first, at most 6. A product without a category is matched by name.
-- alsoViewed: products other installs opened within 2 days of opening this one, most installs first, at most 6,
-- leaving out what is already in closePrice and the caller's own views.
create or replace function public.similar_products(p_id uuid, p_viewer uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  a public.products;
  mid numeric;
  a_top text;
  close_ids uuid[] := '{}';
  also_ids uuid[] := '{}';
begin
  select * into a from public.products where id = p_id;
  if not found then
    return jsonb_build_object('closePrice', '[]'::jsonb, 'alsoViewed', '[]'::jsonb);
  end if;

  mid := (a.price_min + a.price_max) / 2;
  select coalesce(c.parent_slug, c.slug) into a_top from public.categories c where c.slug = a.category_slug;

  if mid is not null and mid > 0 then
    select coalesce(array_agg(id order by cat_rank, gap), '{}') into close_ids
      from (
        select id, cat_rank, gap
          from (
            select p.id,
                   abs((p.price_min + p.price_max) / 2 - mid) / mid as gap,
                   case when p.category_slug = a.category_slug then 0 else 1 end as cat_rank,
                   count(*) filter (where abs((p.price_min + p.price_max) / 2 - mid) / mid <= 0.25) over () as n_close
              from public.products p
              left join public.categories c on c.slug = p.category_slug
             where p.id <> a.id
               and p.price_min is not null and p.price_max is not null
               and abs((p.price_min + p.price_max) / 2 - mid) / mid <= 0.40
               and (
                 (a.category_slug is not null and (p.category_slug = a.category_slug or coalesce(c.parent_slug, c.slug) = a_top))
                 or (a.category_slug is null and similarity(p.name, a.name) > 0.3)
               )
          ) cand
         -- Within 25% when that gives at least 3, else everything within 40%.
         where gap <= 0.25 or n_close < 3
         order by cat_rank, gap
         limit 6
      ) x;
  end if;

  select coalesce(array_agg(product_id order by n desc, last_seen desc), '{}') into also_ids
    from (
      select v.product_id, count(distinct v.viewer) as n, max(v.viewed_at) as last_seen
        from public.product_views mine
        join public.product_views v
          on v.viewer = mine.viewer
         and v.product_id <> mine.product_id
         and v.viewed_at between mine.viewed_at - interval '2 days' and mine.viewed_at + interval '2 days'
       where mine.product_id = a.id
         and mine.viewed_at > now() - interval '90 days'
         and mine.viewer is distinct from p_viewer
         and not (v.product_id = any(close_ids))
       group by v.product_id
      having count(distinct v.viewer) >= 2
       order by n desc, last_seen desc
       limit 6
    ) x;

  return jsonb_build_object(
    'closePrice', public.products_by_ids(close_ids),
    'alsoViewed', public.products_by_ids(also_ids)
  );
end $$;

revoke all on function public.log_product_view(uuid, uuid) from public;
revoke all on function public.similar_products(uuid, uuid) from public;
grant execute on function public.log_product_view(uuid, uuid) to anon, authenticated, service_role;
grant execute on function public.similar_products(uuid, uuid) to anon, authenticated, service_role;
