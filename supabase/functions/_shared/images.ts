// Finds one real photo for a product and stores it in Supabase Storage.
//   1. Icecat Open Catalog: licensed manufacturer images. Needs ICECAT_USER and the product's GTIN/EAN.
//      https://iceclog.com/manual-for-icecat-json-product-requests/
//   2. SerpApi Google Shopping: the best-matching offer (same model, no kits), then its catalogue photo.
//      Needs SERPAPI_KEY (250 free searches a month). The same call also gives a price range.
// Never scrapes Google Images or shop pages. Each product is looked up once (image_checked_at).
import type { SupabaseClient } from 'npm:@supabase/supabase-js@2';
import { env } from './db.ts';

export type ImageResult = {
  status: 'found' | 'none' | 'skipped' | 'error';
  source?: string;
  url?: string;
  price?: { min: number; max: number };
  note?: string;
};

type Product = { id: string; name: string; brand: string | null; gtin?: string | null };

export async function findProductImage(db: SupabaseClient, p: Product): Promise<ImageResult> {
  const providers = (env('IMAGE_PROVIDERS', 'icecat,google_shopping') ?? '').split(',').map(s => s.trim());
  // No keys yet: leave the product unchecked so it's looked up once keys are added.
  if (!env('SERPAPI_KEY') && !env('ICECAT_USER')) return { status: 'skipped', note: 'No SERPAPI_KEY or ICECAT_USER set' };
  let found: { url: string; source: string; credit: string } | null = null;
  let price: { min: number; max: number } | undefined;
  const notes: string[] = [];

  for (const provider of providers) {
    try {
      if (provider === 'icecat' && p.gtin && env('ICECAT_USER')) {
        const url = await fromIcecat(p.gtin);
        if (url) { found = { url, source: 'icecat', credit: 'Icecat' }; break; }
      }
      if (provider === 'google_shopping' && env('SERPAPI_KEY')) {
        const r = await fromGoogleShopping(p.name);
        if (r) {
          price = r.price;
          if (r.image) { found = { url: r.image, source: 'google_shopping', credit: r.shop ?? 'Google Shopping' }; break; }
        }
      }
    } catch (e) {
      notes.push(`${provider}: ${String(e).slice(0, 120)}`);
    }
  }

  const now = new Date().toISOString();
  if (!found) {
    await db.from('products').update({ image_source: 'none', image_checked_at: now }).eq('id', p.id);
    return { status: notes.length ? 'error' : 'none', price, note: notes.join('; ') || undefined };
  }

  // Copy the file into our own bucket, so source links that change or expire don't break the app.
  const stored = await rehost(db, p.id, found.url).catch(() => null);
  await db.from('products').update({
    image_url: stored ?? found.url,
    image_source: found.source,
    image_credit: found.credit,
    image_checked_at: now,
  }).eq('id', p.id);
  return { status: 'found', source: found.source, url: stored ?? found.url, price };
}

async function fromIcecat(gtin: string): Promise<string | null> {
  const user = env('ICECAT_USER')!;
  const headers: Record<string, string> = {};
  const token = env('ICECAT_API_TOKEN');
  if (token) headers['api-token'] = token;
  const res = await fetch(`https://live.icecat.biz/api?lang=EN&shopname=${encodeURIComponent(user)}&GTIN=${encodeURIComponent(gtin)}`, { headers });
  if (!res.ok) return null; // 404 when Icecat doesn't have it, or 403 when the brand is Full Icecat only
  const data = await res.json();
  const img = data?.data?.Image;
  const main = (data?.data?.Gallery ?? []).find((g: any) => g.IsMain === 'Y') ?? (data?.data?.Gallery ?? [])[0];
  return img?.Pic500x500 || img?.HighPic || main?.Pic500x500 || main?.Pic || null;
}

async function fromGoogleShopping(name: string): Promise<{ image?: string; shop?: string; price?: { min: number; max: number } } | null> {
  const key = env('SERPAPI_KEY')!;
  const gl = env('PRICE_COUNTRY', 'it');
  const res = await fetch(`https://serpapi.com/search.json?engine=google_shopping&q=${encodeURIComponent(name)}&gl=${gl}&hl=${gl}&api_key=${key}`);
  if (!res.ok) throw new Error(`serpapi ${res.status}`);
  const data = await res.json();
  const words = name.toLowerCase().split(/\s+/).filter(w => w.length > 2);
  const query = ` ${name.toLowerCase()} `;
  // Model words that make a different product (iPhone 17 Pro is not iPhone 17), and kits or bundles,
  // only count when the search itself has them.
  const variants = ['pro', 'max', 'plus', 'ultra', 'mini', 'lite', 'air', 'fe', 'kit', 'set', 'bundle', 'confezione', 'pack', 'combo'];
  const scored = (data.shopping_results ?? []).map((r: any) => {
    const t = ` ${String(r.title ?? '').toLowerCase()} `;
    // Skip cases, covers, spare parts and used items that mention the product name.
    if (/\b(cover|custodia|case|cuscinetti|ricambio|replacement|pellicola|adapter|adattatore|ricondizionato|refurbished|usato)\b/.test(t)) return null;
    const hits = words.filter(w => t.includes(w)).length;
    if (hits < Math.ceil(words.length * 0.6)) return null;
    const extra = variants.filter(v => new RegExp(`\\b${v}\\b`).test(t) && !new RegExp(`\\b${v}\\b`).test(query)).length;
    // Results tied to Google's product catalogue usually carry the maker's own photo on white.
    const catalogue = r.immersive_product_page_token || r.product_id || r.multiple_sources ? 1 : 0;
    return { r, score: hits * 2 - extra * 5 + catalogue * 1.5 - String(r.title ?? '').length / 100 };
  }).filter(Boolean) as { r: any; score: number }[];
  const matching = scored.filter(s => s.score > 0).map(s => s.r);
  if (matching.length === 0) return null;
  const withImage = scored.filter(s => s.score > 0 && (s.r.serpapi_thumbnail || s.r.thumbnail))
    .sort((a, b) => b.score - a.score)[0]?.r;
  // The shop's thumbnail is small and often a seller's own photo. The catalogue page has the main
  // product photos at a larger size, so use its first one when we can (one more search).
  let image: string | undefined = withImage ? (withImage.serpapi_thumbnail ?? withImage.thumbnail) : undefined;
  const best = scored.filter(s => s.score > 0 && s.r.immersive_product_page_token).sort((a, b) => b.score - a.score)[0]?.r;
  if (best) {
    const big = await catalogueImage(best.immersive_product_page_token, key).catch(() => null);
    if (big) image = big;
  }
  const prices = matching.map((r: any) => r.extracted_price).filter((n: unknown) => typeof n === 'number').sort((a: number, b: number) => a - b);
  const trimmed = prices.length >= 5 ? prices.slice(1, -1) : prices;
  return {
    image,
    shop: best?.source ?? withImage?.source,
    price: trimmed.length ? { min: trimmed[0], max: trimmed[trimmed.length - 1] } : undefined,
  };
}

async function catalogueImage(token: string, key: string): Promise<string | null> {
  const res = await fetch(`https://serpapi.com/search.json?engine=google_immersive_product&page_token=${encodeURIComponent(token)}&api_key=${key}`);
  if (!res.ok) return null;
  const data = await res.json();
  const thumbs: unknown[] = data?.product_results?.thumbnails ?? [];
  const first = thumbs.find(t => typeof t === 'string') as string | undefined;
  return first ?? null;
}

async function rehost(db: SupabaseClient, productId: string, url: string): Promise<string | null> {
  const res = await fetch(url);
  if (!res.ok) return null;
  const type = res.headers.get('content-type') ?? 'image/jpeg';
  if (!type.startsWith('image/')) return null;
  const bytes = new Uint8Array(await res.arrayBuffer());
  if (bytes.length > 3_000_000) return null;
  const ext = type.includes('png') ? 'png' : type.includes('webp') ? 'webp' : 'jpg';
  const path = `${productId}.${ext}`;
  const { error } = await db.storage.from('product-images').upload(path, bytes, { contentType: type, upsert: true });
  if (error) return null;
  return db.storage.from('product-images').getPublicUrl(path).data.publicUrl;
}
