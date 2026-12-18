-- product_page takes text, so it finds a product by id or by slug.
-- Saves, likes and history made in sample mode keep the sample slugs as ids; with a uuid parameter
-- opening them failed with "invalid input syntax for type uuid".
drop function if exists public.product_page(uuid);
create or replace function public.product_page(p_id text) returns jsonb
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
  -- An id, or a slug: products saved on the phone in sample mode carry slugs ("iphone-17").
  where p.id::text = lower(p_id) or p.slug = lower(p_id)
  limit 1
$$;
grant execute on function public.product_page(text) to anon, authenticated, service_role;
