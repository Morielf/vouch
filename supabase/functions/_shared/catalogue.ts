// Looks a product up in shop catalogues when it isn't in Vouch yet, and turns the offers into products.
// Providers, tried in the order of FIND_PROVIDERS (default "amazon,serper,google_shopping"):
//   amazon           Amazon Product Advertising API on amazon.it. Not built yet: needs an approved
//                    Associates account (AMAZON_PAAPI_ACCESS_KEY, AMAZON_PAAPI_SECRET_KEY, AMAZON_AFFILIATE_TAG).
//                    Skipped until those secrets exist.
//   serper           Serper.dev Google Shopping (SERPER_API_KEY). 2,500 free searches, then about $1 per 1,000.
//   google_shopping  SerpApi Google Shopping (SERPAPI_KEY). One search per new query, 250 free a month.
// Never scrapes shop pages or Google directly.
import { env } from './db.ts';

/** One product model found in a shop catalogue (colours and storage sizes merged). */
export type Found = {
  name: string;          // "Apple iPhone 17 Pro"
  brand: string | null;  // "Apple"
  category: string | null;
  image: string | null;  // photo URL at the source, copied into our bucket later
  shop: string | null;   // whose photo it is
  token: string | null;  // Google's catalogue page for a bigger photo, fetched when someone opens the product
  price: { min: number; max: number } | null;
  offers: number;
};

export type ProviderResult = { provider: string; status: 'ok' | 'skipped' | 'error'; found: Found[]; paid: boolean; note?: string };

export function providerOrder(): string[] {
  return (env('FIND_PROVIDERS', 'amazon,serper,google_shopping') ?? '').split(',').map(s => s.trim()).filter(Boolean);
}

export async function lookInShops(provider: string, query: string): Promise<ProviderResult> {
  try {
    if (provider === 'amazon') return await fromAmazon(query);
    if (provider === 'google_shopping') return await fromGoogleShopping(query);
    if (provider === 'serper') return await fromSerper(query);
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

async function fromGoogleShopping(query: string): Promise<ProviderResult> {
  const key = env('SERPAPI_KEY');
  if (!key) return { provider: 'google_shopping', status: 'skipped', found: [], paid: false, note: 'SERPAPI_KEY not set' };
  const gl = env('PRICE_COUNTRY', 'it');
  const res = await fetch(`https://serpapi.com/search.json?engine=google_shopping&q=${encodeURIComponent(query)}&gl=${gl}&hl=${gl}&api_key=${key}`);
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

async function fromSerper(query: string): Promise<ProviderResult> {
  const key = env('SERPER_API_KEY');
  if (!key) return { provider: 'serper', status: 'skipped', found: [], paid: false, note: 'SERPER_API_KEY not set' };
  const gl = env('PRICE_COUNTRY', 'it')!;
  const res = await fetch('https://google.serper.dev/shopping', {
    method: 'POST',
    headers: { 'X-API-KEY': key, 'Content-Type': 'application/json' },
    body: JSON.stringify({ q: query, gl, hl: gl, num: 40 }),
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

/** "1.339,00 €", "€1,339.00" or "1339 EUR" -> 1339 */
export function parsePrice(raw: unknown): number | undefined {
  if (typeof raw === 'number') return raw;
  if (typeof raw !== 'string') return undefined;
  let s = raw.replace(/[^\d.,]/g, '');
  if (!s) return undefined;
  const lastComma = s.lastIndexOf(','), lastDot = s.lastIndexOf('.');
  if (lastComma > lastDot) s = s.replace(/\./g, '').replace(',', '.');      // 1.339,00
  else if (lastComma === -1 && /\.\d{3}$/.test(s)) s = s.replace(/\./g, ''); // 1.339 (Italian thousands)
  else s = s.replace(/,/g, '');                                               // 1,339.00
  const n = Number(s);
  return Number.isFinite(n) && n > 0 ? n : undefined;
}

/** Exported for tests: turns raw shop offers into at most 8 product models that match the query. */
export function groupOffers(query: string, offers: any[]): Found[] {
  const q = tokens(query);
  const qSet = new Set(q);
  const need = Math.max(1, Math.ceil(q.length * 0.6));
  const groups = new Map<string, { name: string; items: any[]; score: number; catalogue: boolean }>();

  for (const r of offers) {
    const title = String(r.title ?? '');
    const t = tokens(title);
    const tSet = new Set(t);
    // Accessories, spare parts and used items only count when the search asks for them.
    if (ACCESSORY.some(w => tSet.has(w) && !qSet.has(w))) continue;
    // "Batteria per Dyson V15", "Stazione compatibile ...": a part word or "per" before the product name.
    const firstHit = t.findIndex(w => qSet.has(w));
    if (firstHit > 0 && t.slice(0, firstHit).some(w => (PART.includes(w) || w === 'per' || w === 'for') && !qSet.has(w))) continue;
    if (tSet.has('compatibile') || tSet.has('compatible')) continue;
    const hits = q.filter(w => tSet.has(w)).length;
    if (hits < need) continue;
    // Numbers in the search are the model (AirPods Pro 3 is not AirPods Pro 2): they must all be there.
    if (q.some(w => /\d/.test(w) && !tSet.has(w))) continue;
    const name = cleanName(title);
    if (!name) continue;
    const key = [...new Set(tokens(name))].sort().join(' ');
    // Model words the query didn't ask for push a result down (iPhone 17 Pro when you typed iPhone 17).
    const extra = VARIANTS.filter(v => tokens(name).includes(v) && !qSet.has(v)).length;
    const catalogue = r.product_id || r.immersive_product_page_token || r.multiple_sources ? 1 : 0;
    const score = hits * 3 - extra * 2 + catalogue - name.length / 200;
    const g = groups.get(key);
    if (g) { g.items.push(r); g.score = Math.max(g.score, score) + 0.2; g.catalogue ||= !!catalogue; }
    else groups.set(key, { name, items: [r], score, catalogue: !!catalogue });
  }

  // "iPhone 18 Pro" from a seller who left out the brand is the same model as "Apple iPhone 18 Pro".
  const list = [...groups.entries()];
  for (const [k, g] of list) {
    const parent = list.find(([k2, g2]) => k2 !== k && groups.has(k2) &&
      tokens(g2.name).slice(1).join(' ') === tokens(g.name).join(' '));
    if (parent) { parent[1].items.push(...g.items); parent[1].score += 0.2; parent[1].catalogue ||= g.catalogue; groups.delete(k); }
  }
  // "AirPods Pro 3 Sky" or "Galaxy S26 SM-S948" is the same model as "AirPods Pro 3" / "Galaxy S26": merge a name into a
  // shorter one when it only adds words that aren't model words (no Pro/Max/Slim..., no plain numbers like a size).
  const byLength = [...groups.entries()].sort((a, b) => tokens(a[1].name).length - tokens(b[1].name).length);
  for (const [k, g] of byLength) {
    if (!groups.has(k)) continue;
    const mine = tokens(g.name);
    for (const [k2, g2] of byLength) {
      if (k2 === k || !groups.has(k2)) continue;
      const longer = tokens(g2.name);
      // The brand word may be missing from a seller's title ("AirPods Pro 3 Sky" vs "Apple AirPods Pro 3").
      const core = mine.filter((w, i) => !(i === 0 && !longer.includes(w)));
      if (core.length < 2 || longer.length < core.length || longer.join(' ') === mine.join(' ') || !core.every(w => longer.includes(w))) continue;
      const added = longer.filter(w => !mine.includes(w));
      if (added.some(w => VARIANTS.includes(w) || /^\d+$/.test(w))) continue;
      g.items.push(...g2.items); g.score += 0.2; g.catalogue ||= g2.catalogue; groups.delete(k2);
    }
  }
  let kept = [...groups.values()];
  // Far cheaper than the best match: a part, a game or a case listed under the product's name.
  const mid = (g: { items: any[] }) => {
    const ps = g.items.map(r => r.extracted_price).filter((n: unknown): n is number => typeof n === 'number' && n > 0).sort((a, b) => a - b);
    return ps.length ? ps[Math.floor(ps.length / 2)] : null;
  };
  const top = [...kept].sort((a, b) => b.score - a.score)[0];
  const topPrice = top ? mid(top) : null;
  if (topPrice) kept = kept.filter(g => { const m = mid(g); return m === null || m >= topPrice * 0.25; });
  // One-off marketplace listings that aren't in Google's product catalogue are often odd or fake.
  // Drop them when there are enough proper matches.
  if (kept.filter(g => g.catalogue).length >= 2) kept = kept.filter(g => g.catalogue || g.items.length > 1);

  return kept
    .sort((a, b) => b.score - a.score)
    .slice(0, 8)
    .map(g => {
      const withPhoto = [...g.items].sort((a, b) => photoRank(b) - photoRank(a))[0];
      const prices = g.items.map(r => r.extracted_price).filter((n: unknown): n is number => typeof n === 'number' && n > 0).sort((a, b) => a - b);
      // Leave out prices far from the middle one (a spare part or a bundle listed under the same name).
      const median = prices[Math.floor(prices.length / 2)];
      const trimmed = prices.filter(p => p >= median * 0.6 && p <= median * 1.6);
      const brand = g.name.split(' ')[0];
      return {
        name: g.name,
        brand: brand && /[a-z]/i.test(brand) ? brand : null,
        category: guessCategory(`${query} ${g.items.map(r => r.title).join(' ')}`),
        image: withPhoto?.serpapi_thumbnail ?? withPhoto?.thumbnail ?? null,
        shop: withPhoto?.source ?? null,
        token: g.items.find(r => r.immersive_product_page_token)?.immersive_product_page_token ?? null,
        price: trimmed.length ? { min: trimmed[0], max: trimmed[trimmed.length - 1] } : null,
        offers: g.items.length,
      };
    });
}

function photoRank(r: any) {
  return (r.serpapi_thumbnail || r.thumbnail ? 2 : 0) + (r.product_id || r.immersive_product_page_token ? 1 : 0);
}

export function tokens(s: string): string[] {
  return s.toLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '').split(/[^a-z0-9]+/).filter(w => w.length > 1 || /\d/.test(w));
}

// Words that end the model name in a shop title: sizes, colours and selling words.
const COLOURS = ['nero', 'nera', 'bianco', 'bianca', 'blu', 'azzurro', 'celeste', 'rosso', 'rossa', 'rosa', 'verde', 'giallo', 'viola',
  'lavanda', 'grigio', 'argento', 'oro', 'arancione', 'titanio', 'menta', 'salvia', 'black', 'white', 'blue', 'red', 'pink', 'green',
  'yellow', 'purple', 'lavender', 'grey', 'gray', 'silver', 'gold', 'orange', 'titanium', 'midnight', 'starlight', 'graphite'];
const FILLER = ['5g', '4g', 'lte', 'dual', 'sim', 'esim', 'smartphone', 'cellulare', 'telefono', 'cuffie', 'auricolari', 'wireless',
  'bluetooth', 'con', 'with', 'per', 'for', 'colore', 'color', 'garanzia', 'italia', 'versione', 'nuovo', 'new', 'ufficiale', 'tim',
  'vodafone', 'wind', 'display', 'fotocamera', 'batteria', 'memoria', 'ram', 'gb', 'tb', 'ml', 'pollici', 'inch',
  'di', 'da', 'in', 'il', 'la', 'le', 'e', 'and', 'the', 'of', 'lusso', 'originale', 'compatibile', 'nuovissimo', 'offerta',
  // Product-type words shops add around the name, in Italian, English and German.
  'aspirapolvere', 'scopa', 'elettrica', 'senza', 'filo', 'ricaricabile', 'cordless', 'vacuum', 'cleaner', 'akkustaubsauger',
  'staubsauger', 'kabellos', 'macchina', 'caffe', 'profumo', 'uomo', 'donna', 'unisex', 'tablet', 'notebook', 'portatile',
  'laptop', 'orologio', 'smartwatch', 'asciugacapelli', 'phon', 'piastra', 'set', 'kit', 'confezione', 'regalo', 'gift',
  'premium', 'console', 'nuove', 'nuova', 'gen', 'generazione', 'generation', 'enterprise', 'edition', 'edizione', 'terabyte',
  'spedizione', 'gratuita', 'immediata', 'disponibile', 'sigillato', 'sealed', 'esclusiva'];
// Spare-part words. They end a name too, and a result whose name has one is a part, not the product.
const PART = ['stazione', 'docking', 'dock', 'base', 'spazzola', 'spazzole', 'filtro', 'filtri', 'filter', 'batteria', 'battery',
  'accessori', 'accessorio', 'accessories', 'tubo', 'testina', 'sacchetti', 'ugello', 'supporto', 'staffa', 'cinturino', 'strap',
  'ricambi', 'ricarica', 'cuscinetti', 'gommini', 'punte', 'tips'];
const ACCESSORY = ['cover', 'custodia', 'case', 'pellicola', 'vetro', 'temperato', 'cuscinetti', 'ricambio', 'replacement', 'adapter',
  'adattatore', 'caricatore', 'charger', 'cavo', 'cable', 'supporto', 'skin', 'ricondizionato', 'refurbished', 'usato', 'used', 'rigenerato',
  'recondicionado', 'reacondicionado', 'seminuovo', 'occasione', 'videogioco', 'gioco', 'game', 'giochi', 'games', 'destro', 'sinistro',
  'singolo', 'auricolare', 'sticker', 'adesivo', 'poster', 'portachiavi', 'replica', 'dummy', 'demo'];
const VARIANTS = ['pro', 'max', 'plus', 'ultra', 'mini', 'lite', 'air', 'fe', 'kit', 'set', 'bundle', 'pack', 'combo',
  'slim', 'digital', 'absolute', 'fluffy', 'extra', 'next', 'pop', 'detect', 'xl', 'se', 'neo'];

export function cleanName(title: string): string | null {
  let t = title.replace(/\([^)]*\)|\[[^\]]*\]/g, ' ').split(/\s[-–|,]\s|,\s|\s\/\s/)[0];
  // Drop quotes and stray punctuation around words ("\"IPhone" -> "IPhone").
  const words = t.split(/\s+/).map(w => w.replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{N}+]+$/gu, '')).filter(Boolean);
  const stop = (w: string): boolean => {
    const k = w.toLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9+]/g, '');
    if (w.includes('/') && w.split('/').some(part => stop(part))) return true;      // "Viola/Oro"
    return COLOURS.includes(k) || FILLER.includes(k) || PART.includes(k) || /^\d+(gb|tb|ml|mah|w|hz|mm|cm)$/.test(k) || /^\d+gb\+\d+gb$/.test(k) || /^20[12]\d$/.test(k);
  };
  while (words.length && stop(words[0])) words.shift();                    // "Smartphone Apple iPhone 15"
  const end = words.findIndex((w, i) => i > 0 && stop(w));                  // "... 256 GB Nero"
  let kept = end === -1 ? words : words.slice(0, end);
  if (kept.length > 1 && /^\d+$/.test(kept[kept.length - 1]) && stop(words[end] ?? '')) {
    // "iPhone 17 256 GB": the bare number belongs to the size, unless it's the only model number.
    const digits = kept.filter(w => /\d/.test(w)).length;
    if (digits > 1) kept = kept.slice(0, -1);
  }
  kept = kept.slice(0, 7);
  // "IPhone" from sellers who capitalise everything: Apple's own spelling.
  kept = kept.map(w => /^i(phone|pad|mac)$/i.test(w) ? 'i' + w.charAt(1).toUpperCase() + w.slice(2).toLowerCase() : w);
  const name = kept.join(' ').replace(/\s+/g, ' ').trim().slice(0, 60);
  return name.split(' ').length >= 2 ? name : null;
}

// Rough category from words in the query and shop titles. Unknown stays null (still searchable, not in Browse).
const CATEGORY_WORDS: [string, RegExp][] = [
  ['tablets', /\b(ipad|tablet|galaxy tab|pad)\b/i],
  ['phones', /\b(iphone|smartphone|cellulare|galaxy [sazm]\d+|pixel \d+|xiaomi|redmi|oneplus|motorola)\b/i],
  ['earbuds', /\b(airpods|earbuds|auricolari|buds|in-ear)\b/i],
  ['headphones', /\b(cuffie|headphones?|over-ear|wh-\d)\b/i],
  ['vacuums', /\b(robot aspirapolvere|aspirapolvere robot|roomba|roborock|robot vacuum)\b/i],
  ['coffee', /\b(macchina (da|per) caff[eè]|espresso|nespresso|caff[eè]|coffee)\b/i],
  ['fragrance', /\b(eau de parfum|eau de toilette|profumo|parfum|edp|edt|fragrance)\b/i],
  ['hair-tools', /\b(asciugacapelli|piastra|arricciacapelli|airwrap|hair dryer|styler|supersonic)\b/i],
];
function guessCategory(text: string): string | null {
  for (const [slug, re] of CATEGORY_WORDS) if (re.test(text)) return slug;
  return null;
}
