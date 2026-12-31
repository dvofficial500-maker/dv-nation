-- DV Nation Community · Module 10
-- Partner Services: finance / insurance / CA / legal / software
-- (Run once)
-- Project: DV NATION COMMUNITY (mwhkizwooqhrnrnqtjfn). New project not.
-- Additive SQL is, some delete not does.
--
-- 28 Dec 2026 live check: this tables from before are and REUSE are happening --
-- consents (every callback consent here people happens is),
-- notifications (to member status did news),
-- audit_log, business_profiles, affiliate_partners /
-- affiliate_commissions (affiliate product for are, inka
-- work is different), service_providers / provider_services /
-- service_categories (directory providers for are).
-- Only these are created:
-- partner_services (checked partner cards; contact email/phone
-- and commission note private are, public to ever not shown),
-- partner_callbacks (callback request + consent snapshot +
-- status tracking + commission accounts).
--
-- Rules which database yourself enforce does is:
-- * Public to only status='published' partner is shown is, that also
-- partner_list() from RPC in safe fields. on Table public to
-- directly select not is, therefore partner of contact/commission
-- note leak not are can.
-- * Callback only login member, only published to partner, and
-- only then when consent tick are. Consent of complete text partner
-- of name in with snapshot save happens is and consents
-- in table people happens is. Data only named partner for is.
-- * on One partner in one time one only active callback; daily
-- at most 5 callback requests.
-- * Member your own callback only yourself see can is and back le
-- can is (RLS). Status and commission only admin badalta is.
-- * DV Nation lender/insurer/guarantor not is -- this matter
-- in consent text also clear written goes is.

-- 1) Missing tables
create table if not exists public.partner_services (
 id uuid primary key default gen_random_uuid(),
 slug text unique,
 name text not null,
 category text not null check (category in
 ('finance','insurance','ca','legal','software')),
 tagline text,
 description text,
 services text,
 service_area text,
 languages text,
 licence_note text,
 fees_note text,
 website_url text,
 contact_email text,
 contact_phone text,
 commission_note text,
 commission_disclosure boolean not null default true,
 status text not null default 'draft'
 check (status in ('draft','published','paused')),
 sort_order int not null default 0,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists partner_services_public_idx
 on public.partner_services (status, category, sort_order);

create table if not exists public.partner_callbacks (
 id uuid primary key default gen_random_uuid(),
 partner_id uuid not null
 references public.partner_services(id) on delete restrict,
 user_id uuid not null,
 member_name text not null,
 phone text not null,
 city text,
 need text,
 preferred_time text not null default 'any'
 check (preferred_time in ('any','morning','afternoon','evening')),
 consent_text text not null,
 consent_at timestamptz not null default now(),
 status text not null default 'new' check (status in
 ('new','shared','contacted','in_progress','converted',
 'closed','rejected','withdrawn')),
 commission_amount numeric not null default 0,
 commission_status text not null default 'none' check
 (commission_status in ('none','pending','approved','paid')),
 admin_note text,
 shared_at timestamptz,
 contacted_at timestamptz,
 closed_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists partner_callbacks_user_idx
 on public.partner_callbacks (user_id, created_at desc);
create index if not exists partner_callbacks_partner_idx
 on public.partner_callbacks (partner_id, status);

-- 2) Helpers (Module 3/4 ones reuse; Create not hon then)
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

create or replace function public.dvn_consent_people(
 p_owner uuid, p_subject uuid, p_type text, p_reason text)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.consents
 (owner_id, consent_type, granted, text_version,
 subject_member_id, reason)
 values (p_owner, p_type, true, 'module10-v1', p_subject, p_reason);
 exception when others then null;
 end;
end $$;

create or replace function public.dvn_notify(
 p_uid uuid, p_title text, p_body text)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.notifications (user_id, title, message, type)
 values (p_uid, p_title, p_body, 'partner');
 exception when others then null;
 end;
end $$;

-- 3) RLS: partner table closed (only RPC), callback member your own saw
alter table public.partner_services enable row level security;
alter table public.partner_callbacks enable row level security;
revoke all on public.partner_services from anon, authenticated;
revoke all on public.partner_callbacks from anon, authenticated;
grant select on public.partner_callbacks to authenticated;
drop policy if exists partner_callbacks_own on public.partner_callbacks;
create policy partner_callbacks_own on public.partner_callbacks
 for select using (user_id = auth.uid() or public.dvn_is_admin());

-- 4) Public partner list (safe fields only; contact/commission not)
create or replace function public.partner_list()
returns jsonb language sql security definer
set search_path = public as $$
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', p.id, 'slug', p.slug, 'name', p.name,
 'category', p.category, 'tagline', p.tagline,
 'description', p.description, 'services', p.services,
 'service_area', p.service_area, 'languages', p.languages,
 'licence_note', p.licence_note, 'fees_note', p.fees_note,
 'website_url', p.website_url,
 'commission_disclosure', p.commission_disclosure
) order by p.sort_order, p.created_at), '[]'::jsonb)
 from public.partner_services p
 where p.status = 'published';
$$;
grant execute on function public.partner_list() to anon, authenticated;

-- 5) Callback request (login + consent essential; data only named partner)
create or replace function public.partner_request_callback(
 p_partner_id uuid, p_name text, p_phone text, p_city text,
 p_need text, p_preferred_time text, p_consent boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 v_partner public.partner_services;
 v_phone text:= regexp_replace(coalesce(p_phone,''), '[^0-9]', '', 'g');
 v_consent text;
 v_row public.partner_callbacks;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if coalesce(p_consent,false) is not true then
 raise exception 'CONSENT_REQUIRED';
 end if;
 select * into v_partner from public.partner_services
 where id = p_partner_id and status = 'published';
 if v_partner.id is null then raise exception 'PARTNER_NOT_LIVE'; end if;
 if length(trim(coalesce(p_name,''))) < 2 then
 raise exception 'NAME_REQUIRED';
 end if;
 if v_phone!~ '^[6-9][0-9]{9}$' then
 raise exception 'PHONE_INVALID';
 end if;
 if exists (select 1 from public.partner_callbacks c
 where c.user_id = v_uid and c.partner_id = p_partner_id
 and c.status in ('new','shared','contacted','in_progress')) then
 raise exception 'DUPLICATE_ACTIVE';
 end if;
 if (select count(*) from public.partner_callbacks c
 where c.user_id = v_uid
 and c.created_at > now() - interval '1 day') >= 5 then
 raise exception 'MAX_5_PER_DAY';
 end if;
 v_consent:= 'Main sahmat hu did DV Nation my name, mobile number, '
 || 'city and my requirement only ' || v_partner.name
 || ' to callback for de. This information any and partner or '
 || 'to company not gave will go. Main understands/understands hu did '
 || 'DV Nation lender/insurer/guarantor not is and final '
 || 'decision partner of will be.';
 insert into public.partner_callbacks
 (partner_id, user_id, member_name, phone, city, need,
 preferred_time, consent_text)
 values (p_partner_id, v_uid, left(trim(p_name),80), v_phone,
 left(nullif(trim(coalesce(p_city,'')),''),60),
 left(nullif(trim(coalesce(p_need,'')),''),600),
 case when p_preferred_time in
 ('any','morning','afternoon','evening')
 then p_preferred_time else 'any' end,
 v_consent)
 returning * into v_row;
 perform public.dvn_consent_people(v_uid, null, 'partner_callback',
 'Partner: ' || v_partner.name || ' (' || v_partner.category || ')');
 perform public.dvn_notify(v_uid, 'Callback request receive went',
 v_partner.name || ' to your callback request sent will go. '
 || 'Status Partner on Services page track.');
 return jsonb_build_object('ok', true, 'id', v_row.id,
 'partner_name', v_partner.name, 'status', v_row.status);
end $$;
revoke execute on function public.partner_request_callback(
 uuid,text,text,text,text,text,boolean) from public, anon;
grant execute on function public.partner_request_callback(
 uuid,text,text,text,text,text,boolean) to authenticated;

-- 6) Member your own request back le
create or replace function public.partner_withdraw_callback(p_id uuid)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_row public.partner_callbacks;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 update public.partner_callbacks
 set status = 'withdrawn', closed_at = now(), updated_at = now()
 where id = p_id and user_id = v_uid
 and status in ('new','shared','contacted','in_progress')
 returning * into v_row;
 if v_row.id is null then raise exception 'NOT_WITHDRAWABLE'; end if;
 return jsonb_build_object('ok', true, 'id', v_row.id,
 'status', v_row.status);
end $$;
revoke execute on function public.partner_withdraw_callback(uuid)
 from public, anon;
grant execute on function public.partner_withdraw_callback(uuid)
 to authenticated;

-- 7) Status RPC (Admin badge check for; any private data not)
create or replace function public.partner_module10_status()
returns jsonb language sql security definer
set search_path = public as $$
 select jsonb_build_object(
 'ready', true,
 'published_partners', (select count(*)::int
 from public.partner_services where status = 'published'),
 'draft_partners', (select count(*)::int
 from public.partner_services where status <> 'published'),
 'callbacks', (select count(*)::int from public.partner_callbacks),
 'converted', (select count(*)::int from public.partner_callbacks
 where status = 'converted'));
$$;
grant execute on function public.partner_module10_status()
 to anon, authenticated;

-- 8) Admin overview: partners + callbacks + commission counts
create or replace function public.partner_admin_overview()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 return jsonb_build_object(
 'partners', coalesce((select jsonb_agg(to_jsonb(p)
 order by p.sort_order, p.created_at)
 from public.partner_services p), '[]'::jsonb),
 'callbacks', coalesce((select jsonb_agg(
 to_jsonb(c) || jsonb_build_object(
 'partner_name', p.name, 'partner_category', p.category)
 order by c.created_at desc)
 from (select * from public.partner_callbacks
 order by created_at desc limit 200) c
 join public.partner_services p on p.id = c.partner_id),
 '[]'::jsonb),
 'commission_by_partner', coalesce((select jsonb_agg(x)
 from (select p.id as partner_id, p.name as partner_name,
 p.category,
 count(c.id)::int as callbacks,
 count(c.id) filter (where c.status = 'converted')::int
 as converted,
 coalesce(sum(c.commission_amount) filter
 (where c.commission_status = 'pending'),0) as pending,
 coalesce(sum(c.commission_amount) filter
 (where c.commission_status = 'approved'),0) as approved,
 coalesce(sum(c.commission_amount) filter
 (where c.commission_status = 'paid'),0) as paid
 from public.partner_services p
 left join public.partner_callbacks c on c.partner_id = p.id
 group by p.id, p.name, p.category
 order by p.sort_order, p.created_at) x), '[]'::jsonb));
end $$;
revoke execute on function public.partner_admin_overview()
 from public, anon;
grant execute on function public.partner_admin_overview()
 to authenticated;

-- 9) Admin: Connect partner / change (from draft start; publish thinking do)
create or replace function public.partner_admin_save_partner(
 p_data jsonb)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_id uuid:= nullif(p_data ->> 'id','')::uuid;
 v_name text:= trim(coalesce(p_data ->> 'name',''));
 v_cat text:= coalesce(p_data ->> 'category','');
 v_status text:= coalesce(p_data ->> 'status','draft');
 v_slug text:= nullif(trim(coalesce(p_data ->> 'slug','')),'');
 v_row public.partner_services;
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 if length(v_name) < 2 then raise exception 'NAME_REQUIRED'; end if;
 if v_cat not in ('finance','insurance','ca','legal','software') then
 raise exception 'BAD_CATEGORY';
 end if;
 if v_status not in ('draft','published','paused') then
 v_status:= 'draft';
 end if;
 if v_slug is null then
 v_slug:= trim(both '-' from regexp_replace(
 lower(v_name), '[^a-z0-9]+', '-', 'g'));
 end if;
 if v_id is null then
 insert into public.partner_services
 (slug, name, category, tagline, description, services,
 service_area, languages, licence_note, fees_note, website_url,
 contact_email, contact_phone, commission_note,
 commission_disclosure, status, sort_order)
 values (v_slug, v_name, v_cat,
 nullif(trim(coalesce(p_data ->> 'tagline','')),''),
 nullif(trim(coalesce(p_data ->> 'description','')),''),
 nullif(trim(coalesce(p_data ->> 'services','')),''),
 nullif(trim(coalesce(p_data ->> 'service_area','')),''),
 nullif(trim(coalesce(p_data ->> 'languages','')),''),
 nullif(trim(coalesce(p_data ->> 'licence_note','')),''),
 nullif(trim(coalesce(p_data ->> 'fees_note','')),''),
 nullif(trim(coalesce(p_data ->> 'website_url','')),''),
 nullif(trim(coalesce(p_data ->> 'contact_email','')),''),
 nullif(trim(coalesce(p_data ->> 'contact_phone','')),''),
 nullif(trim(coalesce(p_data ->> 'commission_note','')),''),
 coalesce((p_data ->> 'commission_disclosure')::boolean, true),
 v_status,
 coalesce(nullif(p_data ->> 'sort_order','')::int, 0))
 returning * into v_row;
 else
 update public.partner_services set
 slug = v_slug, name = v_name, category = v_cat,
 tagline = nullif(trim(coalesce(p_data ->> 'tagline','')),''),
 description = nullif(trim(coalesce(p_data ->> 'description','')),''),
 services = nullif(trim(coalesce(p_data ->> 'services','')),''),
 service_area = nullif(trim(coalesce(p_data ->> 'service_area','')),''),
 languages = nullif(trim(coalesce(p_data ->> 'languages','')),''),
 licence_note = nullif(trim(coalesce(p_data ->> 'licence_note','')),''),
 fees_note = nullif(trim(coalesce(p_data ->> 'fees_note','')),''),
 website_url = nullif(trim(coalesce(p_data ->> 'website_url','')),''),
 contact_email = nullif(trim(coalesce(p_data ->> 'contact_email','')),''),
 contact_phone = nullif(trim(coalesce(p_data ->> 'contact_phone','')),''),
 commission_note = nullif(trim(coalesce(p_data ->> 'commission_note','')),''),
 commission_disclosure =
 coalesce((p_data ->> 'commission_disclosure')::boolean, true),
 status = v_status,
 sort_order = coalesce(nullif(p_data ->> 'sort_order','')::int, 0),
 updated_at = now()
 where id = v_id
 returning * into v_row;
 if v_row.id is null then raise exception 'PARTNER_NOT_FOUND'; end if;
 end if;
 return jsonb_build_object('ok', true, 'id', v_row.id,
 'name', v_row.name, 'status', v_row.status);
end $$;
revoke execute on function public.partner_admin_save_partner(jsonb)
 from public, anon;
grant execute on function public.partner_admin_save_partner(jsonb)
 to authenticated;

-- 10) Admin: callback status + commission accounts
create or replace function public.partner_admin_set_callback(
 p_id uuid, p_status text, p_commission_amount numeric,
 p_commission_status text, p_admin_note text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_row public.partner_callbacks; v_partner text;
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 if p_status not in ('new','shared','contacted','in_progress',
 'converted','closed','rejected','withdrawn') then
 raise exception 'BAD_STATUS';
 end if;
 if coalesce(p_commission_status,'none') not in
 ('none','pending','approved','paid') then
 raise exception 'BAD_COMMISSION_STATUS';
 end if;
 update public.partner_callbacks set
 status = p_status,
 commission_amount = greatest(coalesce(p_commission_amount,0),0),
 commission_status = coalesce(p_commission_status,'none'),
 admin_note = nullif(trim(coalesce(p_admin_note,'')),''),
 shared_at = case when p_status in
 ('shared','contacted','in_progress','converted')
 and shared_at is null then now() else shared_at end,
 contacted_at = case when p_status in
 ('contacted','in_progress','converted')
 and contacted_at is null then now() else contacted_at end,
 closed_at = case when p_status in
 ('converted','closed','rejected','withdrawn')
 then coalesce(closed_at, now()) else null end,
 updated_at = now()
 where id = p_id
 returning * into v_row;
 if v_row.id is null then raise exception 'CALLBACK_NOT_FOUND'; end if;
 select name into v_partner from public.partner_services
 where id = v_row.partner_id;
 perform public.dvn_notify(v_row.user_id, 'Callback status update',
 coalesce(v_partner,'Partner') || ' one callback request of '
 || 'status ab: ' || p_status || '. View Partner on Services page.');
 return jsonb_build_object('ok', true, 'id', v_row.id,
 'status', v_row.status,
 'commission_amount', v_row.commission_amount,
 'commission_status', v_row.commission_status);
end $$;
revoke execute on function public.partner_admin_set_callback(
 uuid,text,numeric,text,text) from public, anon;
grant execute on function public.partner_admin_set_callback(
 uuid,text,numeric,text,text) to authenticated;

select 'Module 10 Partner Services is ready' as result;
