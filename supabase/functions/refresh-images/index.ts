// POST /functions/v1/refresh-images
// Looks up photos for products that have none yet, IMAGE_BATCH at a time (default 10).
// Run it once after loading the catalogue, then daily with pg_cron like refresh-prices.
// Body (optional): { "productId": "...", "force": true } to redo one product.
import { corsHeaders, json } from '../_shared/cors.ts';
import { adminClient, env } from '../_shared/db.ts';
import { findProductImage } from '../_shared/images.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  const token = req.headers.get('Authorization')?.replace(/^Bearer\s+/i, '');
  const isAdmin = token === Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const body = await req.json().catch(() => ({}));
  // Anyone may run the normal batch: it only looks at products never checked before, so the
  // cost is bounded by the catalogue size. Redoing a product (productId/force) needs the service role.
  if (!isAdmin && (body.productId || body.force)) return json({ error: 'forbidden' }, 403);
  const db = adminClient();
  let query = db.from('products').select('id, name, brand, gtin');
  if (typeof body.productId === 'string') {
    query = query.eq('id', body.productId);
    if (body.force !== true) query = query.is('image_checked_at', null);
  } else {
    query = query.is('image_checked_at', null).limit(Number(env('IMAGE_BATCH', '10')));
  }
  const { data: products, error } = await query;
  if (error) return json({ error: error.message }, 500);

  const results = [];
  for (const p of products ?? []) {
    results.push({ id: p.id, name: p.name, ...(await findProductImage(db, p)) });
  }
  return json({ checked: results.length, results });
});
