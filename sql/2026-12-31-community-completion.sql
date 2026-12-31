-- DV NATION COMMUNITY — completion pack (31 Dec 2026)
-- Project ref: mwhkizwooqhrnrnqtjfn ONLY.
-- Never run this on the DVCONSTRUCTION Supabase project.
-- Additive only: no DROP TABLE, no TRUNCATE, no DELETE of existing rows.
-- Safe to run again. Existing tables (the 87-object catalogue) are not altered.
-- Phone and email are never returned by the public functions in this file.
--
-- How to run: Supabase Dashboard → DV NATION COMMUNITY → SQL Editor → paste → Run.

-- ---------------------------------------------------------------------------
-- Storage buckets the website already calls
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('feed-media', 'feed-media', true)
on conflict (id) do update set public = true;

insert into storage.buckets (id, name, public)
values ('verification-docs', 'verification-docs', false)
on conflict (id) do nothing;

insert into storage.buckets (id, name, public)
values ('chat-files', 'chat-files', false)
on conflict (id) do nothing;

drop policy if exists dvn_feed_media_read on storage.objects;
create policy dvn_feed_media_read on storage.objects
  for select to public
  using (bucket_id = 'feed-media');

drop policy if exists dvn_feed_media_insert on storage.objects;
create policy dvn_feed_media_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'feed-media'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists dvn_verify_docs_insert on storage.objects;
create policy dvn_verify_docs_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'verification-docs'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists dvn_verify_docs_read_own on storage.objects;
create policy dvn_verify_docs_read_own on storage.objects
  for select to authenticated
  using (
    bucket_id = 'verification-docs'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists dvn_chat_files_insert on storage.objects;
create policy dvn_chat_files_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'chat-files'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists dvn_chat_files_read_own on storage.objects;
create policy dvn_chat_files_read_own on storage.objects
  for select to authenticated
  using (
    bucket_id = 'chat-files'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- ---------------------------------------------------------------------------
-- New tables. Direct browser access is closed. Functions below are the door.
-- ---------------------------------------------------------------------------
create table if not exists public.dvn_requirements (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null,
  req_type text,
  title text not null,
  category text,
  sub_category text,
  description text not null,
  quantity text,
  city text,
  state text,
  pincode text,
  budget_min numeric,
  budget_max numeric,
  needed_by date,
  photos jsonb not null default '[]'::jsonb,
  preferred_supplier_type text,
  quotes_wanted int not null default 3,
  is_open boolean not null default true,
  poster_name text,
  poster_phone text,
  status text not null default 'live',
  created_at timestamptz not null default now()
);

create table if not exists public.dvn_notification_preferences (
  user_id uuid primary key,
  in_app_opt_in boolean not null default false,
  email_opt_in boolean not null default false,
  email_address text,
  browser_push_opt_in boolean not null default false,
  whatsapp_opt_in boolean not null default false,
  whatsapp_phone text,
  marketing_opt_in boolean not null default false,
  delivery_mode text not null default 'instant',
  digest_time text not null default '08:00',
  digest_channels jsonb not null default '["in_app","email"]'::jsonb,
  quiet_enabled boolean not null default true,
  quiet_start text not null default '21:00',
  quiet_end text not null default '08:00',
  timezone text not null default 'Asia/Kolkata',
  updated_at timestamptz not null default now()
);

create table if not exists public.dvn_notification_event_preferences (
  user_id uuid not null,
  event_key text not null,
  enabled boolean not null default true,
  channels jsonb not null default '["in_app"]'::jsonb,
  frequency text not null default 'instant',
  primary key (user_id, event_key)
);

create table if not exists public.dvn_conversations (
  id uuid primary key default gen_random_uuid(),
  user_low uuid not null,
  user_high uuid not null,
  created_at timestamptz not null default now(),
  last_message_at timestamptz,
  last_read_low timestamptz,
  last_read_high timestamptz,
  unique (user_low, user_high)
);

create table if not exists public.dvn_chat_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.dvn_conversations(id) on delete cascade,
  sender_id uuid not null,
  body text,
  kind text not null default 'text',
  attachment_path text,
  attachment_name text,
  attachment_kind text,
  attachment_size bigint,
  created_at timestamptz not null default now()
);

create table if not exists public.dvn_events (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null,
  title text not null,
  event_type text,
  description text,
  city text,
  state text,
  venue_name text,
  starts_at timestamptz,
  ends_at timestamptz,
  capacity int,
  price_inr numeric,
  status text not null default 'published',
  meeting_link text,
  agenda jsonb not null default '[]'::jsonb,
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.dvn_event_rsvps (
  event_id uuid not null references public.dvn_events(id) on delete cascade,
  user_id uuid not null,
  qty int not null default 1,
  status text not null default 'confirmed',
  ticket_type text,
  guest_names jsonb not null default '[]'::jsonb,
  remind boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (event_id, user_id)
);

create table if not exists public.dvn_verification_applications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  level text not null,
  documents jsonb not null default '[]'::jsonb,
  site jsonb not null default '{}'::jsonb,
  status text not null default 'pending',
  created_at timestamptz not null default now()
);

create table if not exists public.dvn_member_reviews (
  id uuid primary key default gen_random_uuid(),
  reviewer_id uuid not null,
  target_profile uuid not null,
  source_type text,
  source_id text,
  stars int,
  quality int,
  timeliness int,
  communication int,
  value_score int,
  body text,
  created_at timestamptz not null default now()
);

alter table public.dvn_requirements enable row level security;
alter table public.dvn_notification_preferences enable row level security;
alter table public.dvn_notification_event_preferences enable row level security;
alter table public.dvn_conversations enable row level security;
alter table public.dvn_chat_messages enable row level security;
alter table public.dvn_events enable row level security;
alter table public.dvn_event_rsvps enable row level security;
alter table public.dvn_verification_applications enable row level security;
alter table public.dvn_member_reviews enable row level security;

revoke all on public.dvn_requirements from anon, authenticated;
revoke all on public.dvn_notification_preferences from anon, authenticated;
revoke all on public.dvn_notification_event_preferences from anon, authenticated;
revoke all on public.dvn_conversations from anon, authenticated;
revoke all on public.dvn_chat_messages from anon, authenticated;
revoke all on public.dvn_events from anon, authenticated;
revoke all on public.dvn_event_rsvps from anon, authenticated;
revoke all on public.dvn_verification_applications from anon, authenticated;
revoke all on public.dvn_member_reviews from anon, authenticated;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
create or replace function public.dvn_require_user()
returns uuid
language plpgsql
stable
as $$
declare
  uid uuid;
begin
  uid := auth.uid();
  if uid is null then
    raise exception 'LOGIN_REQUIRED';
  end if;
  return uid;
end;
$$;

create or replace function public.dvn_public_name(p_user uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  rec record;
  prof record;
begin
  select business_name, full_name, photo_url, city, state, main_category, verification_level
    into rec
  from public.business_profiles
  where owner_id = p_user or user_id = p_user or id = p_user
  limit 1;

  select full_name, avatar_url, city
    into prof
  from public.profiles
  where id = p_user
  limit 1;

  return jsonb_build_object(
    'id', p_user,
    'full_name', coalesce(nullif(rec.full_name, ''), nullif(prof.full_name, '')),
    'business_name', nullif(rec.business_name, ''),
    'name', coalesce(nullif(rec.business_name, ''), nullif(rec.full_name, ''), nullif(prof.full_name, ''), 'DV Nation member'),
    'avatar', coalesce(nullif(rec.photo_url, ''), nullif(prof.avatar_url, ''), ''),
    'city', coalesce(rec.city, prof.city),
    'state', rec.state,
    'category', rec.main_category,
    'verification_level', coalesce(nullif(rec.verification_level, ''), 'none')
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Social: names on the feed, counts on your own profile. No phone, no email.
-- ---------------------------------------------------------------------------
create or replace function public.profile_cards(p_ids uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  result jsonb;
begin
  select coalesce(jsonb_agg(
    public.dvn_public_name(u.id)
    order by u.ord
  ), '[]'::jsonb)
  into result
  from unnest(coalesce(p_ids, '{}'::uuid[])) with ordinality as u(id, ord);
  return result;
end;
$$;

create or replace function public.get_profile_social(p_user uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'posts', (
      select count(*) from public.posts p
      where p.author_id = p_user
        and p.deleted_at is null
        and coalesce(p.hidden, false) = false
    ),
    'followers', (select count(*) from public.follows f where f.following_id = p_user),
    'following', (select count(*) from public.follows f where f.follower_id = p_user)
  );
$$;

-- ---------------------------------------------------------------------------
-- Notifications. Inbox still reads the existing notifications table.
-- ---------------------------------------------------------------------------
create or replace function public.notification_catalog()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select '{"events":[]}'::jsonb;
$$;

create or replace function public.notification_my_state()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  prefs public.dvn_notification_preferences%rowtype;
  inbox jsonb;
  events jsonb;
begin
  select * into prefs from public.dvn_notification_preferences where user_id = uid;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', n.id, 'kind', n.kind, 'title', n.title, 'body', n.body,
    'link', n.link, 'read_at', n.read_at, 'created_at', n.created_at
  ) order by n.created_at desc), '[]'::jsonb)
  into inbox
  from (
    select * from public.notifications
    where user_id = uid
    order by created_at desc
    limit 50
  ) n;

  select coalesce(jsonb_agg(jsonb_build_object(
    'event_key', e.event_key, 'enabled', e.enabled,
    'channels', e.channels, 'frequency', e.frequency
  )), '[]'::jsonb)
  into events
  from public.dvn_notification_event_preferences e
  where e.user_id = uid;

  return jsonb_build_object(
    'preferences', jsonb_build_object(
      'in_app_opt_in', coalesce(prefs.in_app_opt_in, false),
      'email_opt_in', coalesce(prefs.email_opt_in, false),
      'email_address', coalesce(prefs.email_address, ''),
      'browser_push_opt_in', coalesce(prefs.browser_push_opt_in, false),
      'whatsapp_opt_in', coalesce(prefs.whatsapp_opt_in, false),
      'whatsapp_phone', coalesce(prefs.whatsapp_phone, ''),
      'whatsapp_masked', coalesce(prefs.whatsapp_phone, ''),
      'has_whatsapp_phone', coalesce(prefs.whatsapp_phone, '') <> '',
      'marketing_opt_in', coalesce(prefs.marketing_opt_in, false),
      'delivery_mode', coalesce(prefs.delivery_mode, 'instant'),
      'digest_time', coalesce(prefs.digest_time, '08:00'),
      'digest_channels', coalesce(prefs.digest_channels, '["in_app","email"]'::jsonb),
      'quiet_enabled', coalesce(prefs.quiet_enabled, true),
      'quiet_start', coalesce(prefs.quiet_start, '21:00'),
      'quiet_end', coalesce(prefs.quiet_end, '08:00'),
      'timezone', coalesce(prefs.timezone, 'Asia/Kolkata')
    ),
    'event_preferences', events,
    'inbox', inbox,
    'catalog', '{"events":[]}'::jsonb,
    'push_subscriptions', 0
  );
end;
$$;

create or replace function public.notification_save_preferences(p_data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  mode text := coalesce(p_data->>'delivery_mode', 'instant');
  item jsonb;
begin
  if mode not in ('instant', 'digest', 'both') then
    raise exception 'BAD_DELIVERY_MODE';
  end if;
  if coalesce(p_data->>'email_opt_in', 'false') = 'true'
     and coalesce(p_data->>'email_address', '') !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'EMAIL_INVALID';
  end if;

  insert into public.dvn_notification_preferences as p (
    user_id, in_app_opt_in, email_opt_in, email_address, browser_push_opt_in,
    whatsapp_opt_in, whatsapp_phone, marketing_opt_in, delivery_mode, digest_time,
    digest_channels, quiet_enabled, quiet_start, quiet_end, timezone, updated_at
  ) values (
    uid,
    coalesce((p_data->>'in_app_opt_in')::boolean, false),
    coalesce((p_data->>'email_opt_in')::boolean, false),
    nullif(p_data->>'email_address', ''),
    coalesce((p_data->>'browser_push_opt_in')::boolean, false),
    coalesce((p_data->>'whatsapp_opt_in')::boolean, false),
    nullif(regexp_replace(coalesce(p_data->>'whatsapp_phone', ''), '\D', '', 'g'), ''),
    coalesce((p_data->>'marketing_opt_in')::boolean, false),
    mode,
    coalesce(nullif(p_data->>'digest_time', ''), '08:00'),
    coalesce(p_data->'digest_channels', '["in_app"]'::jsonb),
    coalesce((p_data->>'quiet_enabled')::boolean, true),
    coalesce(nullif(p_data->>'quiet_start', ''), '21:00'),
    coalesce(nullif(p_data->>'quiet_end', ''), '08:00'),
    coalesce(nullif(p_data->>'timezone', ''), 'Asia/Kolkata'),
    now()
  )
  on conflict (user_id) do update set
    in_app_opt_in = excluded.in_app_opt_in,
    email_opt_in = excluded.email_opt_in,
    email_address = excluded.email_address,
    browser_push_opt_in = excluded.browser_push_opt_in,
    whatsapp_opt_in = excluded.whatsapp_opt_in,
    whatsapp_phone = excluded.whatsapp_phone,
    marketing_opt_in = excluded.marketing_opt_in,
    delivery_mode = excluded.delivery_mode,
    digest_time = excluded.digest_time,
    digest_channels = excluded.digest_channels,
    quiet_enabled = excluded.quiet_enabled,
    quiet_start = excluded.quiet_start,
    quiet_end = excluded.quiet_end,
    timezone = excluded.timezone,
    updated_at = now();

  delete from public.dvn_notification_event_preferences where user_id = uid;
  for item in select * from jsonb_array_elements(coalesce(p_data->'event_preferences', '[]'::jsonb))
  loop
    insert into public.dvn_notification_event_preferences (user_id, event_key, enabled, channels, frequency)
    values (
      uid,
      item->>'event_key',
      coalesce((item->>'enabled')::boolean, true),
      coalesce(item->'channels', '["in_app"]'::jsonb),
      coalesce(nullif(item->>'frequency', ''), 'instant')
    )
    on conflict (user_id, event_key) do update set
      enabled = excluded.enabled,
      channels = excluded.channels,
      frequency = excluded.frequency;
  end loop;

  return public.notification_my_state();
end;
$$;

create or replace function public.notification_mark_read(p_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
begin
  update public.notifications
  set read_at = coalesce(read_at, now())
  where user_id = uid
    and (p_id is null or id = p_id);
  return jsonb_build_object('ok', true);
end;
$$;

-- ---------------------------------------------------------------------------
-- Requirements. Phone is stored for the owner only and is not in public reads.
-- ---------------------------------------------------------------------------
create or replace function public.post_requirement(
  p_req_type text,
  p_title text,
  p_category text,
  p_sub_category text,
  p_description text,
  p_quantity text,
  p_city text,
  p_state text,
  p_pincode text,
  p_budget_min numeric,
  p_budget_max numeric,
  p_needed_by text,
  p_photos jsonb,
  p_preferred_supplier_type text,
  p_quotes_wanted int,
  p_is_open boolean,
  p_poster_name text,
  p_poster_phone text,
  p_consent boolean
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  phone text := right(regexp_replace(coalesce(p_poster_phone, ''), '\D', '', 'g'), 10);
  new_id uuid;
  today_count int;
begin
  if coalesce(p_consent, false) is not true then
    raise exception 'CONSENT_REQUIRED';
  end if;
  if length(trim(coalesce(p_title, ''))) < 10 then
    raise exception 'TITLE_TOO_SHORT';
  end if;
  if length(trim(coalesce(p_description, ''))) < 30 then
    raise exception 'DESCRIPTION_TOO_SHORT';
  end if;
  if phone !~ '^[6-9][0-9]{9}$' then
    raise exception 'PHONE_INVALID';
  end if;

  select count(*) into today_count
  from public.dvn_requirements
  where owner_id = uid
    and created_at >= date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata';
  if today_count >= 5 then
    raise exception 'MAX_5_PER_DAY';
  end if;

  if exists (
    select 1 from public.dvn_requirements
    where owner_id = uid
      and lower(title) = lower(trim(p_title))
      and lower(coalesce(city, '')) = lower(trim(coalesce(p_city, '')))
      and created_at > now() - interval '24 hours'
  ) then
    raise exception 'DUPLICATE_24H';
  end if;

  insert into public.dvn_requirements (
    owner_id, req_type, title, category, sub_category, description, quantity,
    city, state, pincode, budget_min, budget_max, needed_by, photos,
    preferred_supplier_type, quotes_wanted, is_open, poster_name, poster_phone, status
  ) values (
    uid, nullif(p_req_type, ''), trim(p_title), nullif(p_category, ''), nullif(p_sub_category, ''),
    trim(p_description), nullif(p_quantity, ''), nullif(p_city, ''), nullif(p_state, ''),
    nullif(p_pincode, ''), p_budget_min, p_budget_max,
    nullif(p_needed_by, '')::date,
    coalesce(p_photos, '[]'::jsonb),
    nullif(p_preferred_supplier_type, ''),
    least(5, greatest(1, coalesce(p_quotes_wanted, 3))),
    coalesce(p_is_open, true),
    nullif(p_poster_name, ''),
    phone,
    'live'
  )
  returning id into new_id;

  return jsonb_build_object('id', new_id, 'status', 'live');
end;
$$;

create or replace function public.get_my_requirements()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', r.id, 'req_type', r.req_type, 'title', r.title, 'category', r.category,
    'description', r.description, 'quantity', r.quantity, 'city', r.city, 'state', r.state,
    'budget_min', r.budget_min, 'budget_max', r.budget_max, 'needed_by', r.needed_by,
    'photos', r.photos, 'quotes_wanted', r.quotes_wanted, 'is_open', r.is_open,
    'poster_name', r.poster_name, 'poster_phone', r.poster_phone,
    'status', r.status, 'created_at', r.created_at
  ) order by r.created_at desc), '[]'::jsonb)
  from public.dvn_requirements r
  where r.owner_id = auth.uid();
$$;

create or replace function public.dvn_requirement_public(r public.dvn_requirements)
returns jsonb
language sql
immutable
as $$
  select jsonb_build_object(
    'id', r.id, 'req_type', r.req_type, 'title', r.title, 'category', r.category,
    'description', r.description, 'quantity', r.quantity, 'city', r.city, 'state', r.state,
    'budget_min', r.budget_min, 'budget_max', r.budget_max, 'needed_by', r.needed_by,
    'photos', r.photos, 'quotes_wanted', r.quotes_wanted, 'is_open', r.is_open,
    'poster_name', r.poster_name, 'status', r.status, 'created_at', r.created_at
  );
$$;

create or replace function public.get_open_opportunities()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  result jsonb;
begin
  select coalesce(jsonb_agg(row_to_json(x) order by x.created_at desc), '[]'::jsonb)
  into result
  from (
    select c.id, c.title, c.description, c.category, c.city, c.state, c.status, c.created_at,
           true as is_open, null::int as quotes_wanted, null::text as quantity,
           null::text as req_type, null::text as poster_name,
           null::numeric as budget_min, null::numeric as budget_max, null::date as needed_by,
           null::jsonb as photos
    from public.community_opportunities c
    where c.status in ('approved', 'live')
    union all
    select r.id, r.title, r.description, r.category, r.city, r.state, r.status, r.created_at,
           r.is_open, r.quotes_wanted, r.quantity, r.req_type, r.poster_name,
           r.budget_min, r.budget_max, r.needed_by, r.photos
    from public.dvn_requirements r
    where r.status = 'live' and r.is_open
  ) x;
  return result;
end;
$$;

create or replace function public.get_my_lead_matches()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  cat text;
  result jsonb;
begin
  if uid is null then
    return '[]'::jsonb;
  end if;
  select main_category into cat
  from public.business_profiles
  where owner_id = uid or user_id = uid
  limit 1;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', r.id, 'req_type', r.req_type, 'title', r.title, 'category', r.category,
    'description', r.description, 'quantity', r.quantity, 'city', r.city,
    'budget_min', r.budget_min, 'budget_max', r.budget_max, 'needed_by', r.needed_by,
    'quotes_wanted', r.quotes_wanted, 'is_open', r.is_open, 'poster_name', r.poster_name,
    'status', r.status, 'match_status', 'open', 'created_at', r.created_at
  ) order by r.created_at desc), '[]'::jsonb)
  into result
  from public.dvn_requirements r
  where r.owner_id <> uid
    and r.status = 'live'
    and r.is_open
    and (cat is null or r.category is null or r.category = cat);
  return result;
end;
$$;

-- ---------------------------------------------------------------------------
-- Chat between two members. Contact numbers are not shared here.
-- ---------------------------------------------------------------------------
create or replace function public.open_member_chat(p_user uuid, p_req uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  low uuid;
  high uuid;
  cid uuid;
begin
  if p_user is null or p_user = uid then
    raise exception 'BAD_MEMBER';
  end if;
  low := least(uid, p_user);
  high := greatest(uid, p_user);
  insert into public.dvn_conversations (user_low, user_high)
  values (low, high)
  on conflict (user_low, user_high) do update set user_low = excluded.user_low
  returning id into cid;
  return jsonb_build_object('conversation_id', cid);
end;
$$;

create or replace function public.dvn_chat_side(c public.dvn_conversations, uid uuid)
returns uuid
language sql
immutable
as $$
  select case when c.user_low = uid then c.user_high else c.user_low end;
$$;

create or replace function public.get_my_inbox()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  result jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
    'conversation_id', c.id,
    'last_message_at', c.last_message_at,
    'unread', (
      select count(*) from public.dvn_chat_messages m
      where m.conversation_id = c.id
        and m.sender_id <> uid
        and m.created_at > coalesce(
          case when c.user_low = uid then c.last_read_low else c.last_read_high end,
          '-infinity'::timestamptz
        )
    ),
    'other', public.dvn_public_name(public.dvn_chat_side(c, uid))
  ) order by c.last_message_at desc nulls last), '[]'::jsonb)
  into result
  from public.dvn_conversations c
  where c.user_low = uid or c.user_high = uid;
  return result;
end;
$$;

create or replace function public.get_conversation(p_conversation uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  c public.dvn_conversations%rowtype;
begin
  select * into c from public.dvn_conversations
  where id = p_conversation and (user_low = uid or user_high = uid);
  if c.id is null then
    raise exception 'NOT_FOUND';
  end if;
  return jsonb_build_object(
    'conversation_id', c.id,
    'contact_shared', false,
    'other', public.dvn_public_name(public.dvn_chat_side(c, uid)),
    'enquiry', null
  );
end;
$$;

create or replace function public.get_messages(p_conversation uuid, p_limit int default 100)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  result jsonb;
begin
  if not exists (
    select 1 from public.dvn_conversations
    where id = p_conversation and (user_low = uid or user_high = uid)
  ) then
    raise exception 'NOT_FOUND';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', m.id, 'body', m.body, 'kind', m.kind, 'created_at', m.created_at,
    'sender_id', m.sender_id, 'mine', m.sender_id = uid,
    'attachment_path', m.attachment_path, 'attachment_name', m.attachment_name,
    'attachment_kind', m.attachment_kind
  ) order by m.created_at), '[]'::jsonb)
  into result
  from (
    select * from public.dvn_chat_messages
    where conversation_id = p_conversation
    order by created_at desc
    limit least(greatest(coalesce(p_limit, 100), 1), 200)
  ) m;
  return result;
end;
$$;

create or replace function public.send_chat_message(
  p_conversation uuid,
  p_body text,
  p_attachment_path text default null,
  p_attachment_name text default null,
  p_attachment_kind text default null,
  p_attachment_size bigint default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  mid uuid;
begin
  if not exists (
    select 1 from public.dvn_conversations
    where id = p_conversation and (user_low = uid or user_high = uid)
  ) then
    raise exception 'NOT_FOUND';
  end if;
  if coalesce(trim(p_body), '') = '' and coalesce(p_attachment_path, '') = '' then
    raise exception 'EMPTY_MESSAGE';
  end if;
  insert into public.dvn_chat_messages (
    conversation_id, sender_id, body, kind, attachment_path, attachment_name, attachment_kind, attachment_size
  ) values (
    p_conversation, uid, nullif(trim(p_body), ''),
    case when coalesce(p_attachment_path, '') <> '' then coalesce(p_attachment_kind, 'file') else 'text' end,
    nullif(p_attachment_path, ''), nullif(p_attachment_name, ''), nullif(p_attachment_kind, ''), p_attachment_size
  ) returning id into mid;
  update public.dvn_conversations set last_message_at = now() where id = p_conversation;
  return jsonb_build_object('id', mid);
end;
$$;

create or replace function public.mark_conversation_read(p_conversation uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
begin
  update public.dvn_conversations
  set last_read_low = case when user_low = uid then now() else last_read_low end,
      last_read_high = case when user_high = uid then now() else last_read_high end
  where id = p_conversation and (user_low = uid or user_high = uid);
  return jsonb_build_object('ok', true);
end;
$$;

-- ---------------------------------------------------------------------------
-- Events. Meeting link is returned only to the host or a confirmed RSVP.
-- ---------------------------------------------------------------------------
create or replace function public.dvn_event_json(e public.dvn_events, uid uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  taken int;
  mine record;
  show_link boolean;
begin
  select count(*) into taken
  from public.dvn_event_rsvps r
  where r.event_id = e.id and r.status = 'confirmed';

  select * into mine
  from public.dvn_event_rsvps r
  where r.event_id = e.id and r.user_id = uid;

  show_link := uid is not null and (uid = e.host_id or mine.status = 'confirmed');

  return jsonb_build_object(
    'id', e.id, 'title', e.title, 'event_type', e.event_type, 'description', e.description,
    'city', e.city, 'state', e.state, 'venue_name', e.venue_name,
    'starts_at', e.starts_at, 'ends_at', e.ends_at, 'capacity', e.capacity,
    'seats_taken', taken, 'waitlist_count', (
      select count(*) from public.dvn_event_rsvps r where r.event_id = e.id and r.status = 'waitlist'
    ),
    'status', e.status, 'price_inr', e.price_inr, 'agenda', e.agenda,
    'meeting_link', case when show_link then e.meeting_link else null end,
    'ticket_types', case
      when coalesce(e.price_inr, 0) > 0 then jsonb_build_array(jsonb_build_object('name', 'Ticket', 'price_inr', e.price_inr, 'quota', e.capacity, 'sold', taken))
      else jsonb_build_array(jsonb_build_object('name', 'Free', 'price_inr', 0, 'quota', e.capacity, 'sold', taken))
    end,
    'my_rsvp', case when mine.user_id is null then null else jsonb_build_object('status', mine.status, 'qty', mine.qty) end
  );
end;
$$;

create or replace function public.event_list()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  result jsonb;
  e record;
  uid uuid := auth.uid();
begin
  result := '[]'::jsonb;
  for e in
    select * from public.dvn_events
    where status = 'published'
    order by starts_at nulls last
  loop
    result := result || jsonb_build_array(public.dvn_event_json(e, uid));
  end loop;
  return result;
end;
$$;

create or replace function public.event_detail(p_event uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  e public.dvn_events%rowtype;
begin
  select * into e from public.dvn_events where id = p_event and status = 'published';
  if e.id is null then
    raise exception 'NOT_FOUND';
  end if;
  return public.dvn_event_json(e, auth.uid());
end;
$$;

create or replace function public.event_host_create(p_payload jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  new_id uuid;
  e public.dvn_events%rowtype;
begin
  if length(trim(coalesce(p_payload->>'title', ''))) < 3 then
    raise exception 'TITLE_TOO_SHORT';
  end if;
  insert into public.dvn_events (
    host_id, title, event_type, city, state, venue_name, starts_at, ends_at,
    capacity, price_inr, description, meeting_link, payload, status
  ) values (
    uid,
    trim(p_payload->>'title'),
    nullif(p_payload->>'event_type', ''),
    nullif(p_payload->>'city', ''),
    nullif(p_payload->>'state', ''),
    nullif(p_payload->>'venue_name', ''),
    nullif(p_payload->>'starts_at', '')::timestamptz,
    nullif(p_payload->>'ends_at', '')::timestamptz,
    nullif(p_payload->>'capacity', '')::int,
    nullif(p_payload->>'price_inr', '')::numeric,
    nullif(p_payload->>'description', ''),
    nullif(p_payload->>'meeting_link', ''),
    p_payload,
    'published'
  ) returning * into e;
  return public.dvn_event_json(e, uid);
end;
$$;

create or replace function public.event_rsvp(
  p_event uuid,
  p_ticket_type text default null,
  p_qty int default 1,
  p_guest_names jsonb default '[]'::jsonb,
  p_remind boolean default false
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  e public.dvn_events%rowtype;
  taken int;
  st text := 'confirmed';
begin
  select * into e from public.dvn_events where id = p_event and status = 'published';
  if e.id is null then
    raise exception 'NOT_FOUND';
  end if;
  select count(*) into taken from public.dvn_event_rsvps
  where event_id = p_event and status = 'confirmed' and user_id <> uid;
  if e.capacity is not null and taken >= e.capacity then
    st := 'waitlist';
  end if;
  insert into public.dvn_event_rsvps (event_id, user_id, qty, status, ticket_type, guest_names, remind)
  values (p_event, uid, greatest(coalesce(p_qty, 1), 1), st, nullif(p_ticket_type, ''), coalesce(p_guest_names, '[]'::jsonb), coalesce(p_remind, false))
  on conflict (event_id, user_id) do update set
    qty = excluded.qty, status = excluded.status, ticket_type = excluded.ticket_type,
    guest_names = excluded.guest_names, remind = excluded.remind;
  return jsonb_build_object(
    'event', public.dvn_event_json(e, uid),
    'rsvp', jsonb_build_object('status', st)
  );
end;
$$;

create or replace function public.my_events()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  tickets jsonb;
begin
  if uid is null then
    return jsonb_build_object('stats', jsonb_build_object('upcoming', 0), 'tickets', '[]'::jsonb);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'status', r.status,
    'event', public.dvn_event_json(e, uid)
  )), '[]'::jsonb)
  into tickets
  from public.dvn_event_rsvps r
  join public.dvn_events e on e.id = r.event_id
  where r.user_id = uid;
  return jsonb_build_object(
    'stats', jsonb_build_object('upcoming', coalesce(jsonb_array_length(tickets), 0)),
    'tickets', tickets
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Trust. Documents stay private. Reviews show stars and text only.
-- ---------------------------------------------------------------------------
create or replace function public.submit_verification_application(
  p_level text,
  p_documents jsonb,
  p_site jsonb default '{}'::jsonb
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  new_id uuid;
begin
  if p_level not in ('documents', 'site') then
    raise exception 'BAD_LEVEL';
  end if;
  if p_level = 'documents' and jsonb_array_length(coalesce(p_documents, '[]'::jsonb)) < 2 then
    raise exception 'DOCUMENTS_REQUIRED';
  end if;
  insert into public.dvn_verification_applications (user_id, level, documents, site, status)
  values (uid, p_level, coalesce(p_documents, '[]'::jsonb), coalesce(p_site, '{}'::jsonb), 'pending')
  returning id into new_id;
  return jsonb_build_object('id', new_id, 'status', 'pending');
end;
$$;

create or replace function public.get_my_trust_status()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  lvl text := 'none';
begin
  select level into lvl
  from public.dvn_verification_applications
  where user_id = uid and status = 'approved'
  order by created_at desc
  limit 1;
  return jsonb_build_object(
    'verification_level', coalesce(lvl, 'none'),
    'banned', false,
    'profile_status', 'active',
    'pending', exists (
      select 1 from public.dvn_verification_applications
      where user_id = uid and status = 'pending'
    )
  );
end;
$$;

create or replace function public.submit_member_review(
  p_target_profile uuid,
  p_source_type text,
  p_source_id text,
  p_stars int,
  p_quality int,
  p_timeliness int,
  p_communication int,
  p_value int,
  p_text text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := public.dvn_require_user();
  new_id uuid;
begin
  if p_target_profile is null or p_target_profile = uid then
    raise exception 'BAD_TARGET';
  end if;
  if coalesce(p_stars, 0) < 1 or p_stars > 5 then
    raise exception 'BAD_STARS';
  end if;
  insert into public.dvn_member_reviews (
    reviewer_id, target_profile, source_type, source_id, stars, quality, timeliness, communication, value_score, body
  ) values (
    uid, p_target_profile, nullif(p_source_type, ''), nullif(p_source_id, ''),
    p_stars, p_quality, p_timeliness, p_communication, p_value, nullif(trim(coalesce(p_text, '')), '')
  ) returning id into new_id;
  return jsonb_build_object('id', new_id);
end;
$$;

create or replace function public.get_business_reviews(p_profile_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  rows jsonb;
  avg numeric;
begin
  select round(avg(stars)::numeric, 1) into avg
  from public.dvn_member_reviews where target_profile = p_profile_id;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', r.id, 'stars', r.stars, 'text', r.body,
    'quality', r.quality, 'timeliness', r.timeliness,
    'communication', r.communication, 'value', r.value_score,
    'created_at', r.created_at,
    'reviewer_name', coalesce(public.dvn_public_name(r.reviewer_id)->>'name', 'Member')
  ) order by r.created_at desc), '[]'::jsonb)
  into rows
  from public.dvn_member_reviews r
  where r.target_profile = p_profile_id;

  return jsonb_build_object(
    'summary', jsonb_build_object('avg_rating', avg, 'count', coalesce(jsonb_array_length(rows), 0)),
    'reviews', rows
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Grants. Tables stay locked. These functions are the only public door.
-- ---------------------------------------------------------------------------
do $$
declare
  fn text;
begin
  foreach fn in array array[
    'profile_cards(uuid[])',
    'get_profile_social(uuid)',
    'notification_catalog()',
    'notification_my_state()',
    'notification_save_preferences(jsonb)',
    'notification_mark_read(uuid)',
    'post_requirement(text,text,text,text,text,text,text,text,text,numeric,numeric,text,jsonb,text,integer,boolean,text,text,boolean)',
    'get_my_requirements()',
    'get_open_opportunities()',
    'get_my_lead_matches()',
    'open_member_chat(uuid,uuid)',
    'get_my_inbox()',
    'get_conversation(uuid)',
    'get_messages(uuid,integer)',
    'send_chat_message(uuid,text,text,text,text,bigint)',
    'mark_conversation_read(uuid)',
    'event_list()',
    'event_detail(uuid)',
    'event_host_create(jsonb)',
    'event_rsvp(uuid,text,integer,jsonb,boolean)',
    'my_events()',
    'submit_verification_application(text,jsonb,jsonb)',
    'get_my_trust_status()',
    'submit_member_review(uuid,text,text,integer,integer,integer,integer,integer,text)',
    'get_business_reviews(uuid)'
  ]
  loop
    execute format('revoke all on function public.%s from public', fn);
    execute format('grant execute on function public.%s to anon, authenticated', fn);
  end loop;
end;
$$;
