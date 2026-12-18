// Copies a photo into the public product-images bucket, so source links that change or expire don't break the app.
import type { SupabaseClient } from 'npm:@supabase/supabase-js@2';

export async function rehost(db: SupabaseClient, productId: string, url: string, suffix = ''): Promise<string | null> {
  const res = await fetch(url);
  if (!res.ok) return null;
  const type = res.headers.get('content-type') ?? 'image/jpeg';
  if (!type.startsWith('image/')) return null;
  const bytes = new Uint8Array(await res.arrayBuffer());
  if (bytes.length > 3_000_000) return null;
  const ext = type.includes('png') ? 'png' : type.includes('webp') ? 'webp' : 'jpg';
  const path = `${productId}${suffix}.${ext}`;
  const { error } = await db.storage.from('product-images').upload(path, bytes, { contentType: type, upsert: true });
  if (error) return null;
  return db.storage.from('product-images').getPublicUrl(path).data.publicUrl;
}
