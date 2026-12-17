-- Real product photos, looked up once per product on the server and cached.
-- Sources, in order: Icecat Open Catalog (licensed manufacturer images, needs a GTIN/EAN),
-- then SerpApi Google Shopping (first matching offer's photo). Images are copied into
-- the public "product-images" storage bucket so the app never depends on the source's links.

alter table public.products
  add column if not exists gtin text,
  add column if not exists image_source text,        -- icecat | google_shopping | none
  add column if not exists image_credit text,        -- e.g. "Icecat" or the shop's name
  add column if not exists image_checked_at timestamptz;

insert into storage.buckets (id, name, public)
values ('product-images', 'product-images', true)
on conflict (id) do nothing;
