# Vouch

Top comments about a product from several platforms in one place, shown word for word with their real likes and a link back to the original. A free AI on the server tags each comment as positive, negative or mixed, writes a short summary and lists what the product is known for. People can browse categories, save and like products, keep their favourite stores and write their own notes.

**No sign-in.** The TestFlight version has no accounts and no server for personal data. Saved and liked products, your own reviews, history, recent searches and stores are kept only on the iPhone (`Vouch/Services/LocalStore.swift`, one JSON file in Application Support). Deleting the app deletes them.

Native iPhone app in SwiftUI (iOS 26+), backed by Supabase. Built from design v3.

## What's in v1

| Screen | What it does |
|---|---|
| **Search** (tab) | Type a product or keyword, or paste a product link. Shows matches already in Vouch while typing. Recent searches. |
| **Discover** (tab) | Look around the market: categories with subcategories, price spread, the most praised and most complained-about products. |
| **Top 10 in budget** | Pick a category and a price range (presets or custom). Ranked by likes on positive comments, or by the share of positive likes. Each product shows its top praise and top complaint. |
| **Product page** | AI summary with comment counts, likes split (total, and per platform under "How this is counted"), Known for chips that open the comments behind them, top 10 comments per platform with an AI tag and a filter, Elsewhere links (Reddit, Amazon, TikTok), Vouch reviews, and a Where to buy bar. |
| **Where to buy** | Earnings note first, then your stores, then the rest A to Z. Amazon links carry your affiliate tag. |
| **Saved** (tab) | Saved, Liked, History and My stores. Kept on the phone. |
| **Settings** | Appearance (match iPhone, light, dark), erase my data on this iPhone, and how Vouch uses AI and affiliate links. |

**Demo mode:** with no Supabase keys, the app runs on a bundled sample catalogue of 24 products in 8 categories with invented comments, and shows a "Sample data" banner. Everything except live search works offline. No server is needed at all in this mode, which is the plan for the first TestFlight build.

Not in v1 yet: Home Screen widgets, the share extension, live Amazon prices.

## Project layout

```
Vouch/                     SwiftUI app
  App/                     entry point, tab bar, app state, config
  Models/                  data types (match the JSON from Supabase)
  Services/                VouchService protocol, SupabaseService, DemoService, links
  Design/                  colours, fonts and shared components
  Features/                Search, Discover (categories, budget), Product, Saved, Settings
  Resources/SampleData.json  demo catalogue (generated)
supabase/
  migrations/              tables, row level security, read functions
  seed.sql                 sample catalogue: categories, products, price ranges, stores (generated)
  functions/               edge functions: search, analyze, refresh-prices (read-only for the app; no accounts)
tools/catalogue.mjs        writes seed.sql and SampleData.json from one list
project.yml                XcodeGen spec (the .xcodeproj is generated, not committed)
Config/                    build settings; your keys go in Secrets.xcconfig
```

## Run it in the simulator (demo mode, 5 minutes)

You need a Mac with Xcode 26 or newer.

```sh
brew install xcodegen          # once
cd vouch                       # this folder
xcodegen generate
open Vouch.xcodeproj
```

In Xcode pick an iPhone simulator and press Run. Xcode downloads the Supabase package the first time.

To run on your own iPhone, copy `Config/Secrets.example.xcconfig` to `Config/Secrets.xcconfig`, set `VOUCH_TEAM_ID` and `VOUCH_BUNDLE_ID`, run `xcodegen generate` again, and pick your phone.

## Go live with Supabase

The Supabase free plan covers this. Nothing below costs money unless you choose a paid plan or a paid price API.

1. **Create a project** at [supabase.com](https://supabase.com) (free plan). Note the project ref.
2. **Database:**
   ```sh
   brew install supabase/tap/supabase
   supabase login
   supabase link --project-ref <your-ref>
   supabase db push                      # runs supabase/migrations
   psql "<connection string>" -f supabase/seed.sql   # or paste seed.sql into the SQL editor
   ```
3. **Secrets:** copy `supabase/.env.example` to `supabase/.env`, fill in the keys (see the next section), then
   `supabase secrets set --env-file supabase/.env`
4. **Functions:** `supabase functions deploy search analyze refresh-prices refresh-images find-products review-summary`
5. **App:** in `Config/Secrets.xcconfig` set `SUPABASE_HOST` (e.g. `abcd1234.supabase.co`, no `https://`) and `SUPABASE_ANON_KEY` (Project Settings > API). Run `xcodegen generate` and build. The "Sample data" banner disappears.

## Keys you need to provide

| Key | Where | Cost | Needed for |
|---|---|---|---|
| `AI_API_KEY` | [console.groq.com/keys](https://console.groq.com/keys) | Free plan | AI summary, tags, Known for |
| `YOUTUBE_API_KEY` | Google Cloud Console > enable "YouTube Data API v3" > Credentials > API key | Free, 10,000 units/day | YouTube comments |
| `STACK_EXCHANGE_KEY` (optional) | [stackapps.com/apps/oauth/register](https://stackapps.com/apps/oauth/register) | Free | Raises Stack Exchange from 300 to 10,000 requests/day |
| `BSKY_HANDLE` + `BSKY_APP_PASSWORD` (optional) | Bluesky > Settings > App passwords | Free | Only if Bluesky's public search starts asking for sign-in |
| `AMAZON_AFFILIATE_TAG` (app) | Amazon Associates Italy (programma-affiliazione.amazon.it) | Free | Affiliate tag on Amazon links |
| `SERPAPI_KEY` (optional, later) | serpapi.com | 250 searches/month free, then from $25/month | Google Shopping price ranges |

Hacker News needs no key.

## Free limits (checked 16 Dec 2026)

- **AI:** Groq free plan, `openai/gpt-oss-20b`: 10 requests/min, 100 requests/day, 8K tokens/min, 200K tokens/day ([rate limits](https://console.groq.com/docs/rate-limits)). One product analysis is one request of about 4–5K tokens, so about 40 new or changed products a day. Analyses are cached and only re-run when the comments change. Any OpenAI-compatible provider works: change `AI_BASE_URL`, `AI_MODEL` and `AI_API_KEY`.
- **YouTube:** one product costs about 105 quota units (1 search + up to 5 comment lists), so about 90 products a day. `NEW_PRODUCTS_PER_DAY` (default 80) stops new lookups before the quota runs out. Comments refresh every `COMMENTS_TTL_HOURS` (default 72).
- YouTube's API terms require stored data to be refreshed or deleted within 30 days and the source to be shown. Vouch refreshes every 3 days and labels every comment with YouTube and a link back.

## How the AI works

1. `search` collects top comments from YouTube, Bluesky, Stack Exchange and Hacker News through their official APIs and stores them.
2. `analyze` sends up to about 40 comments (most liked per platform, plus Vouch reviews) to the model in one request. It returns a tag for each comment, one or two summary sentences with the comments behind each, and up to 5 praised and 5 complaint topics found in at least 2 comments. The server checks every reference before saving.
3. The likes split is plain SQL over the tags: YouTube likes, Bluesky likes, Stack Exchange votes and Vouch Helpful votes. Hacker News (no comment scores) and Reddit (links only) aren't counted.
4. Vouch reviews count toward the summary and the split, and are always shown in their own section.

## Real comments and the positive/negative bar (product-comments)

When a product page opens in live mode, the app calls `product-comments`. If the saved comments are older than
`COMMENTS_TTL_HOURS` (72), it fetches new ones and has the AI tag them, then the page shows them.

- **YouTube** (main source): one search for "<product> review", keeps only videos whose title names this exact model
  ("XM5" videos never count for the XM6), reads up to 5 of them and keeps the 20 most-liked comments, at most 8 per video.
  Spam (links), timestamp-only lines, very short comments and the video maker's own comments are left out.
  Bluesky, Stack Exchange and Hacker News are added when they have something.
- **AI tags**: each comment is positive, negative, mixed or "no opinion of the product" (about the video, a question, a joke,
  another product, or the AI isn't sure). If the AI answers for less than 80% of the comments, no tags are saved.
- **The bar** counts comments, not likes, so one viral comment can't swing it. It's drawn only with at least 10 comments
  that give an opinion, 8 of them clearly positive or negative, from at least 2 videos or threads (`Opinion` in
  `Models.swift`). Otherwise the page says there isn't enough yet.
- Limits: `COMMENTS_DAILY_LIMIT` (60 product refreshes a day, about 6,300 of YouTube's 10,000 daily units, and 60 of
  Groq's 100 daily requests). Needs `YOUTUBE_API_KEY`; tags also need `AI_API_KEY`.
- Test the video and comment filters with `node --test supabase/functions/_shared/youtube.test.ts`.

## Summary of web reviews (review-summary)

In live mode the summary on a product page comes from reviews on the web, not from comments. The first time someone opens a
product, the `review-summary` function does three Google searches through Serper (pros and cons in English, in Italian, and
problems) and one AI request, then saves the result in `product_web_reviews` for 30 days (3 days when there were too few reviews).

- It reads Google's excerpts, not the review pages themselves. Shops, the brand's own site and other models are left out.
- It lists up to 5 good and 5 bad points. Each needs a quote that is really in the excerpt it names, or it's dropped, so some products show fewer.
- Limits: `SUMMARY_DAILY_LIMIT` (15 new summaries a day) and `SUMMARY_SERPER_MONTHLY_LIMIT` (no new summaries once Serper has had 1,000 calls this month, so search keeps the rest).
- Needs `AI_API_KEY` and `SERPER_API_KEY`. Test the checks with `node --test supabase/functions/_shared/webreviews.test.ts`.

## Accounts (not in the TestFlight version)

The database migration still has tables for accounts (profiles, saved items, reviews, helpful votes, reports). The app no longer uses them. They will be removed or reused when the backend is reworked; nothing the app does writes to them.

## Searching for anything (find-products)

Search isn't limited to the catalogue. When nothing in Vouch matches, the app asks the `find-products`
edge function, which:

1. returns products already in Vouch that have every word you typed;
2. else returns the saved answer for those words, if someone searched them in the last 14 days (2 days when nothing was found);
3. else does **one** shop lookup (a second one for "… prezzo" when the first finds no product; typos count when nothing matches exactly), groups the offers into models (colours and storage sizes merged, cases and used items left out),
   keeps up to 20 models, adds each model to `products` with its price range and photo (copied into the `product-images` bucket), and saves the answer.

Shop results only carry small photos, so the first time someone opens one of these products the app asks for the big photo
from Google's catalogue page (one more search, once per product).

Providers are tried in the order of `FIND_PROVIDERS` (default `amazon,serper,google_shopping`). Amazon is a slot for the
Product Advertising API on amazon.it and is skipped until `AMAZON_PAAPI_ACCESS_KEY` and `AMAZON_PAAPI_SECRET_KEY` exist.
Serper uses `SERPER_API_KEY` (2,500 free searches) and is skipped until that secret exists. Google Shopping uses `SERPAPI_KEY`.

`_shared/grouping.ts` decides which shop offers become products. It knows nicknames ("iphone fold" is the iPhone Duo) and
that "headphones" means "cuffie". After changing it, raise `GROUPING_VERSION` in `find-products/index.ts` so old saved answers
aren't reused, and run `node --test supabase/functions/_shared/grouping.test.ts`.

Budget: every paid call is logged in `provider_calls`. The function stops at `FIND_MONTHLY_BUDGET` calls a month
(default 200 of SerpApi's 250 free, leaving room for photo refreshes) and `FIND_DAILY_LIMIT` a day (default 300), and then
shows "try again tomorrow" with whatever the catalogue has. To see what's been used: `select count(*) from provider_calls where created_at >= date_trunc('month', now());`

Products added this way have `added_by = 'find:google_shopping'`. Their category is guessed from words in the shop titles;
unknown ones have no category, so they show up in search but not in Browse.

## Product photos

Each product gets one real photo, looked up once on the server and copied into the public `product-images` storage bucket (the app just shows `imageURL`, with a drawing on a coloured plate when there is none):

1. **Icecat Open Catalog** (free account, licensed manufacturer images). Needs the product's GTIN/EAN in `products.gtin`. Set `ICECAT_USER`.
2. **SerpApi Google Shopping** (`SERPAPI_KEY`, 250 free searches a month). Picks the best-matching offer (same model, no Pro/Max or kits unless searched) and uses its catalogue photo, which costs one more search; the same search also fills a price range for new products. These are shop photos, so check the shops' terms before a public launch.

New products are looked up inside `search`. For the existing catalogue run `refresh-images` once (10 per call):

```sh
curl -X POST https://<ref>.supabase.co/functions/v1/refresh-images -H "Authorization: Bearer <service role key>"
```

**Wrong photo?** Google's catalogue is sometimes wrong (the iPhone 17 entry showed an older one-camera iPhone). Upload the right file to the `product-images` bucket in the dashboard, then run `update products set image_url = '<public url>', image_source = 'manual', image_checked_at = now() where id = '<id>';` The lookup never touches a product that has `image_checked_at` set. To show the drawing instead, set `image_url = null, image_source = 'none'`.

Amazon photos need the Amazon Creators API (opens after 10 qualifying sales in 30 days). An Associates tag alone only adds your tag to links; it doesn't give photos, and Amazon doesn't allow copying its images without the API.

## Prices

v1 shows **sample price ranges** (e.g. €380–450) from `tools/catalogue.mjs`, labelled as sample in the app. The server has one switch, `PRICE_PROVIDER`:

- `catalogue` (default): sample ranges.
- `google_shopping`: SerpApi's Google Shopping results, rounded outwards to the nearest 10. Run `refresh-prices` daily with pg_cron. Google itself has no shopping-price API and forbids scraping, so a provider like SerpApi is the legal route.
- `amazon`: Amazon Creators API (it replaced PA-API in 2026). Access opens after 10 qualifying sales in 30 days; `refresh-prices/index.ts` has the stub to fill in.

Daily price job (SQL editor, after enabling the `pg_cron` and `pg_net` extensions):

```sql
select cron.schedule('refresh-prices', '0 4 * * *', $$
  select net.http_post(
    url := 'https://<ref>.supabase.co/functions/v1/refresh-prices',
    headers := jsonb_build_object('Authorization', 'Bearer <service role key>')
  ) $$);
```

## Change the sample catalogue

Edit `tools/catalogue.mjs`, then run `node tools/catalogue.mjs`. It rewrites `supabase/seed.sql` and `Vouch/Resources/SampleData.json`.

## Put it on GitHub

```sh
git init -b main
git add -A && git commit -m "Vouch v1"
git remote add origin https://github.com/<you>/vouch.git
git push -u origin main
```

`Config/Secrets.xcconfig` and `supabase/.env` are git-ignored, so keys stay on your Mac.
