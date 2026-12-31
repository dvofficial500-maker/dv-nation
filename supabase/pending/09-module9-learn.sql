-- DV Nation Community · Module 9
-- Learn Hub: guide views, free articles, official portals (Run once)
-- Project: DV NATION COMMUNITY (mwhkizwooqhrnrnqtjfn). New project not.
-- Additive SQL is, some delete not does.
--
-- Truth status: 1000 catalogue and 60 live paid are on guides website;
-- paid PDF in content app ever not is shown, buying official store
-- (DV Nation website) from happens is. Existing tables REUSE are happening:
-- business_profiles (business_type / from main_category recommendation),
-- community_products, gov_department_guides, business_blueprints
-- (published guides/blueprints), saved_items (saved guides),
-- checklist_downloads, notifications, audit_log.
-- Only these are created:
-- learn_articles (free articles, published only public),
-- learn_portals (official government portal cards),
-- learn_guide_views (member ne which guide/article saw, how much baar).
--
-- Rules database enforce does is:
-- * Free article and portal only status='published' on public read;
-- draft only to admin is shown is.
-- * Viewed guide only login member did, only to the member is shown is (RLS).
-- learn_track_view RPC upsert does is -- view_count grows is,
-- last_viewed_at update happens is.
-- * Paid guide of PDF/file here store only not happens -- only guide of
-- name/category track happens is. Buying always official from store.

-- 1) Missing tables
create table if not exists public.learn_articles (
 id uuid primary key default gen_random_uuid(),
 slug text unique not null,
 title text not null,
 category text,
 summary text,
 body text,
 is_free boolean not null default true,
 related_guide_title text,
 official_portal_url text,
 status text not null default 'draft'
 check (status in ('draft','published','archived')),
 published_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.learn_portals (
 id uuid primary key default gen_random_uuid(),
 name text not null,
 domain text,
 url text,
 description text,
 category text,
 status text not null default 'draft'
 check (status in ('draft','published','archived')),
 sort_order int not null default 0,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create unique index if not exists learn_portals_domain_uidx
 on public.learn_portals (domain) where domain is not null and domain <> '';
create table if not exists public.learn_guide_views (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null,
 guide_key text not null,
 guide_title text,
 category text,
 source text,
 view_count int not null default 1,
 first_viewed_at timestamptz not null default now(),
 last_viewed_at timestamptz not null default now(),
 unique (user_id, guide_key)
);
create index if not exists learn_guide_views_user_idx
 on public.learn_guide_views (user_id, last_viewed_at desc);

-- 2) Admin helper (Module 3 one dvn_is_admin reuse; Create not are then)
create or replace function public.dvn_is_admin()
returns boolean language plpgsql security definer
set search_path = public as $$
declare v boolean;
begin
 select (to_jsonb(x) ->> 'is_super_admin')::boolean
 into v from public.get_my_access() x limit 1;
 return coalesce(v, false);
exception when others then
 return false;
end $$;

-- 3) RLS
alter table public.learn_articles enable row level security;
alter table public.learn_portals enable row level security;
alter table public.learn_guide_views enable row level security;
drop policy if exists learn_articles_public_read on public.learn_articles;
create policy learn_articles_public_read on public.learn_articles
 for select using (status = 'published' or public.dvn_is_admin());
drop policy if exists learn_articles_admin_write on public.learn_articles;
create policy learn_articles_admin_write on public.learn_articles
 for all using (public.dvn_is_admin()) with check (public.dvn_is_admin());
drop policy if exists learn_portals_public_read on public.learn_portals;
create policy learn_portals_public_read on public.learn_portals
 for select using (status = 'published' or public.dvn_is_admin());
drop policy if exists learn_portals_admin_write on public.learn_portals;
create policy learn_portals_admin_write on public.learn_portals
 for all using (public.dvn_is_admin()) with check (public.dvn_is_admin());
drop policy if exists learn_views_own on public.learn_guide_views;
create policy learn_views_own on public.learn_guide_views
 for select using (user_id = auth.uid() or public.dvn_is_admin());
grant select on public.learn_articles, public.learn_portals
 to anon, authenticated;
grant select, insert, update, delete
 on public.learn_articles, public.learn_portals to authenticated;
grant select on public.learn_guide_views to authenticated;

-- 4) View track RPC (login member; upsert + count)
create or replace function public.learn_track_view(
 p_guide_key text, p_guide_title text, p_category text, p_source text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_row public.learn_guide_views;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if p_guide_key is null or length(trim(p_guide_key)) = 0
 or length(p_guide_key) > 200 then
 raise exception 'BAD_GUIDE_KEY';
 end if;
 insert into public.learn_guide_views
 (user_id, guide_key, guide_title, category, source)
 values (v_uid, trim(p_guide_key), left(coalesce(p_guide_title,''),300),
 left(coalesce(p_category,''),120),
 left(coalesce(p_source,'learn'),60))
 on conflict (user_id, guide_key) do update
 set view_count = public.learn_guide_views.view_count + 1,
 guide_title = excluded.guide_title,
 category = excluded.category,
 source = excluded.source,
 last_viewed_at = now()
 returning * into v_row;
 return jsonb_build_object('ok', true, 'guide_key', v_row.guide_key,
 'view_count', v_row.view_count,
 'last_viewed_at', v_row.last_viewed_at);
end $$;
revoke execute on function public.learn_track_view(text,text,text,text)
 from public, anon;
grant execute on function public.learn_track_view(text,text,text,text)
 to authenticated;

-- 5) Status RPC (Admin check for)
create or replace function public.learn_module9_status()
returns jsonb language sql security definer
set search_path = public as $$
 select jsonb_build_object(
 'ready', true,
 'published_articles', (select count(*)::int from public.learn_articles
 where status = 'published'),
 'published_portals', (select count(*)::int from public.learn_portals
 where status = 'published'),
 'guide_views', (select count(*)::int from public.learn_guide_views));
$$;
grant execute on function public.learn_module9_status()
 to anon, authenticated;

-- 6) Seed: free articles (website ones only; on again chalane duplicate not)
insert into public.learn_articles
 (slug, title, category, summary, body, official_portal_url,
 status, published_at)
values
 ('tender-first-step','Your first tender: where do you start?','Government & Tenders','Choose a department, understand registration, start with a small job — the clear road to your first tender.','The first step in the world of government tenders is choosing a department. PWD, Nagar Nigam, CPWD, Railway — every department has its own registration, documents and process. Pick one department and understand it deeply; do not run everywhere at once.

The second step is keeping your papers ready: firm registration, PAN, GST, bank account and Udyam — this is the foundation. The third step is choosing a small job where you meet the eligibility; experience from the first job opens the door to the next, bigger one.

Every tender's conditions are in its NIT/tender document — eligibility, EMD and deadline are all confirmed there. Read the full document before bidding. For complete department-wise preparation, get DV Nation's department guide.','https://eprocure.gov.in','published',now()),
 ('udyam-registration-why','Why is Udyam registration essential?','Government & Tenders','The government identity of an MSME — the first paper that helps with tender benefits, payment protection and loans.','Udyam registration is your business's government identity. It is free on the official portal and is created through an Aadhaar-based process — do not pay any private site for it.

Having Udyam brings MSME benefits: benefits such as EMD/tender fee exemptions in some tenders (conditions depend on the tender), the Samadhaan portal route for delayed payment, and a strong identity in a bank loan file.

After registration, keep the certificate safe and update it if your business information changes. Always check the current conditions of benefits on the official portal and in the tender document.','https://udyamregistration.gov.in','published',now()),
 ('gem-seller-beginning','Becoming a seller on GeM: the first 3 steps','Government & Tenders','The portal for selling directly to government departments — a basic understanding of registration, catalogue and bids.','On GeM (Government e-Marketplace), government departments buy products and services. Seller registration happens on the official portal — keep your firm papers, bank details and tax information ready.

After registration, list your catalogue in the right category: clear photos, correct specifications and the right price. Departments buy through both catalogue and bids, so listing quality is your shop.

When you get an order, do delivery and billing through the portal process and watch the timelines. GeM rules change over time — check the current process on the official portal before proceeding. Complete step-by-step preparation is in the GeM guide.','https://gem.gov.in','published',now()),
 ('emd-planning','What is EMD and how do you plan the money?','Government & Tenders','The amount deposited with a bid — how much it is, when it comes back, and how to protect cash flow.','EMD (Earnest Money Deposit) is deposited to show the seriousness of a bid. How much it will be and in what form (online payment, DD, bank guarantee) — all this is written in the tender document and can differ in every tender.

If you do not get the work, the EMD is returned, but the return can take time. That is why locking money in many tenders at once weakens cash flow — first choose the tender where you have a real chance of winning.

MSME/Udyam holders may get EMD exemption in some tenders, but this depends on the tender's conditions. Before bidding, definitely read the EMD section in the NIT.','https://eprocure.gov.in','published',now()),
 ('msme-payment-rights','Payment stuck? Understand MSME rights','Business Guides','The buyer must pay on time — when and how the Samadhaan portal helps.','The biggest pain of a small business is stuck payment. For MSMEs, the law fixes a payment time limit — as per the agreement if there is one, with a rule of payment within a maximum of 45 days.

If payment is not received, a complaint can be made on the MSME Samadhaan portal. For this, keep Udyam registration, invoices and delivery proof ready — strong papers make a strong case.

The best protection is in advance: a written order, clear payment terms and timely invoices. Check the current process and conditions on the official portal.','https://samadhaan.msme.gov.in','published',now()),
 ('business-start-checklist','5 questions before starting a business','Business Guides','Before investing money, ask yourself these five questions — half the mistakes will stop here.','First question: who is the customer and where are they buying from now? Second: how much money will it take in total — not just setup, but including the first 3 months of expenses? Third: how much will remain on one sale, after removing all expenses?

Fourth question: which papers and licences are needed — GST, Udyam, shop act, FSSAI and so on, depending on the business. Fifth: in the first 30 days, where will the first 10 customers come from?

Write the answers to these five on paper. The guide for the business you are taking gives setup, investment and the first-30-days plan in this very order — confirm your answers from there.','https://startupindia.gov.in','published',now())
on conflict (slug) do nothing;

-- 7) Seed: official government portals
insert into public.learn_portals
 (name, domain, url, description, status, sort_order)
values
 ('Udyam Registration','udyamregistration.gov.in','https://udyamregistration.gov.in','MSME/Udyam registration — a small business's government identity, the foundation of tender benefits.','published',1),
 ('GeM — Government e-Marketplace','gem.gov.in','https://gem.gov.in','The portal for selling products/services directly to government departments. Seller registration happens here.','published',2),
 ('CPPP eProcure','eprocure.gov.in','https://eprocure.gov.in','The main portal for central government tenders — notices, documents and online bids are here.','published',3),
 ('MSME Samadhaan','samadhaan.msme.gov.in','https://samadhaan.msme.gov.in','For delayed payment complaints — the buyer must pay on time; if they do not, complain here.','published',4),
 ('Startup India','startupindia.gov.in','https://startupindia.gov.in','DPIIT's official portal for startup recognition and scheme information.','published',5),
 ('GST Portal','gst.gov.in','https://gst.gov.in','All official information related to GST registration, returns and tax is here.','published',6),
 ('MCA21','mca.gov.in','https://mca.gov.in','Company and LLP registration and annual filing — the Ministry of Corporate Affairs portal.','published',7)
on conflict (domain) where domain is not null and domain <> ''
do nothing;

select 'Module 9 Learn Hub is ready' as result;
