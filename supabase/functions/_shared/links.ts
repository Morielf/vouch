// Turn a pasted product link into a product name.
// Amazon:  /Sony-WH-1000XM6-Cancelling-Headphones/dp/B0XXXX -> "Sony WH 1000XM6 Cancelling Headphones"
// Others:  last meaningful path segment, else the page's og:title / <title>.

const STOP = new Set(['dp', 'gp', 'product', 'products', 'p', 'item', 'itm', 'de', 'it', 'en', 'html', 'www', 'ref', 's']);

export function nameFromURL(raw: string): { name: string | null; asin: string | null } {
  let url: URL;
  try { url = new URL(raw.trim()); } catch { return { name: null, asin: null }; }
  const asin = url.pathname.match(/\/(?:dp|gp\/product)\/([A-Z0-9]{10})/i)?.[1]?.toUpperCase() ?? null;
  const segments = url.pathname.split('/').filter(Boolean).map(decodeURIComponent);
  const candidates = segments
    .map(s => s.replace(/\.(html?|php|aspx?)$/i, ''))
    .filter(s => !STOP.has(s.toLowerCase()) && !/^[A-Z0-9]{10}$/.test(s) && !/^\d+$/.test(s) && /[a-z]/i.test(s))
    .filter(s => s.split(/[-_+]/).length >= 2);
  const best = candidates.sort((a, b) => b.length - a.length)[0];
  if (!best) return { name: null, asin };
  const name = best.split(/[-_+]+/).filter(w => w && !/^\d{6,}$/.test(w)).slice(0, 8).join(' ');
  return { name: name || null, asin };
}

export async function titleFromPage(raw: string): Promise<string | null> {
  try {
    const res = await fetch(raw, { headers: { 'User-Agent': 'VouchBot/1.0 (+product title lookup)' }, redirect: 'follow' });
    if (!res.ok) return null;
    const html = (await res.text()).slice(0, 200_000);
    const og = html.match(/<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']+)/i)?.[1];
    const title = og ?? html.match(/<title[^>]*>([^<]+)/i)?.[1];
    return title ? decodeEntities(title).split(/\s[|\-–:]\s/)[0].trim().slice(0, 120) : null;
  } catch {
    return null;
  }
}

export function decodeEntities(s: string): string {
  return s.replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#39;|&#x27;/g, "'")
    .replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&nbsp;/g, ' ')
    .replace(/&#(\d+);/g, (_, n) => String.fromCharCode(Number(n)));
}

export function stripHTML(s: string): string {
  return decodeEntities(s.replace(/<p>/gi, '\n\n').replace(/<br\s*\/?>/gi, '\n').replace(/<[^>]+>/g, '')).trim();
}

export function slugify(s: string): string {
  return s.toLowerCase().normalize('NFKD').replace(/[^\w\s-]/g, '').trim().replace(/[\s_]+/g, '-').replace(/-+/g, '-').slice(0, 80);
}
