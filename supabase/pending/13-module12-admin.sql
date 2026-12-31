-- DV Nation Community · Module 12
-- Admin Panel + Analytics: role-limited Admin / Verifier /
-- Chapter Leader tools (Run once, Module 1-11 after).
-- Project: DV NATION COMMUNITY (mwhkizwooqhrnrnqtjfn). New project not.
-- Additive SQL is, some delete not does.
--
-- REUSE (from before are): community_members, business_profiles,
-- community_opportunities, lead_matches, lead_reports, credit_ledger,
-- verification_applications, member_reports, chat_reports,
-- community_complaints, business_categories, cities,
-- subscription_plans, billing_config, billing_orders,
-- billing_invoices, community_groups, group_members,
-- community_events, learn_articles, learn_portals, partner_services,
-- notifications, audit_log, platform_settings, user_roles
-- (get_my_access() that very reads is -- super admin from that very comes is).
-- Only these are created: dvn_admin_roles (verifier / chapter
-- leader / admin grants which Control from Room gave jaayein),
-- dvn_coupons (plan/credit coupons), dvn_broadcasts (broadcast people).
--
-- HARD RULES (badle not ja can -- in UI lock, in database
-- trigger + RPC check, both place):
-- * One lead at most 5 to members.
-- * Answer of time 24 hours, then slot release.
-- * Business/Enterprise to before 2 hours priority.
-- In all three did value platform_settings 'hard_rules' in is closed;
-- update/delete trigger rokta is, and any RPC inhe badal not can.
--
-- NOTE: This Run SQL in most aakhir. Any old module SQL
-- Run again then Module 12 SQL once then run, so that
-- admin role ones helpers made rahein.
--
-- ROLES:
-- * super_admin (get_my_access): all some, role to give also.
-- * admin: all operational tools (old module admin RPC also,
-- because dvn_is_admin ab super + admin both to believes is),
-- on role to give, SQL and hard rules not.
-- * verifier: only verification queue + member/chat reports.
-- * chapter_leader: only your own chapter (members, waitlist,
-- broadcast your own to chapter) + your own chapter of events to see.

-- 1) Missing tables
create table if not exists public.dvn_admin_roles (
 user_id uuid not null,
 role text not null check (role in ('admin','verifier','chapter_leader')),
 chapter_id text,
 granted_by uuid,
 created_at timestamptz not null default now(),
 primary key (user_id, role)
);
create table if not exists public.dvn_coupons (
 id uuid primary key default gen_random_uuid(),
 code text not null unique,
 discount_type text not null default 'percent'
 check (discount_type in ('percent','flat')),
 discount_value numeric not null check (discount_value > 0),
 applies_to text not null default 'all'
 check (applies_to in ('all','plan','pack')),
 max_uses int check (max_uses is null or max_uses > 0),
 used_count int not null default 0,
 valid_until date,
 is_active boolean not null default true,
 created_by uuid,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table if not exists public.dvn_broadcasts (
 id uuid primary key default gen_random_uuid(),
 segment text not null,
 segment_value text,
 channel text not null default 'in_app',
 title text not null,
 body text not null,
 recipient_count int not null default 0,
 created_by uuid,
 created_at timestamptz not null default now()
);
alter table public.dvn_admin_roles enable row level security;
alter table public.dvn_coupons enable row level security;
alter table public.dvn_broadcasts enable row level security;
revoke all on public.dvn_admin_roles, public.dvn_coupons,
 public.dvn_broadcasts from anon, authenticated;

-- 2) Role helpers (get_my_access + dvn_admin_roles both)
create or replace function public.dvn12_access()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v jsonb:= '{}'::jsonb; x record;
begin
 begin
 select to_jsonb(t) into v from public.get_my_access() t limit 1;
 exception when others then v:= '{}'::jsonb;
 end;
 return coalesce(v, '{}'::jsonb);
end $$;

create or replace function public.dvn12_is_super()
returns boolean language sql security definer
set search_path = public as $$
 select coalesce((public.dvn12_access() ->> 'is_super_admin')::boolean,
 false)
$$;

create or replace function public.dvn12_roles()
returns text[] language plpgsql security definer
set search_path = public as $$
declare
 v jsonb:= public.dvn12_access();
 v_roles text[]:= '{}';
 v_item jsonb;
begin
 if coalesce((v ->> 'is_super_admin')::boolean, false) then
 v_roles:= array_append(v_roles,'super_admin');
 end if;
 if jsonb_typeof(v -> 'roles') = 'array' then
 for v_item in select value from jsonb_array_elements(v -> 'roles')
 loop
 v_roles:= array_append(v_roles, lower(replace(replace(
 coalesce(v_item ->> 'role', v_item ->> 'name',
 trim(both '"' from v_item::text)), ' ', '_'), '-', '_')));
 end loop;
 elsif v ->> 'roles' is not null then
 v_roles:= v_roles || string_to_array(
 lower(replace(v ->> 'roles', ',', ' ')), ' ');
 end if;
 if v ->> 'role' is not null then
 v_roles:= array_append(v_roles,
 lower(replace(replace(v ->> 'role', ' ', '_'), '-', '_')));
 end if;
 if auth.uid() is not null then
 select v_roles || coalesce(array_agg(role), '{}')
 into v_roles
 from public.dvn_admin_roles where user_id = auth.uid();
 -- Chapter leader to be from group_members also believed goes is
 begin
 if exists (select 1 from public.group_members
 where member_id = auth.uid()
 and role = 'leader' and status = 'active') then
 v_roles:= array_append(v_roles, 'chapter_leader');
 end if;
 exception when others then null;
 end;
 end if;
 select coalesce(array_agg(distinct r), '{}') into v_roles
 from unnest(v_roles) r where r is not null and r <> '';
 return v_roles;
end $$;

create or replace function public.dvn12_has(p_roles text[])
returns boolean language sql security definer
set search_path = public as $$
 select auth.uid() is not null
 and public.dvn12_roles() && p_roles
$$;

create or replace function public.dvn12_require(p_roles text[])
returns void language plpgsql security definer
set search_path = public as $$
begin
 if auth.uid() is null then raise exception 'LOGIN_REQUIRED'; end if;
 if not public.dvn12_has(p_roles) then
 raise exception 'ROLE_NOT_ALLOWED';
 end if;
end $$;

create or replace function public.dvn12_my_chapters()
returns text[] language plpgsql security definer
set search_path = public as $$
declare v text[]:= '{}';
begin
 if auth.uid() is null then return v; end if;
 select coalesce(array_agg(chapter_id), '{}') into v
 from public.dvn_admin_roles
 where user_id = auth.uid() and role = 'chapter_leader'
 and chapter_id is not null;
 begin
 select v || coalesce(array_agg(group_id::text), '{}') into v
 from public.group_members
 where member_id = auth.uid() and role = 'leader'
 and status = 'active';
 exception when others then null;
 end;
 select coalesce(array_agg(distinct c), '{}') into v
 from unnest(v) c where c is not null and c <> '';
 return v;
end $$;

-- Old module admin RPC ab super + admin both for khulenge.
-- Verifier / chapter to leader this not is received -- their tools below
-- different, scope with are.
create or replace function public.dvn_is_admin()
returns boolean language sql security definer
set search_path = public as $$
 select public.dvn12_has(array['super_admin','admin'])
$$;
create or replace function public.dvn7_is_admin()
returns boolean language sql security definer
set search_path = public as $$
 select public.dvn12_has(array['super_admin','admin'])
$$;
create or replace function public.dvn8_is_admin()
returns boolean language sql security definer
set search_path = public as $$
 select public.dvn12_has(array['super_admin','admin'])
$$;
revoke execute on function public.dvn12_access(),
 public.dvn12_roles(), public.dvn12_has(text[]),
 public.dvn12_require(text[]), public.dvn12_my_chapters()
 from public, anon;
grant execute on function public.dvn_is_admin(),
 public.dvn7_is_admin(), public.dvn8_is_admin() to authenticated;

-- 3) Audit + notify helpers (old table shapes both sambhalte are)
create or replace function public.dvn12_audit(
 p_action text, p_entity text, p_id text, p_details jsonb)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.audit_log
 (actor_id, action, entity, entity_id, details)
 values (auth.uid(), p_action, p_entity, p_id,
 coalesce(p_details, '{}'::jsonb));
 exception when others then
 begin
 insert into public.audit_log
 (actor, action, table_name, record_id, new_data)
 values (auth.uid(), p_action, p_entity, p_id,
 coalesce(p_details, '{}'::jsonb));
 exception when others then null;
 end;
 end;
end $$;

create or replace function public.dvn12_notify(
 p_user uuid, p_title text, p_body text)
returns void language plpgsql security definer
set search_path = public as $$
begin
 if p_user is null then return; end if;
 begin
 insert into public.notifications (user_id, kind, title, body, link)
 values (p_user, 'admin_update', p_title, p_body, '#notifications');
 exception when others then null;
 end;
end $$;
revoke execute on function public.dvn12_audit(text,text,text,jsonb),
 public.dvn12_notify(uuid,text,text) from public, anon, authenticated;

-- 4) Hard rules: in platform_settings closed, from trigger lock
do $$
begin
 update public.platform_settings
 set value = '{"max_members_per_lead":5,"response_hours":24,"priority_hours":2}'::jsonb,
 updated_at = now()
 where key = 'hard_rules';
 if not found then
 insert into public.platform_settings (key, value, updated_at)
 values ('hard_rules',
 '{"max_members_per_lead":5,"response_hours":24,"priority_hours":2}'::jsonb,
 now());
 end if;
exception when others then null;
end $$;

create or replace function public.dvn12_hard_rules_guard()
returns trigger language plpgsql as $$
begin
 if tg_op = 'INSERT' then
 if new.key = 'hard_rules' and new.value <>
 '{"max_members_per_lead":5,"response_hours":24,"priority_hours":2}'::jsonb then
 raise exception 'HARD_RULE_LOCKED: max 5 members, 24h response, 2h priority badle not ja can';
 end if;
 return new;
 end if;
 if old.key = 'hard_rules' then
 raise exception 'HARD_RULE_LOCKED: max 5 members, 24h response, 2h priority badle not ja can';
 end if;
 return case when tg_op = 'DELETE' then old else new end;
end $$;
do $$
begin
 drop trigger if exists dvn12_hard_rules_guard
 on public.platform_settings;
 create trigger dvn12_hard_rules_guard
 before insert or update or delete on public.platform_settings
 for each row execute function public.dvn12_hard_rules_guard();
exception when others then null;
end $$;

-- quotes_wanted did hard hadh again firm (Module 3 one only)
do $$
begin
 alter table public.community_opportunities
 add constraint community_opp_quotes_chk
 check (quotes_wanted between 1 and 5);
exception when duplicate_object then null;
 when others then null;
end $$;

create or replace function public.admin12_my_roles()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if auth.uid() is null then raise exception 'LOGIN_REQUIRED'; end if;
 return jsonb_build_object(
 'roles', to_jsonb(public.dvn12_roles()),
 'is_super', public.dvn12_is_super(),
 'chapter_ids', to_jsonb(public.dvn12_my_chapters()),
 'hard_rules', jsonb_build_object(
 'max_members_per_lead', 5,
 'response_hours', 24,
 'priority_hours', 2));
end $$;
grant execute on function public.admin12_my_roles() to authenticated;

-- 5) Overview + analytics (missing module table = null, false 0 not)
create or replace function public.dvn12_scalar(p_sql text)
returns bigint language plpgsql security definer
set search_path = public as $$
declare v bigint;
begin
 execute p_sql into v;
 return v;
exception when others then return null;
end $$;
revoke execute on function public.dvn12_scalar(text)
 from public, anon, authenticated;

create or replace function public.admin12_overview()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_roles text[]:= public.dvn12_roles();
 v_admin boolean:= public.dvn12_has(array['super_admin','admin']);
 v_series jsonb:= '[]'::jsonb;
 v_cities jsonb:= '[]'::jsonb;
 v_cats jsonb:= '[]'::jsonb;
begin
 perform public.dvn12_require(
 array['super_admin','admin','verifier','chapter_leader']);
 -- Verifier / Chapter to Leader community-wide analytics not:
 -- only their work of counts, that also scope inside.
 if not v_admin then
 return jsonb_build_object(
 'roles', to_jsonb(v_roles),
 'hard_rules', jsonb_build_object(
 'max_members_per_lead', 5, 'response_hours', 24,
 'priority_hours', 2),
 'counts', jsonb_build_object(
 'verified', case when 'verifier' = any(v_roles)
 then public.dvn12_scalar(
'select count(*) from public.business_profiles where coalesce(verification_level,''none'') <> ''none''') end,
 'chapters', case when 'chapter_leader' = any(v_roles)
 then coalesce(array_length(
 public.dvn12_my_chapters(), 1), 0) end,
 'chapter_members', case when 'chapter_leader' = any(v_roles)
 then public.dvn12_scalar(format(
'select count(*) from public.group_members where status = ''active'' and group_id::text in (%s)',
 coalesce((select string_agg(quote_literal(c), ',')
 from unnest(public.dvn12_my_chapters()) c),
 'null'))) end,
 'events_upcoming', case when 'chapter_leader' = any(v_roles)
 then public.dvn12_scalar(format(
'select count(*) from public.community_events where status = ''live'' and starts_at > now() and chapter_id in (%s)',
 coalesce((select string_agg(quote_literal(c), ',')
 from unnest(public.dvn12_my_chapters()) c),
 'null'))) end,
 'broadcasts', public.dvn12_scalar(format(
'select count(*) from public.dvn_broadcasts where created_by = %L',
 auth.uid()))),
 'queues', jsonb_build_object(
 'verification', case when 'verifier' = any(v_roles)
 then public.dvn12_scalar(
'select count(*) from public.verification_applications where status = ''pending''') end,
 'member_reports', case when 'verifier' = any(v_roles)
 then public.dvn12_scalar(
'select count(*) from public.member_reports where status = ''pending''') end,
 'chat_reports', case when 'verifier' = any(v_roles)
 then public.dvn12_scalar(
'select count(*) from public.chat_reports where status = ''pending''') end,
 'chapter_waitlist', case when 'chapter_leader' = any(v_roles)
 then public.dvn12_scalar(format(
'select count(*) from public.group_members where status = ''waitlist'' and group_id::text in (%s)',
 coalesce((select string_agg(quote_literal(c), ',')
 from unnest(public.dvn12_my_chapters()) c),
 'null'))) end),
'series', '[]'::jsonb,
 'top_cities', '[]'::jsonb,
 'top_categories', '[]'::jsonb);
 end if;
 begin
 select coalesce(jsonb_agg(jsonb_build_object(
 'day', to_char(d.day, 'DD Mon'),
'signups', (select count(*) from public.community_members m
 where m.created_at::date = d.day),
 'requirements', (select count(*)
 from public.community_opportunities o
 where o.created_at::date = d.day),
 'payments', coalesce((select count(*)
 from public.billing_orders b
 where b.status = 'paid'
 and b.created_at::date = d.day), 0))
 order by d.day), '[]'::jsonb)
 into v_series
 from (select (current_date - i)::date as day
 from generate_series(13, 0, -1) i) d;
 exception when others then v_series:= '[]'::jsonb;
 end;
 begin
 select coalesce(jsonb_agg(x order by x.n desc), '[]'::jsonb)
 into v_cities
 from (select jsonb_build_object('label', city, 'n', count(*)) x,
 count(*) n
 from public.community_members
 where city is not null and trim(city) <> ''
 group by city order by count(*) desc limit 8) s;
 exception when others then v_cities:= '[]'::jsonb;
 end;
 begin
 select coalesce(jsonb_agg(x order by x.n desc), '[]'::jsonb)
 into v_cats
 from (select jsonb_build_object('label', industry, 'n', count(*)) x,
 count(*) n
 from public.community_members
 where industry is not null and trim(industry) <> ''
 group by industry order by count(*) desc limit 8) s;
 exception when others then v_cats:= '[]'::jsonb;
 end;
 return jsonb_build_object(
 'roles', to_jsonb(v_roles),
 'hard_rules', jsonb_build_object(
 'max_members_per_lead', 5, 'response_hours', 24,
 'priority_hours', 2),
 'counts', jsonb_build_object(
 'members_total', public.dvn12_scalar(
'select count(*) from public.community_members'),
 'members_pending', public.dvn12_scalar(
'select count(*) from public.community_members where coalesce(status,''pending'') = ''pending'''),
 'members_approved', public.dvn12_scalar(
'select count(*) from public.community_members where status = ''approved'''),
 'profiles', public.dvn12_scalar(
'select count(*) from public.business_profiles'),
 'verified', public.dvn12_scalar(
'select count(*) from public.business_profiles where coalesce(verification_level,''none'') <> ''none'''),
 'paid_members', public.dvn12_scalar(
'select count(*) from public.business_profiles where lower(coalesce(plan,''free'')) <> ''free'''),
 'requirements_live', public.dvn12_scalar(
'select count(*) from public.community_opportunities where status in (''live'',''approved'',''matched'')'),
 'leads_active', public.dvn12_scalar(
'select count(*) from public.lead_matches where status in (''sent'',''viewed'')'),
 'leads_overdue', public.dvn12_scalar(
'select count(*) from public.lead_matches where status in (''sent'',''viewed'') and respond_by < now()'),
 'chapters', public.dvn12_scalar(
'select count(*) from public.community_groups where is_chapter'),
 'events_upcoming', public.dvn12_scalar(
'select count(*) from public.community_events where status = ''live'' and starts_at > now()'),
 'partners_live', public.dvn12_scalar(
'select count(*) from public.partner_services where status = ''published'''),
 'learn_articles', public.dvn12_scalar(
'select count(*) from public.learn_articles where status = ''published'''),
 'payments_paid', case when v_admin then public.dvn12_scalar(
'select count(*) from public.billing_orders where status = ''paid''') end,
 'revenue_money', case when v_admin then public.dvn12_scalar(
'select coalesce(sum(total_money),0) from public.billing_orders where status = ''paid'' and not is_test') end,
 'invoices', case when v_admin then public.dvn12_scalar(
'select count(*) from public.billing_invoices') end,
 'broadcasts', public.dvn12_scalar(
'select count(*) from public.dvn_broadcasts')),
 'queues', jsonb_build_object(
 'verification', public.dvn12_scalar(
'select count(*) from public.verification_applications where status = ''pending'''),
 'requirements', public.dvn12_scalar(
'select count(*) from public.community_opportunities where status in (''pending'',''under_review'')'),
 'fake_reports', public.dvn12_scalar(
'select count(*) from public.lead_reports where status = ''pending'''),
 'member_reports', public.dvn12_scalar(
'select count(*) from public.member_reports where status = ''pending'''),
 'chat_reports', public.dvn12_scalar(
'select count(*) from public.chat_reports where status = ''pending'''),
 'complaints', public.dvn12_scalar(
'select count(*) from public.community_complaints where coalesce(status,''pending'') in (''pending'',''open'',''new'')'),
 'chapter_requests', public.dvn12_scalar(
'select count(*) from public.community_groups where is_chapter and coalesce(status,''pending'') = ''pending'''),
 'event_requests', public.dvn12_scalar(
'select count(*) from public.community_events where status = ''pending'''),
 'refund_requests', case when v_admin then public.dvn12_scalar(
'select count(*) from public.billing_orders where status = ''refund_requested''') end),
'series', v_series,
 'top_cities', v_cities,
 'top_categories', v_cats);
end $$;
grant execute on function public.admin12_overview() to authenticated;

-- 6) Queues: verification, requirement review, lead monitor,
-- fake-lead refunds, reports. Phone number ever not comes.
create or replace function public.admin12_queues()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_admin boolean:= public.dvn12_has(array['super_admin','admin']);
 v_verifier boolean:= public.dvn12_has(
 array['super_admin','admin','verifier']);
 v_out jsonb:= '{}'::jsonb;
 v_rows jsonb;
begin
 perform public.dvn12_require(
 array['super_admin','admin','verifier']);
 if v_verifier and to_regclass('public.verification_applications')
 is not null then
 begin
 execute $q$
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', a.id, 'level', a.level,'status', a.status,
'site_mode', a.site_mode, 'created_at', a.created_at,
 'name', bp.full_name, 'business', bp.business_name,
 'city', bp.city,
 'documents', (select count(*)
 from public.verification_documents d
 where d.application_id = a.id))
 order by a.created_at), '[]'::jsonb)
 from public.verification_applications a
 left join public.business_profiles bp
 on bp.id::text = a.profile_id
 where a.status = 'pending' limit 100$q$ into v_rows;
 exception when others then v_rows:= '[]'::jsonb;
 end;
 v_out:= v_out || jsonb_build_object('verification', v_rows);
 end if;
 if v_verifier and to_regclass('public.member_reports') is not null then
 begin
 execute $q$
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', r.id, 'reason', r.reason, 'details', r.details,
 'created_at', r.created_at,
 'target_name', bp.full_name, 'target_business', bp.business_name)
 order by r.created_at), '[]'::jsonb)
 from public.member_reports r
 left join public.business_profiles bp
 on bp.id::text = r.target_profile_id
 where r.status = 'pending' limit 100$q$ into v_rows;
 exception when others then v_rows:= '[]'::jsonb;
 end;
 v_out:= v_out || jsonb_build_object('member_reports', v_rows);
 end if;
 if v_verifier and to_regclass('public.chat_reports') is not null then
 begin
 execute $q$
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', id, 'reason', reason, 'details', details,
 'created_at', created_at) order by created_at), '[]'::jsonb)
 from public.chat_reports
 where status = 'pending' limit 100$q$ into v_rows;
 exception when others then v_rows:= '[]'::jsonb;
 end;
 v_out:= v_out || jsonb_build_object('chat_reports', v_rows);
 end if;
 if v_admin then
 begin
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', o.id::text, 'title', o.title, 'category', o.category,
 'city', o.city,'status', o.status,
 'quotes_wanted', o.quotes_wanted,
 'created_at', o.created_at,
 'poster_name', rp.poster_name,
 'review_reason', rp.review_reason,
'spam_score', rp.spam_score)
 order by o.created_at), '[]'::jsonb)
 into v_rows
 from public.community_opportunities o
 left join public.requirement_private rp
 on rp.requirement_id = o.id::text
 where o.status in ('pending','under_review') limit 100;
 exception when others then v_rows:= '[]'::jsonb;
 end;
 v_out:= v_out || jsonb_build_object('requirements', v_rows);
 if to_regclass('public.lead_matches') is not null then
 begin
 execute $q$
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', o.id::text, 'title', o.title,'status', o.status,
 'category', o.category, 'city', o.city,
 'quotes_wanted', least(coalesce(o.quotes_wanted,3),5),
 'created_at', o.created_at, 'expires_at', o.expires_at,
 'reroute_count', o.reroute_count,
 'matched', (select count(*) from public.lead_matches lm
 where lm.requirement_id = o.id::text
 and lm.status in ('sent','viewed','quoted',
 'unlocked','accepted')),
 'responded', (select count(*) from public.lead_matches lm
 where lm.requirement_id = o.id::text
 and lm.status in ('quoted','unlocked',
 'accepted','not_interested')),
 'overdue', (select count(*) from public.lead_matches lm
 where lm.requirement_id = o.id::text
 and lm.status in ('sent','viewed')
 and lm.respond_by < now()),
 'priority_until', o.routed_at + interval '2 hours',
 'poster_name', rp.poster_name)
 order by o.created_at desc), '[]'::jsonb)
 from public.community_opportunities o
 left join public.requirement_private rp
 on rp.requirement_id = o.id::text
 where o.status in ('live','approved','matched')
 limit 100$q$ into v_rows;
 exception when others then v_rows:= '[]'::jsonb;
 end;
 v_out:= v_out || jsonb_build_object('lead_monitor', v_rows);
 end if;
 if to_regclass('public.lead_reports') is not null then
 begin
 execute $q$
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', lr.id, 'reason', lr.reason, 'details', lr.details,
 'created_at', lr.created_at, 'title', o.title,
 'city', o.city, 'poster_name', rp.poster_name,
 'reporter_name', bp.full_name,
 'reporter_business', bp.business_name)
 order by lr.created_at), '[]'::jsonb)
 from public.lead_reports lr
 left join public.community_opportunities o
 on o.id::text = lr.requirement_id
 left join public.requirement_private rp
 on rp.requirement_id = lr.requirement_id
 left join public.business_profiles bp
 on coalesce(bp.owner_id::text, bp.user_id::text)
 = lr.member_id::text
 where lr.status = 'pending' limit 100$q$ into v_rows;
 exception when others then v_rows:= '[]'::jsonb;
 end;
 v_out:= v_out || jsonb_build_object('fake_reports', v_rows);
 end if;
 if to_regclass('public.community_complaints') is not null then
 begin
 execute $q$
 select coalesce(jsonb_agg((to_jsonb(c) - 'phone' - 'whatsapp'
 - 'mobile' - 'phone_number')
 order by c.created_at),
 '[]'::jsonb)
 from (select * from public.community_complaints
 where coalesce(status,'pending')
 in ('pending','open','new')
 limit 100) c$q$ into v_rows;
 exception when others then v_rows:= '[]'::jsonb;
 end;
 v_out:= v_out || jsonb_build_object('complaints', v_rows);
 end if;
 end if;
 return v_out;
end $$;
grant execute on function public.admin12_queues() to authenticated;

create or replace function public.admin12_queue_action(
 p_kind text, p_id text, p_action text, p_note text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_admin boolean:= public.dvn12_has(array['super_admin','admin']);
 v_verifier boolean:= public.dvn12_has(
 array['super_admin','admin','verifier']);
 r record; v_refund int:= 0; v_valid int:= 0;
begin
 if p_kind in ('verification','member_report','chat_report') then
 if not v_verifier then raise exception 'ROLE_NOT_ALLOWED'; end if;
 elsif p_kind in ('requirement','fake_report','complaint') then
 if not v_admin then raise exception 'ROLE_NOT_ALLOWED'; end if;
 else
 raise exception 'BAD_KIND';
 end if;

 if p_kind = 'verification' then
 select * into r from public.verification_applications
 where id::text = p_id;
 if not found then raise exception 'NOT_FOUND'; end if;
 if r.status <> 'pending' then
 raise exception 'ALREADY_DECIDED'; end if;
 update public.verification_applications
 set status = case when p_action = 'approve'
 then 'approved' else 'rejected' end,
 verifier_id = auth.uid(),
 verifier_note = nullif(trim(coalesce(p_note,'')), ''),
 decided_at = now()
 where id = r.id;
 begin
 update public.verification_documents
 set status = case when p_action = 'approve'
 then 'verified' else 'rejected' end
 where application_id = r.id;
 exception when others then null;
 end;
 if p_action = 'approve' then
 begin
 update public.business_profiles
 set verification_level = r.level,
 badge_expires_at = now() + interval '12 months',
 verification_updated_at = now()
 where id::text = r.profile_id;
 exception when others then null;
 end;
 perform public.dvn12_notify(r.member_id,
 'Verification badge receive went',
 'Badhaai are — badge 12 months for is live.');
 else
 perform public.dvn12_notify(r.member_id,
 'on Verification one and step',
 coalesce(nullif(trim(coalesce(p_note,'')), ''),
 'Correct documents with again apply, badge soon will be received.'));
 end if;
 begin
 if r.profile_id is not null
 and to_regprocedure('public.dvn_recompute_trust(text)')
 is not null then
 execute'select public.dvn_recompute_trust($1)'
 using r.profile_id;
 end if;
 exception when others then null;
 end if;

 elsif p_kind = 'requirement' then
 if p_action = 'approve' then
 update public.community_opportunities
 set status = 'live', routed_at = now(),
 expires_at = now() + interval '7 days',
 quotes_wanted = least(coalesce(quotes_wanted,3), 5)
 where id::text = p_id;
 begin
 update public.requirement_private set review_reason = null
 where requirement_id = p_id;
 if to_regprocedure('public.dvn_route_requirement(text,int)')
 is not null then
 execute'select public.dvn_route_requirement($1, 0)'
 using p_id;
 end if;
 exception when others then null;
 end;
 else
 update public.community_opportunities set status = 'rejected'
 where id::text = p_id;
 begin
 update public.requirement_private
 set review_reason = p_note where requirement_id = p_id;
 exception when others then null;
 end;
 end if;

 elsif p_kind = 'fake_report' then
 select * into r from public.lead_reports where id::text = p_id;
 if not found then raise exception 'NOT_FOUND'; end if;
 if r.status <> 'pending' then
 raise exception 'ALREADY_DECIDED'; end if;
 if p_action = 'valid' and not r.credit_refunded then
 insert into public.credit_ledger
 (member_id, amount, reason, requirement_id)
 values (r.member_id, 1, 'fake_lead_refund', r.requirement_id);
 v_refund:= 1;
 begin
 update public.business_profiles
 set poster_quality_score =
 greatest(0, coalesce(poster_quality_score,100) - 15)
 where coalesce(owner_id::text, user_id::text) = (
 select poster_id::text from public.requirement_private
 where requirement_id = r.requirement_id);
 exception when others then null;
 end;
 perform public.dvn12_notify(r.member_id,
 'Credit refund is done',
 'Fake lead report correct nikli — 1 lead credit back receive went.');
 end if;
 update public.lead_reports
 set status = case when p_action = 'valid'
 then 'valid' else 'invalid' end,
 credit_refunded = credit_refunded or (v_refund = 1),
 reviewed_at = now(), reviewed_by = auth.uid()
 where id = r.id;

 elsif p_kind = 'member_report' then
 select * into r from public.member_reports where id::text = p_id;
 if not found then raise exception 'NOT_FOUND'; end if;
 if r.status <> 'pending' then
 raise exception 'ALREADY_DECIDED'; end if;
 update public.member_reports
 set status = case when p_action = 'valid'
 then 'valid' else 'invalid' end,
 reviewed_by = auth.uid(),
 review_note = nullif(trim(coalesce(p_note,'')), ''),
 reviewed_at = now()
 where id = r.id;
 if p_action = 'valid' and r.target_member_id is not null then
 select count(*) into v_valid from public.member_reports
 where target_member_id = r.target_member_id
 and status = 'valid'
 and created_at > now() - interval '12 months';
 if v_valid >= 3 then
 begin
 if to_regprocedure(
 'public.dvn_suspend_member(uuid,text,int,text,uuid)')
 is not null then
 execute'select public.dvn_suspend_member($1,$2,30,$3,$4)'
 using r.target_member_id, r.target_profile_id,
 '3 valid reports (12 months) — 30 day suspension.',
 auth.uid();
 end if;
 exception when others then null;
 end;
 end if;
 end if;

 elsif p_kind = 'chat_report' then
 update public.chat_reports
 set status = case when p_action = 'resolve'
 then 'resolved' else 'dismissed' end,
 resolved_at = now()
 where id::text = p_id;

 elsif p_kind = 'complaint' then
 begin
 execute 'update public.community_complaints
 set status = $1 where id::text = $2'
 using case when p_action = 'resolve'
 then 'resolved' else 'closed' end, p_id;
 exception when others then
 raise exception 'COMPLAINT_TABLE_SHAPE';
 end;
 end if;

 perform public.dvn12_audit('queue_' || p_kind || '_' || p_action,
 p_kind, p_id, jsonb_build_object('note', p_note,
 'refunded', v_refund));
 return jsonb_build_object('ok', true, 'refunded', v_refund,
 'valid_count_12m', v_valid);
end $$;
grant execute on function public.admin12_queue_action(
 text, text, text, text) to authenticated;

-- 7) Members + role grants (role only super admin de can is)
create or replace function public.admin12_members(
 p_search text, p_status text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_rows jsonb;
begin
 perform public.dvn12_require(array['super_admin','admin']);
 select coalesce(jsonb_agg(x order by ca desc), '[]'::jsonb)
 into v_rows
 from (select (to_jsonb(m) - 'phone' - 'whatsapp' - 'mobile'
 - 'phone_number') as x, m.created_at as ca
 from public.community_members m
 where (coalesce(p_status,'') = ''
 or coalesce(m.status,'pending') = p_status)
 and (coalesce(trim(p_search),'') = ''
 or m.full_name ilike '%' || p_search || '%'
 or coalesce(m.business_name,'')
 ilike '%' || p_search || '%'
 or coalesce(m.city,'') ilike '%' || p_search || '%'
 or coalesce(m.industry,'')
 ilike '%' || p_search || '%')
 order by m.created_at desc limit 200) s;
 return v_rows;
end $$;
grant execute on function public.admin12_members(text, text)
 to authenticated;

create or replace function public.admin12_member_status(
 p_id text, p_status text)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 perform public.dvn12_require(array['super_admin','admin']);
 if p_status not in ('pending','approved','rejected') then
 raise exception 'BAD_STATUS';
 end if;
 update public.community_members set status = p_status
 where id::text = p_id;
 if not found then raise exception 'NOT_FOUND'; end if;
 perform public.dvn12_audit('member_status_' || p_status,
 'member', p_id, '{}'::jsonb);
 return jsonb_build_object('ok', true,'status', p_status);
end $$;
grant execute on function public.admin12_member_status(text, text)
 to authenticated;

create or replace function public.admin12_roles_list()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_rows jsonb;
begin
 perform public.dvn12_require(array['super_admin','admin']);
 select coalesce(jsonb_agg(jsonb_build_object(
 'user_id', r.user_id, 'role', r.role,
 'chapter_id', r.chapter_id, 'created_at', r.created_at,
 'email', u.email) order by r.created_at desc), '[]'::jsonb)
 into v_rows
 from public.dvn_admin_roles r
 left join auth.users u on u.id = r.user_id;
 return v_rows;
end $$;
grant execute on function public.admin12_roles_list() to authenticated;

create or replace function public.admin12_set_role(
 p_email text, p_role text, p_chapter_id text, p_remove boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_user uuid;
begin
 if not public.dvn12_is_super() then
 raise exception 'SUPER_ADMIN_ONLY';
 end if;
 if p_role not in ('admin','verifier','chapter_leader') then
 raise exception 'BAD_ROLE';
 end if;
 select id into v_user from auth.users
 where lower(email) = lower(trim(coalesce(p_email,''))) limit 1;
 if v_user is null then raise exception 'USER_NOT_FOUND'; end if;
 if coalesce(p_remove, false) then
 delete from public.dvn_admin_roles
 where user_id = v_user and role = p_role;
 else
 insert into public.dvn_admin_roles
 (user_id, role, chapter_id, granted_by)
 values (v_user, p_role,
 nullif(trim(coalesce(p_chapter_id,'')), ''), auth.uid())
 on conflict (user_id, role) do update
 set chapter_id = excluded.chapter_id,
 granted_by = excluded.granted_by;
 end if;
 perform public.dvn12_audit(
 case when coalesce(p_remove,false) then 'role_removed'
 else 'role_granted' end,
 'role', v_user::text,
 jsonb_build_object('role', p_role, 'chapter_id', p_chapter_id));
 return jsonb_build_object('ok', true, 'role', p_role);
end $$;
grant execute on function public.admin12_set_role(
 text, text, text, boolean) to authenticated;

-- 8) Categories + cities (existing tables, shape according to)
create or replace function public.admin12_catalogue()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_cats jsonb:= '[]'::jsonb; v_cities jsonb:= '[]'::jsonb;
begin
 perform public.dvn12_require(array['super_admin','admin']);
 begin
 execute $q$select coalesce(jsonb_agg(to_jsonb(c)), '[]'::jsonb)
 from (select * from public.business_categories limit 300) c$q$
 into v_cats;
 exception when others then v_cats:= '[]'::jsonb;
 end;
 begin
 execute $q$select coalesce(jsonb_agg(to_jsonb(c)
 order by c.name), '[]'::jsonb)
 from (select * from public.cities limit 500) c$q$
 into v_cities;
 exception when others then v_cities:= '[]'::jsonb;
 end;
 return jsonb_build_object('categories', v_cats, 'cities', v_cities);
end $$;
grant execute on function public.admin12_catalogue() to authenticated;

create or replace function public.admin12_category_save(
 p_id text, p_name text, p_slug text, p_active boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_cols text[]; v_name_col text; v_sql text; v_n int;
 v_sets text[]:= '{}'; v_ins_cols text[]:= '{}';
 v_ins_vals text[]:= '{}';
begin
 perform public.dvn12_require(array['super_admin','admin']);
 if coalesce(trim(p_name),'') = '' then
 raise exception 'NAME_REQUIRED';
 end if;
 select array_agg(column_name) into v_cols
 from information_schema.columns
 where table_schema = 'public'
 and table_name = 'business_categories';
 v_name_col:= case when 'name' = any(v_cols) then 'name'
 when 'title' = any(v_cols) then 'title' end;
 if v_name_col is null then raise exception 'CATEGORY_TABLE_SHAPE'; end if;
 if coalesce(trim(p_id),'') <> '' then
 v_sets:= array_append(v_sets,
 format('%I = %L', v_name_col, trim(p_name)));
 if'slug' = any(v_cols) and coalesce(trim(p_slug),'') <> '' then
 v_sets:= array_append(v_sets,
 format('slug = %L', lower(trim(p_slug))));
 end if;
 if 'is_active' = any(v_cols) then
 v_sets:= array_append(v_sets,
 format('is_active = %L', coalesce(p_active, true)));
 elsif'status' = any(v_cols) then
 v_sets:= array_append(v_sets, format('status = %L',
 case when coalesce(p_active,true)
 then 'active' else 'inactive' end));
 end if;
 v_sql:= format('update public.business_categories set %s
 where id::text = %L',
 array_to_string(v_sets, ', '), p_id);
 execute v_sql;
 get diagnostics v_n = row_count;
 if v_n = 0 then raise exception 'NOT_FOUND'; end if;
 else
 v_ins_cols:= array_append(v_ins_cols, v_name_col);
 v_ins_vals:= array_append(v_ins_vals, format('%L', trim(p_name)));
 if'slug' = any(v_cols) then
 v_ins_cols:= array_append(v_ins_cols,'slug');
 v_ins_vals:= array_append(v_ins_vals, format('%L',
 lower(coalesce(nullif(trim(p_slug),''),
 regexp_replace(trim(p_name), '[^a-zA-Z0-9]+', '-', 'g')))));
 end if;
 if 'is_active' = any(v_cols) then
 v_ins_cols:= array_append(v_ins_cols, 'is_active');
 v_ins_vals:= array_append(v_ins_vals,
 format('%L', coalesce(p_active, true)));
 end if;
 execute format('insert into public.business_categories (%s)
 values (%s)',
 array_to_string(v_ins_cols, ', '),
 array_to_string(v_ins_vals, ', '));
 end if;
 perform public.dvn12_audit('category_saved', 'category',
 coalesce(p_id, p_name), jsonb_build_object('name', p_name));
 return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin12_category_save(
 text, text, text, boolean) to authenticated;

create or replace function public.admin12_city_save(
 p_name text, p_state text, p_remove boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 perform public.dvn12_require(array['super_admin','admin']);
 if coalesce(trim(p_name),'') = '' or coalesce(trim(p_state),'') = ''
 then raise exception 'NAME_STATE_REQUIRED'; end if;
 if coalesce(p_remove, false) then
 delete from public.cities
 where lower(name) = lower(trim(p_name))
 and lower(state) = lower(trim(p_state));
 else
 insert into public.cities (name, state)
 values (trim(p_name), trim(p_state))
 on conflict do nothing;
 end if;
 perform public.dvn12_audit(
 case when coalesce(p_remove,false) then 'city_removed'
 else 'city_added' end,
 'city', trim(p_name) || ', ' || trim(p_state), '{}'::jsonb);
 return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin12_city_save(
 text, text, boolean) to authenticated;

-- 9) Plans / credits summary + coupons
create or replace function public.admin12_plans_coupons()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_plans jsonb:= '[]'::jsonb; v_packs jsonb;
 v_coupons jsonb:= '[]'::jsonb; v_credits jsonb:= '{}'::jsonb;
begin
 perform public.dvn12_require(array['super_admin','admin']);
 begin
 select coalesce(jsonb_agg(jsonb_build_object(
 'code', code, 'name', name,
 'price_monthly_inr', price_monthly_inr,
 'price_yearly_inr', price_yearly_inr,
 'monthly_credits', monthly_credits,
 'is_active', is_active,
 'members', (select count(*) from public.business_profiles bp
 where lower(coalesce(bp.plan,'free')) = code))
 order by sort_order), '[]'::jsonb)
 into v_plans from public.subscription_plans;
 exception when others then v_plans:= '[]'::jsonb;
 end;
 begin
 select value into v_packs from public.billing_config
 where key = 'credit_packs';
 exception when others then v_packs:= null;
 end;
 select coalesce(jsonb_agg(to_jsonb(c) order by c.created_at desc),
 '[]'::jsonb)
 into v_coupons from public.dvn_coupons c;
 v_credits:= jsonb_build_object(
 'issued', public.dvn12_scalar(
'select coalesce(sum(amount),0) from public.credit_ledger where amount > 0'),
'spent', public.dvn12_scalar(
'select coalesce(sum(-amount),0) from public.credit_ledger where amount < 0'),
 'fake_refunds', public.dvn12_scalar(
'select count(*) from public.credit_ledger where reason = ''fake_lead_refund'''));
 return jsonb_build_object('plans', v_plans,
 'credit_packs', coalesce(v_packs, '[]'::jsonb),
 'coupons', v_coupons, 'credits', v_credits);
end $$;
grant execute on function public.admin12_plans_coupons()
 to authenticated;

create or replace function public.admin12_coupon_save(
 p_code text, p_discount_type text, p_discount_value numeric,
 p_applies_to text, p_max_uses int, p_valid_until date,
 p_is_active boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 perform public.dvn12_require(array['super_admin','admin']);
 if coalesce(trim(p_code),'') = '' then
 raise exception 'CODE_REQUIRED';
 end if;
 if p_discount_type = 'percent'
 and (p_discount_value <= 0 or p_discount_value > 90) then
 raise exception 'DISCOUNT_RANGE';
 end if;
 insert into public.dvn_coupons
 (code, discount_type, discount_value, applies_to, max_uses,
 valid_until, is_active, created_by)
 values (upper(trim(p_code)), p_discount_type, p_discount_value,
 coalesce(p_applies_to,'all'), p_max_uses, p_valid_until,
 coalesce(p_is_active,true), auth.uid())
 on conflict (code) do update set
 discount_type = excluded.discount_type,
 discount_value = excluded.discount_value,
 applies_to = excluded.applies_to,
 max_uses = excluded.max_uses,
 valid_until = excluded.valid_until,
 is_active = excluded.is_active,
 updated_at = now();
 perform public.dvn12_audit('coupon_saved', 'coupon',
 upper(trim(p_code)), jsonb_build_object(
 'type', p_discount_type, 'value', p_discount_value));
 return jsonb_build_object('ok', true, 'code', upper(trim(p_code)));
end $$;
grant execute on function public.admin12_coupon_save(
 text, text, numeric, text, int, date, boolean) to authenticated;

-- 10) Chapters + events (to leader only your own chapter)
create or replace function public.admin12_chapters_events()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_admin boolean:= public.dvn12_has(array['super_admin','admin']);
 v_mine text[]:= public.dvn12_my_chapters();
 v_chapters jsonb:= '[]'::jsonb; v_events jsonb:= '[]'::jsonb;
 v_wait jsonb:= '[]'::jsonb;
begin
 perform public.dvn12_require(
 array['super_admin','admin','chapter_leader']);
 begin
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', g.id::text, 'name', g.name, 'city', g.city,
'state', g.state,'status', coalesce(g.status,'pending'),
 'max_members', g.max_members, 'leader_id', g.leader_id,
 'members', (select count(*) from public.group_members gm
 where gm.group_id::text = g.id::text
 and gm.status = 'active'),
 'waitlist', (select count(*) from public.group_members gm
 where gm.group_id::text = g.id::text
 and gm.status = 'waitlist'))
 order by g.created_at desc), '[]'::jsonb)
 into v_chapters
 from public.community_groups g
 where g.is_chapter
 and (v_admin or g.id::text = any(v_mine))
 limit 200;
 exception when others then v_chapters:= '[]'::jsonb;
 end;
 begin
 select coalesce(jsonb_agg(jsonb_build_object(
 'chapter_id', gm.group_id::text, 'member_id', gm.member_id,
 'name', bp.full_name, 'business', bp.business_name,
'sub_category', gm.sub_category,
 'waitlist_reason', gm.waitlist_reason,
 'created_at', gm.created_at)
 order by gm.created_at), '[]'::jsonb)
 into v_wait
 from public.group_members gm
 left join public.business_profiles bp
 on coalesce(bp.owner_id::text, bp.user_id::text)
 = gm.member_id::text
 where gm.status = 'waitlist'
 and (v_admin or gm.group_id::text = any(v_mine))
 limit 200;
 exception when others then v_wait:= '[]'::jsonb;
 end;
 if to_regclass('public.community_events') is not null then
 begin
 execute $q$
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', id, 'title', title, 'event_type', event_type,
 'city', city,'status', status,'starts_at', starts_at,
 'host_name', host_name, 'chapter_id', chapter_id,
 'rsvps', (select count(*) from public.event_rsvps r
 where r.event_id = e.id
 and r.status in ('going','confirmed')))
 order by starts_at desc), '[]'::jsonb)
 from public.community_events e
 where ($1 or chapter_id = any($2))
 limit 200$q$
 into v_events using v_admin, v_mine;
 exception when others then v_events:= '[]'::jsonb;
 end;
 end if;
 return jsonb_build_object('chapters', v_chapters,
 'waitlist', v_wait, 'events', v_events,
 'my_chapter_ids', to_jsonb(v_mine));
end $$;
grant execute on function public.admin12_chapters_events()
 to authenticated;

create or replace function public.admin12_chapter_event_action(
 p_kind text, p_id text, p_action text, p_member text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_admin boolean:= public.dvn12_has(array['super_admin','admin']);
 v_mine text[]:= public.dvn12_my_chapters();
begin
 if p_kind = 'chapter' then
 if not v_admin then raise exception 'ROLE_NOT_ALLOWED'; end if;
 update public.community_groups
 set status = case when p_action = 'approve'
 then 'active' else 'rejected' end,
 decided_at = now()
 where id::text = p_id and is_chapter;
 if not found then raise exception 'NOT_FOUND'; end if;
 elsif p_kind = 'event' then
 if not v_admin then raise exception 'ROLE_NOT_ALLOWED'; end if;
 update public.community_events
 set status = case when p_action = 'approve'
 then 'live' else 'rejected' end,
 decided_at = now(), updated_at = now()
 where id::text = p_id;
 if not found then raise exception 'NOT_FOUND'; end if;
 elsif p_kind = 'waitlist' then
 if not v_admin and not (p_id = any(v_mine)) then
 raise exception 'ROLE_NOT_ALLOWED';
 end if;
 if p_action = 'promote' then
 if exists (select 1 from public.community_groups g
 where g.id::text = p_id
 and (select count(*) from public.group_members gm
 where gm.group_id::text = p_id
 and gm.status = 'active')
 >= coalesce(g.max_members, 50)) then
 raise exception 'CHAPTER_FULL';
 end if;
 update public.group_members
 set status = 'active', joined_at = now(),
 updated_at = now()
 where group_id::text = p_id
 and member_id::text = p_member and status = 'waitlist';
 else
 delete from public.group_members
 where group_id::text = p_id
 and member_id::text = p_member and status = 'waitlist';
 end if;
 if not found then raise exception 'NOT_FOUND'; end if;
 perform public.dvn12_notify(p_member::uuid,
 case when p_action = 'promote'
 then 'Chapter seat receive went'
 else 'Chapter waitlist update' end,
 case when p_action = 'promote'
 then 'Badhaai are — you chapter of active member are.'
 else 'Is baar seat not received, in agle chapter opportunity firm.' end);
 else
 raise exception 'BAD_KIND';
 end if;
 perform public.dvn12_audit(
 p_kind || '_' || p_action, p_kind, p_id,
 jsonb_build_object('member', p_member));
 return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin12_chapter_event_action(
 text, text, text, text) to authenticated;

-- 11) Learn + partners
create or replace function public.admin12_learn_partners()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_articles jsonb:= '[]'::jsonb; v_portals jsonb:= '[]'::jsonb;
 v_partners jsonb:= '[]'::jsonb;
begin
 perform public.dvn12_require(array['super_admin','admin']);
 if to_regclass('public.learn_articles') is not null then
 begin
 execute $q$select coalesce(jsonb_agg(jsonb_build_object(
 'id', id,'slug', slug, 'title', title,
 'category', category,'status', status,
 'views', (select count(*) from public.learn_guide_views v
 where v.guide_slug = a.slug),
 'updated_at', updated_at) order by updated_at desc),
 '[]'::jsonb) from public.learn_articles a limit 200$q$
 into v_articles;
 exception when others then
 begin
 execute $q$select coalesce(jsonb_agg(to_jsonb(a)
 order by a.updated_at desc), '[]'::jsonb)
 from public.learn_articles a limit 200$q$ into v_articles;
 exception when others then v_articles:= '[]'::jsonb;
 end;
 end;
 end if;
 if to_regclass('public.learn_portals') is not null then
 begin
 execute $q$select coalesce(jsonb_agg(to_jsonb(p)
 order by p.sort_order), '[]'::jsonb)
 from public.learn_portals p limit 200$q$ into v_portals;
 exception when others then v_portals:= '[]'::jsonb;
 end;
 end if;
 if to_regclass('public.partner_services') is not null then
 begin
 execute $q$select coalesce(jsonb_agg(jsonb_build_object(
 'id', id, 'name', name, 'category', category,
'status', status,'service_area', service_area,
 'callbacks', (select count(*) from public.partner_callbacks c
 where c.partner_id = p.id),
 'updated_at', updated_at) order by updated_at desc),
 '[]'::jsonb) from public.partner_services p limit 200$q$
 into v_partners;
 exception when others then
 begin
 execute $q$select coalesce(jsonb_agg(to_jsonb(p)
 order by p.updated_at desc), '[]'::jsonb)
 from public.partner_services p limit 200$q$ into v_partners;
 exception when others then v_partners:= '[]'::jsonb;
 end;
 end;
 end if;
 return jsonb_build_object('articles', v_articles,
 'portals', v_portals, 'partners', v_partners);
end $$;
grant execute on function public.admin12_learn_partners()
 to authenticated;

create or replace function public.admin12_learn_partner_action(
 p_kind text, p_id text, p_status text)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 perform public.dvn12_require(array['super_admin','admin']);
 if p_kind = 'article' then
 if p_status not in ('draft','published','archived') then
 raise exception 'BAD_STATUS'; end if;
 update public.learn_articles
 set status = p_status, updated_at = now(),
 published_at = case when p_status = 'published'
 then coalesce(published_at, now())
 else published_at end
 where id::text = p_id;
 elsif p_kind = 'portal' then
 if p_status not in ('draft','published','archived') then
 raise exception 'BAD_STATUS'; end if;
 update public.learn_portals
 set status = p_status, updated_at = now()
 where id::text = p_id;
 elsif p_kind = 'partner' then
 if p_status not in ('draft','published','paused') then
 raise exception 'BAD_STATUS'; end if;
 update public.partner_services
 set status = p_status, updated_at = now()
 where id::text = p_id;
 else
 raise exception 'BAD_KIND';
 end if;
 if not found then raise exception 'NOT_FOUND'; end if;
 perform public.dvn12_audit(p_kind || '_' || p_status,
 p_kind, p_id, '{}'::jsonb);
 return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin12_learn_partner_action(
 text, text, text) to authenticated;

create or replace function public.admin12_article_save(
 p_title text, p_category text, p_summary text, p_body text,
 p_status text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_slug text;
begin
 perform public.dvn12_require(array['super_admin','admin']);
 if coalesce(trim(p_title),'') = '' then
 raise exception 'TITLE_REQUIRED';
 end if;
 v_slug:= trim(both '-' from lower(regexp_replace(
 trim(p_title), '[^a-zA-Z0-9]+', '-', 'g')));
 if v_slug = '' then
 v_slug:= 'article-' || extract(epoch from now())::bigint;
 end if;
 insert into public.learn_articles
 (slug, title, category, summary, body, status, published_at)
 values (v_slug, trim(p_title), nullif(trim(p_category),''),
 nullif(trim(p_summary),''), nullif(trim(p_body),''),
 coalesce(nullif(p_status,''), 'draft'),
 case when p_status = 'published' then now() end)
 on conflict (slug) do update set
 title = excluded.title, category = excluded.category,
 summary = excluded.summary, body = excluded.body,
 status = excluded.status, updated_at = now();
 perform public.dvn12_audit('article_saved', 'article', v_slug,
 jsonb_build_object('status', p_status));
 return jsonb_build_object('ok', true,'slug', v_slug);
end $$;
grant execute on function public.admin12_article_save(
 text, text, text, text, text) to authenticated;

-- 12) Payments + invoices (CSV export for complete list)
create or replace function public.admin12_payments()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_orders jsonb:= '[]'::jsonb; v_invoices jsonb:= '[]'::jsonb;
begin
 perform public.dvn12_require(array['super_admin','admin']);
 if to_regclass('public.billing_orders') is not null then
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', id, 'kind', kind, 'plan_code', plan_code,
 'pack_credits', pack_credits,
 'billing_interval', billing_interval,
 'base_inr', round(base_money / 100.0, 2),
 'gst_inr', round(gst_money / 100.0, 2),
 'total_inr', round(total_money / 100.0, 2),
'status', status, 'is_test', is_test,
 'buyer_name', buyer_name, 'buyer_email', buyer_email,
 'buyer_gstin', buyer_gstin,
 'razorpay_order_id', razorpay_order_id,
 'razorpay_payment_id', razorpay_payment_id,
 'created_at', created_at) order by created_at desc),
 '[]'::jsonb)
 into v_orders
 from (select * from public.billing_orders
 order by created_at desc limit 1000) o;
 end if;
 if to_regclass('public.billing_invoices') is not null then
 select coalesce(jsonb_agg(jsonb_build_object(
 'invoice_number', invoice_number,
 'invoice_date', invoice_date,'status', status,
 'buyer_name', buyer_name, 'buyer_gstin', buyer_gstin,
 'description', description,'sac_code', sac_code,
 'base_inr', round(base_money / 100.0, 2),
 'gst_rate', gst_rate,
 'gst_inr', round(gst_money / 100.0, 2),
 'total_inr', round(total_money / 100.0, 2),
 'order_id', order_id) order by invoice_date desc),
 '[]'::jsonb)
 into v_invoices
 from (select * from public.billing_invoices
 order by created_at desc limit 1000) i;
 end if;
 return jsonb_build_object('orders', v_orders,
 'invoices', v_invoices);
end $$;
grant execute on function public.admin12_payments() to authenticated;

-- 13) Broadcast (in-app; bahari channel Module 11 from template)
create or replace function public.dvn12_segment_users(
 p_segment text, p_value text)
returns uuid[] language plpgsql security definer
set search_path = public as $$
declare v uuid[]:= '{}';
begin
 begin
 if p_segment = 'chapter' then
 select coalesce(array_agg(distinct member_id), '{}') into v
 from public.group_members
 where group_id::text = p_value and status = 'active';
 elsif p_segment = 'city' then
 select coalesce(array_agg(distinct
 coalesce(owner_id, user_id::text::uuid)), '{}') into v
 from public.business_profiles
 where lower(coalesce(city,'')) = lower(coalesce(p_value,''));
 elsif p_segment = 'category' then
 select coalesce(array_agg(distinct
 coalesce(owner_id, user_id::text::uuid)), '{}') into v
 from public.business_profiles
 where lower(coalesce(main_category,'')) =
 lower(coalesce(p_value,''));
 elsif p_segment = 'plan' then
 select coalesce(array_agg(distinct
 coalesce(owner_id, user_id::text::uuid)), '{}') into v
 from public.business_profiles
 where lower(coalesce(plan,'free')) =
 lower(coalesce(p_value,'free'));
 elsif p_segment = 'verified' then
 select coalesce(array_agg(distinct
 coalesce(owner_id, user_id::text::uuid)), '{}') into v
 from public.business_profiles
 where coalesce(verification_level,'none') <> 'none';
 else
 select coalesce(array_agg(distinct
 coalesce(owner_id, user_id::text::uuid)), '{}') into v
 from public.business_profiles;
 end if;
 exception when others then v:= '{}';
 end;
 select coalesce(array_agg(distinct u), '{}') into v
 from unnest(v) u where u is not null;
 return v;
end $$;
revoke execute on function public.dvn12_segment_users(text, text)
 from public, anon, authenticated;

create or replace function public.admin12_broadcast_preview(
 p_segment text, p_value text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_admin boolean:= public.dvn12_has(array['super_admin','admin']);
 v_mine text[]:= public.dvn12_my_chapters();
begin
 perform public.dvn12_require(
 array['super_admin','admin','chapter_leader']);
 if not v_admin and not (p_segment = 'chapter'
 and p_value = any(v_mine)) then
 raise exception 'ROLE_NOT_ALLOWED';
 end if;
 return jsonb_build_object('recipients',
 coalesce(array_length(
 public.dvn12_segment_users(p_segment, p_value), 1), 0));
end $$;
grant execute on function public.admin12_broadcast_preview(text, text)
 to authenticated;

create or replace function public.admin12_broadcast_send(
 p_segment text, p_value text, p_title text, p_body text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_admin boolean:= public.dvn12_has(array['super_admin','admin']);
 v_mine text[]:= public.dvn12_my_chapters();
 v_users uuid[]; v_count int:= 0; v_id uuid;
begin
 perform public.dvn12_require(
 array['super_admin','admin','chapter_leader']);
 if not v_admin and not (p_segment = 'chapter'
 and p_value = any(v_mine)) then
 raise exception 'ROLE_NOT_ALLOWED';
 end if;
 if coalesce(trim(p_title),'') = ''
 or coalesce(trim(p_body),'') = '' then
 raise exception 'TITLE_BODY_REQUIRED';
 end if;
 v_users:= public.dvn12_segment_users(p_segment, p_value);
 insert into public.notifications (user_id, kind, title, body, link)
 select u, 'broadcast', trim(p_title), trim(p_body), '#notifications'
 from unnest(v_users) u;
 get diagnostics v_count = row_count;
 insert into public.dvn_broadcasts
 (segment, segment_value, channel, title, body,
 recipient_count, created_by)
 values (p_segment, p_value, 'in_app', trim(p_title),
 trim(p_body), v_count, auth.uid())
 returning id into v_id;
 perform public.dvn12_audit('broadcast_sent', 'broadcast',
 v_id::text, jsonb_build_object('segment', p_segment,
 'value', p_value, 'recipients', v_count));
 return jsonb_build_object('ok', true, 'recipients', v_count,
 'id', v_id);
end $$;
grant execute on function public.admin12_broadcast_send(
 text, text, text, text) to authenticated;

create or replace function public.admin12_broadcasts()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_rows jsonb;
begin
 perform public.dvn12_require(
 array['super_admin','admin','chapter_leader']);
 select coalesce(jsonb_agg(to_jsonb(b) order by b.created_at desc),
 '[]'::jsonb)
 into v_rows
 from (select * from public.dvn_broadcasts
 where public.dvn12_has(array['super_admin','admin'])
 or created_by = auth.uid()
 order by created_at desc limit 100) b;
 return v_rows;
end $$;
grant execute on function public.admin12_broadcasts() to authenticated;

-- 14) Settings (soft) + audit log
create or replace function public.admin12_settings()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v jsonb:= '{}'::jsonb;
begin
 perform public.dvn12_require(array['super_admin','admin']);
 begin
 select coalesce(jsonb_object_agg(key, value), '{}'::jsonb)
 into v from public.platform_settings
 where key in ('hard_rules','site_notice','support_email',
 'community_name','registration_open');
 exception when others then v:= '{}'::jsonb;
 end;
 return jsonb_build_object('settings', v, 'hard_rules',
 jsonb_build_object('max_members_per_lead', 5,
 'response_hours', 24, 'priority_hours', 2));
end $$;
grant execute on function public.admin12_settings() to authenticated;

create or replace function public.admin12_set_setting(
 p_key text, p_value jsonb)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 perform public.dvn12_require(array['super_admin','admin']);
 if p_key = 'hard_rules'
 or p_key ilike '%max_members%'
 or p_key ilike '%response_hours%'
 or p_key ilike '%priority_hours%' then
 raise exception 'HARD_RULE_LOCKED';
 end if;
 if p_key not in ('site_notice','support_email',
 'community_name','registration_open') then
 raise exception 'BAD_SETTING';
 end if;
 update public.platform_settings
 set value = p_value, updated_at = now() where key = p_key;
 if not found then
 insert into public.platform_settings (key, value, updated_at)
 values (p_key, p_value, now());
 end if;
 perform public.dvn12_audit('setting_saved','setting', p_key,
 jsonb_build_object('value', p_value));
 return jsonb_build_object('ok', true);
end $$;
grant execute on function public.admin12_set_setting(text, jsonb)
 to authenticated;

create or replace function public.admin12_audit_log(p_search text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_rows jsonb:= '[]'::jsonb; v_cols text[];
 v_actor text; v_entity text; v_eid text; v_details text;
begin
 perform public.dvn12_require(array['super_admin','admin']);
 select array_agg(column_name) into v_cols
 from information_schema.columns
 where table_schema = 'public' and table_name = 'audit_log';
 if v_cols is null then return v_rows; end if;
 v_actor:= case when 'actor_id' = any(v_cols) then 'a.actor_id'
 when 'actor' = any(v_cols) then 'a.actor'
 else 'null::uuid' end;
 v_entity:= case when 'entity' = any(v_cols) then 'a.entity'
 when 'table_name' = any(v_cols)
 then 'a.table_name' else 'null::text' end;
 v_eid:= case when 'entity_id' = any(v_cols)
 then 'a.entity_id::text'
 when 'record_id' = any(v_cols)
 then 'a.record_id::text' else 'null::text' end;
 v_details:= case when 'details' = any(v_cols) then 'a.details'
 when 'new_data' = any(v_cols) then 'a.new_data'
 else 'null::jsonb' end;
 begin
 execute format($q$
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', a.id::text,
 'actor_id', (%s)::text,
 'actor_email', u.email,
 'action', a.action,
 'entity', %s,
 'entity_id', %s,
 'details', %s,
 'created_at', a.created_at)
 order by a.created_at desc), '[]'::jsonb)
 from (select * from public.audit_log
 where coalesce(trim($1),'') = ''
 or action ilike '%%' || $1 || '%%'
 order by created_at desc limit 300) a
 left join auth.users u on u.id = %s$q$,
 v_actor, v_entity, v_eid, v_details, v_actor)
 into v_rows using p_search;
 exception when others then v_rows:= '[]'::jsonb;
 end;
 return v_rows;
end $$;
grant execute on function public.admin12_audit_log(text)
 to authenticated;

select 'Module 12 ready -- Control Room, role-limited tools, analytics, hard rules locked' as result;
