-- DV Nation Community · Module 8
-- Events: Online / City Meetup / Workshop / Site Visit (Run once)
-- Project: DV NATION COMMUNITY (mwhkizwooqhrnrnqtjfn). New project not.
-- Module 2/3/6/7 SQL before ran hon then most good; this SQL additive
-- is, some delete not does.
--
-- Truth status: events did any table from before not is. Existing tables
-- REUSE are happening:
-- community_groups (from chapter event to connect -- chapter_id),
-- business_profiles (host/attendee of name, city),
-- notifications (RSVP, waitlist promotion, reminders),
-- audit_log (every big action of record),
-- billing_config (Module 6 one GST rate, Razorpay key id,
-- checkout endpoint, live_enabled -- paid ticket from that very will run).
-- Only these are created:
-- community_events, event_ticket_types, event_rsvps,
-- event_orders, event_feedback, event_gallery, event_reminders,
-- event_links (online link + complete address private, only confirmed
-- to members from RPC is received is -- in public list ever not).
--
-- Rules database RPCs enforce do are:
-- * Type: online / meetup / workshop / site_visit.
-- * RSVP only login member; one member did one active seat per event;
-- qty 1-5 (guest name with). Seat full = waitlist, seat empty
-- happen only most old waitlist one your own you promote + notification.
-- * Paid ticket: price + GST (from billing_config), amount always
-- server-side. Payment Razorpay TEST MODE structure is --
-- live_enabled=on false live payment of activation reject will be.
-- Seat payment webhook signature on verify hone only firm
-- (activate_event_order only service_role / Edge Function).
-- Browser of success message seat ever firm not does.
-- Card details kahin store not happen.
-- * QR check-in: every RSVP of your own ticket code (DVN-XXXXXXXX).
-- Check-in only host or admin; one code one only baar will run.
-- * Reminders: on RSVP notification; from event 24 hours and
-- 1 hours before of reminder dvn8_send_due_reminders() sends is
-- (pg_cron from Run every 15 minute -- below note is), and admin
-- from haath also bhej can is. Every in bhej event_reminders people.
-- * Feedback only that very of whose seat confirmed/checked-in thi and
-- event start are already are. Gallery photo attendee bhej can is,
-- host/admin approve kare tabhi public will show.
-- * Member of event request pending goes is; admin approve kare
-- tabhi live. Phone/email kahin public not happens.

-- 1) Missing tables
create table if not exists public.community_events (
 id uuid primary key default gen_random_uuid(),
 slug text unique,
 title text not null,
 event_type text not null default 'meetup'
 check (event_type in ('online','meetup','workshop','site_visit')),
 category text,
 description text,
 agenda jsonb not null default '[]'::jsonb,
 host_id uuid,
 host_name text,
 chapter_id text,
 city text,
 state text,
 venue_name text,
 cover_url text,
 starts_at timestamptz not null,
 ends_at timestamptz,
 timezone text not null default 'Asia/Kolkata',
 capacity int check (capacity is null or capacity between 5 and 5000),
 status text not null default 'pending'
 check (status in ('pending','live','cancelled','completed','rejected')),
 feedback_open boolean not null default true,
 created_by uuid,
 decided_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

create table if not exists public.event_ticket_types (
 id uuid primary key default gen_random_uuid(),
 event_id uuid not null references public.community_events(id)
 on delete cascade,
 name text not null default 'General',
 price_inr numeric not null default 0 check (price_inr >= 0),
 quota int check (quota is null or quota > 0),
 sort_order int not null default 1,
 is_active boolean not null default true,
 created_at timestamptz not null default now()
);

create table if not exists public.event_rsvps (
 id uuid primary key default gen_random_uuid(),
 event_id uuid not null references public.community_events(id)
 on delete cascade,
 user_id uuid not null,
 ticket_type_id uuid references public.event_ticket_types(id),
 qty int not null default 1 check (qty between 1 and 5),
 guest_names jsonb not null default '[]'::jsonb,
 status text not null default 'confirmed'
 check (status in ('confirmed','waitlist','cancelled','checked_in')),
 waitlist_position int,
 ticket_code text unique,
 payment_status text not null default 'free'
 check (payment_status in
 ('free','pending','paid','refund_pending','refunded')),
 order_id uuid,
 remind boolean not null default true,
 checked_in_at timestamptz,
 checked_in_by uuid,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

create table if not exists public.event_orders (
 id uuid primary key default gen_random_uuid(),
 rsvp_id uuid not null references public.event_rsvps(id)
 on delete cascade,
 event_id uuid not null references public.community_events(id)
 on delete cascade,
 user_id uuid not null,
 base_money bigint not null,
 gst_money bigint not null default 0,
 gst_rate numeric not null default 18,
 amount_money bigint not null,
 currency text not null default 'INR',
 status text not null default 'created'
 check (status in ('created','paid','failed','refunded')),
 razorpay_order_id text,
 razorpay_payment_id text,
 is_test boolean not null default true,
 idempotency_key text unique,
 paid_at timestamptz,
 created_at timestamptz not null default now()
);

create table if not exists public.event_feedback (
 id uuid primary key default gen_random_uuid(),
 event_id uuid not null references public.community_events(id)
 on delete cascade,
 user_id uuid not null,
 rating int not null check (rating between 1 and 5),
 quality int check (quality between 1 and 5),
 venue int check (venue between 1 and 5),
 value_for_money int check (value_for_money between 1 and 5),
 comment text,
 recommend boolean,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique (event_id, user_id)
);

create table if not exists public.event_gallery (
 id uuid primary key default gen_random_uuid(),
 event_id uuid not null references public.community_events(id)
 on delete cascade,
 user_id uuid not null,
 image_url text not null,
 caption text,
 status text not null default 'pending'
 check (status in ('pending','approved','rejected')),
 created_at timestamptz not null default now()
);

create table if not exists public.event_reminders (
 id uuid primary key default gen_random_uuid(),
 event_id uuid not null references public.community_events(id)
 on delete cascade,
 kind text not null,
 sent_count int not null default 0,
 sent_by uuid,
 created_at timestamptz not null default now()
);

-- Online link + complete address in private table: in public list
-- only venue of name and city goes is.
create table if not exists public.event_links (
 event_id uuid primary key references public.community_events(id)
 on delete cascade,
 meeting_link text,
 address_line text,
 map_url text,
 updated_at timestamptz not null default now()
);

alter table public.community_events enable row level security;
alter table public.event_ticket_types enable row level security;
alter table public.event_rsvps enable row level security;
alter table public.event_orders enable row level security;
alter table public.event_feedback enable row level security;
alter table public.event_gallery enable row level security;
alter table public.event_reminders enable row level security;
alter table public.event_links enable row level security;
revoke all on public.community_events from anon, authenticated;
revoke all on public.event_ticket_types from anon, authenticated;
revoke all on public.event_rsvps from anon, authenticated;
revoke all on public.event_orders from anon, authenticated;
revoke all on public.event_feedback from anon, authenticated;
revoke all on public.event_gallery from anon, authenticated;
revoke all on public.event_reminders from anon, authenticated;
revoke all on public.event_links from anon, authenticated;
grant all on public.community_events, public.event_ticket_types,
 public.event_rsvps, public.event_orders, public.event_feedback,
 public.event_gallery, public.event_reminders, public.event_links
 to service_role;

create index if not exists community_events_live_idx
 on public.community_events(status, starts_at);
create index if not exists community_events_city_idx
 on public.community_events(city, starts_at);
create index if not exists event_rsvps_event_idx
 on public.event_rsvps(event_id, status, created_at);
create index if not exists event_rsvps_user_idx
 on public.event_rsvps(user_id, created_at desc);
do $$
begin
 create unique index event_rsvps_one_active_uidx
 on public.event_rsvps(event_id, user_id)
 where status in ('confirmed','waitlist','checked_in');
exception when others then null;
end $$;
create index if not exists event_orders_rsvp_idx
 on public.event_orders(rsvp_id, created_at desc);
create index if not exists event_gallery_event_idx
 on public.event_gallery(event_id, status, created_at desc);
create index if not exists event_reminders_event_idx
 on public.event_reminders(event_id, kind, created_at desc);

-- 2) Helpers (Module 7 one only pattern, your own name with)
create or replace function public.dvn8_is_admin()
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

create or replace function public.dvn8_notify(
 p_uid uuid, p_title text, p_body text)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.notifications (user_id, title, message, type)
 values (p_uid, p_title, p_body, 'event');
 exception when others then null;
 end;
end $$;

create or replace function public.dvn8_audit(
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

create or replace function public.dvn8_name(p_uid uuid)
returns text language plpgsql security definer
set search_path = public as $$
declare v text;
begin
 select coalesce(nullif(bp.business_name,''), nullif(bp.full_name,''))
 into v from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text) = p_uid::text
 order by bp.completeness desc nulls last limit 1;
 return coalesce(v, 'DV Nation member');
exception when others then
 return 'DV Nation member';
end $$;

create or replace function public.dvn8_cfg(p_key text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v jsonb;
begin
 select value into v from public.billing_config where key = p_key;
 return v;
exception when others then
 return null;
end $$;

create or replace function public.dvn8_seats(p_event uuid)
returns int language sql security definer
set search_path = public as $$
 select coalesce(sum(qty),0)::int from public.event_rsvps
 where event_id = p_event and status in ('confirmed','checked_in');
$$;

create or replace function public.dvn8_code()
returns text language plpgsql security definer
set search_path = public as $$
declare v text;
begin
 loop
 v:= 'DVN-' || upper(substr(md5(random()::text
 || clock_timestamp()::text), 1, 8));
 exit when not exists (
 select 1 from public.event_rsvps where ticket_code = v);
 end loop;
 return v;
end $$;

create or replace function public.dvn8_rsvp_json(r public.event_rsvps)
returns jsonb language sql security definer
set search_path = public as $$
 select jsonb_build_object(
 'id', r.id, 'event_id', r.event_id, 'qty', r.qty,
 'guest_names', r.guest_names,'status', r.status,
 'waitlist_position', r.waitlist_position,
 'ticket_code', r.ticket_code,
 'payment_status', r.payment_status,
 'ticket_type_id', r.ticket_type_id,
 'remind', r.remind, 'checked_in_at', r.checked_in_at,
 'created_at', r.created_at);
$$;

create or replace function public.dvn8_event_json(
 p_event uuid, p_detail boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 e public.community_events; v_uid uuid:= auth.uid();
 v_my public.event_rsvps; v_can_private boolean:= false;
 v_tickets jsonb; v_gallery jsonb; v_feedback jsonb;
begin
 select * into e from public.community_events where id = p_event;
 if not found then return null; end if;
 if v_uid is not null then
 select * into v_my from public.event_rsvps
 where event_id = e.id and user_id = v_uid
 and status in ('confirmed','waitlist','checked_in')
 limit 1;
 end if;
 v_can_private:= public.dvn8_is_admin()
 or (v_uid is not null and e.host_id = v_uid)
 or (v_my.id is not null
 and v_my.status in ('confirmed','checked_in'));
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', t.id, 'name', t.name, 'price_inr', t.price_inr,
 'quota', t.quota,
'sold', coalesce((select sum(r.qty) from public.event_rsvps r
 where r.ticket_type_id = t.id
 and r.status in ('confirmed','checked_in')),0))
 order by t.sort_order, t.created_at), '[]'::jsonb)
 into v_tickets
 from public.event_ticket_types t
 where t.event_id = e.id and t.is_active = true;
 if p_detail then
 select coalesce(jsonb_agg(jsonb_build_object(
 'id', g.id, 'image_url', g.image_url, 'caption', g.caption,
 'by_name', public.dvn8_name(g.user_id),
 'created_at', g.created_at)
 order by g.created_at desc), '[]'::jsonb)
 into v_gallery
 from (select * from public.event_gallery
 where event_id = e.id and status = 'approved'
 order by created_at desc limit 60) g;
 select jsonb_build_object(
 'count', count(*),
 'avg_rating', round(avg(rating)::numeric, 1),
 'recommend_pct', case when count(*) filter
 (where recommend is not null) = 0 then null
 else round(100.0 * count(*) filter (where recommend)
 / count(*) filter (where recommend is not null)) end,
 'recent', coalesce((select jsonb_agg(jsonb_build_object(
 'rating', f.rating, 'comment', f.comment,
 'by_name', public.dvn8_name(f.user_id),
 'created_at', f.created_at)
 order by f.created_at desc)
 from (select * from public.event_feedback
 where event_id = e.id and coalesce(comment,'') <> ''
 order by created_at desc limit 20) f), '[]'::jsonb))
 into v_feedback
 from public.event_feedback where event_id = e.id;
 end if;
 return jsonb_build_object(
 'id', e.id,'slug', e.slug, 'title', e.title,
 'event_type', e.event_type, 'category', e.category,
 'description', e.description, 'agenda', e.agenda,
 'host_id', e.host_id,
 'host_name', coalesce(e.host_name,
 case when e.host_id is null then 'DV Nation'
 else public.dvn8_name(e.host_id) end),
 'chapter_id', e.chapter_id,
 'chapter_name', (select g.name from public.community_groups g
 where g.id::text = e.chapter_id limit 1),
 'city', e.city,'state', e.state, 'venue_name', e.venue_name,
 'cover_url', e.cover_url,
'starts_at', e.starts_at, 'ends_at', e.ends_at,
 'timezone', e.timezone, 'capacity', e.capacity,
'status', e.status, 'feedback_open', e.feedback_open,
'seats_taken', public.dvn8_seats(e.id),
'seats_left', case when e.capacity is null then null
 else greatest(e.capacity - public.dvn8_seats(e.id), 0) end,
 'waitlist_count', (select count(*)::int from public.event_rsvps
 where event_id = e.id and status = 'waitlist'),
 'ticket_types', v_tickets,
 'min_price_inr', (select min((t->>'price_inr')::numeric)
 from jsonb_array_elements(v_tickets) t),
 'my_rsvp', case when v_my.id is null then null
 else public.dvn8_rsvp_json(v_my) end,
 'meeting_link', case when v_can_private then
 (select l.meeting_link from public.event_links l
 where l.event_id = e.id) end,
 'address_line', case when v_can_private then
 (select l.address_line from public.event_links l
 where l.event_id = e.id) end,
 'map_url', case when v_can_private then
 (select l.map_url from public.event_links l
 where l.event_id = e.id) end,
 'gallery', coalesce(v_gallery, '[]'::jsonb),
 'feedback', v_feedback,
 'created_at', e.created_at);
exception when others then
 -- community_groups / business_profiles not hon then also event appears
 return jsonb_build_object(
 'id', e.id, 'title', e.title, 'event_type', e.event_type,
 'description', e.description, 'agenda', e.agenda,
 'host_name', coalesce(e.host_name, 'DV Nation'),
 'city', e.city,'state', e.state, 'venue_name', e.venue_name,
'starts_at', e.starts_at, 'ends_at', e.ends_at,
 'capacity', e.capacity,'status', e.status,
'seats_taken', public.dvn8_seats(e.id),
 'ticket_types', coalesce(v_tickets, '[]'::jsonb),
 'my_rsvp', case when v_my.id is null then null
 else public.dvn8_rsvp_json(v_my) end,
 'gallery', '[]'::jsonb, 'feedback', null);
end $$;

-- Waitlist promotion: seat empty are then most old before
create or replace function public.dvn8_promote(p_event uuid)
returns int language plpgsql security definer
set search_path = public as $$
declare
 e public.community_events; r public.event_rsvps; v_n int:= 0;
begin
 select * into e from public.community_events where id = p_event;
 if not found or e.capacity is null then return 0; end if;
 loop
 select * into r from public.event_rsvps
 where event_id = p_event and status = 'waitlist'
 order by created_at asc limit 1;
 exit when not found;
 exit when public.dvn8_seats(p_event) + r.qty > e.capacity;
 update public.event_rsvps
 set status = 'confirmed', waitlist_position = null,
 updated_at = now()
 where id = r.id;
 v_n:= v_n + 1;
 perform public.dvn8_notify(r.user_id,
 'Seat receive went — ' || e.title,
 case when r.payment_status = 'pending'
 then 'from Waitlist seat confirm is done is. Ticket of payment '
 || 'by doing seat firm, QR your is in My Tickets.'
 else 'from Waitlist seat confirm is done is. Ticket QR '
 || 'your is in My Tickets — on entry to show.'
 end);
 end loop;
 -- remaining waitlist did position again gin take
 update public.event_rsvps r
 set waitlist_position = w.pos, updated_at = now()
 from (select id, row_number() over (order by created_at) as pos
 from public.event_rsvps
 where event_id = p_event and status = 'waitlist') w
 where r.id = w.id;
 return v_n;
end $$;

-- 3) Public list + detail (without login also appears, private link not)
create or replace function public.event_list()
returns jsonb language sql security definer
set search_path = public as $$
 select coalesce(jsonb_agg(
 public.dvn8_event_json(e.id, false) order by e.starts_at asc),
 '[]'::jsonb)
 from (select id, starts_at from public.community_events
 where status in ('live','completed')
 and starts_at > now() - interval '90 days'
 order by starts_at asc limit 200) e;
$$;

create or replace function public.event_detail(p_event text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare e public.community_events;
begin
 select * into e from public.community_events
 where id::text = p_event or slug = p_event limit 1;
 if not found then raise exception 'EVENT_NOT_FOUND'; end if;
 if e.status not in ('live','completed','cancelled')
 and not public.dvn8_is_admin()
 and (auth.uid() is null or e.host_id <> auth.uid()) then
 raise exception 'EVENT_NOT_LIVE';
 end if;
 return public.dvn8_event_json(e.id, true);
end $$;

create or replace function public.my_events()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_rows jsonb;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
 'rsvp', public.dvn8_rsvp_json(r),
 'event', public.dvn8_event_json(r.event_id, false))
 order by e.starts_at asc), '[]'::jsonb)
 into v_rows
 from public.event_rsvps r
 join public.community_events e on e.id = r.event_id
 where r.user_id = v_uid
 and r.status in ('confirmed','waitlist','checked_in');
 return jsonb_build_object(
 'tickets', v_rows,
'stats', jsonb_build_object(
 'upcoming', (select count(*)::int from public.event_rsvps r
 join public.community_events e on e.id = r.event_id
 where r.user_id = v_uid
 and r.status in ('confirmed','checked_in')
 and e.starts_at > now()),
 'waitlist', (select count(*)::int from public.event_rsvps
 where user_id = v_uid and status = 'waitlist'),
 'attended', (select count(*)::int from public.event_rsvps
 where user_id = v_uid and status = 'checked_in'),
 'hosting', (select count(*)::int from public.community_events
 where host_id = v_uid and status in ('pending','live'))));
end $$;

-- 4) RSVP / waitlist / cancel / reminder toggle
create or replace function public.event_rsvp(
 p_event text, p_ticket_type text, p_qty int,
 p_guest_names jsonb, p_remind boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); e public.community_events;
 t public.event_ticket_types; r public.event_rsvps;
 v_qty int:= coalesce(p_qty, 1); v_status text; v_pos int;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into e from public.community_events
 where id::text = p_event or slug = p_event limit 1;
 if not found then raise exception 'EVENT_NOT_FOUND'; end if;
 if e.status <> 'live' then raise exception 'EVENT_NOT_LIVE'; end if;
 if e.starts_at <= now() then raise exception 'RSVP_CLOSED'; end if;
 if v_qty < 1 or v_qty > 5 then raise exception 'QTY_RANGE'; end if;
 select * into r from public.event_rsvps
 where event_id = e.id and user_id = v_uid
 and status in ('confirmed','waitlist','checked_in') limit 1;
 if found then
 return jsonb_build_object('already', true,
 'rsvp', public.dvn8_rsvp_json(r),
 'event', public.dvn8_event_json(e.id, true));
 end if;
 if p_ticket_type is not null and p_ticket_type <> '' then
 select * into t from public.event_ticket_types
 where id::text = p_ticket_type and event_id = e.id
 and is_active = true;
 if not found then raise exception 'TICKET_NOT_FOUND'; end if;
 else
 select * into t from public.event_ticket_types
 where event_id = e.id and is_active = true
 order by sort_order, created_at limit 1;
 end if;
 if t.id is not null and t.quota is not null
 and coalesce((select sum(qty) from public.event_rsvps
 where ticket_type_id = t.id
 and status in ('confirmed','checked_in')),0) + v_qty
 > t.quota then
 v_status:= 'waitlist';
 elsif e.capacity is not null
 and public.dvn8_seats(e.id) + v_qty > e.capacity then
 v_status:= 'waitlist';
 else
 v_status:= 'confirmed';
 end if;
 if v_status = 'waitlist' then
 select count(*) + 1 into v_pos from public.event_rsvps
 where event_id = e.id and status = 'waitlist';
 end if;
 insert into public.event_rsvps
 (event_id, user_id, ticket_type_id, qty, guest_names, status,
 waitlist_position, ticket_code, payment_status, remind)
 values (e.id, v_uid, t.id, v_qty,
 coalesce(p_guest_names, '[]'::jsonb), v_status, v_pos,
 public.dvn8_code(),
 case when coalesce(t.price_inr,0) > 0 then 'pending'
 else 'free' end,
 coalesce(p_remind, true))
 returning * into r;
 perform public.dvn8_notify(v_uid,
 case when v_status = 'waitlist'
 then 'in Waitlist name has arrived — ' || e.title
 else 'Seat firm — ' || e.title end,
 case when v_status = 'waitlist'
 then 'Seat is full, you waitlist #' || v_pos || ' on are. '
 || 'Seat empty happen only your own you promotion will be.'
 when r.payment_status = 'pending'
 then 'Ticket of payment by doing seat firm. QR My Tickets '
 || 'in is, calendar file from that very download do take.'
 else 'Ticket QR is in My Tickets. Calendar file download '
 || 'do take, event before reminder also will be received.' end);
 perform public.dvn8_audit(v_uid, 'event_rsvp', 'community_events',
 e.id::text, jsonb_build_object('status', v_status, 'qty', v_qty));
 return jsonb_build_object('already', false,
 'rsvp', public.dvn8_rsvp_json(r),
 'event', public.dvn8_event_json(e.id, true));
end $$;

create or replace function public.event_rsvp_cancel(p_rsvp text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); r public.event_rsvps;
 e public.community_events;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into r from public.event_rsvps where id::text = p_rsvp;
 if not found then raise exception 'RSVP_NOT_FOUND'; end if;
 if r.user_id <> v_uid and not public.dvn8_is_admin() then
 raise exception 'NOT_YOURS';
 end if;
 if r.status = 'checked_in' then
 raise exception 'ALREADY_CHECKED_IN';
 end if;
 if r.status = 'cancelled' then
 return jsonb_build_object('ok', true, 'already', true);
 end if;
 select * into e from public.community_events where id = r.event_id;
 update public.event_rsvps
 set status = 'cancelled', waitlist_position = null,
 payment_status = case when payment_status = 'paid'
 then 'refund_pending' else payment_status end,
 updated_at = now()
 where id = r.id;
 perform public.dvn8_promote(r.event_id);
 perform public.dvn8_notify(r.user_id,
 'RSVP cancel is done — ' || coalesce(e.title,'event'),
 case when r.payment_status = 'paid'
 then 'Your seat chhod gave went is. Paid ticket of refund '
 || 'team from Razorpay on original method will send.'
 else 'Your seat chhod gave went is. Man badle then again '
 || 'you can RSVP, seat are then receive will go.' end);
 perform public.dvn8_audit(v_uid, 'event_rsvp_cancel',
 'community_events', r.event_id::text,
 jsonb_build_object('rsvp_id', r.id));
 return jsonb_build_object('ok', true,
 'refund_pending', r.payment_status = 'paid');
end $$;

create or replace function public.event_rsvp_remind(
 p_rsvp text, p_on boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); r public.event_rsvps;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 update public.event_rsvps set remind = coalesce(p_on, true),
 updated_at = now()
 where id::text = p_rsvp and user_id = v_uid
 returning * into r;
 if not found then raise exception 'RSVP_NOT_FOUND'; end if;
 return jsonb_build_object('ok', true, 'remind', r.remind);
end $$;

-- 5) Paid ticket: order server-side, Razorpay test mode structure
create or replace function public.event_ticket_order(
 p_rsvp text, p_idempotency text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); r public.event_rsvps;
 e public.community_events; t public.event_ticket_types;
 o public.event_orders; v_rate numeric; v_base bigint;
 v_gst bigint; v_key text; v_endpoint text; v_live boolean;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into r from public.event_rsvps where id::text = p_rsvp;
 if not found then raise exception 'RSVP_NOT_FOUND'; end if;
 if r.user_id <> v_uid then raise exception 'NOT_YOURS'; end if;
 if r.status = 'waitlist' then raise exception 'WAITLIST_NO_PAY'; end if;
 if r.status not in ('confirmed','checked_in') then
 raise exception 'RSVP_NOT_ACTIVE';
 end if;
 if r.payment_status = 'paid' then
 raise exception 'ALREADY_PAID';
 end if;
 select * into e from public.community_events where id = r.event_id;
 select * into t from public.event_ticket_types
 where id = r.ticket_type_id;
 if t.id is null or coalesce(t.price_inr,0) <= 0 then
 raise exception 'FREE_TICKET';
 end if;
 if p_idempotency is not null and p_idempotency <> '' then
 select * into o from public.event_orders
 where idempotency_key = p_idempotency;
 if found then
 return jsonb_build_object('order_id', o.id,
 'amount_money', o.amount_money, 'base_money', o.base_money,
 'gst_money', o.gst_money, 'gst_rate', o.gst_rate,
 'already', true);
 end if;
 end if;
 v_rate:= coalesce((public.dvn8_cfg('gst_rate'))::text::numeric, 18);
 v_base:= round(t.price_inr * r.qty * 100)::bigint;
 v_gst:= round(v_base * v_rate / 100)::bigint;
 insert into public.event_orders
 (rsvp_id, event_id, user_id, base_money, gst_money, gst_rate,
 amount_money, idempotency_key, is_test)
 values (r.id, e.id, v_uid, v_base, v_gst, v_rate,
 v_base + v_gst, nullif(p_idempotency,''),
 coalesce((public.dvn8_cfg('payment_mode'))::text, '"test"')
 <> '"live"')
 returning * into o;
 update public.event_rsvps set order_id = o.id, updated_at = now()
 where id = r.id;
 v_key:= coalesce(public.dvn8_cfg('razorpay_key_id') #>> '{}', '');
 v_endpoint:= coalesce(
 public.dvn8_cfg('checkout_endpoint') #>> '{}', '');
 v_live:= coalesce(
 (public.dvn8_cfg('live_enabled'))::text::boolean, false);
 return jsonb_build_object(
 'order_id', o.id, 'amount_money', o.amount_money,
 'base_money', o.base_money, 'gst_money', o.gst_money,
 'gst_rate', o.gst_rate, 'currency', 'INR',
 'event_title', e.title, 'ticket_name', t.name, 'qty', r.qty,
 'razorpay_key_id', v_key, 'checkout_endpoint', v_endpoint,
 'live_enabled', v_live,
 'payment_mode', case when v_live then 'live' else 'test' end);
end $$;

-- Activation only Edge Function (service_role) -- webhook signature
-- verify happened without this call only not will be. Live payment owner approval
-- (billing_config.live_enabled) without reject.
create or replace function public.activate_event_order(
 p_order_id uuid, p_razorpay_order_id text,
 p_razorpay_payment_id text, p_is_test boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare o public.event_orders; e public.community_events;
 v_live boolean;
begin
 select * into o from public.event_orders where id = p_order_id
 for update;
 if not found then raise exception 'ORDER_NOT_FOUND'; end if;
 if o.status = 'paid' then
 return jsonb_build_object('ok', true, 'already', true);
 end if;
 v_live:= coalesce(
 (public.dvn8_cfg('live_enabled'))::text::boolean, false);
 if not coalesce(p_is_test, true) and not v_live then
 raise exception 'LIVE_NOT_ENABLED';
 end if;
 update public.event_orders
 set status = 'paid', razorpay_order_id = p_razorpay_order_id,
 razorpay_payment_id = p_razorpay_payment_id,
 is_test = coalesce(p_is_test, true), paid_at = now()
 where id = o.id;
 update public.event_rsvps
 set payment_status = 'paid', updated_at = now()
 where id = o.rsvp_id;
 select * into e from public.community_events where id = o.event_id;
 perform public.dvn8_notify(o.user_id,
 'Ticket firm — ' || coalesce(e.title,'event'),
 'Payment verify is done, seat is firm. Ticket QR My Tickets '
 || 'in is — on entry that very to show.');
 perform public.dvn8_audit(o.user_id, 'event_ticket_paid',
 'community_events', o.event_id::text,
 jsonb_build_object('order_id', o.id,
 'amount_money', o.amount_money, 'is_test', p_is_test));
 return jsonb_build_object('ok', true);
end $$;

create or replace function public.mark_event_order_failed(
 p_order_id uuid, p_razorpay_order_id text)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 update public.event_orders
 set status = 'failed', razorpay_order_id = p_razorpay_order_id
 where id = p_order_id and status = 'created';
 return jsonb_build_object('ok', true);
end $$;

-- 6) QR check-in (host / admin)
create or replace function public.event_checkin(
 p_event text, p_code text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); e public.community_events;
 r public.event_rsvps;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into e from public.community_events
 where id::text = p_event or slug = p_event limit 1;
 if not found then raise exception 'EVENT_NOT_FOUND'; end if;
 if e.host_id <> v_uid and not public.dvn8_is_admin() then
 raise exception 'HOST_ONLY';
 end if;
 select * into r from public.event_rsvps
 where event_id = e.id
 and upper(ticket_code) = upper(trim(coalesce(p_code,'')))
 limit 1;
 if not found then raise exception 'CODE_NOT_FOUND'; end if;
 if r.status = 'checked_in' then
 return jsonb_build_object('ok', false, 'already', true,
 'name', public.dvn8_name(r.user_id), 'qty', r.qty,
 'checked_in_at', r.checked_in_at);
 end if;
 if r.status = 'waitlist' then
 raise exception 'WAITLIST_NOT_CONFIRMED';
 end if;
 if r.status = 'cancelled' then raise exception 'RSVP_CANCELLED'; end if;
 if r.payment_status = 'pending' then
 raise exception 'PAYMENT_PENDING';
 end if;
 update public.event_rsvps
 set status = 'checked_in', checked_in_at = now(),
 checked_in_by = v_uid, updated_at = now()
 where id = r.id returning * into r;
 perform public.dvn8_audit(v_uid, 'event_checkin',
 'community_events', e.id::text,
 jsonb_build_object('rsvp_id', r.id, 'qty', r.qty));
 return jsonb_build_object('ok', true,
 'name', public.dvn8_name(r.user_id), 'qty', r.qty,
 'guest_names', r.guest_names,
 'checked_in_at', r.checked_in_at,
'seats_in', (select coalesce(sum(qty),0)::int
 from public.event_rsvps
 where event_id = e.id and status = 'checked_in'));
end $$;

-- 7) Feedback + gallery
create or replace function public.event_feedback_submit(
 p_event text, p_rating int, p_quality int, p_venue int,
 p_value int, p_comment text, p_recommend boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); e public.community_events;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into e from public.community_events
 where id::text = p_event or slug = p_event limit 1;
 if not found then raise exception 'EVENT_NOT_FOUND'; end if;
 if not e.feedback_open then raise exception 'FEEDBACK_CLOSED'; end if;
 if e.starts_at > now() then raise exception 'EVENT_NOT_STARTED'; end if;
 if coalesce(p_rating,0) < 1 or p_rating > 5 then
 raise exception 'RATING_RANGE';
 end if;
 if not exists (select 1 from public.event_rsvps
 where event_id = e.id and user_id = v_uid
 and status in ('confirmed','checked_in')) then
 raise exception 'NOT_ATTENDEE';
 end if;
 insert into public.event_feedback
 (event_id, user_id, rating, quality, venue, value_for_money,
 comment, recommend)
 values (e.id, v_uid, p_rating,
 case when p_quality between 1 and 5 then p_quality end,
 case when p_venue between 1 and 5 then p_venue end,
 case when p_value between 1 and 5 then p_value end,
 nullif(left(trim(coalesce(p_comment,'')), 800), ''),
 p_recommend)
 on conflict (event_id, user_id) do update
 set rating = excluded.rating, quality = excluded.quality,
 venue = excluded.venue,
 value_for_money = excluded.value_for_money,
 comment = excluded.comment,
 recommend = excluded.recommend, updated_at = now();
 return jsonb_build_object('ok', true,
 'event', public.dvn8_event_json(e.id, true));
end $$;

create or replace function public.event_gallery_add(
 p_event text, p_image_url text, p_caption text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); e public.community_events;
 v_status text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into e from public.community_events
 where id::text = p_event or slug = p_event limit 1;
 if not found then raise exception 'EVENT_NOT_FOUND'; end if;
 if coalesce(p_image_url,'') not like 'https://%' then
 raise exception 'IMAGE_URL_HTTPS';
 end if;
 if e.host_id = v_uid or public.dvn8_is_admin() then
 v_status:= 'approved';
 elsif exists (select 1 from public.event_rsvps
 where event_id = e.id and user_id = v_uid
 and status in ('confirmed','checked_in')) then
 v_status:= 'pending';
 else
 raise exception 'NOT_ATTENDEE';
 end if;
 insert into public.event_gallery
 (event_id, user_id, image_url, caption, status)
 values (e.id, v_uid, left(trim(p_image_url), 600),
 nullif(left(trim(coalesce(p_caption,'')), 200), ''), v_status);
 return jsonb_build_object('ok', true,'status', v_status,
 'event', public.dvn8_event_json(e.id, true));
end $$;

create or replace function public.event_gallery_decide(
 p_id text, p_approve boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); g public.event_gallery;
 e public.community_events;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into g from public.event_gallery where id::text = p_id;
 if not found then raise exception 'PHOTO_NOT_FOUND'; end if;
 select * into e from public.community_events where id = g.event_id;
 if e.host_id <> v_uid and not public.dvn8_is_admin() then
 raise exception 'HOST_ONLY';
 end if;
 update public.event_gallery
 set status = case when p_approve then 'approved'
 else 'rejected' end
 where id = g.id;
 return jsonb_build_object('ok', true);
end $$;

-- 8) Member host request (pending) -- admin approve kare then live
create or replace function public.event_host_create(p_payload jsonb)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); e public.community_events;
 v_title text:= trim(coalesce(p_payload->>'title',''));
 v_type text:= coalesce(p_payload->>'event_type','meetup');
 v_start timestamptz:= (p_payload->>'starts_at')::timestamptz;
 v_price numeric:= coalesce((p_payload->>'price_inr')::numeric, 0);
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if length(v_title) < 8 then raise exception 'TITLE_TOO_SHORT'; end if;
 if v_type not in ('online','meetup','workshop','site_visit') then
 raise exception 'BAD_TYPE';
 end if;
 if v_start is null or v_start <= now() then
 raise exception 'START_FUTURE';
 end if;
 if v_price < 0 then raise exception 'PRICE_RANGE'; end if;
 insert into public.community_events
 (title, event_type, category, description, agenda, host_id,
 host_name, chapter_id, city, state, venue_name, starts_at,
 ends_at, capacity, status, created_by)
 values (left(v_title, 120), v_type,
 nullif(p_payload->>'category',''),
 nullif(left(coalesce(p_payload->>'description',''), 2000),''),
 coalesce(p_payload->'agenda', '[]'::jsonb), v_uid,
 public.dvn8_name(v_uid),
 nullif(p_payload->>'chapter_id',''),
 nullif(p_payload->>'city',''), nullif(p_payload->>'state',''),
 nullif(p_payload->>'venue_name',''), v_start,
 (p_payload->>'ends_at')::timestamptz,
 (p_payload->>'capacity')::int, 'pending', v_uid)
 returning * into e;
 insert into public.event_ticket_types (event_id, name, price_inr)
 values (e.id, 'General', v_price);
 insert into public.event_links (event_id, meeting_link, address_line)
 values (e.id, nullif(p_payload->>'meeting_link',''),
 nullif(p_payload->>'address_line',''))
 on conflict (event_id) do update
 set meeting_link = excluded.meeting_link,
 address_line = excluded.address_line, updated_at = now();
 perform public.dvn8_audit(v_uid, 'event_host_request',
 'community_events', e.id::text,
 jsonb_build_object('title', e.title, 'type', v_type));
 return jsonb_build_object('ok', true, 'event_id', e.id,
'status', 'pending');
end $$;

-- 9) Reminders: due ones your own you (pg_cron), admin from haath also
create or replace function public.dvn8_send_reminders(
 p_event uuid, p_kind text, p_by uuid)
returns int language plpgsql security definer
set search_path = public as $$
declare e public.community_events; r record; v_n int:= 0;
begin
 select * into e from public.community_events where id = p_event;
 if not found then return 0; end if;
 for r in
 select user_id, status from public.event_rsvps
 where event_id = p_event
 and status in ('confirmed','waitlist') and remind = true
 loop
 perform public.dvn8_notify(r.user_id,
 'Reminder — ' || e.title,
 'Event ' || to_char(e.starts_at at time zone 'Asia/Kolkata',
 'DD Mon, HH12:MI AM') || ' baje is'
 || case when e.event_type = 'online'
 then ' (online — link is in My Tickets).'
 else ' — ' || coalesce(e.venue_name, e.city, '') || '.' end
 || case when r.status = 'waitlist'
 then ' You in now waitlist are, seat mile then news '
 || 'immediately will be received.'
 else ' Ticket QR with to keep.' end);
 v_n:= v_n + 1;
 end loop;
 insert into public.event_reminders (event_id, kind, sent_count, sent_by)
 values (p_event, p_kind, v_n, p_by);
 return v_n;
end $$;

-- pg_cron from Run every 15 minute (Supabase -> Database -> Extensions
-- -> pg_cron on by doing):
-- select cron.schedule('dvn-events-reminders', '*/15 * * * *',
-- $$select public.dvn8_send_due_reminders()$$);
create or replace function public.dvn8_send_due_reminders()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare e record; v_day int:= 0; v_hour int:= 0;
begin
 for e in
 select id from public.community_events
 where status = 'live'
 and starts_at between now() + interval '23 hours'
 and now() + interval '25 hours'
 and not exists (select 1 from public.event_reminders m
 where m.event_id = community_events.id and m.kind = 'day')
 loop
 v_day:= v_day + public.dvn8_send_reminders(e.id, 'day', null);
 end loop;
 for e in
 select id from public.community_events
 where status = 'live'
 and starts_at between now() + interval '45 minutes'
 and now() + interval '75 minutes'
 and not exists (select 1 from public.event_reminders m
 where m.event_id = community_events.id and m.kind = 'hour')
 loop
 v_hour:= v_hour + public.dvn8_send_reminders(e.id, 'hour', null);
 end loop;
 -- are already events completed mark
 update public.community_events set status = 'completed',
 updated_at = now()
 where status = 'live'
 and coalesce(ends_at, starts_at + interval '3 hours') < now();
 return jsonb_build_object('day_reminders', v_day,
 'hour_reminders', v_hour);
end $$;

-- 10) Admin: overview, save, decide, attendees, remind, feedback
create or replace function public.events_module8_status()
returns jsonb language sql security definer
set search_path = public as $$
 select jsonb_build_object(
 'ready', true,
 'live_events', (select count(*)::int from public.community_events
 where status = 'live'),
 'pending_events', (select count(*)::int
 from public.community_events where status = 'pending'),
 'rsvps', (select count(*)::int from public.event_rsvps
 where status in ('confirmed','waitlist','checked_in')));
$$;

create or replace function public.admin_events_overview()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn8_is_admin() then
 raise exception 'ADMIN_ONLY';
 end if;
 return jsonb_build_object(
'stats', jsonb_build_object(
 'live', (select count(*)::int from public.community_events
 where status = 'live' and starts_at > now()),
 'pending', (select count(*)::int from public.community_events
 where status = 'pending'),
'seats', (select coalesce(sum(qty),0)::int
 from public.event_rsvps
 where status in ('confirmed','checked_in')),
 'waitlist', (select count(*)::int from public.event_rsvps
 where status = 'waitlist'),
 'checked_in', (select coalesce(sum(qty),0)::int
 from public.event_rsvps where status = 'checked_in'),
 'ticket_revenue_money', (select coalesce(sum(amount_money),0)
 from public.event_orders where status = 'paid'),
 'avg_rating', (select round(avg(rating)::numeric,1)
 from public.event_feedback)),
 'pending', coalesce((select jsonb_agg(
 public.dvn8_event_json(e.id, false)
 order by e.created_at asc)
 from (select id, created_at from public.community_events
 where status = 'pending' limit 50) e), '[]'::jsonb),
 'events', coalesce((select jsonb_agg(
 public.dvn8_event_json(e.id, false)
 order by e.starts_at asc)
 from (select id, starts_at from public.community_events
 where status in ('live','completed','cancelled')
 and starts_at > now() - interval '90 days'
 order by starts_at asc limit 100) e), '[]'::jsonb),
 'gallery_pending', coalesce((select jsonb_agg(jsonb_build_object(
 'id', g.id, 'event_id', g.event_id,
 'event_title', (select title from public.community_events
 where id = g.event_id),
 'image_url', g.image_url, 'caption', g.caption,
 'by_name', public.dvn8_name(g.user_id),
 'created_at', g.created_at) order by g.created_at asc)
 from (select * from public.event_gallery
 where status = 'pending' limit 50) g), '[]'::jsonb),
 'feedback_recent', coalesce((select jsonb_agg(jsonb_build_object(
 'event_title', (select title from public.community_events
 where id = f.event_id),
 'rating', f.rating, 'comment', f.comment,
 'recommend', f.recommend,
 'by_name', public.dvn8_name(f.user_id),
 'created_at', f.created_at) order by f.created_at desc)
 from (select * from public.event_feedback
 order by created_at desc limit 30) f), '[]'::jsonb));
end $$;

create or replace function public.admin_event_save(
 p_id text, p_payload jsonb)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); e public.community_events;
 v_title text:= trim(coalesce(p_payload->>'title',''));
 v_type text:= coalesce(p_payload->>'event_type','meetup');
 v_start timestamptz:= (p_payload->>'starts_at')::timestamptz;
 t jsonb;
begin
 if not public.dvn8_is_admin() then
 raise exception 'ADMIN_ONLY';
 end if;
 if length(v_title) < 8 then raise exception 'TITLE_TOO_SHORT'; end if;
 if v_type not in ('online','meetup','workshop','site_visit') then
 raise exception 'BAD_TYPE';
 end if;
 if v_start is null then raise exception 'START_REQUIRED'; end if;
 if p_id is not null and p_id <> '' then
 update public.community_events set
 title = left(v_title, 120), event_type = v_type,
 category = nullif(p_payload->>'category',''),
 description = nullif(left(
 coalesce(p_payload->>'description',''), 2000),''),
 agenda = coalesce(p_payload->'agenda', agenda),
 host_name = nullif(p_payload->>'host_name',''),
 chapter_id = nullif(p_payload->>'chapter_id',''),
 city = nullif(p_payload->>'city',''),
 state = nullif(p_payload->>'state',''),
 venue_name = nullif(p_payload->>'venue_name',''),
 cover_url = nullif(p_payload->>'cover_url',''),
 starts_at = v_start,
 ends_at = (p_payload->>'ends_at')::timestamptz,
 capacity = (p_payload->>'capacity')::int,
 status = coalesce(nullif(p_payload->>'status',''), status),
 feedback_open = coalesce(
 (p_payload->>'feedback_open')::boolean, feedback_open),
 updated_at = now()
 where id::text = p_id returning * into e;
 if not found then raise exception 'EVENT_NOT_FOUND'; end if;
 else
 insert into public.community_events
 (title, event_type, category, description, agenda, host_id,
 host_name, chapter_id, city, state, venue_name, cover_url,
 starts_at, ends_at, capacity, status, created_by)
 values (left(v_title, 120), v_type,
 nullif(p_payload->>'category',''),
 nullif(left(coalesce(p_payload->>'description',''), 2000),''),
 coalesce(p_payload->'agenda', '[]'::jsonb), v_uid,
 coalesce(nullif(p_payload->>'host_name',''), 'DV Nation'),
 nullif(p_payload->>'chapter_id',''),
 nullif(p_payload->>'city',''), nullif(p_payload->>'state',''),
 nullif(p_payload->>'venue_name',''),
 nullif(p_payload->>'cover_url',''), v_start,
 (p_payload->>'ends_at')::timestamptz,
 (p_payload->>'capacity')::int,
 coalesce(nullif(p_payload->>'status',''), 'live'), v_uid)
 returning * into e;
 end if;
 -- ticket types: in payload came then that very set (old closed)
 if p_payload? 'ticket_types'
 and jsonb_typeof(p_payload->'ticket_types') = 'array'
 and jsonb_array_length(p_payload->'ticket_types') > 0 then
 update public.event_ticket_types set is_active = false
 where event_id = e.id;
 for t in select * from jsonb_array_elements(
 p_payload->'ticket_types') loop
 if coalesce(t->>'id','') <> '' and exists (
 select 1 from public.event_ticket_types
 where id::text = t->>'id' and event_id = e.id) then
 update public.event_ticket_types set
 name = coalesce(nullif(t->>'name',''), 'General'),
 price_inr = coalesce((t->>'price_inr')::numeric, 0),
 quota = (t->>'quota')::int, is_active = true
 where id::text = t->>'id';
 else
 insert into public.event_ticket_types
 (event_id, name, price_inr, quota, sort_order)
 values (e.id, coalesce(nullif(t->>'name',''), 'General'),
 coalesce((t->>'price_inr')::numeric, 0),
 (t->>'quota')::int,
 coalesce((t->>'sort_order')::int, 1));
 end if;
 end loop;
 elsif not exists (select 1 from public.event_ticket_types
 where event_id = e.id) then
 insert into public.event_ticket_types (event_id, name, price_inr)
 values (e.id, 'General',
 coalesce((p_payload->>'price_inr')::numeric, 0));
 end if;
 insert into public.event_links
 (event_id, meeting_link, address_line, map_url)
 values (e.id, nullif(p_payload->>'meeting_link',''),
 nullif(p_payload->>'address_line',''),
 nullif(p_payload->>'map_url',''))
 on conflict (event_id) do update
 set meeting_link = excluded.meeting_link,
 address_line = excluded.address_line,
 map_url = excluded.map_url, updated_at = now();
 perform public.dvn8_promote(e.id);
 perform public.dvn8_audit(v_uid, 'admin_event_save',
 'community_events', e.id::text,
 jsonb_build_object('title', e.title,'status', e.status));
 return jsonb_build_object('ok', true,
 'event', public.dvn8_event_json(e.id, true));
end $$;

create or replace function public.admin_event_decide(
 p_event text, p_approve boolean, p_note text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare e public.community_events;
begin
 if not public.dvn8_is_admin() then
 raise exception 'ADMIN_ONLY';
 end if;
 update public.community_events
 set status = case when p_approve then 'live' else 'rejected' end,
 decided_at = now(), updated_at = now()
 where id::text = p_event and status = 'pending'
 returning * into e;
 if not found then raise exception 'ALREADY_DECIDED'; end if;
 if e.host_id is not null then
 perform public.dvn8_notify(e.host_id,
 case when p_approve
 then 'Event live is done — ' || e.title
 else 'on Event request decision — ' || e.title end,
 case when p_approve
 then 'Your event on Events page is live. RSVP and QR '
 || 'check-in from wahin will run.'
 else coalesce(nullif(p_note,''),
 'Now this event live not are got. Detail sudhaar do '
 || 'Send again request.') end);
 end if;
 perform public.dvn8_audit(auth.uid(), 'admin_event_decide',
 'community_events', e.id::text,
 jsonb_build_object('approve', p_approve));
 return jsonb_build_object('ok', true,'status', e.status);
end $$;

create or replace function public.admin_event_attendees(p_event text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare e public.community_events;
begin
 if not public.dvn8_is_admin() then
 raise exception 'ADMIN_ONLY';
 end if;
 select * into e from public.community_events
 where id::text = p_event or slug = p_event limit 1;
 if not found then raise exception 'EVENT_NOT_FOUND'; end if;
 return jsonb_build_object(
 'event', public.dvn8_event_json(e.id, false),
 'attendees', coalesce((select jsonb_agg(jsonb_build_object(
 'id', r.id, 'name', public.dvn8_name(r.user_id),
 'qty', r.qty, 'guest_names', r.guest_names,
'status', r.status,
 'waitlist_position', r.waitlist_position,
 'payment_status', r.payment_status,
 'code_tail', right(coalesce(r.ticket_code,''), 4),
 'checked_in_at', r.checked_in_at,
 'created_at', r.created_at)
 order by case r.status when 'checked_in' then 0
 when 'confirmed' then 1 when 'waitlist' then 2 else 3 end,
 r.created_at asc)
 from public.event_rsvps r
 where r.event_id = e.id and r.status <> 'cancelled'),
 '[]'::jsonb),
 'reminders', coalesce((select jsonb_agg(jsonb_build_object(
 'kind', m.kind,'sent_count', m.sent_count,
 'created_at', m.created_at) order by m.created_at desc)
 from (select * from public.event_reminders
 where event_id = e.id
 order by created_at desc limit 20) m), '[]'::jsonb));
end $$;

create or replace function public.admin_event_remind(
 p_event text, p_kind text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare e public.community_events; v_n int;
begin
 if not public.dvn8_is_admin() then
 raise exception 'ADMIN_ONLY';
 end if;
 select * into e from public.community_events
 where id::text = p_event or slug = p_event limit 1;
 if not found then raise exception 'EVENT_NOT_FOUND'; end if;
 v_n:= public.dvn8_send_reminders(e.id,
 coalesce(nullif(p_kind,''), 'manual'), auth.uid());
 return jsonb_build_object('ok', true,'sent', v_n);
end $$;

-- 11) Permissions: public only list/detail/status, remaining login,
-- activation only service_role (Edge Function webhook)
revoke all on function
 public.dvn8_is_admin(), public.dvn8_notify(uuid,text,text),
 public.dvn8_audit(uuid,text,text,text,jsonb),
 public.dvn8_name(uuid), public.dvn8_cfg(text),
 public.dvn8_seats(uuid), public.dvn8_code(),
 public.dvn8_rsvp_json(public.event_rsvps),
 public.dvn8_event_json(uuid,boolean),
 public.dvn8_promote(uuid),
 public.dvn8_send_reminders(uuid,text,uuid),
 public.dvn8_send_due_reminders(),
 public.event_list(), public.event_detail(text),
 public.my_events(),
 public.event_rsvp(text,text,int,jsonb,boolean),
 public.event_rsvp_cancel(text),
 public.event_rsvp_remind(text,boolean),
 public.event_ticket_order(text,text),
 public.activate_event_order(uuid,text,text,boolean),
 public.mark_event_order_failed(uuid,text),
 public.event_checkin(text,text),
 public.event_feedback_submit(text,int,int,int,int,text,boolean),
 public.event_gallery_add(text,text,text),
 public.event_gallery_decide(text,boolean),
 public.event_host_create(jsonb),
 public.events_module8_status(),
 public.admin_events_overview(),
 public.admin_event_save(text,jsonb),
 public.admin_event_decide(text,boolean,text),
 public.admin_event_attendees(text),
 public.admin_event_remind(text,text)
from public, anon, authenticated;

grant execute on function
 public.event_list(), public.event_detail(text),
 public.events_module8_status()
to anon, authenticated;

grant execute on function
 public.my_events(),
 public.event_rsvp(text,text,int,jsonb,boolean),
 public.event_rsvp_cancel(text),
 public.event_rsvp_remind(text,boolean),
 public.event_ticket_order(text,text),
 public.event_checkin(text,text),
 public.event_feedback_submit(text,int,int,int,int,text,boolean),
 public.event_gallery_add(text,text,text),
 public.event_gallery_decide(text,boolean),
 public.event_host_create(jsonb),
 public.admin_events_overview(),
 public.admin_event_save(text,jsonb),
 public.admin_event_decide(text,boolean,text),
 public.admin_event_attendees(text),
 public.admin_event_remind(text,text)
to authenticated;

grant execute on function
 public.activate_event_order(uuid,text,text,boolean),
 public.mark_event_order_failed(uuid,text),
 public.dvn8_send_due_reminders()
to service_role;

notify pgrst, 'reload schema';
select 'Module 8 ready -- events, RSVP, waitlist, ticket, QR check-in, reminders, feedback, gallery' as result;
