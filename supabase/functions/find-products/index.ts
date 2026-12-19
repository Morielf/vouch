// POST /functions/v1/find-products   Body: { "query": "iphone 18" }  or  { "photoFor": "<product id>" }
// Returns product cards for anything a person types, not only what's in the catalogue:
//   1. Products already in Vouch whose name has every word of the query.
//   2. The saved answer for this query, if it was looked up in the last FIND_CACHE_DAYS days.
//   3. Otherwise one shop catalogue lookup (Amazon when it's set up, then Google Shopping), which
//      creates a product for each model found, with its photo copied into the product-images bucket.
// photoFor: shop search results only carry small photos. When someone opens a product found this way,
// the app asks once for the big photo from Google's catalogue page (one more search, only for products people open).
// Keeps inside the SerpApi free allowance with FIND_MONTHLY_BUDGET and FIND_DAILY_LIMIT.
import { corsHeaders, json } from '../_shared/cors.ts';
import { adminClient, env } from '../_shared/db.ts';
import { slugify } from '../_shared/links.ts';
import { rehost } from '../_shared/storage.ts';
import { bigPhoto, hasKey, lookInShops, providerOrder } from '../_shared/catalogue.ts';
import { canonicalQuery, type Found, isCloseMatch, tokens } from '../_shared/grouping.ts';

const CACHE_DAYS = Number(env('FIND_CACHE_DAYS', '14'));
const EMPTY_CACHE_DAYS = Number(env('FIND_EMPTY_CACHE_DAYS', '2'));
// Calls a month per provider. SerpApi: 200 of its 250 free (the rest is for photos). Serper: its 2,500 free last 6 months.
const MONTHLY_BUDGET: Record<string, number> = {
  google_shopping: Number(env('FIND_MONTHLY_BUDGET', '200')),
  serper: Number(env('FIND_SERPER_MONTHLY_BUDGET', '1500')),
  amazon: 100_000,
};
const DAILY_LIMIT = Number(env('FIND_DAILY_LIMIT', '300')); // all providers together

// Part of the saved-answer key. Raise it when grouping changes, so answers made by the old rules aren't reused.
const GROUPING_VERSION = 'v3';
// A plain name can bring back only covers and parts. Asking for its price ("iphone duo prezzo") brings back the product.
const RETRY_WORD = env('FIND_RETRY_WORD', 'prezzo');

type DB = ReturnType<typeof adminClient>;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  try {
    const body = await req.json().catch(() => ({}));
    if (typeof body.photoFor === 'string') return json(await upgradePhoto(adminClient(), body.photoFor));
    const typed = typeof body.query === 'string' ? body.query.trim().slice(0, 80) : '';
    const raw = canonicalQuery(typed);
    const words = tokens(raw);
    if (words.length === 0) return json({ error: 'bad_request', message: 'Type a product name.' }, 400);
    const key = `${GROUPING_VERSION}:${words.join(' ')}`;
    const db = adminClient();

    // 1. Already in Vouch
    const inCatalogue = await catalogueMatches(db, raw, words);

    // 2. Asked before
    const { data: cached } = await db.from('search_cache').select('product_ids, fetched_at, provider').eq('query_key', key).maybeSingle();
    if (cached) {
      const age = (Date.now() - new Date(cached.fetched_at).getTime()) / 86_400_000;
      const fresh = age < (cached.product_ids.length ? CACHE_DAYS : EMPTY_CACHE_DAYS);
      if (fresh || body.dryRun) {
        return json({ source: 'cache', products: await cards(db, merge(inCatalogue, cached.product_ids)) });
      }
    }
    if (body.dryRun) return json({ source: 'catalogue', products: await cards(db, inCatalogue) });

    // 3. Look in the shops, within budget
    const usable = [];
    for (const p of providerOrder()) if (hasKey(p) && await withinBudget(db, p)) usable.push(p);
    if (usable.length === 0) {
      return json({
        source: 'limit',
        products: await cards(db, inCatalogue),
        message: 'Vouch has looked up as many new products as it can for now. Try again tomorrow.',
      });
    }

    let found: Found[] = [];
    let provider = 'none';
    const notes: string[] = [];
    search: for (const p of usable) {
      for (const searchText of [raw, `${raw} ${RETRY_WORD}`]) {
        const r = await lookInShops(p, raw, searchText);
        if (r.paid) await db.from('provider_calls').insert({ provider: p, query: tokens(searchText).join(' '), ok: r.status === 'ok' });
        if (r.note) notes.push(`${p}: ${r.note}`);
        if (r.status !== 'ok') break; // the provider is down or refused: a second try won't help
        provider = p;
        found = r.found;
        if (found.length) break search;
      }
    }
    if (provider === 'none') {
      console.error('find-products: no provider worked', notes);
      return json({ source: 'error', products: await cards(db, inCatalogue), message: 'Couldn’t reach the shops just now. Try again in a moment.' });
    }

    const ids: string[] = [];
    const photos: Promise<void>[] = [];
    for (const f of found) {
      const id = await upsertProduct(db, f, provider, photos).catch(e => { console.error('upsert', f.name, e); return null; });
      if (id && !ids.includes(id)) ids.push(id);
    }
    await Promise.all(photos);
    await db.from('search_cache').upsert({ query_key: key, provider, product_ids: ids, fetched_at: new Date().toISOString() });

    const products = await cards(db, merge(inCatalogue, ids));
    return json({
      source: 'live',
      products,
      message: products.length ? undefined : `Shops don’t have anything called “${typed}” right now. It may not be out yet, or try fewer words.`,
    });
  } catch (e) {
    console.error(e);
    return json({ error: 'server_error', message: 'Something went wrong on Vouch’s side. Try again in a moment.' }, 500);
  }
});

async function withinBudget(db: DB, provider: string, reserve = 0) {
  const monthStart = new Date(); monthStart.setUTCDate(1); monthStart.setUTCHours(0, 0, 0, 0);
  const dayStart = new Date(Date.now() - 86_400_000);
  const [{ count: month }, { count: day }] = await Promise.all([
    db.from('provider_calls').select('id', { count: 'exact', head: true }).eq('provider', provider).gte('created_at', monthStart.toISOString()),
    db.from('provider_calls').select('id', { count: 'exact', head: true }).gte('created_at', dayStart.toISOString()),
  ]);
  return (month ?? 0) < (MONTHLY_BUDGET[provider] ?? 0) - reserve && (day ?? 0) < DAILY_LIMIT;
}

/** Swaps a found product's small photo for the big one, once. Returns the product card when it changed. */
async function upgradePhoto(db: DB, id: string) {
  if (!/^[0-9a-f-]{36}$/i.test(id)) return { updated: false };
  const { data: p } = await db.from('products').select('id, shopping_token, photo_upgraded_at').eq('id', id).maybeSingle();
  if (!p?.shopping_token || p.photo_upgraded_at) return { updated: false };
  // Keep 10 searches back for new queries: a small photo is better than no results.
  if (!(await withinBudget(db, 'google_shopping', 10))) return { updated: false };
  // Mark first, so two phones opening the same product don't both pay.
  const { data: claimed } = await db.from('products').update({ photo_upgraded_at: new Date().toISOString() })
    .eq('id', id).is('photo_upgraded_at', null).select('id');
  if (!claimed?.length) return { updated: false };
  await db.from('provider_calls').insert({ provider: 'google_shopping', query: `photo:${id}` });
  const url = await bigPhoto(p.shopping_token).catch(() => null);
  const stored = url ? await rehost(db, id, url, '-large').catch(() => null) : null;
  if (!stored) return { updated: false };
  await db.from('products').update({ image_url: stored }).eq('id', id);
  const [product] = await cards(db, [id]);
  return { updated: true, product };
}

function merge(a: string[], b: string[]) { return [...new Set([...a, ...b])]; }

async function cards(db: DB, ids: string[]) {
  if (ids.length === 0) return [];
  const { data, error } = await db.rpc('products_by_ids', { p_ids: ids });
  if (error) throw error;
  return data ?? [];
}

/** Catalogue products with every word of the query in their name or brand. Without any, the ones a typo away. */
async function catalogueMatches(db: DB, raw: string, words: string[]): Promise<string[]> {
  const { data } = await db.rpc('search_products', { p_query: raw });
  const near: { id: string; text: string }[] = (data ?? []).map((p: any) => ({ id: p.id, text: `${p.brand ?? ''} ${p.name}` }));
  const exact = near.filter(p => { const have = new Set(tokens(p.text)); return words.every(w => have.has(w)); });
  return (exact.length > 0 ? exact : near.filter(p => isCloseMatch(raw, p.text))).map(p => p.id);
}

/** Same model, ignoring the brand word: "Apple iPhone 17" and "iPhone 17" match, "iPhone 17 Pro" doesn't. */
function modelKey(name: string, brand: string | null) {
  const b = brand ? tokens(brand) : [];
  return [...new Set(tokens(name).filter(w => !b.includes(w)))].sort().join(' ');
}

/** Finds or adds the product. Photo copies are started and added to `photos`, so many can run at once. */
async function upsertProduct(db: DB, f: Found, provider: string, photos: Promise<void>[]): Promise<string | null> {
  const want = modelKey(f.name, f.brand);
  // Reuse a product we already have for this model (catalogue or an earlier search).
  const { data: near } = await db.rpc('search_products', { p_query: f.name });
  const same = (near ?? []).find((p: any) => modelKey(p.name, p.brand ?? f.brand) === want);
  if (same) return same.id;

  const slug = slugify(f.name);
  const { data: bySlug } = await db.from('products').select('id').eq('slug', slug).maybeSingle();
  if (bySlug) return bySlug.id;

  const now = new Date().toISOString();
  const price = f.price ? {
    price_min: Math.floor(f.price.min / 10) * 10,
    price_max: Math.max(Math.ceil(f.price.max / 10) * 10, Math.floor(f.price.min / 10) * 10 + 10),
    price_source: 'google_shopping', price_checked_at: now,
  } : { price_source: 'none' };
  const { data: row, error } = await db.from('products').insert({
    slug, name: f.name, brand: f.brand, category_slug: f.category, added_by: `find:${provider}`, ...price,
    // Marked as checked so the photo lookup in `search` doesn't spend another search on it.
    image_source: f.image ? provider : 'none', image_credit: f.shop, image_checked_at: now, shopping_token: f.token,
  }).select('id').single();
  if (error) throw error;

  if (f.image) photos.push(savePhoto(db, row.id, f.image));
  return row.id;
}

async function savePhoto(db: DB, id: string, image: string): Promise<void> {
  const stored = await rehost(db, id, image).catch(() => null);
  const { error } = await db.from('products').update({ image_url: stored ?? image }).eq('id', id);
  if (error) console.error('photo', id, error);
}
