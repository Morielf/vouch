// POST /functions/v1/search
// Body: { "query": "sony xm6" } or { "url": "https://www.amazon.it/..." } or { "productId": "...", "refresh": true }
// Finds or creates the product, refreshes its platform comments when they are older than
// COMMENTS_TTL_HOURS, runs the AI analysis when the comments changed, and returns the product id.
import { corsHeaders, json } from '../_shared/cors.ts';
import { adminClient, env } from '../_shared/db.ts';
import { nameFromURL, slugify, titleFromPage } from '../_shared/links.ts';
import { fetchAll } from '../_shared/sources.ts';
import { analyzeProduct } from '../_shared/analyze.ts';
import { findProductImage } from '../_shared/images.ts';

const TTL_HOURS = Number(env('COMMENTS_TTL_HOURS', '72'));
const NEW_PRODUCTS_PER_DAY = Number(env('NEW_PRODUCTS_PER_DAY', '80')); // keeps YouTube quota safe

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  try {
    const body = await req.json().catch(() => ({}));
    const db = adminClient();

    // ---- 1. Work out the product name ----
    let name: string | null = typeof body.query === 'string' ? body.query.trim().slice(0, 120) : null;
    let asin: string | null = null;
    if (!name && typeof body.url === 'string') {
      const parsed = nameFromURL(body.url);
      asin = parsed.asin;
      name = parsed.name ?? (await titleFromPage(body.url));
      if (!name) return json({ error: 'no_product_in_link', message: 'Couldn’t find a product name in that link. Try typing it instead.' }, 422);
    }

    // ---- 2. Find or create it ----
    let product: { id: string; name: string; brand: string | null; category_slug: string | null; comments_fetched_at: string | null } | null = null;
    if (typeof body.productId === 'string') {
      const { data } = await db.from('products').select('id, name, brand, category_slug, comments_fetched_at').eq('id', body.productId).single();
      product = data;
    } else if (name && name.length >= 2) {
      const { data: matches } = await db.rpc('search_products', { p_query: name });
      const best = (matches ?? [])[0];
      if (best && similar(best.name, name)) {
        const { data } = await db.from('products').select('id, name, brand, category_slug, comments_fetched_at').eq('id', best.id).single();
        product = data;
      } else {
        const since = new Date(Date.now() - 86_400_000).toISOString();
        const { count } = await db.from('products').select('id', { count: 'exact', head: true }).gte('created_at', since);
        if ((count ?? 0) >= NEW_PRODUCTS_PER_DAY) {
          return json({ error: 'daily_limit', message: 'Vouch has looked up as many new products as it can today. Try one from Discover, or again tomorrow.' }, 429);
        }
        const clean = titleCase(name);
        const cols = 'id, name, brand, category_slug, comments_fetched_at';
        const { data: existing } = await db.from('products').select(cols).eq('slug', slugify(clean)).maybeSingle();
        if (existing) {
          product = existing;
        } else {
          // New products have no price until a price provider fills it in.
          const { data, error } = await db.from('products')
            .insert({ slug: slugify(clean), name: clean, amazon_asin: asin, price_source: 'none' })
            .select(cols).single();
          if (error) throw error;
          product = data;
        }
      }
    }
    if (!product) return json({ error: 'bad_request', message: 'Send a query, a url or a productId.' }, 400);

    // ---- 3. Refresh comments when stale ----
    const stale = !product.comments_fetched_at ||
      Date.now() - new Date(product.comments_fetched_at).getTime() > TTL_HOURS * 3_600_000 ||
      body.refresh === true;
    let sources: { platform: string; status: string; count: number; note?: string }[] = [];
    if (stale) {
      const results = await fetchAll(product.name, product.category_slug, product.brand);
      sources = results.map(r => ({ platform: r.platform, status: r.status, count: r.comments.length, note: r.note }));
      const rows = results.flatMap(r => r.comments.map(c => ({ ...c, product_id: product!.id, fetched_at: new Date().toISOString() })));
      if (rows.length > 0) {
        const { error } = await db.from('source_comments').upsert(rows, { onConflict: 'product_id,platform,external_id' });
        if (error) throw error;
      }
      await db.from('products').update({ comments_fetched_at: new Date().toISOString() }).eq('id', product.id);
    }

    // ---- 3b. Real photo, looked up once per product (and a price range when the photo comes from Google Shopping) ----
    let image: unknown = { status: 'cached' };
    const { data: imgRow } = await db.from('products').select('image_checked_at, gtin, price_source').eq('id', product.id).single();
    if (imgRow && !imgRow.image_checked_at) {
      try {
        const r = await findProductImage(db, { id: product.id, name: product.name, brand: product.brand, gtin: imgRow.gtin });
        image = { status: r.status, source: r.source };
        // New products have no price yet: use the range from the same Google Shopping search.
        if (r.price && imgRow.price_source === 'none') {
          await db.from('products').update({
            price_min: Math.floor(r.price.min / 10) * 10,
            price_max: Math.max(Math.ceil(r.price.max / 10) * 10, Math.floor(r.price.min / 10) * 10 + 10),
            price_source: 'google_shopping', price_checked_at: new Date().toISOString(),
          }).eq('id', product.id);
        }
      } catch (e) { image = { status: 'error', note: String(e).slice(0, 160) }; }
    }

    // ---- 4. AI analysis (skips itself when nothing changed) ----
    let analysis: unknown = { status: 'not_needed' };
    if (stale) {
      try { analysis = await analyzeProduct(db, product.id); }
      catch (e) { analysis = { status: 'error', note: String(e).slice(0, 200) }; }
    }

    return json({ productId: product.id, name: product.name, refreshed: stale, sources, analysis, image });
  } catch (e) {
    console.error(e);
    return json({ error: 'server_error', message: 'Something went wrong on Vouch’s side. Try again in a moment.' }, 500);
  }
});

function words(s: string) { return s.toLowerCase().split(/[^a-z0-9]+/).filter(w => w.length > 1); }
function similar(a: string, b: string) {
  // Share at least 60% of the shorter name's words, and at least 2 words unless one name is a single word.
  const A = new Set(words(a)), B = new Set(words(b));
  const shared = [...B].filter(w => A.has(w)).length;
  const shorter = Math.min(A.size, B.size);
  if (shorter === 0) return false;
  return shared / shorter >= 0.6 && (shared >= 2 || shorter === 1 && A.size === B.size);
}
function titleCase(s: string) {
  return s.split(/\s+/).map(w => /[A-Z0-9]/.test(w) ? w : w.charAt(0).toUpperCase() + w.slice(1)).join(' ');
}
