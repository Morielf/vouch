// Sample catalogue for Vouch v1.
//
// One source of truth for:
//   - supabase/seed.sql            (categories, products, price ranges, stores)
//   - Vouch/Resources/SampleData.json (the same catalogue plus sample comments, for demo mode)
//
// All prices are sample ranges in EUR, not live prices. All comments are invented sample text
// and only ship in the app's demo mode, which shows a "Sample data" banner.
//
// Run:  node tools/catalogue.mjs

import { writeFileSync } from 'node:fs';

// Real photos found by the refresh-images function and stored in the vouch Supabase project (Storage bucket product-images).
const IMAGE_BASE = 'https://usvjxlmbpgfnamwxpwkt.supabase.co/storage/v1/object/public/product-images/';
const IMAGES = {
  "airpods-pro-3": "9bcb45d7-9de7-440e-98bf-4af8d53e3b2d",
  "bose-qc-ultra": "6ee0013d-d82a-411c-b66a-22dbf1c91fe8",
  "breville-barista-express": "55eae6fc-c92d-47fc-88b4-6e52aaa3c311",
  "delonghi-magnifica-evo": "0c054a29-3e88-4a5e-a494-757984d07384",
  "dior-sauvage-edp": "d6c4a9cc-83e6-472a-9d0f-169160fe306f",
  "dyson-airwrap": "42a7d44e-7c47-4c15-ac9e-6a1063b18f40",
  "dyson-supersonic": "7fcd1cbd-c54b-4f9e-b2fd-6e3979cf92c8",
  "eufy-x10-pro": "1d7394a4-3b3c-4e92-9497-9ceed810072d",
  "galaxy-buds-3-pro": "7f483158-2eff-4bd0-ad1f-ca78b6beccf0",
  "galaxy-s26": "700cb515-7285-47c1-9e5c-5356f4e1122e",
  "galaxy-tab-s10": "5bf37c75-1d5a-48c2-bf1b-05c7549979d3",
  "ipad-air-m3": "48b5711b-da8a-4856-8a85-a998a5382856",
  // iphone-17: Google Shopping only had a wrong photo (an older one-camera iPhone), so it shows the drawing.
  "irobot-roomba-combo": "aaa4fbc5-e130-4c06-a1f1-40778eec3d92",
  "lattafa-khamrah": "046cdb9a-ccd2-4a6c-bb70-db981224f58d",
  "nespresso-vertuo-pop": "e9f8efca-d4db-498b-bef6-f2b0ee8c332c",
  "nothing-ear": "b4ecbe0b-3cd7-4ac6-b5f8-9ec84b4d261c",
  "pixel-10": "0cf89354-d57d-41b4-9bf1-8041fa4363f9",
  "roborock-s8-maxv": "1a62cc94-769b-4b4e-bd40-7af79d1a8d7c",
  "sennheiser-momentum-4": "f6e25258-5424-4249-8c22-bad8444aaa62",
  "shark-flexstyle": "384436a8-d3b9-4dd5-8308-f6b094dce9e7",
  "sony-wh-1000xm6": "7657b0e3-1af9-4f5d-8624-60d0bb492a31",
  "soundcore-space-one": "1734e4c0-6b04-41a5-a2f7-62cdc1319e1e",
  "ysl-libre-edp": "bc2e5939-468b-485c-b4b9-2329331c437c"
};
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');

export const categories = [
  { slug: 'audio', name: 'Audio', symbol: 'headphones', parent: null },
  { slug: 'headphones', name: 'Headphones', symbol: 'headphones', parent: 'audio' },
  { slug: 'earbuds', name: 'Earbuds', symbol: 'earbuds', parent: 'audio' },
  { slug: 'phones-tablets', name: 'Phones & tablets', symbol: 'iphone', parent: null },
  { slug: 'phones', name: 'Phones', symbol: 'iphone', parent: 'phones-tablets' },
  { slug: 'tablets', name: 'Tablets', symbol: 'ipad', parent: 'phones-tablets' },
  { slug: 'home', name: 'Home', symbol: 'house', parent: null },
  { slug: 'vacuums', name: 'Robot vacuums', symbol: 'fan', parent: 'home' },
  { slug: 'coffee', name: 'Coffee machines', symbol: 'cup.and.saucer', parent: 'home' },
  { slug: 'beauty', name: 'Beauty', symbol: 'sparkles', parent: null },
  { slug: 'fragrance', name: 'Fragrance', symbol: 'drop', parent: 'beauty' },
  { slug: 'hair-tools', name: 'Hair tools', symbol: 'wind', parent: 'beauty' },
];

// [slug, name, brand, category, priceMin, priceMax, praise, praiseLikes, praisePlatform, complaint, complaintLikes, complaintPlatform, posLikes, negLikes, mixLikes]
const P = [
  ['sony-wh-1000xm6', 'Sony WH-1000XM6', 'Sony', 'headphones', 380, 450,
    'Wore them on a 14 hour flight. Comfort is the real upgrade. Battery was still at 40% when we landed.', 3140, 'youtube',
    'The hinge started creaking around month four, so keep the receipt.', 4812, 'youtube', 8900, 2700, 900],
  ['bose-qc-ultra', 'Bose QuietComfort Ultra Headphones', 'Bose', 'headphones', 330, 400,
    'Still the most comfortable noise cancelling I have worn. I forget they are on.', 2210, 'youtube',
    'Spatial audio mode drains the battery fast, I keep it off.', 1320, 'bluesky', 6100, 2300, 700],
  ['sennheiser-momentum-4', 'Sennheiser Momentum 4', 'Sennheiser', 'headphones', 230, 300,
    'Sixty hours of battery is not marketing. I charge them twice a month.', 1870, 'youtube',
    'The ear cups get warm after an hour in summer.', 640, 'youtube', 4300, 1100, 500],
  ['soundcore-space-one', 'Soundcore Space One', 'Anker', 'headphones', 80, 100,
    'For under a hundred euros the noise cancelling is shockingly good on the train.', 1520, 'youtube',
    'Call quality is poor outside, people said I sounded far away.', 890, 'youtube', 3600, 1300, 400],
  ['airpods-pro-3', 'AirPods Pro 3', 'Apple', 'earbuds', 230, 280,
    'Hearing aid mode genuinely helped my dad. That alone made them worth it.', 5200, 'youtube',
    'Left bud started crackling after eight months, second pair under warranty.', 2100, 'youtube', 11800, 3900, 1200],
  ['galaxy-buds-3-pro', 'Samsung Galaxy Buds3 Pro', 'Samsung', 'earbuds', 170, 230,
    'With a Samsung phone the seamless switching between devices just works.', 1150, 'youtube',
    'The stem design falls out of my ears when I run.', 980, 'bluesky', 3100, 1800, 500],
  ['nothing-ear', 'Nothing Ear', 'Nothing', 'earbuds', 110, 150,
    'Best sounding earbuds I have had at this price, and the case is fun to fidget with.', 760, 'bluesky',
    'Noise cancelling is fine, not great. Planes are still loud.', 540, 'youtube', 2400, 900, 400],
  ['iphone-17', 'iPhone 17', 'Apple', 'phones', 900, 1000,
    'The 120Hz screen finally on the base model. Scrolling feels like a Pro now.', 6400, 'youtube',
    'Still slow charging compared to Android phones at this price.', 2900, 'youtube', 14200, 5300, 2100],
  ['pixel-10', 'Google Pixel 10', 'Google', 'phones', 750, 900,
    'Photos of my kids indoors are sharper than anything I had before.', 3300, 'youtube',
    'Gets warm during video calls and the battery drops quickly.', 2500, 'youtube', 8100, 4200, 1300],
  ['galaxy-s26', 'Samsung Galaxy S26', 'Samsung', 'phones', 850, 950,
    'Seven years of updates means this is the last phone I buy for a long time.', 2700, 'youtube',
    'The default apps are cluttered, took me an hour to clean it up.', 1600, 'bluesky', 7000, 3100, 1500],
  ['ipad-air-m3', 'iPad Air (M3)', 'Apple', 'tablets', 650, 750,
    'Replaced my laptop for university notes. Battery lasts a full day of lectures.', 2100, 'youtube',
    'The base storage fills up fast if you download offline video.', 1250, 'stackexchange', 5200, 1700, 600],
  ['galaxy-tab-s10', 'Samsung Galaxy Tab S10', 'Samsung', 'tablets', 700, 850,
    'The pen comes in the box and it feels like real paper with a matte protector.', 980, 'youtube',
    'Many Android apps still look like stretched phone apps.', 1430, 'youtube', 2900, 2100, 700],
  ['roborock-s8-maxv', 'Roborock S8 MaxV Ultra', 'Roborock', 'vacuums', 1000, 1300,
    'It mops, empties itself and washes its own mop. I have not touched it in three weeks.', 1900, 'youtube',
    'App wanted way too many permissions before it would map my flat.', 860, 'stackexchange', 4400, 1500, 600],
  ['eufy-x10-pro', 'eufy X10 Pro Omni', 'eufy', 'vacuums', 450, 600,
    'Half the price of the big names and it handles pet hair just as well.', 1400, 'youtube',
    'Gets stuck on our thick rug every single day.', 1100, 'youtube', 3200, 1700, 500],
  ['irobot-roomba-combo', 'iRobot Roomba Combo j9+', 'iRobot', 'vacuums', 600, 800,
    'Obstacle avoidance is great, it has never eaten a cable.', 720, 'youtube',
    'Mapping lost my rooms twice after a firmware update.', 1350, 'bluesky', 1900, 2400, 600],
  ['delonghi-magnifica-evo', "De'Longhi Magnifica Evo", "De'Longhi", 'coffee', 350, 450,
    'Two years, two coffees a day, zero problems. Descale it and it keeps going.', 2600, 'youtube',
    'The milk frother is fiddly to clean.', 980, 'youtube', 5800, 1600, 700],
  ['breville-barista-express', 'Sage Barista Express', 'Sage', 'coffee', 550, 650,
    'Taught me to make proper espresso. Grinder built in saves space.', 2200, 'youtube',
    'Steep learning curve, the first week of shots were sour.', 1500, 'stackexchange', 4700, 2200, 1100],
  ['nespresso-vertuo-pop', 'Nespresso Vertuo Pop', 'Nespresso', 'coffee', 70, 100,
    'Perfect for a small flat, makes a decent mug in under a minute.', 900, 'bluesky',
    'Pods only from Nespresso, the cost adds up fast.', 2300, 'youtube', 1800, 2600, 500],
  ['dior-sauvage-edp', 'Dior Sauvage Eau de Parfum', 'Dior', 'fragrance', 90, 140,
    'Gets compliments every time, lasts a full working day on me.', 3800, 'youtube',
    'Everyone wears it now, I smell it on half the train.', 2900, 'youtube', 8200, 4100, 1800],
  ['ysl-libre-edp', 'YSL Libre Eau de Parfum', 'YSL', 'fragrance', 80, 130,
    'Lavender and vanilla that somehow works in summer and winter.', 1700, 'youtube',
    'Projection fades after three hours on my skin.', 1100, 'bluesky', 3900, 1700, 800],
  ['lattafa-khamrah', 'Lattafa Khamrah', 'Lattafa', 'fragrance', 25, 40,
    'Smells far more expensive than it is. Warm, sweet, perfect for autumn.', 2400, 'youtube',
    'Batch differences are real, my second bottle was weaker.', 870, 'youtube', 4600, 1300, 600],
  ['dyson-airwrap', 'Dyson Airwrap Multi-styler', 'Dyson', 'hair-tools', 450, 550,
    'Curls last two days on my fine hair, no heat damage like my old iron.', 4100, 'youtube',
    'Takes real practice, the first ten tries were a mess.', 2700, 'youtube', 9300, 4400, 1600],
  ['shark-flexstyle', 'Shark FlexStyle', 'Shark', 'hair-tools', 220, 300,
    'Does eighty percent of what the Airwrap does for half the price.', 2300, 'youtube',
    'Louder than I expected, my partner hears it from the other room.', 760, 'bluesky', 4800, 1300, 500],
  ['dyson-supersonic', 'Dyson Supersonic', 'Dyson', 'hair-tools', 350, 450,
    'Dries my thick hair in half the time and it is light enough to hold.', 1900, 'youtube',
    'Expensive for a hair dryer, hard to justify unless you use it daily.', 1600, 'youtube', 3700, 2000, 700],
];

export const products = P.map((r, i) => ({
  slug: r[0], name: r[1], brand: r[2], category: r[3],
  priceMin: r[4], priceMax: r[5],
  praise: { text: r[6], likes: r[7], platform: r[8] },
  complaint: { text: r[9], likes: r[10], platform: r[11] },
  likes: { positive: r[12], negative: r[13], mixed: r[14] },
}));

export const stores = [
  // Italy. Search URL formats should be spot-checked in a browser before launch.
  { slug: 'amazon', name: 'Amazon', searchURL: 'https://www.amazon.it/s?k={q}', affiliate: true },
  { slug: 'tiktok-shop', name: 'TikTok Shop', searchURL: 'https://www.tiktok.com/search?q={q}', affiliate: true },
  { slug: 'mediaworld', name: 'MediaWorld', searchURL: 'https://www.mediaworld.it/it/search.html?query={q}', affiliate: false },
  { slug: 'unieuro', name: 'Unieuro', searchURL: 'https://www.unieuro.it/online/?q={q}', affiliate: false },
  { slug: 'idealo', name: 'idealo (price comparison)', searchURL: 'https://www.idealo.it/prezzi/MainSearchProductCategory.html?q={q}', affiliate: false },
];

// ---------- Full sample product page (demo mode) for the Sony headphones, matching design v3 ----------
const sonyComments = [
  ['youtube', '@audio_dan', 4812, 'negative', 'Noise cancelling is a clear step up from the XM5. The hinge started creaking around month four though, so keep the receipt.', '“Six months with the XM6” by Sound Bench'],
  ['youtube', '@mira.k', 3140, 'positive', 'Wore them on a 14 hour flight. Comfort is the real upgrade. Battery was still at 40% when we landed.', '“XM6 vs QC Ultra, long haul test” by Carry Light'],
  ['youtube', '@techwithsam', 2610, 'mixed', 'If you already own the XM5, skip it. Coming from anything older, buy it.', '“Worth the upgrade?” by Sam Reviews'],
  ['youtube', '@lena_listens', 1980, 'positive', 'The noise cancelling on the U-Bahn is unreal. I missed my stop twice because I could not hear the announcements.', '“Six months with the XM6” by Sound Bench'],
  ['youtube', '@rk_gear', 880, 'negative', 'Love the sound. Right hinge creaks every time I put them on, Sony swapped them once already.', '“XM6 vs QC Ultra, long haul test” by Carry Light'],
  ['youtube', '@paulo.audio', 760, 'negative', 'Touch controls keep pausing my music when I adjust them with my hand. Turned them off.', '“Worth the upgrade?” by Sam Reviews'],
  ['bluesky', '@tomasz.bsky.social', 412, 'negative', 'Day 90 with the XM6: the creak is real. A drop of silicone grease fixed mine.', 'Post'],
  ['bluesky', '@hanna.design', 388, 'positive', 'Finally headphones that fold flat into a case that fits my work bag.', 'Post'],
  ['bluesky', '@marco.codes', 301, 'positive', 'Wore them for a full workday of calls, no headache, battery at 70%.', 'Post'],
  ['bluesky', '@jules.writes', 122, 'negative', 'Wind noise on calls outside is bad. People kept asking me to repeat myself.', 'Post'],
  ['stackexchange', 'Ravi K.', 46, 'positive', 'Multipoint works reliably with a MacBook and an Android phone at the same time, you just need the latest firmware.', 'Does the XM6 support multipoint with macOS?'],
  ['stackexchange', 'Ines', 21, 'mixed', 'LDAC only works on Android. On iPhone you are limited to AAC, which still sounds good but is not hi-res.', 'Which codec does the XM6 use on iPhone?'],
  ['hackernews', 'throwaway_dsp', 214, 'positive', 'The ANC improvement is mostly in the mid frequencies, voices in open offices are noticeably quieter than on the XM5.', 'Sony WH-1000XM6 teardown'],
];

function sonyPage() {
  const comments = sonyComments.map(([platform, author, metric, sentiment, text, context], i) => ({
    id: `sony-c${i + 1}`, platform, author, authorURL: null, text, metric,
    metricKind: { youtube: 'likes', bluesky: 'likes', stackexchange: 'votes', hackernews: 'points' }[platform],
    url: { youtube: 'https://www.youtube.com/results?search_query=Sony+WH-1000XM6+review',
           bluesky: 'https://bsky.app/search?q=Sony%20WH-1000XM6',
           stackexchange: 'https://hardwarerecs.stackexchange.com/search?q=XM6',
           hackernews: 'https://hn.algolia.com/?q=XM6' }[platform],
    context, publishedAt: '2026-11-20T10:00:00Z', sentiment,
  }));
  const keywords = [
    ['Noise cancelling', 'positive', 14, ['sony-c1', 'sony-c4', 'sony-c13']],
    ['Comfort', 'positive', 11, ['sony-c2', 'sony-c9']],
    ['Battery life', 'positive', 9, ['sony-c2', 'sony-c9']],
    ['Folding case', 'positive', 4, ['sony-c8']],
    ['Hinge creak', 'negative', 6, ['sony-c1', 'sony-c5', 'sony-c7']],
    ['Touch controls', 'negative', 5, ['sony-c6']],
    ['Wind on calls', 'negative', 4, ['sony-c10']],
  ].map(([label, polarity, count, commentIds], i) => ({
    id: `sony-k${i + 1}`, label, polarity, count, commentIds,
    likes: commentIds.reduce((s, id) => s + comments.find(c => c.id === id).metric, 0),
  }));
  return {
    insight: {
      summary: 'People praise the noise cancelling and all-day comfort, often on long flights. The main complaints are a hinge that creaks after a few months and touch controls that fire by accident.',
      summaryCites: [18, 11],
      commentsRead: 34,
      keywords,
      split: {
        total: { positive: 8900, negative: 2700, mixed: 900 },
        platforms: [
          { platform: 'youtube', positive: 7100, negative: 2200, mixed: 750 },
          { platform: 'bluesky', positive: 1500, negative: 450, mixed: 100 },
          { platform: 'stackexchange', positive: 260, negative: 30, mixed: 40 },
          { platform: 'vouch', positive: 40, negative: 20, mixed: 10 },
        ],
      },
      model: 'sample',
      updatedAt: '2026-12-16T15:40:00Z',
    },
    comments,
    reviews: [
      { id: 'sony-r1', author: 'Morgan', text: 'Bought them for my commute three months ago. The noise cancelling is the best I have owned, but mine started creaking too. Still keeping them.', ownership: 'owns', helpful: 24, sentiment: 'mixed', createdAt: '2026-11-30T09:00:00Z', isMine: false },
      { id: 'sony-r2', author: 'Aylin', text: 'Tried them in a shop next to the Bose. Sony sounded warmer, Bose felt lighter on my head.', ownership: 'tried', helpful: 9, sentiment: 'mixed', createdAt: '2026-12-08T17:20:00Z', isMine: false },
    ],
  };
}

function shortPage(p) {
  const comments = [
    { id: `${p.slug}-c1`, platform: p.praise.platform, author: '@sample_user', authorURL: null, text: p.praise.text, metric: p.praise.likes },
    { id: `${p.slug}-c2`, platform: p.complaint.platform, author: '@another_user', authorURL: null, text: p.complaint.text, metric: p.complaint.likes },
  ].map((c, i) => ({
    ...c,
    metricKind: c.platform === 'stackexchange' ? 'votes' : c.platform === 'hackernews' ? 'points' : 'likes',
    url: `https://www.youtube.com/results?search_query=${encodeURIComponent(p.name + ' review')}`,
    context: c.platform === 'youtube' ? `“${p.name} review” (sample)` : 'Post',
    publishedAt: '2026-11-10T10:00:00Z',
    sentiment: i === 0 ? 'positive' : 'negative',
  }));
  return { insight: null, comments, reviews: [] };
}

function sampleJSON() {
  return {
    note: 'Sample data for demo mode. Prices are sample EUR ranges and every comment is invented.',
    categories: categories.map(c => ({ id: c.slug, slug: c.slug, name: c.name, symbol: c.symbol, parentId: c.parent })),
    products: products.map(p => ({
      id: p.slug, name: p.name, brand: p.brand, categoryId: p.category,
      imageURL: IMAGES[p.slug] ? IMAGE_BASE + IMAGES[p.slug] + '.webp' : null,
      price: { min: p.priceMin, max: p.priceMax, currency: 'EUR', source: 'catalogue', checkedAt: '2026-12-16T00:00:00Z' },
      likes: p.likes,
      topPraise: p.praise, topComplaint: p.complaint,
    })),
    pages: Object.fromEntries(products.map(p => [p.slug, p.slug === 'sony-wh-1000xm6' ? sonyPage() : shortPage(p)])),
    stores: stores.map(s => ({ id: s.slug, ...s })),
  };
}

const q = s => s === null || s === undefined ? 'null' : `'${String(s).replace(/'/g, "''")}'`;

function seedSQL() {
  const lines = ['-- Generated by tools/catalogue.mjs. Sample catalogue: categories, products, sample EUR price ranges, stores.',
    '-- No comments are seeded: real comments are fetched by the search function.', ''];
  lines.push('insert into public.categories (slug, name, symbol, parent_slug, sort) values');
  lines.push(categories.map((c, i) => `  (${q(c.slug)}, ${q(c.name)}, ${q(c.symbol)}, ${q(c.parent)}, ${i})`).join(',\n') + '\non conflict (slug) do update set name = excluded.name, symbol = excluded.symbol, parent_slug = excluded.parent_slug, sort = excluded.sort;', '');
  lines.push('insert into public.products (slug, name, brand, category_slug, price_min, price_max, currency, price_source, price_checked_at) values');
  lines.push(products.map(p => `  (${q(p.slug)}, ${q(p.name)}, ${q(p.brand)}, ${q(p.category)}, ${p.priceMin}, ${p.priceMax}, 'EUR', 'catalogue', now())`).join(',\n') + '\non conflict (slug) do update set name = excluded.name, brand = excluded.brand, category_slug = excluded.category_slug, price_min = excluded.price_min, price_max = excluded.price_max;', '');
  lines.push('insert into public.stores (slug, name, search_url, affiliate) values');
  lines.push(stores.map(s => `  (${q(s.slug)}, ${q(s.name)}, ${q(s.searchURL)}, ${s.affiliate})`).join(',\n') + '\non conflict (slug) do update set name = excluded.name, search_url = excluded.search_url, affiliate = excluded.affiliate;', '');
  return lines.join('\n');
}

writeFileSync(join(root, 'supabase', 'seed.sql'), seedSQL());
writeFileSync(join(root, 'Vouch', 'Resources', 'SampleData.json'), JSON.stringify(sampleJSON(), null, 1));
console.log(`Wrote seed.sql and SampleData.json: ${categories.length} categories, ${products.length} products.`);
