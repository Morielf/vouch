// Looks a product up in shop catalogues when it isn't in Vouch yet, and turns the offers into products.
// Providers, tried in the order of FIND_PROVIDERS (default "amazon,serper,google_shopping"):
//   amazon           Amazon Product Advertising API on amazon.it. Not built yet: needs an approved
//                    Associates account (AMAZON_PAAPI_ACCESS_KEY, AMAZON_PAAPI_SECRET_KEY, AMAZON_AFFILIATE_TAG).
//                    Skipped until those secrets exist.
//   serper           Serper.dev Google Shopping (SERPER_API_KEY). 2,500 free searches, then about $1 per 1,000.
//   google_shopping  SerpApi Google Shopping (SERPAPI_KEY). One search per new query, 250 free a month.
// Never scrapes shop pages or Google directly.
import { env } from './db.ts';
import { type Found, groupOffers, parsePrice } from './grouping.ts';

export type ProviderResult = { provider: string; status: 'ok' | 'skipped' | 'error'; found: Found[]; paid: boolean; note?: string };

export function providerOrder(): string[] {
  return (env('FIND_PROVIDERS', 'amazon,serper,google_shopping') ?? '').split(',').map(s => s.trim()).filter(Boolean);
}

/** `searchText` is what the shop search gets; results are still matched against `query`. */
export async function lookInShops(provider: string, query: string, searchText = query): Promise<ProviderResult> {
  try {
    if (provider === 'amazon') return await fromAmazon(query);
    if (provider === 'google_shopping') return await fromGoogleShopping(query, searchText);
    if (provider === 'serper') return await fromSerper(query, searchText);
    return { provider, status: 'skipped', found: [], paid: false, note: 'unknown provider' };
  } catch (e) {
    return { provider, status: 'error', found: [], paid: true, note: String(e).slice(0, 200) };
  }
}

// ---------- Amazon (slot for later) ----------

async function fromAmazon(_query: string): Promise<ProviderResult> {
  if (!env('AMAZON_PAAPI_ACCESS_KEY') || !env('AMAZON_PAAPI_SECRET_KEY')) {
    return { provider: 'amazon', status: 'skipped', found: [], paid: false, note: 'Amazon API keys not set' };
  }
  // TODO: SearchItems on webservices.amazon.it (marketplace www.amazon.it), map each item to Found,
  // and keep the ASIN so Buy links go straight to the product with the affiliate tag.
  return { provider: 'amazon', status: 'skipped', found: [], paid: false, note: 'Amazon lookup not built yet' };
}

// ---------- Google Shopping via SerpApi ----------

/** The first big photo on Google's catalogue page for a product (one SerpApi search). */
export async function bigPhoto(token: string): Promise<string | null> {
  const key = env('SERPAPI_KEY');
  if (!key) return null;
  const res = await fetch(`https://serpapi.com/search.json?engine=google_immersive_product&page_token=${encodeURIComponent(token)}&api_key=${key}`);
  if (!res.ok) throw new Error(`serpapi ${res.status}`);
  const data = await res.json();
  const thumbs: unknown[] = data?.product_results?.thumbnails ?? [];
  return (thumbs.find(t => typeof t === 'string') as string | undefined) ?? null;
}

async function fromGoogleShopping(query: string, searchText: string): Promise<ProviderResult> {
  const key = env('SERPAPI_KEY');
  if (!key) return { provider: 'google_shopping', status: 'skipped', found: [], paid: false, note: 'SERPAPI_KEY not set' };
  const gl = env('PRICE_COUNTRY', 'it');
  const res = await fetch(`https://serpapi.com/search.json?engine=google_shopping&q=${encodeURIComponent(searchText)}&gl=${gl}&hl=${gl}&api_key=${key}`);
  if (!res.ok) throw new Error(`serpapi ${res.status}`);
  const data = await res.json();
  return { provider: 'google_shopping', status: 'ok', found: groupOffers(query, data.shopping_results ?? []), paid: true };
}

// ---------- Google Shopping via Serper.dev ----------

export function hasKey(provider: string): boolean {
  if (provider === 'serper') return !!env('SERPER_API_KEY');
  if (provider === 'google_shopping') return !!env('SERPAPI_KEY');
  return !!env('AMAZON_PAAPI_ACCESS_KEY') && !!env('AMAZON_PAAPI_SECRET_KEY');
}

async function fromSerper(query: string, searchText: string): Promise<ProviderResult> {
  const key = env('SERPER_API_KEY');
  if (!key) return { provider: 'serper', status: 'skipped', found: [], paid: false, note: 'SERPER_API_KEY not set' };
  const gl = env('PRICE_COUNTRY', 'it')!;
  const res = await fetch('https://google.serper.dev/shopping', {
    method: 'POST',
    headers: { 'X-API-KEY': key, 'Content-Type': 'application/json' },
    body: JSON.stringify({ q: searchText, gl, hl: gl, num: 40 }),
  });
  if (!res.ok) throw new Error(`serper ${res.status}`);
  const data = await res.json();
  // Same shape as SerpApi's results, so grouping works the same.
  const offers = (data.shopping ?? []).map((r: any) => ({
    title: r.title, source: r.source, product_id: r.productId,
    extracted_price: parsePrice(r.price), thumbnail: typeof r.imageUrl === 'string' && r.imageUrl.startsWith('http') ? r.imageUrl : undefined,
  }));
  return { provider: 'serper', status: 'ok', found: groupOffers(query, offers), paid: true };
}
