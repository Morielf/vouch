// Fetch top comments for a product from platforms that allow it through official, free APIs.
// Reddit, Amazon and TikTok are links only (opened by the app), so they are not here.
import { env } from './db.ts';
import { stripHTML } from './links.ts';
import { keepComment, pickSpread, videoMatches } from './youtube.ts';

export type Platform = 'youtube' | 'bluesky' | 'stackexchange' | 'hackernews';

export type FetchedComment = {
  platform: Platform;
  external_id: string;
  author: string;
  author_url: string | null;
  body: string;
  metric: number;
  metric_kind: 'likes' | 'votes' | 'points';
  url: string;
  context: string | null;
  published_at: string | null;
};

export type SourceResult = { platform: Platform; status: 'ok' | 'skipped' | 'error'; comments: FetchedComment[]; note?: string };

const MAX_BODY = 1500;
const clip = (s: string) => (s.length > MAX_BODY ? s.slice(0, MAX_BODY - 1) + '…' : s);

async function getJSON(url: string, init?: RequestInit) {
  const res = await fetch(url, init);
  if (!res.ok) throw new Error(`${new URL(url).host} ${res.status}: ${(await res.text()).slice(0, 200)}`);
  return res.json();
}

// ---------- YouTube Data API v3 ----------
// Quota: 10,000 units/day free. search.list = 100 units, commentThreads.list = 1 unit.
// One product costs about 105 units (one search, up to 5 comment lists), so roughly 90 products a day.
// Only videos whose title names this exact model are read, and at most 8 comments come from any one video,
// so the list stays about the product and isn't one creator's audience.
export const YOUTUBE_TARGET = 20;
const YOUTUBE_PER_VIDEO = 8;

export async function fetchYouTube(query: string, brand: string | null = null): Promise<SourceResult> {
  const key = env('YOUTUBE_API_KEY');
  if (!key) return { platform: 'youtube', status: 'skipped', comments: [], note: 'YOUTUBE_API_KEY not set' };
  const base = 'https://www.googleapis.com/youtube/v3';
  const search = await getJSON(`${base}/search?part=snippet&type=video&maxResults=10&order=relevance&relevanceLanguage=en&q=${encodeURIComponent(query + ' review')}&key=${key}`);
  const videos: { id: string; title: string; channel: string; channelId: string | null }[] = (search.items ?? [])
    .map((it: any) => ({ id: it.id.videoId, title: stripHTML(it.snippet.title), channel: it.snippet.channelTitle, channelId: it.snippet.channelId ?? null }))
    .filter((v: { title: string }) => videoMatches(query, brand, v.title))
    .slice(0, 5);
  if (videos.length === 0) return { platform: 'youtube', status: 'ok', comments: [], note: 'no review video names this model' };

  const lists = await Promise.allSettled(videos.map(v =>
    getJSON(`${base}/commentThreads?part=snippet&videoId=${v.id}&order=relevance&maxResults=50&textFormat=plainText&key=${key}`)
      .then(r => ({ v, items: r.items ?? [] }))));
  const perVideo: (FetchedComment & { likes: number })[][] = [];
  for (const l of lists) {
    if (l.status !== 'fulfilled') continue; // comments turned off on that video
    const { v, items } = l.value;
    const kept: (FetchedComment & { likes: number })[] = [];
    for (const it of items) {
      const s = it.snippet.topLevelComment.snippet;
      const text = s.textOriginal ?? stripHTML(s.textDisplay ?? '');
      const raw = { id: it.id, text, likes: s.likeCount ?? 0, authorChannelId: s.authorChannelId?.value ?? null };
      if (!keepComment(raw, v.channelId)) continue;
      kept.push({
        platform: 'youtube', external_id: it.id,
        author: s.authorDisplayName, author_url: s.authorChannelUrl ?? null,
        body: clip(text), metric: raw.likes, likes: raw.likes, metric_kind: 'likes',
        url: `https://www.youtube.com/watch?v=${v.id}&lc=${it.id}`,
        context: `“${v.title}” by ${v.channel}`,
        published_at: s.publishedAt ?? null,
      });
    }
    perVideo.push(kept);
  }
  const comments = pickSpread(perVideo, YOUTUBE_PER_VIDEO, YOUTUBE_TARGET).map(({ likes: _, ...c }) => c as FetchedComment);
  return { platform: 'youtube', status: 'ok', comments, note: `${videos.length} videos` };
}

// ---------- Bluesky ----------
// Public search, sorted by top. If the public AppView asks for auth, set BSKY_HANDLE and
// BSKY_APP_PASSWORD (an app password from Bluesky settings, not the account password).
export async function fetchBluesky(query: string): Promise<SourceResult> {
  const q = encodeURIComponent(query);
  let host = 'https://public.api.bsky.app';
  const headers: Record<string, string> = {};
  const handle = env('BSKY_HANDLE');
  const pass = env('BSKY_APP_PASSWORD');
  if (handle && pass) {
    const session = await getJSON('https://bsky.social/xrpc/com.atproto.server.createSession', {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ identifier: handle, password: pass }),
    });
    host = 'https://bsky.social';
    headers.Authorization = `Bearer ${session.accessJwt}`;
  }
  const data = await getJSON(`${host}/xrpc/app.bsky.feed.searchPosts?q=${q}&sort=top&limit=50`, { headers });
  const comments: FetchedComment[] = (data.posts ?? []).map((p: any) => {
    const rkey = String(p.uri).split('/').pop();
    return {
      platform: 'bluesky', external_id: p.uri,
      author: `@${p.author.handle}`, author_url: `https://bsky.app/profile/${p.author.handle}`,
      body: clip(p.record?.text ?? ''), metric: p.likeCount ?? 0, metric_kind: 'likes',
      url: `https://bsky.app/profile/${p.author.handle}/post/${rkey}`,
      context: 'Post', published_at: p.indexedAt ?? p.record?.createdAt ?? null,
    } as FetchedComment;
  }).filter((c: FetchedComment) => c.body.length > 15);
  return { platform: 'bluesky', status: 'ok', comments: top(comments, 10) };
}

// ---------- Hacker News (Algolia) ----------
// Comment scores are not public, so comments carry their thread's points and are not counted
// in the likes split.
export async function fetchHackerNews(query: string): Promise<SourceResult> {
  const stories = await getJSON(`https://hn.algolia.com/api/v1/search?tags=story&hitsPerPage=2&query=${encodeURIComponent(query)}`);
  const hits: any[] = (stories.hits ?? []).filter((h: any) => (h.num_comments ?? 0) > 0);
  const comments: FetchedComment[] = [];
  for (const s of hits) {
    const c = await getJSON(`https://hn.algolia.com/api/v1/search?tags=comment,story_${s.objectID}&hitsPerPage=4`);
    for (const h of c.hits ?? []) {
      const body = stripHTML(h.comment_text ?? '');
      if (body.length < 40) continue;
      comments.push({
        platform: 'hackernews', external_id: h.objectID,
        author: h.author, author_url: `https://news.ycombinator.com/user?id=${h.author}`,
        body: clip(body), metric: s.points ?? 0, metric_kind: 'points',
        url: `https://news.ycombinator.com/item?id=${h.objectID}`,
        context: s.title, published_at: h.created_at ?? null,
      });
    }
  }
  return { platform: 'hackernews', status: 'ok', comments: comments.slice(0, 6) };
}

// ---------- Stack Exchange ----------
// Free without a key (300 requests/day per IP); STACK_EXCHANGE_KEY raises it to 10,000.
const SE_SITES: Record<string, { site: string; domain: string }> = {
  apple: { site: 'apple', domain: 'apple.stackexchange.com' },
  android: { site: 'android', domain: 'android.stackexchange.com' },
  hardware: { site: 'hardwarerecs', domain: 'hardwarerecs.stackexchange.com' },
  coffee: { site: 'coffee', domain: 'coffee.stackexchange.com' },
};

export function stackSiteFor(category: string | null, brand: string | null): string | null {
  if (category === 'coffee') return 'coffee';
  if (category === 'fragrance' || category === 'hair-tools') return null;
  if (category === 'phones' || category === 'tablets') return brand?.toLowerCase() === 'apple' ? 'apple' : 'android';
  return 'hardware';
}

export async function fetchStackExchange(query: string, siteKey: string | null): Promise<SourceResult> {
  if (!siteKey) return { platform: 'stackexchange', status: 'skipped', comments: [], note: 'no matching site for this category' };
  const { site, domain } = SE_SITES[siteKey];
  const key = env('STACK_EXCHANGE_KEY');
  const k = key ? `&key=${key}` : '';
  const qs = await getJSON(`https://api.stackexchange.com/2.3/search/advanced?order=desc&sort=votes&pagesize=4&site=${site}&q=${encodeURIComponent(query)}${k}`);
  const questions: any[] = qs.items ?? [];
  if (questions.length === 0) return { platform: 'stackexchange', status: 'ok', comments: [] };
  const titles = new Map(questions.map(q => [q.question_id, stripHTML(q.title)]));
  const ans = await getJSON(`https://api.stackexchange.com/2.3/questions/${questions.map(q => q.question_id).join(';')}/answers?order=desc&sort=votes&pagesize=12&site=${site}&filter=withbody${k}`);
  const comments: FetchedComment[] = (ans.items ?? []).map((a: any) => ({
    platform: 'stackexchange', external_id: String(a.answer_id),
    author: stripHTML(a.owner?.display_name ?? 'Anonymous'), author_url: a.owner?.link ?? null,
    body: clip(stripHTML(a.body ?? '')), metric: a.score ?? 0, metric_kind: 'votes',
    url: `https://${domain}/a/${a.answer_id}`,
    context: titles.get(a.question_id) ?? null,
    published_at: a.creation_date ? new Date(a.creation_date * 1000).toISOString() : null,
  }));
  return { platform: 'stackexchange', status: 'ok', comments: top(comments, 8) };
}

function top(list: FetchedComment[], n: number): FetchedComment[] {
  const seen = new Set<string>();
  return list
    .filter(c => c.body.trim().length > 0 && !seen.has(c.external_id) && seen.add(c.external_id))
    .sort((a, b) => b.metric - a.metric)
    .slice(0, n);
}

export async function fetchAll(query: string, category: string | null, brand: string | null): Promise<SourceResult[]> {
  const jobs: [Platform, () => Promise<SourceResult>][] = [
    ['youtube', () => fetchYouTube(query, brand)],
    ['bluesky', () => fetchBluesky(query)],
    ['hackernews', () => fetchHackerNews(query)],
    ['stackexchange', () => fetchStackExchange(query, stackSiteFor(category, brand))],
  ];
  const settled = await Promise.allSettled(jobs.map(([, run]) => run()));
  return settled.map((s, i) => s.status === 'fulfilled'
    ? s.value
    : { platform: jobs[i][0], status: 'error', comments: [], note: String(s.reason).slice(0, 200) });
}
