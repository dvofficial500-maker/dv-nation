-- DV Nation Community · Module 7
-- Referrals and City Chapters (Run once)
-- Project: DV NATION COMMUNITY (mwhkizwooqhrnrnqtjfn). New project not.
-- Module 2/3/4/5/6 SQL before ran hon then most good; this SQL additive
-- is, some delete not does.
--
-- Truth status (28 Dec 2026 live check): community_groups (public read,
-- now empty), group_members (private), referrals (private, now only
-- invite-share rows), business_profiles, consents, notifications,
-- audit_log, cities, subscription_plans from before are -- that very reuse are
-- remain. Chapters = community_groups (is_chapter=true), membership
-- + waitlist = group_members, member referral = referrals (new columns
-- judte are, old invite rows waisi did waisi). Missing only this bante
-- are: chapter_meetings, chapter_attendance, chapter_links
-- (online meeting link private, only to members).
--
-- Rules database RPCs enforce do are: chapter default max 50
-- members, one leader, weekly meeting rhythm, optional
-- one-seat-per-subcategory (seat full are then waitlist), Free plan
-- 1 chapter, paid plan 3 chapters until, referral only customer consent
-- checkbox with, status Passed -> Contacted -> Meeting -> Quote ->
-- Won/Lost, on Won deal value essential, thank-you record, givers
-- leaderboard, weekly agenda + attendance, leader tools.
-- Customer of phone only giver and to receiver is shown is, public
-- ever not. in Admin monitor also number masked is shown is.

-- 1) community_groups: chapter columns (additive)
alter table public.community_groups
 add column if not exists is_chapter boolean not null default false,
 add column if not exists leader_id uuid,
 add column if not exists created_by uuid,
 add column if not exists max_members int not null default 50,
 add column if not exists meeting_day int,
 add column if not exists meeting_time text,
 add column if not exists meeting_venue text,
 add column if not exists meeting_link text,
 add column if not exists one_seat_per_subcategory boolean not null default false,
 add column if not exists agenda jsonb not null default
 '["Welcome and 60-second intro","One member did business presentation","Referrals pass","Thank-you for closed business","Learning tip and agle hafte of plan"]'::jsonb,
 add column if not exists decided_at timestamptz,
 add column if not exists created_at timestamptz not null default now();

-- 2) group_members: membership + waitlist columns (additive)
alter table public.group_members
 add column if not exists group_id text,
 add column if not exists member_id uuid,
 add column if not exists role text not null default 'member',
 add column if not exists status text not null default 'active',
 add column if not exists sub_category text,
 add column if not exists waitlist_reason text,
 add column if not exists joined_at timestamptz,
 add column if not exists created_at timestamptz not null default now(),
 add column if not exists updated_at timestamptz not null default now();

-- 3) referrals: member-to-member referral columns (additive).
-- Old invite-share rows (status='shared') untouched stays are.
alter table public.referrals
 add column if not exists giver_id uuid,
 add column if not exists receiver_id uuid,
 add column if not exists chapter_id text,
 add column if not exists customer_name text,
 add column if not exists customer_phone text,
 add column if not exists need text,
 add column if not exists est_value bigint,
 add column if not exists deal_value bigint,
 add column if not exists consent_given boolean not null default false,
 add column if not exists consent_at timestamptz,
 add column if not exists thank_you_note text,
 add column if not exists thanked_at timestamptz,
 add column if not exists status_history jsonb not null default '[]'::jsonb,
 add column if not exists contacted_at timestamptz,
 add column if not exists meeting_at timestamptz,
 add column if not exists quote_at timestamptz,
 add column if not exists closed_at timestamptz,
 add column if not exists created_at timestamptz not null default now(),
 add column if not exists updated_at timestamptz not null default now();

-- 4) Old unknown NOT NULL columns new rows to not rokein
-- (data delete not happens, only majboori hat ti is)
do $$
declare r record;
begin
 for r in
 select table_name, column_name
 from information_schema.columns
 where table_schema = 'public'
 and table_name in ('community_groups','group_members','referrals')
 and is_nullable = 'NO'
 and column_name not in ('id','name','created_at')
 and column_default is null
 loop
 begin
 execute format('alter table public.%I alter column %I drop not null',
 r.table_name, r.column_name);
 exception when others then null;
 end;
 end loop;
end $$;

-- 5) Chapter capacity and meeting day did hadh (new columns, safe)
do $$
begin
 alter table public.community_groups
 add constraint community_groups_max_members_chk
 check (max_members between 5 and 50);
exception when duplicate_object then null;
end $$;
do $$
begin
 alter table public.community_groups
 add constraint community_groups_meeting_day_chk
 check (meeting_day is null or meeting_day between 1 and 7);
exception when duplicate_object then null;
end $$;

-- 6) Missing tables: weekly meetings + attendance
create table if not exists public.chapter_meetings (
 id uuid primary key default gen_random_uuid(),
 chapter_id text not null,
 meeting_date date not null,
 agenda jsonb not null default '[]'::jsonb,
 notes text,
 created_by uuid,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique (chapter_id, meeting_date)
);

create table if not exists public.chapter_attendance (
 id uuid primary key default gen_random_uuid(),
 meeting_id uuid not null references public.chapter_meetings(id) on delete cascade,
 chapter_id text not null,
 member_id uuid not null,
 present boolean not null default false,
 marked_by uuid,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique (meeting_id, member_id)
);

-- Online meeting link in private table: community_groups public-read
-- is, therefore link there not kept -- only chapter to members from RPC
-- is received is.
create table if not exists public.chapter_links (
 chapter_id text primary key,
 meeting_link text,
 updated_at timestamptz not null default now()
);

alter table public.chapter_meetings enable row level security;
alter table public.chapter_attendance enable row level security;
alter table public.chapter_links enable row level security;
revoke all on public.chapter_meetings from anon, authenticated;
revoke all on public.chapter_attendance from anon, authenticated;
revoke all on public.chapter_links from anon, authenticated;

create index if not exists group_members_group_idx
 on public.group_members(group_id, status);
create index if not exists group_members_member_idx
 on public.group_members(member_id, status);
do $$
begin
 create unique index group_members_one_seat_uidx
 on public.group_members(group_id, member_id)
 where status in ('active','waitlist');
exception when others then null;
end $$;
create index if not exists referrals_giver_idx
 on public.referrals(giver_id, created_at desc);
create index if not exists referrals_receiver_idx
 on public.referrals(receiver_id, created_at desc);
create index if not exists referrals_chapter_idx
 on public.referrals(chapter_id, created_at desc);
create index if not exists chapter_attendance_member_idx
 on public.chapter_attendance(member_id, present);

-- 7) Helpers (Module 3/4/5 ones only pattern, your own name with)
create or replace function public.dvn7_is_admin()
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

create or replace function public.dvn7_plan(p_uid uuid)
returns text language sql security definer
set search_path = public as $$
 select coalesce((
 select lower(coalesce(bp.plan,'free'))
 from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text) = p_uid::text
 order by bp.completeness desc nulls last limit 1
), 'free');
$$;

create or replace function public.dvn7_chapter_limit(p_plan text)
returns int language sql immutable as $$
 select case when lower(coalesce(p_plan,'free')) = 'free' then 1 else 3 end;
$$;

create or replace function public.dvn7_notify(
 p_uid uuid, p_title text, p_body text)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.notifications (user_id, title, message, type)
 values (p_uid, p_title, p_body, 'network');
 exception when others then null;
 end;
end $$;

create or replace function public.dvn7_audit(
 p_actor uuid, p_action text, p_entity text, p_id text, p_details jsonb)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.audit_log
 (actor_id, action, entity, entity_id, details)
 values (p_actor, p_action, p_entity, p_id, p_details);
 exception when others then null;
 end;
end $$;

create or replace function public.dvn7_profile(p_uid uuid)
returns jsonb language sql security definer
set search_path = public as $$
 select jsonb_build_object(
 'member_id', p_uid,
 'full_name', bp.full_name,
 'business_name', bp.business_name,
 'city', bp.city,
 'main_category', bp.main_category,
 'sub_categories', coalesce(to_jsonb(bp.sub_categories), '[]'::jsonb),
 'verification_level', coalesce(bp.verification_level,'none'),
 'completeness', coalesce(bp.completeness,0),
 'plan', lower(coalesce(bp.plan,'free')))
 from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text) = p_uid::text
 order by bp.completeness desc nulls last limit 1;
$$;

create or replace function public.dvn7_name(p_uid uuid)
returns text language sql security definer
set search_path = public as $$
 select coalesce(
 nullif(public.dvn7_profile(p_uid) ->> 'business_name',''),
 nullif(public.dvn7_profile(p_uid) ->> 'full_name',''),
 'DV Nation member');
$$;

create or replace function public.dvn7_active_count(p_chapter text)
returns int language sql security definer
set search_path = public as $$
 select count(*)::int from public.group_members
 where group_id = p_chapter and status = 'active';
$$;

create or replace function public.dvn7_my_active_chapters(p_uid uuid)
returns int language sql security definer
set search_path = public as $$
 select count(*)::int from public.group_members gm
 join public.community_groups g on g.id::text = gm.group_id
 where gm.member_id = p_uid and gm.status = 'active'
 and g.is_chapter = true and coalesce(g.status,'active') = 'active';
$$;

create or replace function public.dvn7_next_meeting(p_day int)
returns date language sql immutable as $$
 select case when p_day is null then null
 else current_date + ((p_day - extract(isodow from current_date)::int + 7) % 7)
 end;
$$;

create or replace function public.dvn7_chapter_json(p_chapter text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare g record; v_uid uuid:= auth.uid(); v_my_status text;
begin
 select * into g from public.community_groups
 where id::text = p_chapter and is_chapter = true;
 if not found then return null; end if;
 if v_uid is not null then
 select gm.status into v_my_status from public.group_members gm
 where gm.group_id = g.id::text and gm.member_id = v_uid
 and gm.status in ('active','waitlist') limit 1;
 end if;
 return jsonb_build_object(
 'id', g.id::text,
 'name', g.name,
 'description', g.description,
 'city', g.city,
 'state', g.state,
 'status', coalesce(g.status,'active'),
 'leader_id', g.leader_id,
 'leader_name', case when g.leader_id is null then null
 else public.dvn7_name(g.leader_id) end,
 'max_members', coalesce(g.max_members,50),
 'member_count', public.dvn7_active_count(g.id::text),
 'waitlist_count', (select count(*)::int from public.group_members
 where group_id = g.id::text and status = 'waitlist'),
 'meeting_day', g.meeting_day,
 'meeting_time', g.meeting_time,
 'meeting_venue', g.meeting_venue,
 -- online link only active member / leader / to admin
 'meeting_link', case
 when v_my_status = 'active' or public.dvn7_is_admin() then (
 select cl.meeting_link from public.chapter_links cl
 where cl.chapter_id = g.id::text)
 else null end,
 'one_seat_per_subcategory', coalesce(g.one_seat_per_subcategory,false),
 'agenda', coalesce(g.agenda,'[]'::jsonb),
 'next_meeting_date', public.dvn7_next_meeting(g.meeting_day),
 'created_at', g.created_at,
 'my_status', v_my_status,
 'my_role', case when v_uid is null then null else (
 select gm.role from public.group_members gm
 where gm.group_id = g.id::text and gm.member_id = v_uid
 and gm.status = 'active' limit 1) end
);
end $$;

-- from Waitlist seat empty happen only first eligible member promote
create or replace function public.dvn7_promote_waitlist(p_chapter text)
returns int language plpgsql security definer
set search_path = public as $$
declare
 g record; cand record; v_promoted int:= 0;
begin
 select * into g from public.community_groups
 where id::text = p_chapter and is_chapter = true;
 if not found or coalesce(g.status,'active') <> 'active' then
 return 0;
 end if;
 loop
 exit when public.dvn7_active_count(p_chapter) >= coalesce(g.max_members,50);
 select gm.* into cand
 from public.group_members gm
 where gm.group_id = p_chapter and gm.status = 'waitlist'
 and public.dvn7_my_active_chapters(gm.member_id)
 < public.dvn7_chapter_limit(public.dvn7_plan(gm.member_id))
 and (not coalesce(g.one_seat_per_subcategory,false)
 or not exists (
 select 1 from public.group_members a
 where a.group_id = p_chapter and a.status = 'active'
 and lower(coalesce(a.sub_category,''))
 = lower(coalesce(gm.sub_category,''))))
 order by gm.created_at asc limit 1;
 exit when not found;
 update public.group_members
 set status = 'active', waitlist_reason = null,
 joined_at = now(), updated_at = now()
 where id = cand.id;
 v_promoted:= v_promoted + 1;
 perform public.dvn7_notify(cand.member_id,
 'Chapter seat receive went',
 coalesce(g.name,'Chapter') || ' in your seat firm is done. Next in weekly meeting are received are.');
 perform public.dvn7_audit(cand.member_id, 'chapter_waitlist_promoted',
 'chapter', p_chapter, jsonb_build_object('member_id', cand.member_id));
 end loop;
 return v_promoted;
end $$;

-- 8) Chapters list (public safe fields; on login my_status also)
create or replace function public.chapter_list()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_out jsonb;
begin
 select coalesce(jsonb_agg(public.dvn7_chapter_json(g.id::text)
 order by g.city, g.name), '[]'::jsonb)
 into v_out
 from public.community_groups g
 where g.is_chapter = true and coalesce(g.status,'active') = 'active';
 return v_out;
end $$;

-- 9) My network: plan, limit, my chapters, referrals, stats
create or replace function public.my_network()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 v_plan text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 v_plan:= public.dvn7_plan(v_uid);
 return jsonb_build_object(
 'plan', v_plan,
 'chapter_limit', public.dvn7_chapter_limit(v_plan),
 'active_chapters', public.dvn7_my_active_chapters(v_uid),
 'profile', public.dvn7_profile(v_uid),
 'my_chapters', coalesce((
 select jsonb_agg(x order by x ->> 'name')
 from (
 select public.dvn7_chapter_json(gm.group_id)
 || jsonb_build_object(
 'my_sub_category', gm.sub_category,
 'waitlist_reason', gm.waitlist_reason,
 'waitlist_position', case when gm.status = 'waitlist' then (
 select count(*)::int + 1 from public.group_members w
 where w.group_id = gm.group_id and w.status = 'waitlist'
 and w.created_at < gm.created_at) else null end)
 as x
 from public.group_members gm
 join public.community_groups g on g.id::text = gm.group_id
 where gm.member_id = v_uid
 and gm.status in ('active','waitlist')
 and g.is_chapter = true
) s), '[]'::jsonb),
 'referrals_given', coalesce((
 select jsonb_agg(public.dvn7_referral_json(r.id::text)
 order by r.created_at desc)
 from public.referrals r where r.giver_id = v_uid), '[]'::jsonb),
 'referrals_received', coalesce((
 select jsonb_agg(public.dvn7_referral_json(r.id::text)
 order by r.created_at desc)
 from public.referrals r where r.receiver_id = v_uid), '[]'::jsonb),
 'stats', jsonb_build_object(
 'given', (select count(*)::int from public.referrals where giver_id = v_uid),
 'received', (select count(*)::int from public.referrals where receiver_id = v_uid),
 'won_as_receiver', (select count(*)::int from public.referrals
 where receiver_id = v_uid and status = 'won'),
 'won_value_as_receiver', (select coalesce(sum(deal_value),0)::bigint
 from public.referrals
 where receiver_id = v_uid and status = 'won'),
 'won_from_my_referrals', (select count(*)::int from public.referrals
 where giver_id = v_uid and status = 'won'),
 'won_value_from_my_referrals', (select coalesce(sum(deal_value),0)::bigint
 from public.referrals
 where giver_id = v_uid and status = 'won'),
 'thank_yous_received', (select count(*)::int from public.referrals
 where giver_id = v_uid and thanked_at is not null)
)
);
end $$;

create or replace function public.dvn7_referral_json(p_referral text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare r record; v_uid uuid:= auth.uid();
begin
 select * into r from public.referrals where id::text = p_referral;
 if not found then return null; end if;
 return jsonb_build_object(
 'id', r.id::text,
 'giver_id', r.giver_id,
 'giver_name', public.dvn7_name(r.giver_id),
 'receiver_id', r.receiver_id,
 'receiver_name', public.dvn7_name(r.receiver_id),
 'chapter_id', r.chapter_id,
 'chapter_name', (select g.name from public.community_groups g
 where g.id::text = r.chapter_id),
 'customer_name', r.customer_name,
 -- customer phone only giver / to receiver; remaining all to masked
 'customer_phone', case
 when v_uid is not null and v_uid in (r.giver_id, r.receiver_id)
 then r.customer_phone
 when r.customer_phone is null then null
 else left(r.customer_phone,2) || '******' || right(r.customer_phone,2)
 end,
 'need', r.need,
 'est_value', r.est_value,
 'deal_value', r.deal_value,
 'status', r.status,
 'consent_given', coalesce(r.consent_given,false),
 'thank_you_note', r.thank_you_note,
 'thanked_at', r.thanked_at,
 'status_history', coalesce(r.status_history,'[]'::jsonb),
 'created_at', r.created_at,
 'closed_at', r.closed_at,
 'updated_at', r.updated_at
);
end $$;

-- 10) Chapter detail: members, agenda, attendance, leaderboard, waitlist
create or replace function public.chapter_detail(p_chapter text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 v_ch jsonb:= public.dvn7_chapter_json(p_chapter);
 v_is_leader boolean:= false;
 v_next date;
begin
 if v_ch is null then raise exception 'CHAPTER_NOT_FOUND'; end if;
 v_next:= (v_ch ->> 'next_meeting_date')::date;
 if v_uid is not null then
 v_is_leader:= public.dvn7_is_admin() or exists (
 select 1 from public.group_members
 where group_id = p_chapter and member_id = v_uid
 and status = 'active' and role = 'leader');
 end if;
 return v_ch || jsonb_build_object(
 'is_leader', v_is_leader,
 'login_required_for_members', v_uid is null,
 'members', case when v_uid is null then '[]'::jsonb else coalesce((
 select jsonb_agg(m order by
 case when m ->> 'role' = 'leader' then 0 else 1 end,
 m ->> 'business_name')
 from (
 select coalesce(public.dvn7_profile(gm.member_id),
 jsonb_build_object('member_id', gm.member_id,
 'business_name','DV Nation member'))
 || jsonb_build_object(
 'role', gm.role,
 'sub_category', gm.sub_category,
 'joined_at', gm.joined_at,
 'attendance_present', (
 select count(*)::int from public.chapter_attendance a
 where a.chapter_id = p_chapter
 and a.member_id = gm.member_id and a.present),
 'attendance_total', (
 select count(*)::int from public.chapter_meetings mt
 where mt.chapter_id = p_chapter
 and mt.meeting_date <= current_date))
 as m
 from public.group_members gm
 where gm.group_id = p_chapter and gm.status = 'active'
) s), '[]'::jsonb) end,
 'seats_taken', case when v_uid is null then '[]'::jsonb else coalesce((
 select jsonb_agg(distinct gm.sub_category)
 from public.group_members gm
 where gm.group_id = p_chapter and gm.status = 'active'
 and gm.sub_category is not null), '[]'::jsonb) end,
 'waitlist', case when not v_is_leader then '[]'::jsonb else coalesce((
 select jsonb_agg(w order by w ->> 'created_at')
 from (
 select coalesce(public.dvn7_profile(gm.member_id),
 jsonb_build_object('member_id', gm.member_id,
 'business_name','DV Nation member'))
 || jsonb_build_object(
 'sub_category', gm.sub_category,
 'waitlist_reason', gm.waitlist_reason,
 'created_at', gm.created_at)
 as w
 from public.group_members gm
 where gm.group_id = p_chapter and gm.status = 'waitlist'
) s), '[]'::jsonb) end,
 'next_meeting', jsonb_build_object(
 'date', v_next,
 'agenda', coalesce((
 select mt.agenda from public.chapter_meetings mt
 where mt.chapter_id = p_chapter and mt.meeting_date = v_next
 and jsonb_array_length(coalesce(mt.agenda,'[]'::jsonb)) > 0),
 v_ch -> 'agenda'),
 'notes', (select mt.notes from public.chapter_meetings mt
 where mt.chapter_id = p_chapter and mt.meeting_date = v_next)),
 'recent_meetings', case when v_uid is null then '[]'::jsonb else coalesce((
 select jsonb_agg(x order by x ->> 'meeting_date' desc)
 from (
 select jsonb_build_object(
 'meeting_date', mt.meeting_date,
 'agenda', mt.agenda,
 'notes', mt.notes,
 'present_count', (select count(*)::int
 from public.chapter_attendance a
 where a.meeting_id = mt.id and a.present),
 'my_present', (select a.present
 from public.chapter_attendance a
 where a.meeting_id = mt.id
 and a.member_id = v_uid))
 as x
 from public.chapter_meetings mt
 where mt.chapter_id = p_chapter
 order by mt.meeting_date desc limit 8
) s), '[]'::jsonb) end,
 'leaderboard', case when v_uid is null then '[]'::jsonb
 else public.givers_leaderboard(p_chapter, null) end,
 -- leader of attendance buttons did maujooda state (last meeting)
 'attendance_date', coalesce((
 select max(mt.meeting_date) from public.chapter_meetings mt
 where mt.chapter_id = p_chapter and mt.meeting_date <= current_date),
 v_next),
 'attendance_map', case when not v_is_leader then '{}'::jsonb else coalesce((
 select jsonb_object_agg(a.member_id::text, a.present)
 from public.chapter_attendance a
 join public.chapter_meetings mt on mt.id = a.meeting_id
 where mt.chapter_id = p_chapter
 and mt.meeting_date = coalesce((
 select max(m2.meeting_date) from public.chapter_meetings m2
 where m2.chapter_id = p_chapter
 and m2.meeting_date <= current_date), v_next)),
 '{}'::jsonb) end
);
end $$;

-- 11) Givers leaderboard (chapter-wise or overall, months according to)
create or replace function public.givers_leaderboard(
 p_chapter text default null, p_month text default null)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_from date:= coalesce(
 (case when p_month ~ '^[0-9]{4}-[0-9]{2}$'
 then (p_month || '-01')::date end),
 date_trunc('month', current_date)::date);
 v_to date:= (v_from + interval '1 month')::date;
begin
 if auth.uid() is null then raise exception 'LOGIN_REQUIRED'; end if;
 return coalesce((
 select jsonb_agg(x order by (x ->> 'won_value')::bigint desc,
 (x ->> 'given')::int desc,
 (x ->> 'won')::int desc)
 from (
 select jsonb_build_object(
 'member_id', r.giver_id,
 'name', public.dvn7_name(r.giver_id),
 'business_name', public.dvn7_profile(r.giver_id) ->> 'business_name',
 'city', public.dvn7_profile(r.giver_id) ->> 'city',
 'given', count(*)::int,
 'won', count(*) filter (where r.status = 'won'
 and r.closed_at >= v_from and r.closed_at < v_to)::int,
 'won_value', coalesce(sum(r.deal_value) filter (
 where r.status = 'won'
 and r.closed_at >= v_from and r.closed_at < v_to),0)::bigint,
 'thank_yous', count(*) filter (where r.thanked_at is not null)::int)
 as x
 from public.referrals r
 where r.giver_id is not null
 and r.created_at >= v_from and r.created_at < v_to
 and (p_chapter is null or r.chapter_id = p_chapter)
 group by r.giver_id
 order by coalesce(sum(r.deal_value) filter (
 where r.status = 'won'
 and r.closed_at >= v_from and r.closed_at < v_to),0) desc,
 count(*) desc
 limit 25
) s), '[]'::jsonb);
end $$;

-- 12) Chapter join: capacity / one-seat / plan limit, otherwise waitlist
create or replace function public.chapter_join(
 p_chapter text, p_sub_category text default null)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 g record; v_profile jsonb; v_sub text;
 v_status text:= 'active'; v_reason text:= null; v_pos int;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into g from public.community_groups
 where id::text = p_chapter and is_chapter = true;
 if not found then raise exception 'CHAPTER_NOT_FOUND'; end if;
 if coalesce(g.status,'active') <> 'active' then
 raise exception 'CHAPTER_NOT_ACTIVE';
 end if;
 v_profile:= public.dvn7_profile(v_uid);
 if v_profile is null then raise exception 'PROFILE_REQUIRED'; end if;
 if exists (select 1 from public.group_members
 where group_id = p_chapter and member_id = v_uid
 and status = 'active') then
 raise exception 'ALREADY_MEMBER';
 end if;
 if exists (select 1 from public.group_members
 where group_id = p_chapter and member_id = v_uid
 and status = 'waitlist') then
 raise exception 'ALREADY_WAITLIST';
 end if;
 v_sub:= coalesce(nullif(trim(p_sub_category),''),
 nullif(v_profile -> 'sub_categories' ->> 0,''),
 nullif(v_profile ->> 'main_category',''));
 if v_sub is null then raise exception 'SUB_CATEGORY_REQUIRED'; end if;

 if public.dvn7_active_count(p_chapter) >= coalesce(g.max_members,50) then
 v_status:= 'waitlist'; v_reason:= 'chapter_full';
 elsif coalesce(g.one_seat_per_subcategory,false) and exists (
 select 1 from public.group_members
 where group_id = p_chapter and status = 'active'
 and lower(coalesce(sub_category,'')) = lower(v_sub)) then
 v_status:= 'waitlist'; v_reason:= 'seat_taken';
 elsif public.dvn7_my_active_chapters(v_uid)
 >= public.dvn7_chapter_limit(public.dvn7_plan(v_uid)) then
 raise exception 'PLAN_CHAPTER_LIMIT';
 end if;

 insert into public.group_members
 (group_id, member_id, role, status, sub_category, waitlist_reason, joined_at)
 values (p_chapter, v_uid, 'member', v_status, v_sub, v_reason,
 case when v_status = 'active' then now() end)
 on conflict do nothing;

 if v_status = 'waitlist' then
 select count(*)::int into v_pos from public.group_members
 where group_id = p_chapter and status = 'waitlist'
 and created_at <= (select created_at from public.group_members
 where group_id = p_chapter and member_id = v_uid
 and status = 'waitlist' limit 1);
 end if;
 if g.leader_id is not null and g.leader_id <> v_uid then
 perform public.dvn7_notify(g.leader_id,
 case when v_status = 'active' then 'in Chapter new member'
 else 'in Chapter waitlist new name' end,
 public.dvn7_name(v_uid) || ' · ' || v_sub || ' · ' ||
 coalesce(g.name,'Chapter'));
 end if;
 perform public.dvn7_audit(v_uid,
 case when v_status = 'active' then 'chapter_joined'
 else 'chapter_waitlisted' end,
 'chapter', p_chapter,
 jsonb_build_object('sub_category', v_sub, 'reason', v_reason));
 return jsonb_build_object('status', v_status, 'reason', v_reason,
 'waitlist_position', v_pos,
 'chapter', public.dvn7_chapter_json(p_chapter));
end $$;

create or replace function public.chapter_leave(p_chapter text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); g record;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into g from public.community_groups
 where id::text = p_chapter and is_chapter = true;
 if not found then raise exception 'CHAPTER_NOT_FOUND'; end if;
 if g.leader_id = v_uid then raise exception 'LEADER_CANNOT_LEAVE'; end if;
 update public.group_members
 set status = 'left', updated_at = now()
 where group_id = p_chapter and member_id = v_uid
 and status in ('active','waitlist');
 if not found then raise exception 'NOT_MEMBER'; end if;
 perform public.dvn7_promote_waitlist(p_chapter);
 perform public.dvn7_audit(v_uid, 'chapter_left', 'chapter', p_chapter, '{}'::jsonb);
 return jsonb_build_object('status','left',
 'chapter', public.dvn7_chapter_json(p_chapter));
end $$;

-- 13) New chapter request (member leader will become, admin will approve)
create or replace function public.chapter_create_request(
 p_name text, p_city text, p_state text, p_description text,
 p_meeting_day int, p_meeting_time text, p_meeting_venue text,
 p_one_seat boolean default false)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_id text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if public.dvn7_profile(v_uid) is null then
 raise exception 'PROFILE_REQUIRED';
 end if;
 if char_length(trim(coalesce(p_name,''))) < 5 then
 raise exception 'NAME_TOO_SHORT';
 end if;
 if trim(coalesce(p_city,'')) = '' then raise exception 'CITY_REQUIRED'; end if;
 if p_meeting_day is null or p_meeting_day not between 1 and 7 then
 raise exception 'MEETING_DAY_REQUIRED';
 end if;
 if exists (select 1 from public.community_groups
 where is_chapter = true and created_by = v_uid
 and coalesce(status,'active') = 'pending') then
 raise exception 'ALREADY_PENDING';
 end if;
 insert into public.community_groups
 (name, description, city, state, visibility, status, is_chapter,
 leader_id, created_by, max_members, meeting_day, meeting_time,
 meeting_venue, one_seat_per_subcategory)
 values (trim(p_name), nullif(trim(coalesce(p_description,'')),''),
 trim(p_city), nullif(trim(coalesce(p_state,'')),''),
 'public', 'pending', true, v_uid, v_uid, 50,
 p_meeting_day, nullif(trim(coalesce(p_meeting_time,'')),''),
 nullif(trim(coalesce(p_meeting_venue,'')),''),
 coalesce(p_one_seat,false))
 returning id::text into v_id;
 perform public.dvn7_audit(v_uid, 'chapter_requested', 'chapter', v_id,
 jsonb_build_object('name', trim(p_name), 'city', trim(p_city)));
 return jsonb_build_object('status','pending','chapter_id', v_id);
end $$;

-- 14) Referral receiver search (public profile + chapter partner)
create or replace function public.referral_recipients(p_query text default '')
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_q text:= lower(trim(coalesce(p_query,'')));
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 return coalesce((
 select jsonb_agg(x order by x ->> 'business_name')
 from (
 select distinct on (uid) public.dvn7_profile(uid)
 || jsonb_build_object('member_id', uid) as x
 from (
 select coalesce(bp.owner_id, bp.user_id::text::uuid) as uid
 from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text) <> v_uid::text
 and (
 (bp.is_public = true and coalesce(bp.completeness,0) >= 60
 and coalesce(bp.status,'approved') = 'approved')
 or exists (
 select 1 from public.group_members me
 join public.group_members them
 on them.group_id = me.group_id
 where me.member_id = v_uid and me.status = 'active'
 and them.member_id::text
 = coalesce(bp.owner_id::text, bp.user_id::text)
 and them.status = 'active'))
 and (v_q = '' or lower(coalesce(bp.business_name,'') || ' ' ||
 coalesce(bp.full_name,'') || ' ' || coalesce(bp.city,'') ||
 ' ' || coalesce(bp.main_category,'')) like '%' || v_q || '%')
 limit 60
) ids
 where uid is not null
 limit 20
) s), '[]'::jsonb);
end $$;

-- 15) Give a referral: customer consent checkbox essential, consent log happens is
create or replace function public.referral_give(
 p_receiver uuid, p_chapter text, p_customer_name text,
 p_customer_phone text, p_need text, p_est_value bigint,
 p_consent boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 v_phone text:= right(regexp_replace(coalesce(p_customer_phone,''), '\D', '', 'g'), 10);
 v_id text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if public.dvn7_profile(v_uid) is null then
 raise exception 'PROFILE_REQUIRED';
 end if;
 if p_receiver is null or p_receiver = v_uid then
 raise exception 'RECEIVER_REQUIRED';
 end if;
 if public.dvn7_profile(p_receiver) is null then
 raise exception 'RECEIVER_NOT_FOUND';
 end if;
 if coalesce(p_consent,false) is not true then
 raise exception 'CONSENT_REQUIRED';
 end if;
 if char_length(trim(coalesce(p_customer_name,''))) < 2 then
 raise exception 'CUSTOMER_NAME_REQUIRED';
 end if;
 if v_phone!~ '^[6-9][0-9]{9}$' then raise exception 'PHONE_INVALID'; end if;
 if char_length(trim(coalesce(p_need,''))) < 10 then
 raise exception 'NEED_TOO_SHORT';
 end if;
 if p_chapter is not null and trim(p_chapter) <> '' then
 if not exists (select 1 from public.group_members
 where group_id = p_chapter and member_id = v_uid
 and status = 'active') then
 raise exception 'NOT_CHAPTER_MEMBER';
 end if;
 if not exists (select 1 from public.group_members
 where group_id = p_chapter and member_id = p_receiver
 and status = 'active') then
 raise exception 'RECEIVER_NOT_IN_CHAPTER';
 end if;
 else
 p_chapter:= null;
 end if;

 insert into public.referrals
 (giver_id, receiver_id, chapter_id, customer_name, customer_phone,
 need, est_value, status, consent_given, consent_at, status_history)
 values (v_uid, p_receiver, p_chapter, trim(p_customer_name), v_phone,
 trim(p_need), nullif(p_est_value,0), 'passed', true, now(),
 jsonb_build_array(jsonb_build_object(
 'status','passed','at', now(), 'by', v_uid)))
 returning id::text into v_id;

 begin
 insert into public.consents
 (owner_id, consent_type, granted, text_version, subject_member_id, reason)
 values (v_uid, 'referral_customer_contact', true, 'module7-v1',
 p_receiver,
 'Referral customer contact share: ' || trim(p_customer_name) ||
 ' (customer permission checkbox tick happened)');
 exception when others then null;
 end;

 perform public.dvn7_notify(p_receiver, 'New referral received',
 public.dvn7_name(v_uid) || ' ne you one referral gave: ' ||
 trim(p_customer_name) || ' — ' || left(trim(p_need), 90));
 perform public.dvn7_audit(v_uid, 'referral_passed', 'referral', v_id,
 jsonb_build_object('receiver_id', p_receiver, 'chapter_id', p_chapter));
 return public.dvn7_referral_json(v_id);
end $$;

-- 16) Referral status: Passed -> Contacted -> Meeting -> Quote -> Won/Lost
create or replace function public.referral_update_status(
 p_referral text, p_status text, p_deal_value bigint default null,
 p_note text default null)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); r record;
 v_rank jsonb:= '{"passed":1,"contacted":2,"meeting":3,"quote":4,"won":5,"lost":5}'::jsonb;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into r from public.referrals where id::text = p_referral;
 if not found or r.giver_id is null then
 raise exception 'REFERRAL_NOT_FOUND';
 end if;
 if r.receiver_id <> v_uid then raise exception 'NOT_RECEIVER'; end if;
 if p_status not in ('contacted','meeting','quote','won','lost') then
 raise exception 'BAD_STATUS';
 end if;
 if r.status in ('won','lost') then raise exception 'ALREADY_CLOSED'; end if;
 if (v_rank ->> p_status)::int <= (v_rank ->> r.status)::int then
 raise exception 'STATUS_BACKWARD';
 end if;
 if p_status = 'won' and coalesce(p_deal_value,0) <= 0 then
 raise exception 'DEAL_VALUE_REQUIRED';
 end if;

 update public.referrals set
 status = p_status,
 deal_value = case when p_status = 'won' then p_deal_value
 else deal_value end,
 contacted_at = case when p_status = 'contacted' then now()
 else contacted_at end,
 meeting_at = case when p_status = 'meeting' then now()
 else meeting_at end,
 quote_at = case when p_status = 'quote' then now() else quote_at end,
 closed_at = case when p_status in ('won','lost') then now()
 else closed_at end,
 status_history = coalesce(status_history,'[]'::jsonb)
 || jsonb_build_object('status', p_status, 'at', now(),
 'by', v_uid, 'note', nullif(trim(coalesce(p_note,'')),''),
 'deal_value', case when p_status = 'won'
 then p_deal_value end),
 updated_at = now()
 where id::text = p_referral;

 perform public.dvn7_notify(r.giver_id,
 case p_status
 when 'won' then 'Your referral deal is done'
 when 'lost' then 'Referral deal not happened'
 else 'Referral update' end,
 public.dvn7_name(v_uid) || ' · ' || coalesce(r.customer_name,'Customer') ||
 ' · status: ' || initcap(p_status) ||
 case when p_status = 'won'
 then ' · deal value ₹' || to_char(p_deal_value,'FM99,99,99,999')
 else '' end);
 perform public.dvn7_audit(v_uid, 'referral_' || p_status,
 'referral', p_referral,
 jsonb_build_object('deal_value', p_deal_value));
 return public.dvn7_referral_json(p_referral);
end $$;

-- 17) Thank-you for closed business (receiver -> giver, Won after)
create or replace function public.referral_thank_you(
 p_referral text, p_note text default null)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); r record; v_note text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into r from public.referrals where id::text = p_referral;
 if not found or r.giver_id is null then
 raise exception 'REFERRAL_NOT_FOUND';
 end if;
 if r.receiver_id <> v_uid then raise exception 'NOT_RECEIVER'; end if;
 if r.status <> 'won' then raise exception 'THANK_YOU_AFTER_WON'; end if;
 v_note:= coalesce(nullif(trim(coalesce(p_note,'')),''),
 'Thank you for closed business! Your from referral deal firm happened.');
 update public.referrals
 set thank_you_note = left(v_note, 500), thanked_at = now(),
 updated_at = now()
 where id::text = p_referral;
 perform public.dvn7_notify(r.giver_id, 'Thank-you received',
 public.dvn7_name(v_uid) || ': ' || left(v_note, 140));
 perform public.dvn7_audit(v_uid, 'referral_thank_you',
 'referral', p_referral, '{}'::jsonb);
 return public.dvn7_referral_json(p_referral);
end $$;

-- 18) Leader tools: settings, agenda/meeting, attendance, waitlist, members
create or replace function public.dvn7_require_leader(p_chapter text)
returns void language plpgsql security definer
set search_path = public as $$
begin
 if auth.uid() is null then raise exception 'LOGIN_REQUIRED'; end if;
 if public.dvn7_is_admin() then return; end if;
 if not exists (select 1 from public.group_members
 where group_id = p_chapter and member_id = auth.uid()
 and status = 'active' and role = 'leader') then
 raise exception 'LEADER_ONLY';
 end if;
end $$;

create or replace function public.chapter_settings_update(
 p_chapter text, p_max_members int, p_meeting_day int,
 p_meeting_time text, p_meeting_venue text, p_meeting_link text,
 p_one_seat boolean, p_agenda jsonb, p_description text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid();
begin
 perform public.dvn7_require_leader(p_chapter);
 if p_max_members is not null and p_max_members not between 5 and 50 then
 raise exception 'MAX_MEMBERS_RANGE';
 end if;
 if p_max_members is not null
 and p_max_members < public.dvn7_active_count(p_chapter) then
 raise exception 'MAX_BELOW_CURRENT';
 end if;
 if p_meeting_day is not null and p_meeting_day not between 1 and 7 then
 raise exception 'MEETING_DAY_REQUIRED';
 end if;
 update public.community_groups set
 max_members = coalesce(p_max_members, max_members),
 meeting_day = coalesce(p_meeting_day, meeting_day),
 meeting_time = nullif(trim(coalesce(p_meeting_time,'')),''),
 meeting_venue = nullif(trim(coalesce(p_meeting_venue,'')),''),
 one_seat_per_subcategory = coalesce(p_one_seat, one_seat_per_subcategory),
 agenda = case when p_agenda is not null
 and jsonb_typeof(p_agenda) = 'array'
 and jsonb_array_length(p_agenda) between 1 and 12
 then p_agenda else agenda end,
 description = nullif(trim(coalesce(p_description,'')),'')
 where id::text = p_chapter and is_chapter = true;
 if not found then raise exception 'CHAPTER_NOT_FOUND'; end if;
 -- online link in private table (in public table ever not)
 insert into public.chapter_links (chapter_id, meeting_link)
 values (p_chapter, nullif(trim(coalesce(p_meeting_link,'')),''))
 on conflict (chapter_id) do update set
 meeting_link = excluded.meeting_link, updated_at = now();
 perform public.dvn7_promote_waitlist(p_chapter);
 perform public.dvn7_audit(v_uid, 'chapter_settings_updated',
 'chapter', p_chapter, '{}'::jsonb);
 return public.chapter_detail(p_chapter);
end $$;

create or replace function public.meeting_save(
 p_chapter text, p_meeting_date date, p_agenda jsonb, p_notes text)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 perform public.dvn7_require_leader(p_chapter);
 if p_meeting_date is null then raise exception 'MEETING_DATE_REQUIRED'; end if;
 insert into public.chapter_meetings
 (chapter_id, meeting_date, agenda, notes, created_by)
 values (p_chapter, p_meeting_date,
 coalesce(p_agenda,'[]'::jsonb),
 nullif(trim(coalesce(p_notes,'')),''), auth.uid())
 on conflict (chapter_id, meeting_date) do update set
 agenda = case when jsonb_array_length(coalesce(excluded.agenda,'[]'::jsonb)) > 0
 then excluded.agenda else chapter_meetings.agenda end,
 notes = coalesce(excluded.notes, chapter_meetings.notes),
 updated_at = now();
 perform public.dvn7_audit(auth.uid(), 'chapter_meeting_saved',
 'chapter', p_chapter,
 jsonb_build_object('meeting_date', p_meeting_date));
 return public.chapter_detail(p_chapter);
end $$;

create or replace function public.attendance_mark(
 p_chapter text, p_meeting_date date, p_member uuid, p_present boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_meeting uuid;
begin
 perform public.dvn7_require_leader(p_chapter);
 if p_meeting_date is null then raise exception 'MEETING_DATE_REQUIRED'; end if;
 if not exists (select 1 from public.group_members
 where group_id = p_chapter and member_id = p_member
 and status = 'active') then
 raise exception 'NOT_MEMBER';
 end if;
 insert into public.chapter_meetings (chapter_id, meeting_date, created_by)
 values (p_chapter, p_meeting_date, auth.uid())
 on conflict (chapter_id, meeting_date) do update set updated_at = now()
 returning id into v_meeting;
 insert into public.chapter_attendance
 (meeting_id, chapter_id, member_id, present, marked_by)
 values (v_meeting, p_chapter, p_member, coalesce(p_present,false), auth.uid())
 on conflict (meeting_id, member_id) do update set
 present = excluded.present, marked_by = excluded.marked_by,
 updated_at = now();
 return jsonb_build_object('meeting_date', p_meeting_date,
 'member_id', p_member,
 'present', coalesce(p_present,false));
end $$;

create or replace function public.waitlist_decide(
 p_chapter text, p_member uuid, p_action text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare g record; cand record;
begin
 perform public.dvn7_require_leader(p_chapter);
 select * into g from public.community_groups
 where id::text = p_chapter and is_chapter = true;
 if not found then raise exception 'CHAPTER_NOT_FOUND'; end if;
 select * into cand from public.group_members
 where group_id = p_chapter and member_id = p_member and status = 'waitlist';
 if not found then raise exception 'NOT_WAITLIST'; end if;
 if p_action = 'remove' then
 update public.group_members set status = 'removed', updated_at = now()
 where id = cand.id;
 elsif p_action = 'promote' then
 if public.dvn7_active_count(p_chapter) >= coalesce(g.max_members,50) then
 raise exception 'CHAPTER_FULL';
 end if;
 if coalesce(g.one_seat_per_subcategory,false) and exists (
 select 1 from public.group_members
 where group_id = p_chapter and status = 'active'
 and lower(coalesce(sub_category,''))
 = lower(coalesce(cand.sub_category,''))) then
 raise exception 'SEAT_TAKEN';
 end if;
 if public.dvn7_my_active_chapters(p_member)
 >= public.dvn7_chapter_limit(public.dvn7_plan(p_member)) then
 raise exception 'PLAN_CHAPTER_LIMIT';
 end if;
 update public.group_members
 set status = 'active', waitlist_reason = null,
 joined_at = now(), updated_at = now()
 where id = cand.id;
 perform public.dvn7_notify(p_member, 'Chapter seat receive went',
 coalesce(g.name,'Chapter') || ' in your seat firm is done.');
 else
 raise exception 'BAD_ACTION';
 end if;
 perform public.dvn7_audit(auth.uid(), 'chapter_waitlist_' || p_action,
 'chapter', p_chapter, jsonb_build_object('member_id', p_member));
 return public.chapter_detail(p_chapter);
end $$;

create or replace function public.chapter_member_remove(
 p_chapter text, p_member uuid)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare g record;
begin
 perform public.dvn7_require_leader(p_chapter);
 select * into g from public.community_groups
 where id::text = p_chapter and is_chapter = true;
 if not found then raise exception 'CHAPTER_NOT_FOUND'; end if;
 if g.leader_id = p_member then raise exception 'LEADER_CANNOT_REMOVE'; end if;
 update public.group_members set status = 'removed', updated_at = now()
 where group_id = p_chapter and member_id = p_member
 and status in ('active','waitlist');
 if not found then raise exception 'NOT_MEMBER'; end if;
 perform public.dvn7_notify(p_member, 'Chapter membership update',
 coalesce(g.name,'Chapter') ||
 ' from your membership leader ne closed did is. Question are then from support matter.');
 perform public.dvn7_promote_waitlist(p_chapter);
 perform public.dvn7_audit(auth.uid(), 'chapter_member_removed',
 'chapter', p_chapter, jsonb_build_object('member_id', p_member));
 return public.chapter_detail(p_chapter);
end $$;

create or replace function public.chapter_leader_transfer(
 p_chapter text, p_member uuid)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare g record;
begin
 perform public.dvn7_require_leader(p_chapter);
 select * into g from public.community_groups
 where id::text = p_chapter and is_chapter = true;
 if not found then raise exception 'CHAPTER_NOT_FOUND'; end if;
 if not exists (select 1 from public.group_members
 where group_id = p_chapter and member_id = p_member
 and status = 'active') then
 raise exception 'NOT_MEMBER';
 end if;
 update public.group_members set role = 'member', updated_at = now()
 where group_id = p_chapter and role = 'leader' and status = 'active';
 update public.group_members set role = 'leader', updated_at = now()
 where group_id = p_chapter and member_id = p_member and status = 'active';
 update public.community_groups set leader_id = p_member
 where id::text = p_chapter;
 perform public.dvn7_notify(p_member, 'You chapter leader ban went',
 coalesce(g.name,'Chapter') ||
 ' did leadership ab your near is — weekly meeting, agenda and attendance you sambhaloge.');
 perform public.dvn7_audit(auth.uid(), 'chapter_leader_transferred',
 'chapter', p_chapter, jsonb_build_object('new_leader', p_member));
 return public.chapter_detail(p_chapter);
end $$;

-- 19) Admin: status, overview, chapter approve/create, member search
create or replace function public.network_module7_status()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn7_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 return jsonb_build_object(
 'chapters_active', (select count(*)::int from public.community_groups
 where is_chapter = true
 and coalesce(status,'active') = 'active'),
 'chapters_pending', (select count(*)::int from public.community_groups
 where is_chapter = true and status = 'pending'),
 'members_active', (select count(*)::int from public.group_members gm
 join public.community_groups g
 on g.id::text = gm.group_id
 where g.is_chapter = true and gm.status = 'active'),
 'waitlist_total', (select count(*)::int from public.group_members gm
 join public.community_groups g
 on g.id::text = gm.group_id
 where g.is_chapter = true and gm.status = 'waitlist'),
 'referrals_total', (select count(*)::int from public.referrals
 where giver_id is not null),
 'referrals_open', (select count(*)::int from public.referrals
 where giver_id is not null
 and status in ('passed','contacted','meeting','quote')),
 'referrals_won', (select count(*)::int from public.referrals
 where giver_id is not null and status = 'won'),
 'won_value_total', (select coalesce(sum(deal_value),0)::bigint
 from public.referrals
 where giver_id is not null and status = 'won'),
 'meetings_total', (select count(*)::int from public.chapter_meetings),
 'attendance_present', (select count(*)::int from public.chapter_attendance
 where present)
);
end $$;

create or replace function public.admin_network_overview()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn7_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 return jsonb_build_object(
 'pending_chapters', coalesce((
 select jsonb_agg(public.dvn7_chapter_json(g.id::text)
 || jsonb_build_object(
 'creator_name', public.dvn7_name(g.created_by),
 'creator_profile', public.dvn7_profile(g.created_by))
 order by g.created_at)
 from public.community_groups g
 where g.is_chapter = true and g.status = 'pending'), '[]'::jsonb),
 'chapters', coalesce((
 select jsonb_agg(public.dvn7_chapter_json(g.id::text)
 order by g.city, g.name)
 from public.community_groups g
 where g.is_chapter = true
 and coalesce(g.status,'active') in ('active','paused')), '[]'::jsonb),
 'recent_referrals', coalesce((
 select jsonb_agg(public.dvn7_referral_json(r.id::text)
 order by r.created_at desc)
 from (select id, created_at from public.referrals
 where giver_id is not null
 order by created_at desc limit 30) r), '[]'::jsonb),
 'top_givers', public.givers_leaderboard(null, null)
);
end $$;

create or replace function public.admin_chapter_decide(
 p_chapter text, p_approve boolean, p_note text default null)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare g record; v_sub text;
begin
 if not public.dvn7_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 select * into g from public.community_groups
 where id::text = p_chapter and is_chapter = true;
 if not found then raise exception 'CHAPTER_NOT_FOUND'; end if;
 if coalesce(g.status,'active') <> 'pending' then
 raise exception 'ALREADY_DECIDED';
 end if;
 if coalesce(p_approve,false) then
 if g.leader_id is not null
 and public.dvn7_my_active_chapters(g.leader_id)
 >= public.dvn7_chapter_limit(public.dvn7_plan(g.leader_id)) then
 raise exception 'PLAN_CHAPTER_LIMIT';
 end if;
 update public.community_groups
 set status = 'active', decided_at = now()
 where id::text = p_chapter;
 if g.leader_id is not null then
 v_sub:= coalesce(
 nullif(public.dvn7_profile(g.leader_id) -> 'sub_categories' ->> 0,''),
 nullif(public.dvn7_profile(g.leader_id) ->> 'main_category',''),
 'Chapter Leader');
 insert into public.group_members
 (group_id, member_id, role, status, sub_category, joined_at)
 values (p_chapter, g.leader_id, 'leader', 'active', v_sub, now())
 on conflict do nothing;
 perform public.dvn7_notify(g.leader_id, 'Chapter approve is done',
 coalesce(g.name,'Chapter') ||
 ' is live and you iske leader are. to Members invite, first weekly Keep meeting did agenda ready.');
 end if;
 else
 update public.community_groups
 set status = 'rejected', decided_at = now()
 where id::text = p_chapter;
 if g.created_by is not null then
 perform public.dvn7_notify(g.created_by, 'Chapter request update',
 coalesce(g.name,'Chapter') || ' did request now approve not happened.' ||
 case when nullif(trim(coalesce(p_note,'')),'') is not null
 then ' Wajah: ' || trim(p_note) else '' end);
 end if;
 end if;
 perform public.dvn7_audit(auth.uid(),
 case when coalesce(p_approve,false) then 'chapter_approved'
 else 'chapter_rejected' end,
 'chapter', p_chapter, jsonb_build_object('note', p_note));
 return public.admin_network_overview();
end $$;

create or replace function public.admin_chapter_create(
 p_name text, p_city text, p_state text, p_description text,
 p_meeting_day int, p_meeting_time text, p_meeting_venue text,
 p_one_seat boolean default false, p_leader uuid default null,
 p_max_members int default 50)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_id text; v_sub text;
begin
 if not public.dvn7_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 if char_length(trim(coalesce(p_name,''))) < 5 then
 raise exception 'NAME_TOO_SHORT';
 end if;
 if trim(coalesce(p_city,'')) = '' then raise exception 'CITY_REQUIRED'; end if;
 if p_meeting_day is null or p_meeting_day not between 1 and 7 then
 raise exception 'MEETING_DAY_REQUIRED';
 end if;
 if coalesce(p_max_members,50) not between 5 and 50 then
 raise exception 'MAX_MEMBERS_RANGE';
 end if;
 if p_leader is not null and public.dvn7_profile(p_leader) is null then
 raise exception 'RECEIVER_NOT_FOUND';
 end if;
 insert into public.community_groups
 (name, description, city, state, visibility, status, is_chapter,
 leader_id, created_by, max_members, meeting_day, meeting_time,
 meeting_venue, one_seat_per_subcategory, decided_at)
 values (trim(p_name), nullif(trim(coalesce(p_description,'')),''),
 trim(p_city), nullif(trim(coalesce(p_state,'')),''),
 'public', 'active', true, p_leader, auth.uid(),
 coalesce(p_max_members,50), p_meeting_day,
 nullif(trim(coalesce(p_meeting_time,'')),''),
 nullif(trim(coalesce(p_meeting_venue,'')),''),
 coalesce(p_one_seat,false), now())
 returning id::text into v_id;
 if p_leader is not null then
 v_sub:= coalesce(
 nullif(public.dvn7_profile(p_leader) -> 'sub_categories' ->> 0,''),
 nullif(public.dvn7_profile(p_leader) ->> 'main_category',''),
 'Chapter Leader');
 insert into public.group_members
 (group_id, member_id, role, status, sub_category, joined_at)
 values (v_id, p_leader, 'leader', 'active', v_sub, now())
 on conflict do nothing;
 perform public.dvn7_notify(p_leader, 'You chapter leader ban went',
 trim(p_name) || ' chapter is live and you iske leader are.');
 end if;
 perform public.dvn7_audit(auth.uid(), 'chapter_created_admin',
 'chapter', v_id, jsonb_build_object('leader_id', p_leader));
 return public.admin_network_overview();
end $$;

create or replace function public.admin_member_search(p_query text default '')
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_q text:= lower(trim(coalesce(p_query,'')));
begin
 if not public.dvn7_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 return coalesce((
 select jsonb_agg(x order by x ->> 'business_name')
 from (
 select distinct on (uid) public.dvn7_profile(uid)
 || jsonb_build_object('member_id', uid) as x
 from (
 select coalesce(bp.owner_id, bp.user_id::text::uuid) as uid
 from public.business_profiles bp
 where v_q = '' or lower(coalesce(bp.business_name,'') || ' ' ||
 coalesce(bp.full_name,'') || ' ' || coalesce(bp.city,''))
 like '%' || v_q || '%'
 limit 60
) ids
 where uid is not null
 limit 20
) s), '[]'::jsonb);
end $$;

-- 20) on Plans page chapter limit clear appears (in Connect features)
do $$
begin
 update public.subscription_plans
 set features = coalesce(features,'[]'::jsonb)
 || '["1 city chapter membership"]'::jsonb
 where code = 'free'
 and not coalesce(features,'[]'::jsonb) @> '["1 city chapter membership"]'::jsonb;
 update public.subscription_plans
 set features = coalesce(features,'[]'::jsonb)
 || '["3 city chapters until membership"]'::jsonb
 where code in ('pro','business','enterprise')
 and not coalesce(features,'[]'::jsonb) @> '["3 city chapters until membership"]'::jsonb;
exception when others then null;
end $$;

-- 21) Grants: helpers closed, RPCs only login to member
-- (chapter list/detail public safe fields with anon to also)
revoke all on function
 public.dvn7_is_admin(), public.dvn7_plan(uuid),
 public.dvn7_chapter_limit(text), public.dvn7_notify(uuid,text,text),
 public.dvn7_audit(uuid,text,text,text,jsonb), public.dvn7_profile(uuid),
 public.dvn7_name(uuid), public.dvn7_active_count(text),
 public.dvn7_my_active_chapters(uuid), public.dvn7_next_meeting(int),
 public.dvn7_chapter_json(text), public.dvn7_promote_waitlist(text),
 public.dvn7_referral_json(text), public.dvn7_require_leader(text)
from public, anon, authenticated;

revoke all on function
 public.chapter_list(), public.chapter_detail(text),
 public.my_network(), public.givers_leaderboard(text,text),
 public.chapter_join(text,text), public.chapter_leave(text),
 public.chapter_create_request(text,text,text,text,int,text,text,boolean),
 public.referral_recipients(text),
 public.referral_give(uuid,text,text,text,text,bigint,boolean),
 public.referral_update_status(text,text,bigint,text),
 public.referral_thank_you(text,text),
 public.chapter_settings_update(text,int,int,text,text,text,boolean,jsonb,text),
 public.meeting_save(text,date,jsonb,text),
 public.attendance_mark(text,date,uuid,boolean),
 public.waitlist_decide(text,uuid,text),
 public.chapter_member_remove(text,uuid),
 public.chapter_leader_transfer(text,uuid),
 public.network_module7_status(), public.admin_network_overview(),
 public.admin_chapter_decide(text,boolean,text),
 public.admin_chapter_create(text,text,text,text,int,text,text,boolean,uuid,int),
 public.admin_member_search(text)
from public, anon, authenticated;

grant execute on function
 public.chapter_list(), public.chapter_detail(text)
to anon, authenticated;

grant execute on function
 public.my_network(), public.givers_leaderboard(text,text),
 public.chapter_join(text,text), public.chapter_leave(text),
 public.chapter_create_request(text,text,text,text,int,text,text,boolean),
 public.referral_recipients(text),
 public.referral_give(uuid,text,text,text,text,bigint,boolean),
 public.referral_update_status(text,text,bigint,text),
 public.referral_thank_you(text,text),
 public.chapter_settings_update(text,int,int,text,text,text,boolean,jsonb,text),
 public.meeting_save(text,date,jsonb,text),
 public.attendance_mark(text,date,uuid,boolean),
 public.waitlist_decide(text,uuid,text),
 public.chapter_member_remove(text,uuid),
 public.chapter_leader_transfer(text,uuid),
 public.network_module7_status(), public.admin_network_overview(),
 public.admin_chapter_decide(text,boolean,text),
 public.admin_chapter_create(text,text,text,text,int,text,text,boolean,uuid,int),
 public.admin_member_search(text)
to authenticated;

select 'Module 7 ready -- chapters, referrals, waitlist, leaderboard, meetings' as result;
