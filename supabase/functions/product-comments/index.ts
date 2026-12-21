// POST /functions/v1/product-comments   Body: { "productId": "<uuid>" }
// Called by the app when a product page opens. Fetches real comments (YouTube first, then Bluesky, Stack Exchange,
// Hacker News) when the saved ones are older than COMMENTS_TTL_HOURS, and has the AI tag each one positive,
// negative, mixed or no opinion. The app reads them back through product_page.
// Answers: { status: "fresh" | "updated" | "limit" | "unavailable", comments }
import { corsHeaders, json } from '../_shared/cors.ts';
import { adminClient, env } from '../_shared/db.ts';
import { fetchAll } from '../_shared/sources.ts';
import { analyzeProduct } from '../_shared/analyze.ts';

const TTL_HOURS = Number(env('COMMENTS_TTL_HOURS', '72'));
// Products that may be refreshed a day. Each uses about 105 of YouTube's 10,000 free daily units and one AI request.
const DAILY_LIMIT = Number(env('COMMENTS_DAILY_LIMIT', '60'));
const PROVIDER = 'comments';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  try {
    const { productId } = await req.json().catch(() => ({}));
    if (typeof productId !== 'string' || !/^[0-9a-f-]{36}$/i.test(productId)) return json({ error: 'bad_request', message: 'productId required' }, 400);
    const db = adminClient();

    const { data: product, error } = await db.from('products')
      .select('id, name, brand, category_slug, comments_fetched_at').eq('id', productId).maybeSingle();
    if (error) throw error;
    if (!product) return json({ error: 'not_found', message: 'That product isn\u2019t in Vouch.' }, 404);

    const count = async () => {
      const { count } = await db.from('source_comments').select('id', { count: 'exact', head: true }).eq('product_id', productId);
      return count ?? 0;
    };
    const age = product.comments_fetched_at ? (Date.now() - new Date(product.comments_fetched_at).getTime()) / 3_600_000 : Infinity;
    if (age < TTL_HOURS) return json({ status: 'fresh', comments: await count() });
    if (!env('YOUTUBE_API_KEY')) return json({ status: 'unavailable', comments: await count() });

    const since = new Date(Date.now() - 86_400_000).toISOString();
    const { count: used } = await db.from('provider_calls').select('id', { count: 'exact', head: true })
      .eq('provider', PROVIDER).gte('created_at', since);
    if ((used ?? 0) >= DAILY_LIMIT) return json({ status: 'limit', comments: await count() });

    // Mark it first, so a second phone opening the same product doesn't fetch it again at the same time.
    await db.from('products').update({ comments_fetched_at: new Date().toISOString() }).eq('id', productId);
    const results = await fetchAll(product.name, product.category_slug, product.brand);
    const ok = results.some(r => r.status === 'ok');
    await db.from('provider_calls').insert({ provider: PROVIDER, query: product.name.slice(0, 120), ok });
    const rows = results.flatMap(r => r.comments.map(c => ({ ...c, product_id: productId, fetched_at: new Date().toISOString() })));
    if (rows.length > 0) {
      const { error: upsertError } = await db.from('source_comments').upsert(rows, { onConflict: 'product_id,platform,external_id' });
      if (upsertError) throw upsertError;
    }
    if (!ok) {
      // Every source failed (for example YouTube's quota ran out): try again next time instead of in 72 hours.
      await db.from('products').update({ comments_fetched_at: product.comments_fetched_at }).eq('id', productId);
    }

    let analysis: unknown = { status: 'not_needed' };
    if (rows.length > 0) {
      try { analysis = await analyzeProduct(db, productId); }
      catch (e) { analysis = { status: 'error', note: String(e).slice(0, 200) }; console.error('analyze', product.name, e); }
    }
    const sources = results.map(r => ({ platform: r.platform, status: r.status, count: r.comments.length, note: r.note }));
    return json({ status: 'updated', comments: await count(), sources, analysis });
  } catch (e) {
    console.error(e);
    return json({ error: 'server_error', message: 'Something went wrong on Vouch\u2019s side. Try again in a moment.' }, 500);
  }
});
