// POST /functions/v1/analyze  { "productId": "...", "force": true }
// Re-runs the AI analysis for one product. Service role only (for you, from the dashboard or curl).
import { corsHeaders, json } from '../_shared/cors.ts';
import { adminClient } from '../_shared/db.ts';
import { analyzeProduct } from '../_shared/analyze.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  const token = req.headers.get('Authorization')?.replace(/^Bearer\s+/i, '');
  if (token !== Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')) return json({ error: 'forbidden' }, 403);
  const { productId, force } = await req.json().catch(() => ({}));
  if (typeof productId !== 'string') return json({ error: 'productId required' }, 400);
  try {
    return json(await analyzeProduct(adminClient(), productId, { force: force === true }));
  } catch (e) {
    return json({ error: String(e).slice(0, 300) }, 500);
  }
});
