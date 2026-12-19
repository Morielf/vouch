// POST /functions/v1/review-summary   Body: { "productId": "<uuid>" }
// A short AI summary of web reviews with up to five good and five bad points, each with the review pages behind it.
//   1. The saved summary, if it's younger than SUMMARY_CACHE_DAYS.
//   2. Otherwise three Google searches through Serper (never Google directly) and one AI request, then it's saved.
// Never uses comments or reviews from Vouch. Only the search excerpts are read, not the pages themselves.
import { corsHeaders, json } from '../_shared/cors.ts';
import { adminClient, env } from '../_shared/db.ts';
import { aiConfigured, chatJSON, currentModel } from '../_shared/ai.ts';
import { buildPrompt, checkAnswer, pickSources, reviewQueries } from '../_shared/webreviews.ts';

const CACHE_DAYS = Number(env('SUMMARY_CACHE_DAYS', '30'));
const EMPTY_CACHE_DAYS = Number(env('SUMMARY_EMPTY_CACHE_DAYS', '3'));
const DAILY_LIMIT = Number(env('SUMMARY_DAILY_LIMIT', '15'));
// Serper calls a month after which no new summaries are written, so product search always has the rest.
const SERPER_MONTHLY_LIMIT = Number(env('SUMMARY_SERPER_MONTHLY_LIMIT', '1000'));
const MIN_SOURCES = 3;
const AI_PROVIDER = 'ai:review-summary';
// Thinking models count their thinking in this too.
const MAX_TOKENS = 4000;

type DB = ReturnType<typeof adminClient>;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  try {
    const { productId } = await req.json().catch(() => ({}));
    if (typeof productId !== 'string' || !/^[0-9a-f-]{36}$/i.test(productId)) return json({ error: 'bad_request', message: 'productId required' }, 400);
    const db = adminClient();

    const { data: saved, error } = await db.from('product_web_reviews')
      .select('summary, points, sources, updated_at').eq('product_id', productId).maybeSingle();
    if (error) throw error;
    if (saved) {
      const age = (Date.now() - new Date(saved.updated_at).getTime()) / 86_400_000;
      if (age < (saved.points.length ? CACHE_DAYS : EMPTY_CACHE_DAYS)) return json(answer(saved));
    }
    // An old summary is better than none when a new one can't be written.
    const fallback = (status: string) => json(saved?.points.length ? answer(saved) : { status });

    const { data: product } = await db.from('products').select('name, brand').eq('id', productId).maybeSingle();
    if (!product) return json({ error: 'not_found', message: 'That product isn\u2019t in Vouch.' }, 404);
    if (!aiConfigured() || !env('SERPER_API_KEY')) return fallback('unavailable');
    if (!(await withinBudget(db))) return fallback('limit');

    try {
      const row = await writeSummary(db, productId, product.name, product.brand);
      return json(answer(row));
    } catch (e) {
      console.error('review-summary', product.name, e);
      return fallback('unavailable');
    }
  } catch (e) {
    console.error(e);
    return json({ error: 'server_error', message: 'Something went wrong on Vouch\u2019s side. Try again in a moment.' }, 500);
  }
});

type Row = { summary: unknown[]; points: unknown[]; sources: unknown[]; updated_at: string };

function answer(row: Row) {
  return { status: row.points.length ? 'ok' : 'empty', summary: row.summary, points: row.points, sources: row.sources, updatedAt: row.updated_at };
}

async function writeSummary(db: DB, productId: string, name: string, brand: string | null): Promise<Row> {
  const results = (await Promise.all(reviewQueries(name).map(q => searchWeb(db, q)))).flat();
  const sources = pickSources(name, brand, results);
  let checked: ReturnType<typeof checkAnswer> = { summary: [], points: [] };
  if (sources.length >= MIN_SOURCES) {
    await db.from('provider_calls').insert({ provider: AI_PROVIDER, query: name });
    checked = checkAnswer(await chatJSON(buildPrompt(name, sources), { maxTokens: MAX_TOKENS }), sources);
  }
  const row: Row = {
    ...checked,
    sources: sources.map(({ id, url, site, title }) => ({ id, url, site, title })),
    updated_at: new Date().toISOString(),
  };
  const { error } = await db.from('product_web_reviews').upsert({ product_id: productId, model: currentModel(), ...row });
  if (error) throw error;
  return row;
}

async function searchWeb(db: DB, q: string): Promise<unknown[]> {
  const italian = /recensione/.test(q);
  const res = await fetch('https://google.serper.dev/search', {
    method: 'POST',
    headers: { 'X-API-KEY': env('SERPER_API_KEY')!, 'Content-Type': 'application/json' },
    body: JSON.stringify({ q, gl: italian ? 'it' : 'us', hl: italian ? 'it' : 'en', num: 10 }),
  });
  await db.from('provider_calls').insert({ provider: 'serper', query: q.slice(0, 120), ok: res.ok });
  if (!res.ok) throw new Error(`serper ${res.status}`);
  return (await res.json()).organic ?? [];
}

async function withinBudget(db: DB): Promise<boolean> {
  const month = new Date(); month.setUTCDate(1); month.setUTCHours(0, 0, 0, 0);
  const day = new Date(Date.now() - 86_400_000);
  const count = (provider: string, since: Date) =>
    db.from('provider_calls').select('id', { count: 'exact', head: true }).eq('provider', provider).gte('created_at', since.toISOString());
  const [written, searched] = await Promise.all([count(AI_PROVIDER, day), count('serper', month)]);
  if (written.error || searched.error) throw written.error ?? searched.error;
  return (written.count ?? 0) < DAILY_LIMIT && (searched.count ?? 0) < SERPER_MONTHLY_LIMIT;
}
