-- DV Nation owner access: only your owner login all padh/update kare
-- OWNER_EMAIL did place your own Write Supabase Authentication one email,
-- Run then in SQL Editor. This Growth then ones SQL with will run.

grant select, insert, update on community_members, community_products,
 community_opportunities, community_complaints, affiliate_products,
 affiliate_coupons, advisor_questions, checklist_downloads,
 referrals to authenticated;

drop policy if exists "owner all members" on community_members;
create policy "owner all members" on community_members
 for all to authenticated
 using ((auth.jwt() ->> 'email') = 'OWNER_EMAIL')
 with check ((auth.jwt() ->> 'email') = 'OWNER_EMAIL');
drop policy if exists "owner all products" on community_products;
create policy "owner all products" on community_products
 for all to authenticated
 using ((auth.jwt() ->> 'email') = 'OWNER_EMAIL')
 with check ((auth.jwt() ->> 'email') = 'OWNER_EMAIL');
drop policy if exists "owner all opportunities" on community_opportunities;
create policy "owner all opportunities" on community_opportunities
 for all to authenticated
 using ((auth.jwt() ->> 'email') = 'OWNER_EMAIL')
 with check ((auth.jwt() ->> 'email') = 'OWNER_EMAIL');
drop policy if exists "owner all complaints" on community_complaints;
create policy "owner all complaints" on community_complaints
 for all to authenticated
 using ((auth.jwt() ->> 'email') = 'OWNER_EMAIL')
 with check ((auth.jwt() ->> 'email') = 'OWNER_EMAIL');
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
drop policy if exists "owner all advisor" on advisor_questions;
create policy "owner all advisor" on advisor_questions
 for all to authenticated
 using ((auth.jwt() ->> 'email') = 'OWNER_EMAIL')
 with check ((auth.jwt() ->> 'email') = 'OWNER_EMAIL');
drop policy if exists "owner all checklist" on checklist_downloads;
create policy "owner all checklist" on checklist_downloads
 for all to authenticated
 using ((auth.jwt() ->> 'email') = 'OWNER_EMAIL')
 with check ((auth.jwt() ->> 'email') = 'OWNER_EMAIL');
drop policy if exists "owner all referrals" on referrals;
create policy "owner all referrals" on referrals
 for all to authenticated
 using ((auth.jwt() ->> 'email') = 'OWNER_EMAIL')
 with check ((auth.jwt() ->> 'email') = 'OWNER_EMAIL');

select 'Owner access is ready' as result;
