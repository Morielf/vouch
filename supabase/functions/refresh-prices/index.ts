// POST /functions/v1/refresh-prices   (service role only; run daily with pg_cron, see README)
// Updates price ranges using the provider named in PRICE_PROVIDER:
//   catalogue (default)  do nothing: keep the sample ranges from seed.sql
//   google_shopping      SerpApi's Google Shopping endpoint (250 free searches/month, then paid).
//                        Needs SERPAPI_KEY. Checks PRICE_BATCH products per run, oldest first.
//   amazon               Amazon Creators API. Needs Associates account with 10 qualifying sales in
//                        30 days. Not implemented yet: see priceFromAmazon below.
// Ranges are rounded outwards to the nearest 10, e.g. 52.99-58.50 -> 50-60.
import { corsHeaders, json } from '../_shared/cors.ts';
import { adminClient, env } from '../_shared/db.ts';

type Range = { min: number; max: number; offers: { store: string; url: string; price: number }[] };

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  const token = req.headers.get('Authorization')?.replace(/^Bearer\s+/i, '');
  if (token !== Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')) return json({ error: 'forbidden' }, 403);

  const provider = env('PRICE_PROVIDER', 'catalogue');
  if (provider === 'catalogue') return json({ provider, updated: 0, note: 'Using sample catalogue ranges.' });

  const db = adminClient();
  const batch = Number(env('PRICE_BATCH', '8'));
  const { data: products } = await db.from('products').select('id, name, amazon_asin')
    .order('price_checked_at', { ascending: true, nullsFirst: true }).limit(batch);

  const results = [];
  for (const p of products ?? []) {
    try {
      const r = provider === 'google_shopping' ? await priceFromGoogleShopping(p.name)
        : provider === 'amazon' ? await priceFromAmazon(p.amazon_asin) : null;
      if (!r) { results.push({ id: p.id, status: 'no_price' }); continue; }
      await db.from('products').update({
        price_min: Math.floor(r.min / 10) * 10,
        price_max: Math.max(Math.ceil(r.max / 10) * 10, Math.floor(r.min / 10) * 10 + 10),
        price_source: provider, price_checked_at: new Date().toISOString(),
      }).eq('id', p.id);
      results.push({ id: p.id, status: 'ok', min: r.min, max: r.max });
    } catch (e) {
      results.push({ id: p.id, status: 'error', note: String(e).slice(0, 160) });
    }
  }
  return json({ provider, results });
});

async function priceFromGoogleShopping(name: string): Promise<Range | null> {
  const key = env('SERPAPI_KEY');
  if (!key) throw new Error('SERPAPI_KEY not set');
  const gl = env('PRICE_COUNTRY', 'it');
  const res = await fetch(`https://serpapi.com/search.json?engine=google_shopping&q=${encodeURIComponent(name)}&gl=${gl}&hl=it&api_key=${key}`);
  if (!res.ok) throw new Error(`serpapi ${res.status}`);
  const data = await res.json();
  const words = name.toLowerCase().split(/\s+/).filter(w => w.length > 2);
  const offers = (data.shopping_results ?? [])
    .filter((r: any) => typeof r.extracted_price === 'number' &&
      words.filter(w => String(r.title).toLowerCase().includes(w)).length >= Math.ceil(words.length * 0.6))
    .slice(0, 10)
    .map((r: any) => ({ store: r.source, url: r.product_link ?? r.link, price: r.extracted_price }));
  if (offers.length === 0) return null;
  // Drop the cheapest and dearest outliers when there are enough offers (accessories, bundles).
  const prices = offers.map((o: any) => o.price).sort((a: number, b: number) => a - b);
  const trimmed = prices.length >= 5 ? prices.slice(1, -1) : prices;
  return { min: trimmed[0], max: trimmed[trimmed.length - 1], offers };
}

// Amazon Creators API (replaced PA-API 5 in 2026). Access opens after 10 qualifying sales in the
// last 30 days: https://affiliate-program.amazon.com/creatorsapi/docs/en-us/introduction
// Implement GetItems with the credentials from Associates Central here once you have them.
async function priceFromAmazon(_asin: string | null): Promise<Range | null> {
  throw new Error('Amazon Creators API not set up yet');
}
