-- DV Nation Community: to website from Supabase live jodne of one-time SQL
-- Project: mwhkizwooqhrnrnqtjfn (DV NATION COMMUNITY) · run it in the SQL Editor
-- Isse registration, directory, opportunities, advisor, checklist,
-- referral, support and catalogue — all from tables live will run.

-- 1) Directory opt-in column + safe public view
alter table community_members
 add column if not exists directory_opt_in boolean default false;

create or replace view community_directory as
 select id, full_name, profession, business_name, city, state,
 industry, business_stage, offers, looking_for, created_at
 from community_members
 where status = 'approved' and directory_opt_in = true;

grant select on community_directory to anon, authenticated;

-- 2) Public to only essential access (RLS always on)
alter table community_members enable row level security;
alter table community_products enable row level security;
alter table community_opportunities enable row level security;
alter table community_complaints enable row level security;
alter table affiliate_products enable row level security;
alter table affiliate_coupons enable row level security;
alter table advisor_questions enable row level security;
alter table checklist_downloads enable row level security;
alter table referrals enable row level security;

grant insert on community_members, community_opportunities,
 community_complaints, advisor_questions, checklist_downloads,
 referrals to anon, authenticated;
grant select on community_products, community_opportunities,
 affiliate_products, affiliate_coupons to anon, authenticated;

-- Registration: consent with only
drop policy if exists "community join" on community_members;
create policy "community join" on community_members
 for insert to anon, authenticated with check (consent = true);

-- Catalogue public is: which product row is, that will be shown on Marketplace
-- (draft/rejected website yourself chhupa gives is)
drop policy if exists "public read products" on community_products;
create policy "public read products" on community_products
 for select to anon, authenticated using (true);

-- Opportunities: public only approved saw, post only pending jaye
drop policy if exists "community opp read" on community_opportunities;
create policy "community opp read" on community_opportunities
 for select to anon, authenticated using (status = 'approved');
drop policy if exists "community opp submit" on community_opportunities;
create policy "community opp submit" on community_opportunities
 for insert to anon, authenticated with check (status = 'pending');

-- Support / advisor / checklist / referral: public only bhej can is,
-- to read only owner from login will be (Settings then one SQL)
drop policy if exists "public send support" on community_complaints;
create policy "public send support" on community_complaints
 for insert to anon, authenticated with check (true);
drop policy if exists "public ask advisor" on advisor_questions;
create policy "public ask advisor" on advisor_questions
 for insert to anon, authenticated with check (true);
drop policy if exists "public checklist event" on checklist_downloads;
create policy "public checklist event" on checklist_downloads
 for insert to anon, authenticated with check (true);
drop policy if exists "public referral share" on referrals;
create policy "public referral share" on referrals
 for insert to anon, authenticated with check (true);

-- Affiliate: public only approved product + verified coupon saw
drop policy if exists "public read approved products" on affiliate_products;
create policy "public read approved products" on affiliate_products
 for select to anon, authenticated using (status = 'approved');
drop policy if exists "public read verified coupons" on affiliate_coupons;
create policy "public read verified coupons" on affiliate_coupons
 for select to anon, authenticated using (status = 'verified');

select 'DV Nation website from Supabase live jud went' as result;
