import { createClient, type SupabaseClient } from 'npm:@supabase/supabase-js@2';

/** Service-role client. Only used inside edge functions, never shipped to the app. */
export function adminClient(): SupabaseClient {
  return createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false },
  });
}

/** The signed-in user behind the request's Authorization header, or null. */
export async function requestUser(req: Request) {
  const token = req.headers.get('Authorization')?.replace(/^Bearer\s+/i, '');
  if (!token) return null;
  const { data, error } = await adminClient().auth.getUser(token);
  if (error || !data.user) return null;
  return data.user;
}

export function env(name: string, fallback?: string): string | undefined {
  const v = Deno.env.get(name);
  return v && v.length > 0 ? v : fallback;
}
