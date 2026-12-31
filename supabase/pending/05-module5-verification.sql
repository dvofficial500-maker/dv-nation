-- DV Nation Community · Module 5
-- Trust, Verification and Reviews (Run once)
-- Project: DV NATION COMMUNITY (mwhkizwooqhrnrnqtjfn). New project not.
-- Module 2/3/4 SQL before ran hon then most good; this SQL additive is,
-- missing columns yourself connect gives is, some delete not does.
--
-- REUSE (from before are): business_profiles (verification_level,
-- phone_verified, trust_score, avg_rating, review_count, response_rate,
-- status), enquiries, requirement_quotes, deal_outcomes,
-- requirement_private, chat_reports, notifications, audit_log, consents.
-- Missing the, only this bante are: verification_applications,
-- verification_documents, member_reviews, member_reports,
-- member_sanctions, banned_phones + private storage bucket
-- verification-docs.
--
-- Rules which database yourself enforce does is (on frontend trust not):
-- * L1 Phone Verified = OTP (auth phone confirmed). L2 Documents
-- Verified = any 2 different documents, manual verifier approve kare
-- tabhi badge. L3 Site Verified = visit/video + geotagged photo +
-- checklist, verifier approve kare tabhi badge. L3 for L2 essential.
-- * Document/site photo is in PRIVATE bucket. Public display ever
-- not -- only admin verifier short-time signed from URL sees is.
-- * Every badge in 12 months expire. Expire badge directory/profile
-- on not is shown and trust points also hat go are.
-- * Review only accepted enquiry or confirmed deal (deal_outcomes
-- did_deal) after. One deal = one review. Yourself to review not.
-- Stars + Quality/Timeliness/Communication/Value (all 1-5).
-- * Report team check does is. in 12 months 3 valid reports =
-- temporary suspension (30 day) your own you. Admin warn / suspend /
-- can ban. Banned phone of in hash blocklist stays is --
-- that very from number again join/verify not will be.
-- * Trust score (100): verification 40 (L1 10, L2 30, L3 40) +
-- reviews 30 + profile completeness 15 + response rate 10 +
-- confirmed deals 5 - valid reports (every one -10, max -30)
-- - warnings (every one -5, max -15).

-- 1) on Existing tables missing columns (additive)
alter table public.business_profiles
 add column if not exists owner_id uuid,
 add column if not exists user_id uuid,
 add column if not exists phone text,
 add column if not exists verification_level text not null default 'none',
 add column if not exists phone_verified boolean not null default false,
 add column if not exists trust_score int,
 add column if not exists avg_rating numeric(2,1),
 add column if not exists review_count int not null default 0,
 add column if not exists response_rate int,
 add column if not exists completeness int not null default 0,
 add column if not exists plan text not null default 'free',
 add column if not exists status text not null default 'pending',
 add column if not exists is_public boolean not null default false,
 add column if not exists badge_expires_at timestamptz,
 add column if not exists verification_updated_at timestamptz,
 add column if not exists suspended_until timestamptz,
 add column if not exists warning_count int not null default 0,
 add column if not exists valid_report_count int not null default 0,
 add column if not exists deal_count int not null default 0;

alter table public.enquiries
 add column if not exists sender_id uuid,
 add column if not exists receiver_id uuid,
 add column if not exists receiver_profile_id text;

-- Old verified to members 12 months of badge time do
-- (real verification date in old data not is).
update public.business_profiles
 set badge_expires_at = now() + interval '12 months',
 verification_updated_at = coalesce(verification_updated_at, now())
 where coalesce(verification_level, 'none') <> 'none'
 and badge_expires_at is null;

-- 2) Verification tables (document image here not, only private path)
create table if not exists public.verification_applications (
 id uuid primary key default gen_random_uuid(),
 member_id uuid not null,
 profile_id text,
 level text not null check (level in ('documents','site')),
 status text not null default 'pending'
 check (status in ('pending', 'approved', 'rejected')),
 site_mode text check (site_mode in ('visit', 'video')),
 site_address text,
 preferred_at timestamptz,
 checklist jsonb not null default '[]'::jsonb,
 geo_lat double precision,
 geo_lng double precision,
 verifier_id uuid,
 verifier_note text,
 created_at timestamptz not null default now(),
 decided_at timestamptz
);
create index if not exists verification_apps_member_idx
 on public.verification_applications (member_id, created_at desc);
create index if not exists verification_apps_status_idx
 on public.verification_applications (status, created_at);
create unique index if not exists verification_apps_pending_uidx
 on public.verification_applications (member_id, level)
 where status = 'pending';

create table if not exists public.verification_documents (
 id uuid primary key default gen_random_uuid(),
 application_id uuid not null
 references public.verification_applications(id) on delete cascade,
 member_id uuid not null,
 doc_type text not null,
 storage_path text not null,
 file_name text,
 status text not null default'submitted'
 check (status in ('submitted', 'verified', 'rejected')),
 created_at timestamptz not null default now()
);
create index if not exists verification_docs_app_idx
 on public.verification_documents (application_id);

-- 3) Reviews (only accepted enquiry / confirmed deal after)
create table if not exists public.member_reviews (
 id uuid primary key default gen_random_uuid(),
 reviewer_id uuid not null,
 target_profile_id text not null,
 target_member_id uuid,
 source_type text not null check (source_type in ('enquiry', 'deal')),
 source_id text not null,
 stars int not null check (stars between 1 and 5),
 quality int not null check (quality between 1 and 5),
 timeliness int not null check (timeliness between 1 and 5),
 communication int not null check (communication between 1 and 5),
 value_rating int not null check (value_rating between 1 and 5),
 review_text text check (char_length(coalesce(review_text, '')) <= 1000),
 status text not null default 'published'
 check (status in ('published', 'hidden')),
 created_at timestamptz not null default now(),
 unique (reviewer_id, source_type, source_id)
);
create index if not exists member_reviews_target_idx
 on public.member_reviews (target_profile_id, created_at desc);

-- 4) Reports + sanctions + banned phones
create table if not exists public.member_reports (
 id uuid primary key default gen_random_uuid(),
 reporter_id uuid not null,
 target_profile_id text,
 target_member_id uuid,
 reason text not null check (reason in (
 'advance_fraud', 'fake_documents', 'wrong_info','spam',
 'bad_behaviour', 'payment_stuck', 'other')),
 details text check (char_length(coalesce(details, '')) <= 1000),
 status text not null default 'pending'
 check (status in ('pending', 'valid', 'invalid')),
 reviewed_by uuid,
 review_note text,
 created_at timestamptz not null default now(),
 reviewed_at timestamptz
);
create index if not exists member_reports_target_idx
 on public.member_reports (target_member_id, status, created_at desc);
create unique index if not exists member_reports_pending_uidx
 on public.member_reports (reporter_id, target_member_id)
 where status = 'pending';

create table if not exists public.member_sanctions (
 id uuid primary key default gen_random_uuid(),
 member_id uuid not null,
 profile_id text,
 action text not null
 check (action in ('warn','suspend', 'ban', 'unsuspend', 'unban')),
 reason text,
 prev_status text,
 starts_at timestamptz not null default now(),
 ends_at timestamptz,
 created_by uuid,
 created_at timestamptz not null default now()
);
create index if not exists member_sanctions_member_idx
 on public.member_sanctions (member_id, created_at desc);

create table if not exists public.banned_phones (
 phone_hash text primary key,
 member_id uuid,
 reason text,
 created_by uuid,
 created_at timestamptz not null default now()
);

alter table public.verification_applications enable row level security;
alter table public.verification_documents enable row level security;
alter table public.member_reviews enable row level security;
alter table public.member_reports enable row level security;
alter table public.member_sanctions enable row level security;
alter table public.banned_phones enable row level security;
-- Any direct table policy not: all some the following from RPCs happens is,
-- so that document path, report and ban ever bypass not are.
revoke all on public.verification_applications,
 public.verification_documents, public.member_reviews,
 public.member_reports, public.member_sanctions,
 public.banned_phones from public, anon, authenticated;

-- 5) Private bucket: documents only to verifier, public to ever not
insert into storage.buckets (id, name, public)
values ('verification-docs', 'verification-docs', false)
on conflict (id) do update set public = false;

-- 6) Helpers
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

create or replace function public.dvn_notify5(
 p_uid uuid, p_title text, p_body text)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.notifications (user_id, title, message, type)
 values (p_uid, p_title, p_body, 'trust');
 exception when others then null;
 end;
end $$;

create or replace function public.dvn_audit5(
 p_actor uuid, p_action text, p_entity text,
 p_entity_id text, p_details jsonb)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.audit_log
 (actor_id, action, entity, entity_id, details)
 values (p_actor, p_action, p_entity, p_entity_id, p_details);
 exception when others then null;
 end;
end $$;

create or replace function public.dvn_phone_hash(p_phone text)
returns text language sql immutable as $$
 select case
 when length(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g')) >= 10
 then encode(sha256(convert_to(
 right(regexp_replace(p_phone, '\D', '', 'g'), 10), 'UTF8')), 'hex')
 else null end;
$$;

create or replace function public.dvn_my_profile(p_uid uuid)
returns public.business_profiles language sql security definer
set search_path = public as $$
 select bp.* from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text) = p_uid::text
 order by bp.completeness desc nulls last, bp.created_at
 limit 1;
$$;

-- Badge expiry with real level (expire = badge not)
create or replace function public.dvn_effective_level(
 p_level text, p_expires timestamptz)
returns text language sql immutable as $$
 select case
 when coalesce(p_level, 'none') = 'none' then 'none'
 when p_expires is not null and p_expires <= now() then 'none'
 else p_level end;
$$;

create or replace function public.dvn_is_banned(p_uid uuid)
returns boolean language sql security definer
set search_path = public as $$
 select exists (
 select 1 from public.member_sanctions s
 where s.member_id = p_uid and s.action = 'ban'
 and not exists (
 select 1 from public.member_sanctions u
 where u.member_id = p_uid and u.action = 'unban'
 and u.created_at > s.created_at)
) or exists (
 select 1 from auth.users au
 join public.banned_phones b
 on b.phone_hash = public.dvn_phone_hash(au.phone)
 where au.id = p_uid
);
$$;

-- Temporary suspension of time complete are then profile back open
-- (on ban this ever not opens).
create or replace function public.dvn_lift_expired_suspension(p_uid uuid)
returns void language plpgsql security definer
set search_path = public as $$
declare v_prev text;
begin
 if public.dvn_is_banned(p_uid) then return; end if;
 if exists (
 select 1 from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text) = p_uid::text
 and bp.status ='suspended'
 and bp.suspended_until is not null
 and bp.suspended_until <= now()
) then
 select s.prev_status into v_prev
 from public.member_sanctions s
 where s.member_id = p_uid and s.action ='suspend'
 order by s.created_at desc limit 1;
 update public.business_profiles
 set status = case when v_prev = 'approved'
 then 'approved' else 'pending' end,
 suspended_until = null
 where coalesce(owner_id::text, user_id::text) = p_uid::text
 and status ='suspended';
 insert into public.member_sanctions (member_id, action, reason)
 values (p_uid, 'unsuspend', 'Temporary suspension of time complete');
 perform public.dvn_notify5(p_uid, 'Suspension end is done',
 'Your profile back is live. Rules of keep in mind — '
 || 'again on valid reports lambi suspension lagegi.');
 end if;
end $$;

-- Module 3 tables not made hon then review eligibility for
-- in that very shape make (Module 3 in SQL after also will run).
create table if not exists public.deal_outcomes (
 id uuid primary key default gen_random_uuid(),
 requirement_id text not null,
 responder_id uuid not null,
 role text not null check (role in ('poster', 'member')),
 counterparty_id uuid,
 did_deal boolean not null,
 deal_value_range text,
 created_at timestamptz not null default now(),
 unique (requirement_id, responder_id)
);
alter table public.deal_outcomes enable row level security;
revoke all on public.deal_outcomes from public, anon, authenticated;

-- 7) Trust score: one only formula, in database calculate happens is
create or replace function public.dvn_trust_breakdown(p_profile_id text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_bp public.business_profiles;
 v_level text; v_verify int; v_reviews numeric; v_complete numeric;
 v_response numeric; v_deals int; v_valid int; v_warn int;
 v_avg numeric; v_count int; v_total int;
begin
 select * into v_bp from public.business_profiles
 where id::text = p_profile_id limit 1;
 if v_bp.id is null then return null; end if;
 v_level:= public.dvn_effective_level(
 v_bp.verification_level, v_bp.badge_expires_at);
 v_verify:= case v_level
 when'site' then 40 when 'documents' then 30
 when 'phone' then 10 else 0 end;
 select round(avg(stars)::numeric, 1), count(*)
 into v_avg, v_count
 from public.member_reviews
 where target_profile_id = p_profile_id and status = 'published';
 -- Reviews 30: average stars according to, on 3 reviews complete weight
 v_reviews:= case when coalesce(v_count, 0) = 0 then 0
 else round(30 * (v_avg / 5.0) * least(1, v_count / 3.0), 1) end;
 v_complete:= round(15 * least(100, coalesce(v_bp.completeness, 0))
 / 100.0, 1);
 v_response:= round(10 * least(100, coalesce(v_bp.response_rate, 0))
 / 100.0, 1);
 select count(*) into v_deals from public.deal_outcomes d
 where d.did_deal = true
 and (d.responder_id = coalesce(v_bp.owner_id, v_bp.user_id)
 or d.counterparty_id = coalesce(v_bp.owner_id, v_bp.user_id));
 select count(*) into v_valid from public.member_reports r
 where r.target_member_id = coalesce(v_bp.owner_id, v_bp.user_id)
 and r.status = 'valid'
 and r.created_at > now() - interval '12 months';
 select count(*) into v_warn from public.member_sanctions s
 where s.member_id = coalesce(v_bp.owner_id, v_bp.user_id)
 and s.action = 'warn'
 and s.created_at > now() - interval '12 months';
 v_total:= greatest(0, least(100, round(
 v_verify + v_reviews + v_complete + v_response
 + least(5, v_deals)
 - least(30, v_valid * 10)
 - least(15, v_warn * 5))::int));
 return jsonb_build_object(
 'profile_id', v_bp.id,
 'verification_level', v_level,
 'badge_expires_at', v_bp.badge_expires_at,
 'badge_expired', coalesce(v_bp.verification_level, 'none') <> 'none'
 and v_level = 'none',
 'verification_points', v_verify,
 'review_points', v_reviews,
 'avg_rating', v_avg,
 'review_count', coalesce(v_count, 0),
 'completeness_points', v_complete,
 'response_points', v_response,
 'deal_points', least(5, v_deals),
 'deal_count', v_deals,
 'valid_reports_12m', v_valid,
 'report_penalty', least(30, v_valid * 10),
 'warnings_12m', v_warn,
 'warning_penalty', least(15, v_warn * 5),
 'trust_score', v_total);
end $$;

create or replace function public.dvn_recompute_trust(p_profile_id text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v jsonb;
begin
 v:= public.dvn_trust_breakdown(p_profile_id);
 if v is null then return null; end if;
 update public.business_profiles
 set trust_score = (v ->> 'trust_score')::int,
 avg_rating = (v ->> 'avg_rating')::numeric,
 review_count = (v ->> 'review_count')::int,
 deal_count = (v ->> 'deal_count')::int,
 valid_report_count = (v ->> 'valid_reports_12m')::int,
 warning_count = (v ->> 'warnings_12m')::int
 where id::text = p_profile_id;
 return v;
end $$;

-- 8) L1 sync: OTP login (auth phone confirmed) = Phone Verified badge
create or replace function public.sync_phone_verification()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 v_phone text; v_confirmed timestamptz;
 v_bp public.business_profiles;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if public.dvn_is_banned(v_uid) then raise exception 'BANNED'; end if;
 select phone, phone_confirmed_at into v_phone, v_confirmed
 from auth.users where id = v_uid;
 v_bp:= public.dvn_my_profile(v_uid);
 if v_confirmed is null then
 return jsonb_build_object('phone_verified', false,
 'reason', 'from OTP phone verify');
 end if;
 if v_bp.id is not null then
 update public.business_profiles
 set phone_verified = true,
 phone = coalesce(phone, v_phone),
 verification_level = case
 when public.dvn_effective_level(
 verification_level, badge_expires_at)
 in ('documents','site')
 then verification_level else 'phone' end,
 badge_expires_at = case
 when public.dvn_effective_level(
 verification_level, badge_expires_at)
 in ('documents','site')
 then badge_expires_at
 else now() + interval '12 months' end,
 verification_updated_at = now()
 where id = v_bp.id;
 perform public.dvn_recompute_trust(v_bp.id::text);
 end if;
 return jsonb_build_object('phone_verified', true,
 'badge_expires_at', now() + interval '12 months');
end $$;

-- Join / OTP before: banned phone again join not do can.
-- Only haan/not answer is received is, any information outside not goes.
create or replace function public.check_phone_banned(p_phone text)
returns boolean language sql security definer
set search_path = public as $$
 select exists (
 select 1 from public.banned_phones
 where phone_hash = public.dvn_phone_hash(p_phone));
$$;

-- 9) Verification application (L2 documents / L3 site)
create or replace function public.submit_verification_application(
 p_level text, p_documents jsonb, p_site jsonb)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 v_bp public.business_profiles;
 v_app uuid; v_doc jsonb; v_types int; v_count int;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if public.dvn_is_banned(v_uid) then raise exception 'BANNED'; end if;
 perform public.dvn_lift_expired_suspension(v_uid);
 v_bp:= public.dvn_my_profile(v_uid);
 if v_bp.id is null then raise exception 'PROFILE_REQUIRED'; end if;
 if v_bp.status ='suspended' then raise exception 'SUSPENDED'; end if;
 if p_level not in ('documents','site') then
 raise exception 'BAD_LEVEL'; end if;
 if exists (
 select 1 from public.verification_applications
 where member_id = v_uid and level = p_level
 and status = 'pending')
 then raise exception 'ALREADY_PENDING'; end if;

 if p_level = 'documents' then
 select count(*), count(distinct d ->> 'doc_type')
 into v_count, v_types
 from jsonb_array_elements(coalesce(p_documents, '[]'::jsonb)) d
 where coalesce(d ->>'storage_path', '') like v_uid::text || '/%'
 and coalesce(d ->> 'doc_type', '') <> '';
 if v_count < 2 or v_types < 2 then
 raise exception 'TWO_DOCUMENTS_REQUIRED'; end if;
 else
 if public.dvn_effective_level(
 v_bp.verification_level, v_bp.badge_expires_at)
 not in ('documents','site')
 then raise exception 'DOCUMENTS_FIRST'; end if;
 if coalesce(p_site ->>'site_mode', '') not in ('visit', 'video')
 then raise exception 'SITE_MODE_REQUIRED'; end if;
 if length(trim(coalesce(p_site ->>'site_address', ''))) < 10
 then raise exception 'SITE_ADDRESS_REQUIRED'; end if;
 if coalesce(jsonb_typeof(p_site -> 'checklist'), 'null') <> 'array'
 or jsonb_array_length(p_site -> 'checklist') < 3
 then raise exception 'CHECKLIST_REQUIRED'; end if;
 select count(*) into v_count
 from jsonb_array_elements(coalesce(p_documents, '[]'::jsonb)) d
 where coalesce(d ->>'storage_path', '') like v_uid::text || '/%';
 if v_count < 1 then raise exception 'SITE_PHOTO_REQUIRED'; end if;
 end if;

 insert into public.verification_applications
 (member_id, profile_id, level, site_mode, site_address,
 preferred_at, checklist, geo_lat, geo_lng)
 values
 (v_uid, v_bp.id::text, p_level,
 nullif(p_site ->>'site_mode', ''),
 nullif(trim(coalesce(p_site ->>'site_address', '')), ''),
 nullif(p_site ->> 'preferred_at', '')::timestamptz,
 coalesce(p_site -> 'checklist', '[]'::jsonb),
 nullif(p_site ->> 'geo_lat', '')::double precision,
 nullif(p_site ->> 'geo_lng', '')::double precision)
 returning id into v_app;

 for v_doc in
 select * from jsonb_array_elements(
 coalesce(p_documents, '[]'::jsonb))
 loop
 if coalesce(v_doc ->>'storage_path', '')
 like v_uid::text || '/%' then
 insert into public.verification_documents
 (application_id, member_id, doc_type, storage_path, file_name)
 values (v_app, v_uid,
 coalesce(nullif(v_doc ->> 'doc_type', ''),'site_photo'),
 v_doc ->>'storage_path',
 nullif(v_doc ->> 'file_name', ''));
 end if;
 end loop;

 perform public.dvn_audit5(v_uid, 'verification_applied',
 'verification', v_app::text,
 jsonb_build_object('level', p_level));
 return jsonb_build_object('application_id', v_app,
'status', 'pending', 'level', p_level);
end $$;

-- 10) Review eligibility: accepted enquiry or confirmed deal only road is
create or replace function public.dvn_review_targets(p_uid uuid)
returns table (
 source_type text, source_id text,
 target_profile_id text, target_member_id uuid,
 target_name text, target_business text, happened_at timestamptz)
language sql security definer
set search_path = public as $$
 -- Accepted direct enquiry: bhejne one to business review de can is
 select 'enquiry', e.id::text,
 bp.id::text, coalesce(bp.owner_id, bp.user_id),
 bp.full_name, bp.business_name, e.created_at
 from public.enquiries e
 join public.business_profiles bp
 on bp.id::text = e.receiver_profile_id::text
 where e.sender_id = p_uid and e.status = 'accepted'
 and coalesce(bp.owner_id, bp.user_id) <> p_uid
 union
 -- Confirmed deal: outcome dene one counterparty to review de can is
 select 'deal', d.id::text,
 bp.id::text, coalesce(bp.owner_id, bp.user_id),
 bp.full_name, bp.business_name, d.created_at
 from public.deal_outcomes d
 join public.business_profiles bp
 on coalesce(bp.owner_id::text, bp.user_id::text)
 = d.counterparty_id::text
 where d.responder_id = p_uid and d.did_deal = true
 and d.counterparty_id is not null
 and d.counterparty_id <> p_uid
 union
 -- Confirmed deal: counterparty also outcome dene ones to review de can is
 select 'deal', d.id::text,
 bp.id::text, coalesce(bp.owner_id, bp.user_id),
 bp.full_name, bp.business_name, d.created_at
 from public.deal_outcomes d
 join public.business_profiles bp
 on coalesce(bp.owner_id::text, bp.user_id::text)
 = d.responder_id::text
 where d.counterparty_id = p_uid and d.did_deal = true
 and d.responder_id <> p_uid;
$$;

create or replace function public.submit_member_review(
 p_target_profile text, p_source_type text, p_source_id text,
 p_stars int, p_quality int, p_timeliness int,
 p_communication int, p_value int, p_text text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 v_target record; v_id uuid;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if public.dvn_is_banned(v_uid) then raise exception 'BANNED'; end if;
 if p_stars not between 1 and 5 or p_quality not between 1 and 5
 or p_timeliness not between 1 and 5
 or p_communication not between 1 and 5
 or p_value not between 1 and 5
 then raise exception 'STARS_REQUIRED'; end if;
 select * into v_target from public.dvn_review_targets(v_uid) t
 where t.source_type = p_source_type
 and t.source_id = p_source_id
 and t.target_profile_id = p_target_profile
 limit 1;
 if v_target.target_profile_id is null then
 raise exception 'REVIEW_NOT_ELIGIBLE'; end if;
 if exists (
 select 1 from public.member_reviews
 where reviewer_id = v_uid and source_type = p_source_type
 and source_id = p_source_id)
 then raise exception 'ALREADY_REVIEWED'; end if;
 insert into public.member_reviews
 (reviewer_id, target_profile_id, target_member_id,
 source_type, source_id, stars, quality, timeliness,
 communication, value_rating, review_text)
 values
 (v_uid, p_target_profile, v_target.target_member_id,
 p_source_type, p_source_id, p_stars, p_quality, p_timeliness,
 p_communication, p_value,
 nullif(trim(coalesce(p_text, '')), ''))
 returning id into v_id;
 perform public.dvn_recompute_trust(p_target_profile);
 perform public.dvn_notify5(v_target.target_member_id,
 'New review received is',
 'One confirmed deal / accepted enquiry after you '
 || p_stars || ' star review received is. on View Profile.');
 perform public.dvn_audit5(v_uid, 'review_submitted', 'review',
 v_id::text, jsonb_build_object('target', p_target_profile,
'stars', p_stars,'source', p_source_type));
 return jsonb_build_object('review_id', v_id,'status', 'published');
end $$;

-- Public reviews: reviewer of name/business, stars, sub-ratings, text.
-- Phone/email/document some not.
create or replace function public.get_business_reviews(p_profile_id text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_summary jsonb; v_rows jsonb;
begin
 select jsonb_build_object(
 'avg_rating', round(avg(stars)::numeric, 1),
 'review_count', count(*),
 'quality', round(avg(quality)::numeric, 1),
 'timeliness', round(avg(timeliness)::numeric, 1),
 'communication', round(avg(communication)::numeric, 1),
 'value_rating', round(avg(value_rating)::numeric, 1))
 into v_summary
 from public.member_reviews
 where target_profile_id = p_profile_id and status = 'published';
 select coalesce(jsonb_agg(x order by x.created_at desc), '[]'::jsonb)
 into v_rows
 from (
 select r.id, r.stars, r.quality, r.timeliness,
 r.communication, r.value_rating, r.review_text,
 r.source_type, r.created_at,
 coalesce(rbp.business_name, rbp.full_name,
 'DV Nation Member') as reviewer_name,
 rbp.city as reviewer_city
 from public.member_reviews r
 left join public.business_profiles rbp
 on coalesce(rbp.owner_id::text, rbp.user_id::text)
 = r.reviewer_id::text
 where r.target_profile_id = p_profile_id
 and r.status = 'published'
 order by r.created_at desc
 limit 50
) x;
 return jsonb_build_object('summary', v_summary, 'reviews', v_rows);
end $$;

-- 11) Member report (from profile)
create or replace function public.report_member(
 p_target_profile text, p_reason text, p_details text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 v_bp public.business_profiles; v_id uuid;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if p_reason not in ('advance_fraud', 'fake_documents', 'wrong_info',
'spam', 'bad_behaviour', 'payment_stuck', 'other')
 then raise exception 'BAD_REASON'; end if;
 if length(trim(coalesce(p_details, ''))) < 10 then
 raise exception 'DETAILS_REQUIRED'; end if;
 select * into v_bp from public.business_profiles
 where id::text = p_target_profile limit 1;
 if v_bp.id is null then raise exception 'BUSINESS_NOT_FOUND'; end if;
 if coalesce(v_bp.owner_id, v_bp.user_id) = v_uid then
 raise exception 'SELF_REPORT'; end if;
 if exists (
 select 1 from public.member_reports
 where reporter_id = v_uid
 and target_member_id = coalesce(v_bp.owner_id, v_bp.user_id)
 and status = 'pending')
 then raise exception 'ALREADY_REPORTED'; end if;
 insert into public.member_reports
 (reporter_id, target_profile_id, target_member_id, reason, details)
 values (v_uid, p_target_profile,
 coalesce(v_bp.owner_id, v_bp.user_id), p_reason,
 trim(p_details))
 returning id into v_id;
 perform public.dvn_audit5(v_uid, 'member_reported', 'report',
 v_id::text, jsonb_build_object('target', p_target_profile,
 'reason', p_reason));
 return jsonb_build_object('report_id', v_id,'status', 'pending');
end $$;

-- 12) My trust status (profile, badge, score accounts, applications,
-- review of opportunities, mile happened reviews, sanctions)
create or replace function public.get_my_trust_status()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 v_bp public.business_profiles;
 v_phone_confirmed timestamptz;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 perform public.dvn_lift_expired_suspension(v_uid);
 select phone_confirmed_at into v_phone_confirmed
 from auth.users where id = v_uid;
 v_bp:= public.dvn_my_profile(v_uid);
 if v_bp.id is not null then
 perform public.dvn_recompute_trust(v_bp.id::text);
 v_bp:= public.dvn_my_profile(v_uid);
 end if;
 return jsonb_build_object(
 'has_profile', v_bp.id is not null,
 'profile_id', v_bp.id,
 'business_name', v_bp.business_name,
 'full_name', v_bp.full_name,
 'profile_status', v_bp.status,
 'completeness', v_bp.completeness,
 'phone_verified', coalesce(v_bp.phone_verified, false)
 or v_phone_confirmed is not null,
 'verification_level', public.dvn_effective_level(
 v_bp.verification_level, v_bp.badge_expires_at),
 'badge_expires_at', v_bp.badge_expires_at,
 'badge_expired', coalesce(v_bp.verification_level, 'none') <> 'none'
 and public.dvn_effective_level(
 v_bp.verification_level, v_bp.badge_expires_at) = 'none',
'suspended_until', v_bp.suspended_until,
 'banned', public.dvn_is_banned(v_uid),
 'breakdown', case when v_bp.id is null then null
 else public.dvn_trust_breakdown(v_bp.id::text) end,
 'applications', coalesce((
 select jsonb_agg(jsonb_build_object(
 'id', a.id, 'level', a.level,'status', a.status,
'site_mode', a.site_mode,
 'verifier_note', a.verifier_note,
 'created_at', a.created_at, 'decided_at', a.decided_at,
 'documents', coalesce((
 select jsonb_agg(jsonb_build_object(
 'doc_type', d.doc_type,'status', d.status)
 order by d.created_at)
 from public.verification_documents d
 where d.application_id = a.id), '[]'::jsonb))
 order by a.created_at desc)
 from public.verification_applications a
 where a.member_id = v_uid), '[]'::jsonb),
 'eligible_reviews', coalesce((
 select jsonb_agg(jsonb_build_object(
'source_type', t.source_type,'source_id', t.source_id,
 'target_profile_id', t.target_profile_id,
 'target_name', t.target_name,
 'target_business', t.target_business,
 'happened_at', t.happened_at)
 order by t.happened_at desc)
 from public.dvn_review_targets(v_uid) t
 where not exists (
 select 1 from public.member_reviews r
 where r.reviewer_id = v_uid
 and r.source_type = t.source_type
 and r.source_id = t.source_id)), '[]'::jsonb),
 'my_reviews', case when v_bp.id is null
 then jsonb_build_object('summary', null, 'reviews', '[]'::jsonb)
 else public.get_business_reviews(v_bp.id::text) end,
'sanctions', coalesce((
 select jsonb_agg(jsonb_build_object(
 'action', s.action, 'reason', s.reason,
 'ends_at', s.ends_at, 'created_at', s.created_at)
 order by s.created_at desc)
 from public.member_sanctions s
 where s.member_id = v_uid), '[]'::jsonb));
end $$;

-- 13) Admin: verification queue (manual verifier)
create or replace function public.admin_list_verification_applications()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY'; end if;
 return coalesce((
 select jsonb_agg(x order by x.sort_key, x.created_at desc)
 from (
 select case when a.status = 'pending' then 0 else 1 end as sort_key,
 a.id, a.level, a.status, a.site_mode, a.site_address,
 a.preferred_at, a.checklist, a.geo_lat, a.geo_lng,
 a.verifier_note, a.created_at, a.decided_at,
 a.member_id, a.profile_id,
 bp.full_name, bp.business_name, bp.city, bp.state,
 bp.main_category, bp.verification_level,
 bp.badge_expires_at,
 coalesce((
 select jsonb_agg(jsonb_build_object(
 'id', d.id, 'doc_type', d.doc_type,
'storage_path', d.storage_path,
 'file_name', d.file_name,'status', d.status)
 order by d.created_at)
 from public.verification_documents d
 where d.application_id = a.id), '[]'::jsonb)
 as documents
 from public.verification_applications a
 left join public.business_profiles bp
 on bp.id::text = a.profile_id
 order by case when a.status = 'pending' then 0 else 1 end,
 a.created_at desc
 limit 100
) x), '[]'::jsonb);
end $$;

create or replace function public.admin_decide_verification(
 p_application uuid, p_action text, p_note text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_app public.verification_applications;
 v_admin uuid:= auth.uid();
begin
 if not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY'; end if;
 if p_action not in ('approve', 'reject') then
 raise exception 'BAD_ACTION'; end if;
 select * into v_app from public.verification_applications
 where id = p_application;
 if v_app.id is null then raise exception 'NOT_FOUND'; end if;
 if v_app.status <> 'pending' then
 raise exception 'ALREADY_DECIDED'; end if;
 update public.verification_applications
 set status = case when p_action = 'approve'
 then 'approved' else 'rejected' end,
 verifier_id = v_admin,
 verifier_note = nullif(trim(coalesce(p_note, '')), ''),
 decided_at = now()
 where id = p_application;
 update public.verification_documents
 set status = case when p_action = 'approve'
 then 'verified' else 'rejected' end
 where application_id = p_application;
 if p_action = 'approve' then
 update public.business_profiles
 set verification_level = v_app.level,
 badge_expires_at = now() + interval '12 months',
 verification_updated_at = now()
 where id::text = v_app.profile_id;
 perform public.dvn_notify5(v_app.member_id,
 case when v_app.level ='site'
 then 'Site Verified badge receive went'
 else 'Documents Verified badge receive went' end,
 'Badhaai are — badge 12 months for is live. '
 || 'Expiry before again verification by doing renew to do.');
 else
 perform public.dvn_notify5(v_app.member_id,
 'Verification approve not happened',
 coalesce(nullif(trim(coalesce(p_note, '')), ''),
 'Documents clear not the — correct documents with '
 || 'again apply.'));
 end if;
 if v_app.profile_id is not null then
 perform public.dvn_recompute_trust(v_app.profile_id);
 end if;
 perform public.dvn_audit5(v_admin, 'verification_' || p_action,
 'verification', p_application::text,
 jsonb_build_object('level', v_app.level, 'note', p_note));
 return jsonb_build_object('status',
 case when p_action = 'approve' then 'approved' else 'rejected' end,
 'badge_expires_at',
 case when p_action = 'approve'
 then now() + interval '12 months' end);
end $$;

-- 14) Admin: reports queue + 3 on valid report temporary suspension
create or replace function public.admin_list_member_reports()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY'; end if;
 return coalesce((
 select jsonb_agg(x order by x.sort_key, x.created_at desc)
 from (
 select case when r.status = 'pending' then 0 else 1 end as sort_key,
 r.id, r.reason, r.details, r.status, r.created_at,
 r.review_note, r.target_profile_id, r.target_member_id,
 (select count(*) from public.member_reports v
 where v.target_member_id = r.target_member_id
 and v.status = 'valid'
 and v.created_at > now() - interval '12 months')
 as valid_count_12m,
 jsonb_build_object(
 'full_name', rbp.full_name,
 'business_name', rbp.business_name,
 'city', rbp.city) as reporter,
 jsonb_build_object(
 'full_name', tbp.full_name,
 'business_name', tbp.business_name,
 'city', tbp.city,'status', tbp.status,
 'verification_level', tbp.verification_level,
 'trust_score', tbp.trust_score) as reported
 from public.member_reports r
 left join public.business_profiles rbp
 on coalesce(rbp.owner_id::text, rbp.user_id::text)
 = r.reporter_id::text
 left join public.business_profiles tbp
 on tbp.id::text = r.target_profile_id
 order by case when r.status = 'pending' then 0 else 1 end,
 r.created_at desc
 limit 100
) x), '[]'::jsonb);
end $$;

create or replace function public.dvn_suspend_member(
 p_member uuid, p_profile text, p_days int,
 p_reason text, p_by uuid)
returns void language plpgsql security definer
set search_path = public as $$
declare v_prev text;
begin
 select status into v_prev from public.business_profiles
 where id::text = p_profile limit 1;
 update public.business_profiles
 set status ='suspended',
 suspended_until = now() + make_interval(days => p_days)
 where coalesce(owner_id::text, user_id::text) = p_member::text;
 insert into public.member_sanctions
 (member_id, profile_id, action, reason, prev_status,
 ends_at, created_by)
 values (p_member, p_profile,'suspend', p_reason, v_prev,
 now() + make_interval(days => p_days), p_by);
 perform public.dvn_notify5(p_member, 'Profile temporary suspend is',
 coalesce(p_reason, 'Community rules because of profile '
 || p_days || ' day for suspend is.'));
 if p_profile is not null then
 perform public.dvn_recompute_trust(p_profile);
 end if;
end $$;

create or replace function public.admin_decide_member_report(
 p_report uuid, p_valid boolean, p_note text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_r public.member_reports;
 v_admin uuid:= auth.uid();
 v_valid int; v_suspended boolean:= false;
begin
 if not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY'; end if;
 select * into v_r from public.member_reports where id = p_report;
 if v_r.id is null then raise exception 'NOT_FOUND'; end if;
 if v_r.status <> 'pending' then
 raise exception 'ALREADY_DECIDED'; end if;
 update public.member_reports
 set status = case when p_valid then 'valid' else 'invalid' end,
 reviewed_by = v_admin,
 review_note = nullif(trim(coalesce(p_note, '')), ''),
 reviewed_at = now()
 where id = p_report;
 if p_valid and v_r.target_member_id is not null then
 select count(*) into v_valid from public.member_reports
 where target_member_id = v_r.target_member_id
 and status = 'valid'
 and created_at > now() - interval '12 months';
 perform public.dvn_notify5(v_r.target_member_id,
 'One report correct got went',
 'Your khilaf one report team ne correct maani is (12 months '
 || 'in total ' || v_valid || ' valid reports). 3 valid reports '
 || 'on profile temporary suspend are goes is.');
 if v_valid >= 3 and not exists (
 select 1 from public.business_profiles
 where coalesce(owner_id::text, user_id::text)
 = v_r.target_member_id::text
 and status ='suspended'
 and suspended_until > now())
 then
 perform public.dvn_suspend_member(
 v_r.target_member_id, v_r.target_profile_id, 30,
 '3 valid reports (12 months inside) — temporary '
 ||'suspension 30 day. Team review after only profile '
 || 'back khulegi.', v_admin);
 v_suspended:= true;
 end if;
 if v_r.target_profile_id is not null then
 perform public.dvn_recompute_trust(v_r.target_profile_id);
 end if;
 end if;
 perform public.dvn_audit5(v_admin,
 case when p_valid then 'report_valid' else 'report_invalid' end,
 'report', p_report::text,
 jsonb_build_object('valid_count_12m', v_valid,
 'auto_suspended', v_suspended, 'note', p_note));
 return jsonb_build_object('status',
 case when p_valid then 'valid' else 'invalid' end,
 'valid_count_12m', coalesce(v_valid, 0),
 'auto_suspended', v_suspended);
end $$;

-- 15) Admin: warn / suspend / ban / unsuspend / unban
create or replace function public.admin_sanction_member(
 p_profile_id text, p_action text, p_days int, p_reason text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_bp public.business_profiles;
 v_admin uuid:= auth.uid();
 v_member uuid; v_phone text; v_prev text;
begin
 if not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY'; end if;
 if p_action not in ('warn','suspend', 'ban', 'unsuspend', 'unban')
 then raise exception 'BAD_ACTION'; end if;
 select * into v_bp from public.business_profiles
 where id::text = p_profile_id limit 1;
 if v_bp.id is null then raise exception 'BUSINESS_NOT_FOUND'; end if;
 v_member:= coalesce(v_bp.owner_id, v_bp.user_id);
 if v_member is null then raise exception 'BUSINESS_NOT_FOUND'; end if;
 v_prev:= v_bp.status;

 if p_action = 'warn' then
 insert into public.member_sanctions
 (member_id, profile_id, action, reason, created_by)
 values (v_member, p_profile_id, 'warn', p_reason, v_admin);
 perform public.dvn_notify5(v_member, 'Community warning',
 coalesce(p_reason, 'Community rules of keep in mind — '
 || 'on again mistake suspension will apply.'));
 elsif p_action ='suspend' then
 perform public.dvn_suspend_member(v_member, p_profile_id,
 greatest(1, least(365, coalesce(p_days, 30))),
 coalesce(p_reason, 'Admin suspension'), v_admin);
 elsif p_action = 'ban' then
 update public.business_profiles
 set status ='suspended', suspended_until = null
 where coalesce(owner_id::text, user_id::text) = v_member::text;
 insert into public.member_sanctions
 (member_id, profile_id, action, reason, prev_status, created_by)
 values (v_member, p_profile_id, 'ban', p_reason, v_prev, v_admin);
 select phone into v_phone from auth.users where id = v_member;
 if public.dvn_phone_hash(coalesce(v_phone, v_bp.phone)) is not null
 then
 insert into public.banned_phones
 (phone_hash, member_id, reason, created_by)
 values (public.dvn_phone_hash(coalesce(v_phone, v_bp.phone)),
 v_member, p_reason, v_admin)
 on conflict (phone_hash) do update
 set member_id = excluded.member_id,
 reason = excluded.reason;
 end if;
 perform public.dvn_notify5(v_member, 'Account ban is done is',
 coalesce(p_reason, 'Community on rules todne account ban '
 || 'is. This very phone from number again join not will be.'));
 elsif p_action in ('unsuspend', 'unban') then
 insert into public.member_sanctions
 (member_id, profile_id, action, reason, created_by)
 values (v_member, p_profile_id, p_action, p_reason, v_admin);
 if p_action = 'unban' then
 delete from public.banned_phones where member_id = v_member;
 end if;
 update public.business_profiles
 set status = case when completeness >= 60
 then 'approved' else 'pending' end,
 suspended_until = null
 where coalesce(owner_id::text, user_id::text) = v_member::text
 and status ='suspended';
 perform public.dvn_notify5(v_member, 'Profile back khul went',
 'Your profile again is live. Rules of keep in mind.');
 end if;

 perform public.dvn_recompute_trust(p_profile_id);
 perform public.dvn_audit5(v_admin,'sanction_' || p_action,
 'member', p_profile_id,
 jsonb_build_object('days', p_days, 'reason', p_reason));
 return jsonb_build_object('action', p_action, 'done', true);
end $$;

-- 16) Admin status + sabka trust again calculate
create or replace function public.trust_module5_status()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY'; end if;
 return jsonb_build_object(
 'pending_verifications', (select count(*)
 from public.verification_applications where status = 'pending'),
 'documents_verified', (select count(*)
 from public.business_profiles
 where public.dvn_effective_level(
 verification_level, badge_expires_at) = 'documents'),
'site_verified', (select count(*)
 from public.business_profiles
 where public.dvn_effective_level(
 verification_level, badge_expires_at) ='site'),
 'phone_verified', (select count(*)
 from public.business_profiles
 where public.dvn_effective_level(
 verification_level, badge_expires_at) = 'phone'),
 'badges_expiring_30d', (select count(*)
 from public.business_profiles
 where badge_expires_at between now()
 and now() + interval '30 days'),
 'reviews_total', (select count(*) from public.member_reviews
 where status = 'published'),
 'pending_reports', (select count(*) from public.member_reports
 where status = 'pending'),
 'valid_reports_12m', (select count(*) from public.member_reports
 where status = 'valid'
 and created_at > now() - interval '12 months'),
'suspended_now', (select count(*) from public.business_profiles
 where status ='suspended'),
 'banned_phones', (select count(*) from public.banned_phones));
end $$;

create or replace function public.admin_recompute_all_trust()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_row record; v_n int:= 0;
begin
 if not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY'; end if;
 for v_row in select id from public.business_profiles loop
 perform public.dvn_recompute_trust(v_row.id::text);
 v_n:= v_n + 1;
 end loop;
 return jsonb_build_object('profiles_recomputed', v_n);
end $$;

-- 17) Directory views: expire badge ab from view only not will show.
-- Columns that very old + in badge_expires_at aakhir connected is.
alter table public.business_profiles
 add column if not exists cover_url text,
 add column if not exists sub_categories text[] not null default '{}',
 add column if not exists years_in_business int,
 add column if not exists team_size text,
 add column if not exists service_area text,
 add column if not exists description text,
 add column if not exists provide_tags text[] not null default '{}',
 add column if not exists looking_for_tags text[] not null default '{}',
 add column if not exists portfolio jsonb not null default '[]'::jsonb,
 add column if not exists past_work jsonb not null default '[]'::jsonb,
 add column if not exists open_to_subcontract boolean not null default false,
 add column if not exists has_machinery_rent boolean not null default false,
 add column if not exists latitude double precision,
 add column if not exists longitude double precision,
 add column if not exists slug text;

drop view if exists public.business_directory_public;
create view public.business_directory_public as
 select id, full_name, photo_url, cover_url, city, state,
 business_name, business_type, main_category, sub_categories,
 years_in_business, team_size, service_area, description,
 provide_tags, looking_for_tags, portfolio, past_work,
 completeness,
 public.dvn_effective_level(
 verification_level, badge_expires_at) as verification_level,
 trust_score,
 plan, avg_rating, review_count, response_rate,
 open_to_subcontract, has_machinery_rent,
 round(latitude::numeric, 2)::double precision as latitude,
 round(longitude::numeric, 2)::double precision as longitude,
 slug, created_at, badge_expires_at
 from public.business_profiles
 where is_public = true and completeness >= 60
 and status = 'approved';
revoke select on public.business_directory_public from anon;
grant select on public.business_directory_public to authenticated;

drop view if exists public.business_directory_preview;
create view public.business_directory_preview as
 select id, full_name, business_name, city, state, business_type,
 main_category,
 public.dvn_effective_level(
 verification_level, badge_expires_at) as verification_level,
 plan, created_at, badge_expires_at
 from public.business_profiles
 where is_public = true and completeness >= 60
 and status = 'approved'
 order by trust_score desc nulls last, completeness desc,
 created_at desc
 limit 10;
grant select on public.business_directory_preview to anon, authenticated;

-- 18) Storage policies: member only in your own folder upload kare,
-- to read only admin to verifier (signed from URL, a little der for).
drop policy if exists "verification docs member upload"
 on storage.objects;
create policy "verification docs member upload"
 on storage.objects for insert to authenticated
 with check (
 bucket_id = 'verification-docs'
 and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "verification docs admin read"
 on storage.objects;
create policy "verification docs admin read"
 on storage.objects for select to authenticated
 using (
 bucket_id = 'verification-docs'
 and public.dvn_is_admin());

-- 19) Grants: member RPCs from login, public reviews sabko,
-- banned check only haan/not.
revoke all on function public.dvn_notify5(uuid, text, text),
 public.dvn_audit5(uuid, text, text, text, jsonb),
 public.dvn_phone_hash(text),
 public.dvn_my_profile(uuid),
 public.dvn_is_banned(uuid),
 public.dvn_lift_expired_suspension(uuid),
 public.dvn_trust_breakdown(text),
 public.dvn_recompute_trust(text),
 public.dvn_review_targets(uuid),
 public.dvn_suspend_member(uuid, text, int, text, uuid)
 from public, anon, authenticated;
-- dvn_is_admin only your own admin status tells is; storage policy
-- (document read) for authenticated to execute is needed.
grant execute on function public.dvn_is_admin() to authenticated;
revoke all on function
 public.sync_phone_verification(),
 public.submit_verification_application(text, jsonb, jsonb),
 public.submit_member_review(text, text, text, int, int, int, int, int, text),
 public.report_member(text, text, text),
 public.get_my_trust_status(),
 public.admin_list_verification_applications(),
 public.admin_decide_verification(uuid, text, text),
 public.admin_list_member_reports(),
 public.admin_decide_member_report(uuid, boolean, text),
 public.admin_sanction_member(text, text, int, text),
 public.trust_module5_status(),
 public.admin_recompute_all_trust()
 from public, anon;
grant execute on function
 public.sync_phone_verification(),
 public.submit_verification_application(text, jsonb, jsonb),
 public.submit_member_review(text, text, text, int, int, int, int, int, text),
 public.report_member(text, text, text),
 public.get_my_trust_status(),
 public.admin_list_verification_applications(),
 public.admin_decide_verification(uuid, text, text),
 public.admin_list_member_reports(),
 public.admin_decide_member_report(uuid, boolean, text),
 public.admin_sanction_member(text, text, int, text),
 public.trust_module5_status(),
 public.admin_recompute_all_trust()
 to authenticated;
grant execute on function
 public.get_business_reviews(text),
 public.check_phone_banned(text),
 public.dvn_effective_level(text, timestamptz)
 to anon, authenticated;

notify pgrst, 'reload schema';
select 'Module 5 ready -- trust, verification, reviews, reports' as result;
