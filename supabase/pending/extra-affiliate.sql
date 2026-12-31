-- DV Nation Affiliate tables (live schema according to)
-- Tables from before made are; this SQL grant + policy firm does is.
-- OWNER_EMAIL your own owner login Run from email badal do.
create table if not exists affiliate_products (
 id uuid primary key default gen_random_uuid(),
 title text not null, brand text, category text, description text,
 image_url text, affiliate_url text not null, price numeric,
 status text not null default 'draft',
 created_at timestamptz default now());
create table if not exists affiliate_coupons (
 id uuid primary key default gen_random_uuid(),
 code text not null, partner text, title text, expires_at timestamptz,
 status text not null default 'pending',
 created_at timestamptz default now());

alter table affiliate_products enable row level security;
alter table affiliate_coupons enable row level security;

grant select on affiliate_products, affiliate_coupons to anon, authenticated;
grant select, insert, update on affiliate_products, affiliate_coupons to authenticated;

drop policy if exists "public read approved products" on affiliate_products;
create policy "public read approved products" on affiliate_products
 for select to anon, authenticated using (status = 'approved');
drop policy if exists "public read verified coupons" on affiliate_coupons;
create policy "public read verified coupons" on affiliate_coupons
 for select to anon, authenticated using (status = 'verified');
drop policy if exists "owner all affiliate products" on affiliate_products;
create policy "owner all affiliate products" on affiliate_products
 for all to authenticated
 using ((auth.jwt() ->> 'email') = 'OWNER_EMAIL')
 with check ((auth.jwt() ->> 'email') = 'OWNER_EMAIL');
drop policy if exists "owner all affiliate coupons" on affiliate_coupons;
create policy "owner all affiliate coupons" on affiliate_coupons
 for all to authenticated
 using ((auth.jwt() ->> 'email') = 'OWNER_EMAIL')
 with check ((auth.jwt() ->> 'email') = 'OWNER_EMAIL');
