-- DV Nation: 87 tables/views (85 tables + 2 views, 828 columns)
-- Tables from before made are. This SQL only grant + policy firm does is.
-- OWNER_EMAIL your own owner login Run from email badal do.

-- Public only lead + affiliate click bhej can is (padh not can)
grant insert on leads, money_leads, affiliate_clicks to anon, authenticated;
drop policy if exists "public send lead" on leads;
create policy "public send lead" on leads
 for insert to anon, authenticated with check (true);
drop policy if exists "public send money lead" on money_leads;
create policy "public send money lead" on money_leads
 for insert to anon, authenticated with check (true);
drop policy if exists "public affiliate click" on affiliate_clicks;
create policy "public affiliate click" on affiliate_clicks
 for insert to anon, authenticated with check (true);

-- Owner login all tables padh/can update
do $$
declare t text;
begin
 foreach t in array array[
 'advisor_config',
 'advisor_questions',
 'advisor_sessions',
 'affiliate_clicks',
 'affiliate_commissions',
 'affiliate_conversions',
 'affiliate_coupons',
 'affiliate_mappings',
 'affiliate_partners',
 'affiliate_products',
 'audit_log',
 'automation_runs',
 'automation_workflows',
 'blueprint_sources',
 'business_blueprints',
 'business_categories',
 'business_listings',
 'checklist_downloads',
 'community_complaints',
 'community_groups',
 'community_members',
 'community_opportunities',
 'community_products',
 'content_revisions',
 'conversation_participants',
 'conversations',
 'download_logs',
 'enquiries',
 'entitlements',
 'event_outbox',
 'gov_department_guides',
 'gov_departments',
 'gov_sources',
 'gov_updates',
 'group_members',
 'integrations',
 'lead_activities',
 'leads',
 'listing_items',
 'messages',
 'money_approvals',
 'money_campaigns',
 'money_consents',
 'money_customers',
 'money_daily_metrics',
 'money_delivery_jobs',
 'money_leads',
 'money_opportunities',
 'money_order_items',
 'money_orders',
 'money_payments',
 'money_product_assets',
 'money_products',
 'money_source_records',
 'money_workflow_runs',
 'notifications',
 'order_items',
 'orders',
 'payment_events',
 'payments',
 'plan_entitlements',
 'platform_settings',
 'product_bundle_items',
 'product_categories',
 'product_files',
 'product_relations',
 'profiles',
 'provider_documents',
 'provider_reviews',
 'provider_services',
 'quotes',
 'referrals',
 'refunds',
 'role_permissions',
'saved_items',
'service_categories',
'service_orders',
'service_providers',
'sponsored_placements',
'store_coupons',
'subscription_plans',
'support_tickets',
 'user_blocks',
 'user_roles',
 'user_subscriptions'
 ] loop
 execute format('alter table %I enable row level security', t);
 execute format('grant select, insert, update, delete on %I to authenticated', t);
 execute format('drop policy if exists "owner all" on %I', t);
 execute format(
 'create policy "owner all" on %I for all to authenticated '
 'using ((auth.jwt() ->> ''email'') = ''OWNER_EMAIL'') '
 'with check ((auth.jwt() ->> ''email'') = ''OWNER_EMAIL'')', t);
 end loop;
end $$;

select '87 tables did permission is ready' as result;
