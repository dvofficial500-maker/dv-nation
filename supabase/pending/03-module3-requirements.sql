-- DV Nation Community · Module 3
-- Opportunities Board + Lead Routing Engine (Run once)
-- Project: DV NATION COMMUNITY (mwhkizwooqhrnrnqtjfn). New project not.
--
-- 28 Dec 2026 live check: this tables from before are and REUSE are happening --
-- community_opportunities (requirement board), business_profiles
-- (category/service area/completeness/plan/trust), consents,
-- notifications, audit_log, quotes (CRM one, different work did is),
-- enquiries, user_subscriptions, subscription_plans, cities.
-- Missing the, only this bante are: lead_matches, lead_unlocks,
-- credit_ledger, requirement_quotes, lead_reports, deal_outcomes,
-- requirement_private (poster of phone/name -- in public table
-- ever not, otherwise public board from policy number leak will be done).
--
-- Rules which database yourself enforce does is (on frontend trust not):
-- * on One requirement active matched members from quotes_wanted more
-- ever not, and quotes_wanted hard max 5 (check constraint).
-- * Matching: category/sub-category + service area + completeness
-- 60%+ + phone verified + suspended not + vacation mode not.
-- * Score: category 30, distance 20, trust 20, response 15,
-- plan 10, fairness 5 (is hafte less lead = more points).
-- * Business/Enterprise to before 2 hours priority window; remaining
-- slots its after Pro, then Free for khulte are
-- (refresh_lead_routing on page opening runs is; want then
-- from pg_cron every 15 minute schedule do, below note is).
-- * 24 hours answer not = slot release, max 2 re-route.
-- * in 7 day lead expire. Fake lead in 72 hours report,
-- admin correct maane then 1 credit refund + poster quality -15.
-- * Unlock = 1 credit. Monthly credits: Free 3, Pro 15,
-- Business 50, Enterprise 200 (custom -- admin from ledger change).
-- * Poster quote Accept kare then both number free share.

-- 1) community_opportunities: Module 3 columns (additive)
alter table public.community_opportunities
 add column if not exists req_type text,
 add column if not exists sub_category text,
 add column if not exists quantity text,
 add column if not exists pincode text,
 add column if not exists budget_min bigint,
 add column if not exists budget_max bigint,
 add column if not exists needed_by date,
 add column if not exists photos jsonb not null default '[]'::jsonb,
 add column if not exists preferred_supplier_type text,
 add column if not exists quotes_wanted int not null default 3,
 add column if not exists is_open boolean not null default false,
 add column if not exists routed_at timestamptz,
 add column if not exists expires_at timestamptz,
 add column if not exists reroute_count int not null default 0,
 add column if not exists accepted_quote_id uuid,
 add column if not exists accepted_at timestamptz,
 add column if not exists closed_at timestamptz,
 add column if not exists outcome_due_at timestamptz;

do $$
begin
 alter table public.community_opportunities
 add constraint community_opp_quotes_chk
 check (quotes_wanted between 1 and 5);
exception when duplicate_object then null;
end $$;
do $$
begin
 alter table public.community_opportunities
 add constraint community_opp_pincode_chk
 check (pincode is null or pincode ~ '^[1-9][0-9]{5}$');
exception when duplicate_object then null;
end $$;


-- Status flow: Draft -> Under Review -> Live -> Matched ->
-- Closed (Deal Done / Not Done / Expired) or Rejected.
-- Old status check constraint are Apply then hata do new
-- (pending/approved old posts for also valid will stay).
do $$
declare c record;
begin
 for c in select conname from pg_constraint
 where conrelid = 'public.community_opportunities'::regclass
 and contype = 'c'
 and pg_get_constraintdef(oid) ilike '%status%'
 loop
 execute format(
 'alter table public.community_opportunities drop constraint %I',
 c.conname);
 end loop;
exception when others then
 raise notice 'status constraint cleanup skip: %', sqlerrm;
end $$;
do $$
begin
 alter table public.community_opportunities
 add constraint community_opp_status_chk
 check (status in ('draft','pending','under_review','approved',
 'live','matched','closed_deal_done','closed_not_done',
 'expired','rejected'));
exception when duplicate_object then null;
end $$;

-- 2) business_profiles: lead routing for missing columns
alter table public.business_profiles
 add column if not exists phone text,
 add column if not exists not_taking_work boolean not null default false,
 add column if not exists poster_quality_score int not null default 100;

-- 3) Missing tables (requirement_id text is so that old
-- community_opportunities id type which also are, join chal jaye)
create table if not exists public.requirement_private (
 requirement_id text primary key,
 poster_id uuid not null,
 poster_name text,
 poster_phone text,
 spam_score int not null default 0,
 review_reason text,
 consent_text_version text not null default 'module3-v1',
 created_at timestamptz not null default now()
);
create index if not exists requirement_private_poster_idx
 on public.requirement_private(poster_id, created_at desc);

create table if not exists public.lead_matches (
 id uuid primary key default gen_random_uuid(),
 requirement_id text not null,
 member_id uuid not null,
 business_profile_id text,
 score numeric(6,2) not null default 0,
 score_breakdown jsonb not null default '{}'::jsonb,
 status text not null default 'sent'
 check (status in ('sent','viewed','quoted','not_interested',
 'unlocked','accepted','released','expired')),
 sent_at timestamptz not null default now(),
 respond_by timestamptz not null default (now() + interval '24 hours'),
 responded_at timestamptz,
 reroute_round int not null default 0,
 not_interested_reason text,
 unique (requirement_id, member_id)
);
create index if not exists lead_matches_member_idx
 on public.lead_matches(member_id, status, sent_at desc);
create index if not exists lead_matches_req_idx
 on public.lead_matches(requirement_id, status);

create table if not exists public.requirement_quotes (
 id uuid primary key default gen_random_uuid(),
 requirement_id text not null,
 member_id uuid not null,
 business_profile_id text,
 price bigint,
 timeline text,
 message text,
 attachments jsonb not null default '[]'::jsonb,
 status text not null default 'sent'
 check (status in ('sent','accepted','rejected','withdrawn')),
 created_at timestamptz not null default now(),
 unique (requirement_id, member_id)
);
create index if not exists requirement_quotes_req_idx
 on public.requirement_quotes(requirement_id, created_at desc);

create table if not exists public.lead_unlocks (
 id uuid primary key default gen_random_uuid(),
 requirement_id text not null,
 member_id uuid not null,
 unlocked_at timestamptz not null default now(),
 unique (requirement_id, member_id)
);

create table if not exists public.credit_ledger (
 id uuid primary key default gen_random_uuid(),
 member_id uuid not null,
 amount int not null,
 reason text not null,
 requirement_id text,
 period text,
 expires_at timestamptz,
 created_at timestamptz not null default now()
);
create index if not exists credit_ledger_member_idx
 on public.credit_ledger(member_id, created_at desc);
create unique index if not exists credit_ledger_monthly_uidx
 on public.credit_ledger(member_id, period, reason)
 where reason = 'monthly_grant';

create table if not exists public.lead_reports (
 id uuid primary key default gen_random_uuid(),
 requirement_id text not null,
 member_id uuid not null,
 reason text not null
 check (reason in ('fake','unreachable','already_closed','other')),
 details text,
 status text not null default 'pending'
 check (status in ('pending','valid','invalid')),
 credit_refunded boolean not null default false,
 created_at timestamptz not null default now(),
 reviewed_at timestamptz,
 reviewed_by uuid,
 unique (requirement_id, member_id)
);

create table if not exists public.deal_outcomes (
 id uuid primary key default gen_random_uuid(),
 requirement_id text not null,
 responder_id uuid not null,
 role text not null check (role in ('poster','member')),
 counterparty_id uuid,
 did_deal boolean not null,
 deal_value_range text,
 created_at timestamptz not null default now(),
 unique (requirement_id, responder_id)
);

-- 4) RLS: member only your own data padhe; to write only from RPC.
-- on requirement_private direct access any to not.
alter table public.requirement_private enable row level security;
alter table public.lead_matches enable row level security;
alter table public.requirement_quotes enable row level security;
alter table public.lead_unlocks enable row level security;
alter table public.credit_ledger enable row level security;
alter table public.lead_reports enable row level security;
alter table public.deal_outcomes enable row level security;

revoke all on public.requirement_private from anon, authenticated;
revoke insert, update, delete on public.lead_matches,
 public.requirement_quotes, public.lead_unlocks,
 public.credit_ledger, public.lead_reports,
 public.deal_outcomes from anon, authenticated;
grant select on public.lead_matches, public.requirement_quotes,
 public.lead_unlocks, public.credit_ledger, public.lead_reports,
 public.deal_outcomes to authenticated;

drop policy if exists "own lead matches read" on public.lead_matches;
create policy "own lead matches read" on public.lead_matches
 for select to authenticated using (member_id = auth.uid());
drop policy if exists "own quotes read" on public.requirement_quotes;
create policy "own quotes read" on public.requirement_quotes
 for select to authenticated using (member_id = auth.uid());
drop policy if exists "own unlocks read" on public.lead_unlocks;
create policy "own unlocks read" on public.lead_unlocks
 for select to authenticated using (member_id = auth.uid());
drop policy if exists "own credits read" on public.credit_ledger;
create policy "own credits read" on public.credit_ledger
 for select to authenticated using (member_id = auth.uid());
drop policy if exists "own lead reports read" on public.lead_reports;
create policy "own lead reports read" on public.lead_reports
 for select to authenticated using (member_id = auth.uid());
drop policy if exists "own outcomes read" on public.deal_outcomes;
create policy "own outcomes read" on public.deal_outcomes
 for select to authenticated using (responder_id = auth.uid());

-- Public board: approved old posts + poster of khole happened open
-- requirements. Matched-only requirement public to ever not.
drop policy if exists "community opp read" on public.community_opportunities;
create policy "community opp read" on public.community_opportunities
 for select to anon, authenticated
 using (status = 'approved'
 or (is_open = true and status in ('live','matched')));

-- 5) Requirement photos bucket (max 5 files, frontend check does is)
-- PRIVATE bucket: matched-only requirement did photo public from URL
-- ever not khulegi. Photo only poster, matched member, open
-- requirement dekhne ones verified member and to admin signed
-- from URL is received is (below dvn_can_view_requirement_photo).
insert into storage.buckets (id, name, public)
values ('requirement-photos','requirement-photos',false)
on conflict (id) do update set public = false;
drop policy if exists "requirement photos public read" on storage.objects;
drop policy if exists "requirement photos member upload" on storage.objects;
create policy "requirement photos member upload" on storage.objects
 for insert to authenticated
 with check (bucket_id = 'requirement-photos'
 and (storage.foldername(name))[1] = auth.uid()::text);

-- 6) Helpers (security definer; frontend to direct execute not)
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

create or replace function public.dvn_phone_verified(p_uid uuid)
returns boolean language sql security definer
set search_path = public as $$
 select exists (
 select 1 from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text) = p_uid::text
 and (bp.phone_verified = true
 or coalesce(bp.verification_level,'none') <> 'none')
) or exists (
 select 1 from auth.users u
 where u.id = p_uid and u.phone_confirmed_at is not null
);
$$;

create or replace function public.dvn_plan_of(p_uid uuid)
returns text language sql security definer
set search_path = public as $$
 select coalesce((
 select lower(coalesce(bp.plan,'free'))
 from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text) = p_uid::text
 order by bp.completeness desc nulls last limit 1
), 'free');
$$;

create or replace function public.dvn_monthly_credits(p_plan text)
returns int language sql immutable as $$
 select case lower(coalesce(p_plan,'free'))
 when 'pro' then 15
 when 'business' then 50
 when 'enterprise' then 200
 else 3 end;
$$;

create or replace function public.dvn_credit_balance(p_uid uuid)
returns int language plpgsql security definer
set search_path = public as $$
declare v_plan text:= public.dvn_plan_of(p_uid);
begin
 insert into public.credit_ledger (member_id, amount, reason, period)
 values (p_uid, public.dvn_monthly_credits(v_plan),
 'monthly_grant', to_char(now(), 'YYYY-MM'))
 on conflict (member_id, period, reason)
 where reason = 'monthly_grant' do nothing;
 return coalesce((
 select sum(amount)::int from public.credit_ledger
 where member_id = p_uid
 and (expires_at is null or expires_at > now())
), 0);
end $$;

create or replace function public.dvn_notify(
 p_uid uuid, p_title text, p_body text)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.notifications (user_id, title, message, type)
 values (p_uid, p_title, p_body, 'lead');
 exception when others then null;
 end;
end $$;

create or replace function public.dvn_audit(
 p_actor uuid, p_action text, p_req text, p_details jsonb)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.audit_log
 (actor_id, action, entity, entity_id, details)
 values (p_actor, p_action, 'requirement', p_req, p_details);
 exception when others then null;
 end;
end $$;

create or replace function public.dvn_consent(
 p_owner uuid, p_subject uuid, p_reason text)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.consents
 (owner_id, consent_type, granted, text_version,
 subject_member_id, reason)
 values (p_owner, 'contact_share', true, 'module3-v1',
 p_subject, p_reason);
 exception when others then null;
 end;
end $$;


create or replace function public.dvn_can_view_requirement_photo(
 p_name text)
returns boolean language sql security definer
set search_path = public as $$
 select auth.uid() is not null and (
 (storage.foldername(p_name))[1] = auth.uid()::text
 or public.dvn_is_admin()
 or exists (
 select 1 from public.community_opportunities r
 join public.requirement_private rp
 on rp.requirement_id = r.id::text
 where coalesce(r.photos,'[]'::jsonb)::text
 like '%' || p_name || '%'
 and (rp.poster_id = auth.uid()
 or r.is_open = true
 or exists (
 select 1 from public.lead_matches lm
 where lm.requirement_id = r.id::text
 and lm.member_id = auth.uid()))));
$$;
grant execute on function
 public.dvn_can_view_requirement_photo(text) to authenticated;
drop policy if exists "requirement photos member read"
 on storage.objects;
create policy "requirement photos member read" on storage.objects
 for select to authenticated
 using (bucket_id = 'requirement-photos'
 and public.dvn_can_view_requirement_photo(name));

-- 7) Routing engine. Active slots quotes_wanted (max 5) from more
-- ever not -- this very quality-over-quantity of hard rule is.
create or replace function public.dvn_route_requirement(
 p_req text, p_round int default 0)
returns int language plpgsql security definer
set search_path = public as $$
declare
 r record; v_slots int; v_sent int:= 0; v_priority boolean;
begin
 select * into r from public.community_opportunities
 where id::text = p_req for update;
 if not found or r.status not in ('live','matched') then
 return 0;
 end if;
 if r.expires_at is not null and r.expires_at < now() then
 update public.community_opportunities
 set status = 'expired' where id::text = p_req;
 update public.lead_matches set status = 'expired'
 where requirement_id = p_req and status in ('sent','viewed');
 return 0;
 end if;
 select least(coalesce(r.quotes_wanted,3), 5) - count(*) into v_slots
 from public.lead_matches
 where requirement_id = p_req
 and status in ('sent','viewed','quoted','unlocked','accepted');
 if v_slots <= 0 then return 0; end if;
 -- Before 2 hours only Business/Enterprise
 v_priority:= r.routed_at is not null
 and r.routed_at > now() - interval '2 hours';

 with eligible as (
 select bp.*,
 coalesce(bp.owner_id, bp.user_id::text::uuid) as member_uid,
 (case when bp.main_category = r.category then 30
 when r.sub_category is not null
 and r.sub_category = any(coalesce(bp.sub_categories,'{}'))
 then 24
 when r.category = any(coalesce(bp.sub_categories,'{}'))
 then 20 else 0 end) as s_category,
 (case when lower(coalesce(bp.city,'')) = lower(coalesce(r.city,''))
 then 20
 when coalesce(bp.service_area,'') ilike '%' || r.city || '%'
 then 16
 when lower(coalesce(bp.state,'')) = lower(coalesce(r.state,''))
 then 12
 when coalesce(bp.service_area,'') ilike '%all india%'
 then 8 else 6 end) as s_distance,
 round(coalesce(bp.trust_score,
 case coalesce(bp.verification_level,'none')
 when 'site' then 40 when 'documents' then 30
 when 'phone' then 10 else 0 end) / 100.0 * 20, 2)
 as s_trust,
 round(coalesce(bp.response_rate, 50) / 100.0 * 15, 2)
 as s_response,
 (case lower(coalesce(bp.plan,'free'))
 when 'enterprise' then 10 when 'business' then 8
 when 'pro' then 5 else 0 end) as s_plan,
 greatest(0, 5 - (
 select count(*) from public.lead_matches lm
 where lm.member_id =
 coalesce(bp.owner_id, bp.user_id::text::uuid)
 and lm.sent_at > now() - interval '7 days')) as s_fairness
 from public.business_profiles bp
 where coalesce(bp.completeness,0) >= 60
 and coalesce(bp.status,'pending') = 'approved'
 and coalesce(bp.not_taking_work,false) = false
 and (bp.phone_verified = true
 or coalesce(bp.verification_level,'none') <> 'none')
 and (bp.main_category = r.category
 or (r.sub_category is not null
 and r.sub_category = any(coalesce(bp.sub_categories,'{}')))
 or r.category = any(coalesce(bp.sub_categories,'{}')))
 and (coalesce(bp.service_area,'') ilike '%all india%'
 or coalesce(bp.service_area,'') ilike '%' || r.city || '%'
 or lower(coalesce(bp.city,'')) = lower(coalesce(r.city,''))
 or (coalesce(bp.service_area,'') = ''
 and lower(coalesce(bp.state,'')) =
 lower(coalesce(r.state,''))))
 and coalesce(bp.owner_id::text, bp.user_id::text) <>
 coalesce((select poster_id::text
 from public.requirement_private
 where requirement_id = p_req), '')
 and (not v_priority
 or lower(coalesce(bp.plan,'free'))
 in ('business','enterprise'))
 and not exists (
 select 1 from public.lead_matches lm
 where lm.requirement_id = p_req
 and lm.member_id =
 coalesce(bp.owner_id, bp.user_id::text::uuid))
), ranked as (
 select *,
 (s_category + s_distance + s_trust + s_response
 + s_plan + s_fairness) as total
 from eligible
 where member_uid is not null
 order by total desc, completeness desc nulls last
 limit v_slots
), ins as (
 insert into public.lead_matches
 (requirement_id, member_id, business_profile_id, score,
 score_breakdown, status, respond_by, reroute_round)
 select p_req, member_uid, id::text, total,
 jsonb_build_object('category', s_category,
 'distance', s_distance, 'trust', s_trust,
 'response', s_response, 'plan', s_plan,
 'fairness', s_fairness),
 'sent', now() + interval '24 hours', p_round
 from ranked
 on conflict (requirement_id, member_id) do nothing
 returning member_id
), notified as (
 select public.dvn_notify(member_id, 'New matched requirement',
 r.title || ' — ' || coalesce(r.city,'') ||
 '. Send in 24 hours quote or Not Interested.') as n
 from ins
)
 select count(*) into v_sent from notified;
 return v_sent;
end $$;

-- 8) Time-based work: 2h priority window kholna, 24h slot
-- release + max 2 re-route, 7 day expiry.
-- on Page opening frontend ise call does is.
create or replace function public.refresh_lead_routing()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_expired int:= 0; v_released int:= 0; v_routed int:= 0;
 rec record;
begin
 update public.community_opportunities
 set status = 'expired'
 where status in ('live','matched')
 and expires_at is not null and expires_at < now();
 get diagnostics v_expired = row_count;
 update public.lead_matches lm set status = 'expired'
 from public.community_opportunities r
 where lm.requirement_id = r.id::text
 and r.status = 'expired' and lm.status in ('sent','viewed');

 for rec in
 select r.id::text as req_id, r.reroute_count
 from public.community_opportunities r
 where r.status in ('live','matched')
 and exists (select 1 from public.lead_matches lm
 where lm.requirement_id = r.id::text
 and lm.status in ('sent','viewed')
 and lm.respond_by < now())
 loop
 update public.lead_matches set status = 'released'
 where requirement_id = rec.req_id
 and status in ('sent','viewed') and respond_by < now();
 get diagnostics v_released = row_count;
 if coalesce(rec.reroute_count,0) < 2 then
 update public.community_opportunities
 set reroute_count = coalesce(reroute_count,0) + 1
 where id::text = rec.req_id;
 v_routed:= v_routed + public.dvn_route_requirement(
 rec.req_id, coalesce(rec.reroute_count,0) + 1);
 end if;
 end loop;

 -- Priority window end: remaining slots Pro/Free for
 for rec in
 select r.id::text as req_id
 from public.community_opportunities r
 where r.status in ('live','matched')
 and r.routed_at is not null
 and r.routed_at <= now() - interval '2 hours'
 loop
 v_routed:= v_routed +
 public.dvn_route_requirement(rec.req_id, 0);
 end loop;
 return jsonb_build_object('expired', v_expired,
 'released', v_released, 'routed', v_routed);
end $$;

-- 9) Post Requirement + quality check
create or replace function public.post_requirement(
 p_req_type text, p_title text, p_category text,
 p_sub_category text, p_description text, p_quantity text,
 p_city text, p_state text, p_pincode text,
 p_budget_min bigint, p_budget_max bigint, p_needed_by date,
 p_photos jsonb, p_preferred_supplier_type text,
 p_quotes_wanted int, p_is_open boolean,
 p_poster_name text, p_poster_phone text, p_consent boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); v_id text; v_status text;
 v_reason text:= null; v_spam int:= 0; v_prior int;
 v_quality int:= 100; v_quotes int;
 v_text text:= lower(coalesce(p_title,'') || ' ' ||
 coalesce(p_description,''));
 w text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if coalesce(p_consent,false) <> true then
 raise exception 'CONSENT_REQUIRED';
 end if;
 if char_length(trim(coalesce(p_description,''))) < 30 then
 raise exception 'DESCRIPTION_TOO_SHORT';
 end if;
 if char_length(trim(coalesce(p_title,''))) < 10 then
 raise exception 'TITLE_TOO_SHORT';
 end if;
 if coalesce(p_poster_phone,'')!~ '^[6-9][0-9]{9}$' then
 raise exception 'PHONE_INVALID';
 end if;
 if not public.dvn_phone_verified(v_uid) then
 raise exception 'PHONE_NOT_VERIFIED';
 end if;
 v_quotes:= least(5, greatest(1, coalesce(p_quotes_wanted,3)));
 -- Duplicate 24h + max 5/day (poster according to)
 select count(*) into v_prior
 from public.requirement_private
 where poster_id = v_uid
 and created_at > now() - interval '24 hours';
 if exists (
 select 1 from public.requirement_private rp
 join public.community_opportunities r
 on r.id::text = rp.requirement_id
 where rp.poster_id = v_uid
 and rp.created_at > now() - interval '24 hours'
 and (lower(r.title) = lower(trim(p_title))
 or lower(r.description) = lower(trim(p_description)))
) then raise exception 'DUPLICATE_24H'; end if;
 if (select count(*) from public.requirement_private
 where poster_id = v_uid
 and (created_at at time zone 'Asia/Kolkata')::date =
 (now() at time zone 'Asia/Kolkata')::date) >= 5 then
 raise exception 'MAX_5_PER_DAY';
 end if;
 -- Spam score: banned words, in number/email/link description
 foreach w in array array['casino','lottery','guaranteed income',
 'crypto investment','double money','work from home earn',
 'loan approval guaranteed','free recharge'] loop
 if v_text like '%' || w || '%' then v_spam:= v_spam + 60; end if;
 end loop;
 if v_text ~ '(\+?91[\s-]?)?[6-9][0-9]{9}' then
 v_spam:= v_spam + 30;
 end if;
 if v_text like '%http%' or v_text like '%@%' then
 v_spam:= v_spam + 20;
 end if;
 select coalesce(min(poster_quality_score),100) into v_quality
 from public.business_profiles
 where coalesce(owner_id::text, user_id::text) = v_uid::text;
 select count(*) into v_prior
 from public.requirement_private where poster_id = v_uid;
 if v_spam >= 50 then
 v_status:= 'under_review';
 v_reason:= 'in Spam check flag happened — admin will review';
 elsif v_prior < 2 then
 v_status:= 'under_review';
 v_reason:= 'New poster did first 2 requirements admin from review goes are';
 elsif coalesce(v_quality,100) < 60 then
 v_status:= 'under_review';
 v_reason:= 'Poster quality score less is — admin will review';
 else
 v_status:= 'live';
 end if;

 insert into public.community_opportunities
 (title, category, city, state, description, status,
 req_type, sub_category, quantity, pincode,
 budget_min, budget_max, needed_by, photos,
 preferred_supplier_type, quotes_wanted, is_open,
 routed_at, expires_at)
 values
 (trim(p_title), p_category, trim(p_city), p_state,
 trim(p_description), v_status,
 p_req_type, nullif(p_sub_category,''), p_quantity, p_pincode,
 p_budget_min, p_budget_max, p_needed_by,
 coalesce(p_photos,'[]'::jsonb),
 nullif(p_preferred_supplier_type,''), v_quotes,
 coalesce(p_is_open,false),
 case when v_status = 'live' then now() end,
 now() + interval '7 days')
 returning id::text into v_id;

 insert into public.requirement_private
 (requirement_id, poster_id, poster_name, poster_phone,
 spam_score, review_reason)
 values (v_id, v_uid, p_poster_name, p_poster_phone,
 v_spam, v_reason);
 perform public.dvn_consent(v_uid, null,
 'Requirement ' || v_id || ' matching to members share');
 perform public.dvn_audit(v_uid, 'requirement_posted', v_id,
 jsonb_build_object('status', v_status, 'spam', v_spam,
 'quotes_wanted', v_quotes));
 if v_status = 'live' then
 perform public.dvn_route_requirement(v_id, 0);
 end if;
 return jsonb_build_object('id', v_id, 'status', v_status,
 'review_reason', v_reason, 'quotes_wanted', v_quotes,
 'matched', (select count(*) from public.lead_matches
 where requirement_id = v_id
 and status in ('sent','viewed','quoted',
 'unlocked','accepted')));
end $$;

-- 10) Member views (phone on only unlock/accept)
create or replace function public.get_my_credit_balance()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_plan text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 v_plan:= public.dvn_plan_of(v_uid);
 return jsonb_build_object(
 'balance', public.dvn_credit_balance(v_uid),
 'plan', v_plan,
 'monthly_credits', public.dvn_monthly_credits(v_plan));
end $$;

create or replace function public.dvn_requirement_json(
 p_req text, p_viewer uuid)
returns jsonb language sql security definer
set search_path = public as $$
 select jsonb_build_object(
 'id', r.id::text, 'title', r.title, 'req_type', r.req_type,
 'category', r.category, 'sub_category', r.sub_category,
 'description', r.description, 'quantity', r.quantity,
 'city', r.city, 'state', r.state,
 'budget_min', r.budget_min, 'budget_max', r.budget_max,
 'needed_by', r.needed_by, 'photos', coalesce(r.photos,'[]'::jsonb),
 'preferred_supplier_type', r.preferred_supplier_type,
 'quotes_wanted', r.quotes_wanted, 'is_open', r.is_open,
 'status', r.status, 'created_at', r.created_at,
 'expires_at', r.expires_at, 'accepted_at', r.accepted_at,
 'outcome_due_at', r.outcome_due_at,
 'poster_name', rp.poster_name,
 'poster_phone', case when exists (
 select 1 from public.lead_unlocks u
 where u.requirement_id = r.id::text
 and u.member_id = p_viewer)
 or exists (
 select 1 from public.requirement_quotes q
 where q.requirement_id = r.id::text
 and q.member_id = p_viewer and q.status = 'accepted')
 then rp.poster_phone else null end,
 'unlocked', exists (
 select 1 from public.lead_unlocks u
 where u.requirement_id = r.id::text
 and u.member_id = p_viewer),
 'my_quote', (select to_jsonb(q) from public.requirement_quotes q
 where q.requirement_id = r.id::text
 and q.member_id = p_viewer),
 'my_outcome', (select to_jsonb(o) from public.deal_outcomes o
 where o.requirement_id = r.id::text
 and o.responder_id = p_viewer))
 from public.community_opportunities r
 left join public.requirement_private rp
 on rp.requirement_id = r.id::text
 where r.id::text = p_req;
$$;

create or replace function public.get_my_lead_matches()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid();
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 perform public.refresh_lead_routing();
 return coalesce((
 select jsonb_agg(x order by x ->> 'sent_at' desc)
 from (
 select public.dvn_requirement_json(lm.requirement_id, v_uid)
 || jsonb_build_object(
 'match_id', lm.id, 'match_status', lm.status,
 'score', lm.score,
 'score_breakdown', lm.score_breakdown,
 'sent_at', lm.sent_at,
 'respond_by', lm.respond_by) as x
 from public.lead_matches lm
 where lm.member_id = v_uid
 and lm.status in ('sent','viewed','quoted',
 'unlocked','accepted')
) s), '[]'::jsonb);
end $$;

create or replace function public.get_my_requirements()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid();
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 perform public.refresh_lead_routing();
 return coalesce((
 select jsonb_agg(x order by x ->> 'created_at' desc)
 from (
 select public.dvn_requirement_json(r.id::text, v_uid)
 || jsonb_build_object(
 'review_reason', rp.review_reason,
 'matched_count', (select count(*)
 from public.lead_matches lm
 where lm.requirement_id = r.id::text
 and lm.status in ('sent','viewed','quoted',
 'unlocked','accepted')),
 'quotes', coalesce((
 select jsonb_agg(jsonb_build_object(
 'id', q.id, 'price', q.price,
 'timeline', q.timeline, 'message', q.message,
 'status', q.status, 'created_at', q.created_at,
 'member_id', q.member_id,
 'business_name', bp.business_name,
 'full_name', bp.full_name, 'city', bp.city,
 'plan', bp.plan,
 'verification_level', bp.verification_level,
 'phone', case when q.status = 'accepted'
 then bp.phone else null end)
 order by q.created_at desc)
 from public.requirement_quotes q
 left join public.business_profiles bp
 on bp.id::text = q.business_profile_id
 where q.requirement_id = r.id::text), '[]'::jsonb))
 as x
 from public.community_opportunities r
 join public.requirement_private rp
 on rp.requirement_id = r.id::text
 where rp.poster_id = v_uid
) s), '[]'::jsonb);
end $$;

create or replace function public.get_open_opportunities()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid();
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if not public.dvn_phone_verified(v_uid) then
 return '[]'::jsonb;
 end if;
 perform public.refresh_lead_routing();
 return coalesce((
 select jsonb_agg(x order by x ->> 'created_at' desc)
 from (
 select public.dvn_requirement_json(r.id::text, v_uid)
 || jsonb_build_object('open', true) as x
 from public.community_opportunities r
 join public.requirement_private rp
 on rp.requirement_id = r.id::text
 where r.is_open = true
 and r.status in ('live','matched')
 and rp.poster_id <> v_uid
 and exists (
 select 1 from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text)
 = v_uid::text
 and (bp.main_category = r.category
 or r.category = any(coalesce(bp.sub_categories,'{}'))
 or (r.sub_category is not null
 and r.sub_category =
 any(coalesce(bp.sub_categories,'{}')))))
) s), '[]'::jsonb);
end $$;

-- 11) Respond: quote / not interested / unlock / accept
create or replace function public.dvn_can_respond(
 p_req text, p_uid uuid)
returns boolean language sql security definer
set search_path = public as $$
 select exists (
 select 1 from public.lead_matches lm
 where lm.requirement_id = p_req and lm.member_id = p_uid
 and lm.status in ('sent','viewed','quoted','unlocked'))
 or exists (
 select 1 from public.community_opportunities r
 join public.requirement_private rp
 on rp.requirement_id = r.id::text
 where r.id::text = p_req and r.is_open = true
 and r.status in ('live','matched')
 and rp.poster_id <> p_uid
 and public.dvn_phone_verified(p_uid)
 and exists (
 select 1 from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text)
 = p_uid::text
 and (bp.main_category = r.category
 or r.category = any(coalesce(bp.sub_categories,'{}'))
 or (r.sub_category is not null
 and r.sub_category =
 any(coalesce(bp.sub_categories,'{}'))))));
$$;

create or replace function public.send_quote(
 p_req text, p_price bigint, p_timeline text, p_message text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_qid uuid; v_poster uuid;
 v_profile text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if not public.dvn_can_respond(p_req, v_uid) then
 raise exception 'NOT_MATCHED';
 end if;
 select id::text into v_profile from public.business_profiles
 where coalesce(owner_id::text, user_id::text) = v_uid::text
 order by completeness desc nulls last limit 1;
 insert into public.requirement_quotes
 (requirement_id, member_id, business_profile_id,
 price, timeline, message, status)
 values (p_req, v_uid, v_profile, p_price, p_timeline,
 p_message, 'sent')
 on conflict (requirement_id, member_id) do update
 set price = excluded.price, timeline = excluded.timeline,
 message = excluded.message, status = 'sent'
 returning id into v_qid;
 update public.lead_matches
 set status = 'quoted', responded_at = now()
 where requirement_id = p_req and member_id = v_uid
 and status in ('sent','viewed','unlocked');
 select poster_id into v_poster from public.requirement_private
 where requirement_id = p_req;
 perform public.dvn_notify(v_poster, 'New quote came',
 'on Your requirement one quote came is. View in My requirements.');
 perform public.dvn_audit(v_uid, 'quote_sent', p_req,
 jsonb_build_object('quote_id', v_qid, 'price', p_price));
 return jsonb_build_object('quote_id', v_qid, 'status', 'sent');
end $$;

create or replace function public.not_interested(
 p_req text, p_reason text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid();
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 update public.lead_matches
 set status = 'not_interested', responded_at = now(),
 not_interested_reason = p_reason
 where requirement_id = p_req and member_id = v_uid
 and status in ('sent','viewed');
 if not found then raise exception 'NOT_MATCHED'; end if;
 -- Slot immediately agle best to member
 perform public.dvn_route_requirement(p_req, 0);
 return jsonb_build_object('status', 'not_interested');
end $$;

create or replace function public.unlock_contact(p_req text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_phone text; v_name text;
 v_balance int;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select poster_phone, poster_name into v_phone, v_name
 from public.requirement_private where requirement_id = p_req;
 if v_phone is null then raise exception 'REQUIREMENT_NOT_FOUND'; end if;
 if exists (select 1 from public.lead_unlocks
 where requirement_id = p_req and member_id = v_uid)
 or exists (select 1 from public.requirement_quotes
 where requirement_id = p_req and member_id = v_uid
 and status = 'accepted') then
 return jsonb_build_object('phone', v_phone, 'name', v_name,
 'charged', 0,
 'balance', public.dvn_credit_balance(v_uid));
 end if;
 if not public.dvn_can_respond(p_req, v_uid) then
 raise exception 'NOT_MATCHED';
 end if;
 v_balance:= public.dvn_credit_balance(v_uid);
 if v_balance < 1 then raise exception 'NO_CREDITS'; end if;
 insert into public.credit_ledger
 (member_id, amount, reason, requirement_id)
 values (v_uid, -1, 'unlock', p_req);
 insert into public.lead_unlocks (requirement_id, member_id)
 values (p_req, v_uid)
 on conflict (requirement_id, member_id) do nothing;
 update public.lead_matches
 set status = 'unlocked', responded_at = now()
 where requirement_id = p_req and member_id = v_uid
 and status in ('sent','viewed','quoted');
 perform public.dvn_consent(
 (select poster_id from public.requirement_private
 where requirement_id = p_req), v_uid,
 'Lead from unlock number share, requirement ' || p_req);
 perform public.dvn_audit(v_uid, 'contact_unlocked', p_req,
 jsonb_build_object('credits', 1));
 return jsonb_build_object('phone', v_phone, 'name', v_name,
 'charged', 1, 'balance', v_balance - 1);
end $$;

create or replace function public.accept_quote(p_quote uuid)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); q record; v_phone text;
 v_name text; v_biz text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into q from public.requirement_quotes where id = p_quote;
 if not found then raise exception 'QUOTE_NOT_FOUND'; end if;
 if not exists (select 1 from public.requirement_private
 where requirement_id = q.requirement_id
 and poster_id = v_uid) then
 raise exception 'NOT_POSTER';
 end if;
 update public.requirement_quotes set status = 'accepted'
 where id = p_quote;
 update public.lead_matches set status = 'accepted',
 responded_at = now()
 where requirement_id = q.requirement_id
 and member_id = q.member_id;
 update public.community_opportunities
 set status = 'matched', accepted_quote_id = p_quote,
 accepted_at = now(),
 outcome_due_at = now() + interval '7 days'
 where id::text = q.requirement_id;
 select coalesce(bp.phone,
 (select u.phone from auth.users u where u.id = q.member_id)),
 bp.full_name, bp.business_name
 into v_phone, v_name, v_biz
 from public.business_profiles bp
 where bp.id::text = q.business_profile_id;
 perform public.dvn_consent(v_uid, q.member_id,
 'on Quote accept both number free share');
 perform public.dvn_notify(q.member_id, 'Quote accept is done',
 'Poster ne your quote accept did. Number in My leads receive went is.');
 perform public.dvn_audit(v_uid, 'quote_accepted',
 q.requirement_id, jsonb_build_object('quote_id', p_quote));
 return jsonb_build_object('phone', v_phone, 'name', v_name,
 'business_name', v_biz, 'charged', 0);
end $$;

create or replace function public.close_requirement(
 p_req text, p_result text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_status text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if not exists (select 1 from public.requirement_private
 where requirement_id = p_req
 and poster_id = v_uid) then
 raise exception 'NOT_POSTER';
 end if;
 v_status:= case when p_result = 'deal_done'
 then 'closed_deal_done' else 'closed_not_done' end;
 update public.community_opportunities
 set status = v_status, closed_at = now(),
 outcome_due_at = coalesce(outcome_due_at,
 now() + interval '7 days')
 where id::text = p_req;
 return jsonb_build_object('status', v_status);
end $$;

-- 12) Fake lead report (72h) + deal outcome (7 day after)
create or replace function public.report_fake_lead(
 p_req text, p_reason text, p_details text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid();
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if not exists (select 1 from public.lead_unlocks
 where requirement_id = p_req
 and member_id = v_uid
 and unlocked_at > now() - interval '72 hours') then
 raise exception 'REPORT_WINDOW_CLOSED';
 end if;
 insert into public.lead_reports
 (requirement_id, member_id, reason, details)
 values (p_req, v_uid, p_reason, p_details)
 on conflict (requirement_id, member_id) do update
 set reason = excluded.reason, details = excluded.details,
 status = 'pending';
 perform public.dvn_audit(v_uid, 'fake_lead_reported', p_req,
 jsonb_build_object('reason', p_reason));
 return jsonb_build_object('status', 'pending');
end $$;

create or replace function public.submit_deal_outcome(
 p_req text, p_did_deal boolean, p_counterparty uuid,
 p_value_range text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_role text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if exists (select 1 from public.requirement_private
 where requirement_id = p_req and poster_id = v_uid) then
 v_role:= 'poster';
 elsif exists (select 1 from public.requirement_quotes
 where requirement_id = p_req
 and member_id = v_uid
 and status = 'accepted') then
 v_role:= 'member';
 else
 raise exception 'NOT_PARTY';
 end if;
 insert into public.deal_outcomes
 (requirement_id, responder_id, role, counterparty_id,
 did_deal, deal_value_range)
 values (p_req, v_uid, v_role, p_counterparty,
 p_did_deal, p_value_range)
 on conflict (requirement_id, responder_id) do update
 set did_deal = excluded.did_deal,
 counterparty_id = excluded.counterparty_id,
 deal_value_range = excluded.deal_value_range;
 if v_role = 'poster' and p_did_deal then
 update public.community_opportunities
 set status = 'closed_deal_done', closed_at = now()
 where id::text = p_req;
 end if;
 return jsonb_build_object('saved', true,
 'review_unlocked', p_did_deal);
end $$;

-- 13) Admin: review queue, fake-lead refund, lead monitor
create or replace function public.admin_review_requirement(
 p_req text, p_action text, p_reason text)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY';
 end if;
 if p_action = 'approve' then
 update public.community_opportunities
 set status = 'live', routed_at = now(),
 expires_at = now() + interval '7 days'
 where id::text = p_req;
 update public.requirement_private
 set review_reason = null where requirement_id = p_req;
 perform public.dvn_route_requirement(p_req, 0);
 else
 update public.community_opportunities
 set status = 'rejected' where id::text = p_req;
 update public.requirement_private
 set review_reason = p_reason where requirement_id = p_req;
 end if;
 perform public.dvn_audit(auth.uid(),
 'requirement_' || p_action, p_req,
 jsonb_build_object('reason', p_reason));
 return jsonb_build_object('ok', true, 'action', p_action);
end $$;

create or replace function public.admin_list_lead_reports()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY';
 end if;
 return coalesce((
 select jsonb_agg(jsonb_build_object(
 'id', lr.id, 'requirement_id', lr.requirement_id,
 'reason', lr.reason, 'details', lr.details,
 'status', lr.status, 'credit_refunded', lr.credit_refunded,
 'created_at', lr.created_at, 'title', r.title,
 'city', r.city, 'poster_name', rp.poster_name,
 'poster_phone', rp.poster_phone,
 'reporter_name', bp.full_name,
 'reporter_business', bp.business_name)
 order by lr.created_at desc)
 from public.lead_reports lr
 left join public.community_opportunities r
 on r.id::text = lr.requirement_id
 left join public.requirement_private rp
 on rp.requirement_id = lr.requirement_id
 left join public.business_profiles bp
 on coalesce(bp.owner_id::text, bp.user_id::text)
 = lr.member_id::text), '[]'::jsonb);
end $$;

create or replace function public.admin_resolve_lead_report(
 p_report uuid, p_valid boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare lr record; v_refund int:= 0;
begin
 if not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY';
 end if;
 select * into lr from public.lead_reports where id = p_report;
 if not found then raise exception 'REPORT_NOT_FOUND'; end if;
 if p_valid and not lr.credit_refunded then
 insert into public.credit_ledger
 (member_id, amount, reason, requirement_id)
 values (lr.member_id, 1, 'fake_lead_refund',
 lr.requirement_id);
 v_refund:= 1;
 update public.business_profiles
 set poster_quality_score =
 greatest(0, coalesce(poster_quality_score,100) - 15)
 where coalesce(owner_id::text, user_id::text) = (
 select poster_id::text from public.requirement_private
 where requirement_id = lr.requirement_id);
 perform public.dvn_notify(lr.member_id,
 'Credit refund is done',
 'Fake lead report correct nikli — 1 lead credit back receive went.');
 end if;
 update public.lead_reports
 set status = case when p_valid then 'valid' else 'invalid' end,
 credit_refunded = credit_refunded or (v_refund = 1),
 reviewed_at = now(), reviewed_by = auth.uid()
 where id = p_report;
 return jsonb_build_object('ok', true, 'refunded', v_refund);
end $$;

create or replace function public.admin_lead_monitor()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY';
 end if;
 perform public.refresh_lead_routing();
 return coalesce((
 select jsonb_agg(jsonb_build_object(
 'id', r.id::text, 'title', r.title, 'status', r.status,
 'category', r.category, 'city', r.city,
 'quotes_wanted', r.quotes_wanted, 'is_open', r.is_open,
 'created_at', r.created_at, 'expires_at', r.expires_at,
 'reroute_count', r.reroute_count,
 'poster_name', rp.poster_name,
 'poster_phone', rp.poster_phone,
 'spam_score', rp.spam_score,
 'review_reason', rp.review_reason,
 'matched', (select count(*) from public.lead_matches lm
 where lm.requirement_id = r.id::text
 and lm.status in ('sent','viewed','quoted',
 'unlocked','accepted')),
 'quotes', (select count(*) from public.requirement_quotes q
 where q.requirement_id = r.id::text),
 'unlocks', (select count(*) from public.lead_unlocks u
 where u.requirement_id = r.id::text))
 order by r.created_at desc)
 from (select * from public.community_opportunities
 order by created_at desc limit 100) r
 left join public.requirement_private rp
 on rp.requirement_id = r.id::text), '[]'::jsonb);
end $$;

create or replace function public.lead_module3_status()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 return jsonb_build_object('ok', true,
 'requirements', (select count(*)
 from public.community_opportunities
 where req_type is not null),
 'under_review', (select count(*)
 from public.community_opportunities
 where status = 'under_review'),
 'live', (select count(*) from public.community_opportunities
 where status in ('live','matched')),
 'matches', (select count(*) from public.lead_matches),
 'pending_reports', (select count(*)
 from public.lead_reports where status = 'pending'));
end $$;

-- 14) Execute grants: member RPCs only login to member,
-- internal helpers any to direct not.
revoke execute on function public.dvn_is_admin(),
 public.dvn_phone_verified(uuid), public.dvn_plan_of(uuid),
 public.dvn_credit_balance(uuid),
 public.dvn_notify(uuid,text,text),
 public.dvn_audit(uuid,text,text,jsonb),
 public.dvn_consent(uuid,uuid,text),
 public.dvn_route_requirement(text,int),
 public.dvn_requirement_json(text,uuid),
 public.dvn_can_respond(text,uuid)
 from public, anon, authenticated;
grant execute on function public.refresh_lead_routing(),
 public.post_requirement(text,text,text,text,text,text,text,text,
 text,bigint,bigint,date,jsonb,text,int,boolean,text,text,boolean),
 public.get_my_credit_balance(), public.get_my_lead_matches(),
 public.get_my_requirements(), public.get_open_opportunities(),
 public.send_quote(text,bigint,text,text),
 public.not_interested(text,text), public.unlock_contact(text),
 public.accept_quote(uuid), public.close_requirement(text,text),
 public.report_fake_lead(text,text,text),
 public.submit_deal_outcome(text,boolean,uuid,text),
 public.admin_review_requirement(text,text,text),
 public.admin_list_lead_reports(),
 public.admin_resolve_lead_report(uuid,boolean),
 public.admin_lead_monitor(), public.lead_module3_status()
 to authenticated;

notify pgrst, 'reload schema';
select 'Module 3 ready -- lead routing, credits, quotes, reports' as result;

-- Optional: pg_cron on are then time-based work your own you will run
-- (without iske also on page opening refresh_lead_routing runs is):
-- select cron.schedule('dvn-lead-routing', '*/15 * * * *',
-- $$select public.refresh_lead_routing()$$);
