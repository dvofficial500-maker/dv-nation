-- DV Nation Community · Module 4
-- Enquiries, Consent and In-App Chat (Run once)
-- Project: DV NATION COMMUNITY (mwhkizwooqhrnrnqtjfn). New project not.
-- Module 3 SQL before ran are then requirement-unlock chat also live will be.
--
-- REUSE (from before are): enquiries, consents, notifications, audit_log,
-- business_profiles, lead_unlocks, requirement_quotes,
-- requirement_private, community_complaints.
-- Missing the, only this bante are: conversations, chat_messages,
-- chat_blocks, chat_reports + private storage bucket chat-files.
--
-- Rules which database yourself enforce does is (on frontend trust not):
-- * Direct enquiry only chune happened one to business goes is.
-- * Phone/email tabhi is shown is when (a) business owner enquiry Accept
-- kare, or (b) member ne consented requirement 1 from credit unlock did
-- are / poster ne quote Accept did are, or (c) in chat both side
-- "number share" Accept karein. Every share in consents table people.
-- * in Chat phone/email auto-hide stays is until contact share
-- not are jaye (server-side masking, only CSS not).
-- * Daily enquiry limit: Free 5 · Pro 20 · Business 50 · Enterprise 100
-- (IST day according to).
-- * Chat attachment: only image/PDF, max 10 MB, private bucket --
-- file only that very conversation of both to members signed from URL is received is.
-- * Block after message/enquiry closed. Report admin near goes is.
-- * Response time: first answer (accept/decline/reply) track happens is,
-- on business profile avg response minutes + response rate is made is.

-- 1) on Existing tables missing columns (additive, some delete not)
alter table public.enquiries
 add column if not exists subject text,
 add column if not exists category text,
 add column if not exists budget_range text,
 add column if not exists city text,
 add column if not exists needed_by date,
 add column if not exists receiver_id uuid,
 add column if not exists conversation_id uuid,
 add column if not exists first_response_at timestamptz,
 add column if not exists responded_at timestamptz,
 add column if not exists contact_shared_at timestamptz,
 add column if not exists share_reason text;

-- Old status check (pending/accepted/declined) restriction remains, then remove it
do $$
declare r record;
begin
 for r in
 select conname from pg_constraint
 where conrelid = 'public.enquiries'::regclass
 and contype = 'c'
 and pg_get_constraintdef(oid) ilike '%status%'
 loop
 execute format(
 'alter table public.enquiries drop constraint %I', r.conname);
 end loop;
end $$;

alter table public.business_profiles
 add column if not exists phone text,
 add column if not exists avg_response_minutes int,
 add column if not exists response_count int not null default 0;

alter table public.consents
 add column if not exists subject_member_id uuid,
 add column if not exists reason text;

-- 2) Chat tables
create table if not exists public.conversations (
 id uuid primary key default gen_random_uuid(),
 user_a uuid not null,
 user_b uuid not null,
 context text not null default 'enquiry',
 requirement_id text,
 contact_shared boolean not null default false,
 contact_accept_a boolean not null default false,
 contact_accept_b boolean not null default false,
 share_reason text,
 last_message_at timestamptz not null default now(),
 created_at timestamptz not null default now(),
 constraint conversations_pair_order check (user_a < user_b),
 constraint conversations_pair_unique unique (user_a, user_b)
);

create table if not exists public.chat_messages (
 id uuid primary key default gen_random_uuid(),
 conversation_id uuid not null
 references public.conversations(id) on delete cascade,
 sender_id uuid,
 kind text not null default 'text',
 body text,
 attachment_path text,
 attachment_name text,
 attachment_size bigint,
 read_at timestamptz,
 created_at timestamptz not null default now()
);
create index if not exists chat_messages_conv_idx
 on public.chat_messages (conversation_id, created_at);

create table if not exists public.chat_blocks (
 blocker_id uuid not null,
 blocked_id uuid not null,
 created_at timestamptz not null default now(),
 primary key (blocker_id, blocked_id)
);

create table if not exists public.chat_reports (
 id uuid primary key default gen_random_uuid(),
 conversation_id uuid references public.conversations(id)
 on delete set null,
 reporter_id uuid not null,
 reported_id uuid,
 reason text not null,
 details text,
 status text not null default 'pending',
 created_at timestamptz not null default now(),
 resolved_at timestamptz
);

alter table public.conversations enable row level security;
alter table public.chat_messages enable row level security;
alter table public.chat_blocks enable row level security;
alter table public.chat_reports enable row level security;
-- Any direct table policy not: all some the following from RPCs happens is,
-- so that masking / consent / limit ever bypass not are.
revoke all on public.conversations, public.chat_messages,
 public.chat_blocks, public.chat_reports from anon, authenticated;

-- 3) Helpers (Module 3 ones only, again safe from tareeke)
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

create or replace function public.dvn_plan_of(p_uid uuid)
returns text language sql security definer
set search_path = public as $$
 select coalesce((
 select lower(coalesce(bp.plan, 'free'))
 from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text) = p_uid::text
 order by bp.completeness desc nulls last limit 1
), 'free');
$$;

create or replace function public.dvn_notify(
 p_uid uuid, p_title text, p_body text)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.notifications (user_id, title, message, type)
 values (p_uid, p_title, p_body, 'chat');
 exception when others then null;
 end;
end $$;

-- Every contact share / consent from here in consents table people happens is
create or replace function public.dvn_consent_people(
 p_owner uuid, p_subject uuid, p_type text, p_reason text)
returns void language plpgsql security definer
set search_path = public as $$
begin
 begin
 insert into public.consents
 (owner_id, consent_type, granted, text_version,
 subject_member_id, reason)
 values (p_owner, p_type, true, 'module4-v1', p_subject, p_reason);
 exception when others then null;
 end;
end $$;

-- Phone/email auto-hide: contact share before server only chhupa gives is
create or replace function public.dvn_mask_contact(p_text text)
returns text language sql immutable as $$
 select case when p_text is null then null else
 regexp_replace(
 regexp_replace(p_text,
 '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
 '[email hidden]', 'g'),
 '(\+?91[\s-]?)?[6-9][0-9]{4}[\s-]?[0-9]{5}',
 '[number hidden]', 'g')
 end;
$$;

create or replace function public.dvn_daily_enquiry_limit(p_plan text)
returns int language sql immutable as $$
 select case lower(coalesce(p_plan, 'free'))
 when 'pro' then 20
 when 'business' then 50
 when 'enterprise' then 100
 else 5 end;
$$;

create or replace function public.dvn_profile_json(p_uid uuid)
returns jsonb language sql security definer
set search_path = public as $$
 select coalesce((
 select jsonb_build_object(
 'user_id', p_uid,
 'full_name', bp.full_name,
 'business_name', bp.business_name,
 'photo_url', bp.photo_url,
 'city', bp.city,'state', bp.state,
 'category', bp.main_category,
 'verification_level', coalesce(bp.verification_level, 'none'),
 'plan', lower(coalesce(bp.plan, 'free')),
 'avg_response_minutes', bp.avg_response_minutes,
 'response_rate', bp.response_rate)
 from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text) = p_uid::text
 order by bp.completeness desc nulls last limit 1
), jsonb_build_object('user_id', p_uid,
 'full_name', 'DV Nation Member', 'plan', 'free'));
$$;

create or replace function public.dvn_get_conversation(
 p_me uuid, p_other uuid, p_context text, p_req text)
returns public.conversations language plpgsql security definer
set search_path = public as $$
declare v_conv public.conversations;
begin
 insert into public.conversations (user_a, user_b, context, requirement_id)
 values (least(p_me, p_other), greatest(p_me, p_other),
 coalesce(p_context, 'enquiry'), p_req)
 on conflict (user_a, user_b) do update
 set requirement_id = coalesce(
 public.conversations.requirement_id, excluded.requirement_id)
 returning * into v_conv;
 return v_conv;
end $$;

-- Contact share firm do + both towards consent log + system message
create or replace function public.dvn_share_contact_now(
 p_conv uuid, p_reason text)
returns void language plpgsql security definer
set search_path = public as $$
declare v public.conversations;
begin
 select * into v from public.conversations where id = p_conv;
 if v.id is null or v.contact_shared then return; end if;
 update public.conversations
 set contact_shared = true, contact_accept_a = true,
 contact_accept_b = true, share_reason = p_reason
 where id = p_conv;
 perform public.dvn_consent_people(v.user_a, v.user_b,
 'contact_share', p_reason);
 perform public.dvn_consent_people(v.user_b, v.user_a,
 'contact_share', p_reason);
 insert into public.chat_messages
 (conversation_id, sender_id, kind, body)
 values (p_conv, null,'system',
 'Contact share is done — ab both of number/email chat above will appear. This share in consent log darj is.');
 update public.conversations set last_message_at = now()
 where id = p_conv;
end $$;

-- Response time: on before answer business of average + rate update
create or replace function public.dvn_track_response(
 p_enquiry uuid, p_responder uuid)
returns void language plpgsql security definer
set search_path = public as $$
declare v_created timestamptz; v_first timestamptz; v_mins int;
begin
 select created_at, first_response_at into v_created, v_first
 from public.enquiries where id = p_enquiry;
 if v_created is null or v_first is not null then return; end if;
 update public.enquiries set first_response_at = now()
 where id = p_enquiry;
 v_mins:= greatest(0,
 round(extract(epoch from (now() - v_created)) / 60.0))::int;
 update public.business_profiles bp
 set avg_response_minutes = case
 when coalesce(bp.response_count, 0) = 0 then v_mins
 else round((coalesce(bp.avg_response_minutes, v_mins)
 * bp.response_count + v_mins)
 / (bp.response_count + 1.0))::int end,
 response_count = coalesce(bp.response_count, 0) + 1,
 response_rate = coalesce((
 select round(100.0 * count(*) filter
 (where e.first_response_at is not null
 or e.responded_at is not null)
 / nullif(count(*), 0))::int
 from public.enquiries e
 where e.receiver_id = p_responder), bp.response_rate)
 where coalesce(bp.owner_id::text, bp.user_id::text)
 = p_responder::text;
end $$;

-- 4) Daily quota (plan according to)
create or replace function public.get_my_enquiry_quota()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_plan text; v_limit int; v_used int;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 v_plan:= public.dvn_plan_of(v_uid);
 v_limit:= public.dvn_daily_enquiry_limit(v_plan);
 select count(*) into v_used from public.enquiries e
 where e.sender_id = v_uid
 and (e.created_at at time zone 'Asia/Kolkata')::date
 = (now() at time zone 'Asia/Kolkata')::date;
 return jsonb_build_object('plan', v_plan, 'daily_limit', v_limit,
 'used_today', v_used,
 'remaining_today', greatest(0, v_limit - v_used));
end $$;

-- 5) Direct enquiry -- only chune happened to business
create or replace function public.send_direct_enquiry(
 p_profile_id text, p_subject text, p_category text, p_message text,
 p_budget text, p_city text, p_needed_by date, p_consent boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid();
 v_profile public.business_profiles;
 v_receiver uuid; v_conv public.conversations;
 v_enquiry uuid; v_quota jsonb; v_status text:= 'pending';
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if coalesce(p_consent, false) = false then
 raise exception 'CONSENT_REQUIRED'; end if;
 if length(trim(coalesce(p_message, ''))) < 15 then
 raise exception 'MESSAGE_TOO_SHORT'; end if;
 select * into v_profile from public.business_profiles
 where id::text = p_profile_id limit 1;
 if v_profile.id is null then raise exception 'BUSINESS_NOT_FOUND'; end if;
 v_receiver:= coalesce(v_profile.owner_id, v_profile.user_id);
 if v_receiver is null then raise exception 'BUSINESS_NOT_FOUND'; end if;
 if v_receiver = v_uid then raise exception 'SELF_ENQUIRY'; end if;
 if exists (select 1 from public.chat_blocks
 where (blocker_id = v_receiver and blocked_id = v_uid)
 or (blocker_id = v_uid and blocked_id = v_receiver))
 then raise exception 'BLOCKED'; end if;
 v_quota:= public.get_my_enquiry_quota();
 if (v_quota ->> 'remaining_today')::int <= 0 then
 raise exception 'DAILY_LIMIT'; end if;

 v_conv:= public.dvn_get_conversation(
 v_uid, v_receiver, 'enquiry', null);
 if v_conv.contact_shared then v_status:= 'accepted'; end if;

 insert into public.enquiries
 (sender_id, receiver_profile_id, receiver_id, message, status,
 subject, category, budget_range, city, needed_by, conversation_id,
 contact_shared_at, share_reason)
 values
 (v_uid, v_profile.id, v_receiver, trim(p_message), v_status,
 nullif(trim(coalesce(p_subject, '')), ''),
 nullif(trim(coalesce(p_category, '')), ''),
 nullif(trim(coalesce(p_budget, '')), ''),
 nullif(trim(coalesce(p_city, '')), ''),
 p_needed_by, v_conv.id,
 case when v_conv.contact_shared then now() end,
 case when v_conv.contact_shared then 'already_connected' end)
 returning id into v_enquiry;

 insert into public.chat_messages
 (conversation_id, sender_id, kind, body)
 values (v_conv.id, v_uid, 'text',
 case when nullif(trim(coalesce(p_subject, '')), '') is not null
 then 'Enquiry: ' || trim(p_subject) || E'\n' else '' end
 || trim(p_message)
 || case when nullif(trim(coalesce(p_budget, '')), '') is not null
 then E'\nBudget: ' || trim(p_budget) else '' end
 || case when nullif(trim(coalesce(p_city, '')), '') is not null
 then E'\nCity: ' || trim(p_city) else '' end);
 update public.conversations set last_message_at = now()
 where id = v_conv.id;

 -- Sender of consent: name + requirement only is to business will go
 perform public.dvn_consent_people(v_uid, v_receiver,
 'enquiry_share', 'direct_enquiry_sent');
 perform public.dvn_notify(v_receiver, 'New enquiry came is',
 'One member ne your to business direct enquiry sent is. '
 || 'in View Messages — on Accept to do only number share will be.');

 return jsonb_build_object('enquiry_id', v_enquiry,
 'conversation_id', v_conv.id,'status', v_status,
 'contact_shared', v_conv.contact_shared,
 'quota', public.get_my_enquiry_quota());
end $$;

-- 6) Enquiry Accept / Decline -- on Accept only phone share
create or replace function public.respond_enquiry(
 p_enquiry uuid, p_action text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_e public.enquiries;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into v_e from public.enquiries where id = p_enquiry;
 if v_e.id is null then raise exception 'ENQUIRY_NOT_FOUND'; end if;
 if coalesce(v_e.receiver_id,
 (select coalesce(bp.owner_id, bp.user_id)
 from public.business_profiles bp
 where bp.id::text = v_e.receiver_profile_id::text)) <> v_uid
 then raise exception 'NOT_RECEIVER'; end if;
 if v_e.status <> 'pending' then
 raise exception 'ALREADY_RESPONDED'; end if;

 perform public.dvn_track_response(p_enquiry, v_uid);
 if p_action = 'accept' then
 update public.enquiries
 set status = 'accepted', responded_at = now(),
 contact_shared_at = now(), share_reason = 'owner_accepted'
 where id = p_enquiry;
 if v_e.conversation_id is not null then
 perform public.dvn_share_contact_now(
 v_e.conversation_id, 'owner_accepted');
 end if;
 perform public.dvn_notify(v_e.sender_id,
 'Enquiry accept is done',
 'Business ne your enquiry accept do took is — '
 || 'in chat number share is done is.');
 elsif p_action = 'decline' then
 update public.enquiries
 set status = 'declined', responded_at = now()
 where id = p_enquiry;
 if v_e.conversation_id is not null then
 insert into public.chat_messages
 (conversation_id, sender_id, kind, body)
 values (v_e.conversation_id, null,'system',
 'Business ne this enquiry now decline did is. '
 || 'from Directory any and to business enquiry bhej can are.');
 update public.conversations set last_message_at = now()
 where id = v_e.conversation_id;
 end if;
 perform public.dvn_notify(v_e.sender_id, 'Enquiry of answer came',
 'Business ne now this enquiry decline did is.');
 else
 raise exception 'BAD_ACTION';
 end if;
 return jsonb_build_object('ok', true,'status',
 case when p_action = 'accept' then 'accepted' else 'declined' end,
 'conversation_id', v_e.conversation_id);
end $$;

-- 7) Inbox -- all conversations + enquiry status + unread
create or replace function public.get_my_inbox()
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid();
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 return coalesce((
 select jsonb_agg(row_to_json(x)::jsonb order by x.last_message_at desc)
 from (
 select c.id as conversation_id, c.context, c.requirement_id,
 c.contact_shared, c.share_reason, c.last_message_at,
 public.dvn_profile_json(
 case when c.user_a = v_uid then c.user_b else c.user_a end)
 as other,
 (select count(*) from public.chat_messages m
 where m.conversation_id = c.id and m.sender_id <> v_uid
 and m.read_at is null) as unread,
 (select case when c.contact_shared then m.body
 else public.dvn_mask_contact(m.body) end
 from public.chat_messages m
 where m.conversation_id = c.id
 order by m.created_at desc limit 1) as last_message,
 (select jsonb_build_object(
 'id', e.id,'subject', e.subject,'status', e.status,
 'direction', case when e.sender_id = v_uid
 then'sent' else 'received' end,
 'created_at', e.created_at,
 'first_response_at', e.first_response_at)
 from public.enquiries e
 where e.conversation_id = c.id
 order by e.created_at desc limit 1) as enquiry,
 exists (select 1 from public.chat_blocks b
 where b.blocker_id = v_uid
 and b.blocked_id = case when c.user_a = v_uid
 then c.user_b else c.user_a end) as blocked_by_me,
 exists (select 1 from public.chat_blocks b
 where b.blocked_id = v_uid
 and b.blocker_id = case when c.user_a = v_uid
 then c.user_b else c.user_a end) as blocked_me
 from public.conversations c
 where c.user_a = v_uid or c.user_b = v_uid
 order by c.last_message_at desc limit 100
) x), '[]'::jsonb);
end $$;

-- 8) One conversation of header -- phone/email only share after
create or replace function public.get_conversation(p_conversation uuid)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); v_c public.conversations; v_other uuid;
 v_phone text; v_email text;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into v_c from public.conversations where id = p_conversation;
 if v_c.id is null or (v_c.user_a <> v_uid and v_c.user_b <> v_uid)
 then raise exception 'NOT_PARTICIPANT'; end if;
 v_other:= case when v_c.user_a = v_uid then v_c.user_b else v_c.user_a end;
 if v_c.contact_shared then
 select bp.phone into v_phone from public.business_profiles bp
 where coalesce(bp.owner_id::text, bp.user_id::text) = v_other::text
 order by bp.completeness desc nulls last limit 1;
 select u.email into v_email from auth.users u where u.id = v_other;
 end if;
 return jsonb_build_object(
 'conversation_id', v_c.id, 'context', v_c.context,
 'requirement_id', v_c.requirement_id,
 'contact_shared', v_c.contact_shared,
'share_reason', v_c.share_reason,
 'my_contact_accept', case when v_c.user_a = v_uid
 then v_c.contact_accept_a else v_c.contact_accept_b end,
 'other_contact_accept', case when v_c.user_a = v_uid
 then v_c.contact_accept_b else v_c.contact_accept_a end,
 'other', public.dvn_profile_json(v_other),
 'other_phone', v_phone, 'other_email', v_email,
 'blocked_by_me', exists (select 1 from public.chat_blocks
 where blocker_id = v_uid and blocked_id = v_other),
 'blocked_me', exists (select 1 from public.chat_blocks
 where blocker_id = v_other and blocked_id = v_uid),
 'enquiry', (select jsonb_build_object(
 'id', e.id,'subject', e.subject, 'category', e.category,
 'budget_range', e.budget_range, 'city', e.city,
 'needed_by', e.needed_by,'status', e.status,
 'direction', case when e.sender_id = v_uid
 then'sent' else 'received' end,
 'created_at', e.created_at,
 'first_response_at', e.first_response_at)
 from public.enquiries e where e.conversation_id = v_c.id
 order by e.created_at desc limit 1));
end $$;

-- 9) Messages -- share before phone/email masked; read ticks with
create or replace function public.get_messages(
 p_conversation uuid, p_limit int default 100)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_c public.conversations;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into v_c from public.conversations where id = p_conversation;
 if v_c.id is null or (v_c.user_a <> v_uid and v_c.user_b <> v_uid)
 then raise exception 'NOT_PARTICIPANT'; end if;
 return coalesce((
 select jsonb_agg(row_to_json(x)::jsonb order by x.created_at)
 from (
 select m.id, m.kind,
 case when v_c.contact_shared then m.body
 else public.dvn_mask_contact(m.body) end as body,
 m.attachment_path, m.attachment_name, m.attachment_size,
 (m.sender_id = v_uid) as mine,
 (m.read_at is not null) as is_read,
 m.created_at
 from public.chat_messages m
 where m.conversation_id = p_conversation
 order by m.created_at desc
 limit least(greatest(coalesce(p_limit, 100), 1), 200)
) x), '[]'::jsonb);
end $$;

create or replace function public.mark_conversation_read(
 p_conversation uuid)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_n int;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 update public.chat_messages set read_at = now()
 where conversation_id = p_conversation
 and sender_id is not null and sender_id <> v_uid
 and read_at is null
 and exists (select 1 from public.conversations c
 where c.id = p_conversation
 and (c.user_a = v_uid or c.user_b = v_uid));
 get diagnostics v_n = row_count;
 return jsonb_build_object('ok', true, 'marked', v_n);
end $$;

-- 10) Send message -- text / image / PDF (max 10 MB)
create or replace function public.send_chat_message(
 p_conversation uuid, p_body text, p_attachment_path text,
 p_attachment_name text, p_attachment_kind text,
 p_attachment_size bigint)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); v_c public.conversations; v_other uuid;
 v_id uuid; v_kind text:= coalesce(p_attachment_kind, 'text');
 v_enquiry uuid;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into v_c from public.conversations where id = p_conversation;
 if v_c.id is null or (v_c.user_a <> v_uid and v_c.user_b <> v_uid)
 then raise exception 'NOT_PARTICIPANT'; end if;
 v_other:= case when v_c.user_a = v_uid then v_c.user_b else v_c.user_a end;
 if exists (select 1 from public.chat_blocks
 where (blocker_id = v_other and blocked_id = v_uid)
 or (blocker_id = v_uid and blocked_id = v_other))
 then raise exception 'BLOCKED'; end if;
 if p_attachment_path is not null then
 if v_kind not in ('image', 'pdf') then
 raise exception 'BAD_FILE_TYPE'; end if;
 if coalesce(p_attachment_size, 0) > 10485760 then
 raise exception 'FILE_TOO_BIG'; end if;
 if p_attachment_path not like v_uid::text || '/%' then
 raise exception 'BAD_FILE_PATH'; end if;
 else
 v_kind:= 'text';
 if length(trim(coalesce(p_body, ''))) = 0 then
 raise exception 'EMPTY_MESSAGE'; end if;
 if length(p_body) > 4000 then
 raise exception 'MESSAGE_TOO_LONG'; end if;
 end if;

 insert into public.chat_messages
 (conversation_id, sender_id, kind, body, attachment_path,
 attachment_name, attachment_size)
 values (p_conversation, v_uid, v_kind,
 nullif(trim(coalesce(p_body, '')), ''), p_attachment_path,
 p_attachment_name, p_attachment_size)
 returning id into v_id;
 update public.conversations set last_message_at = now()
 where id = p_conversation;

 -- Enquiry receiver of first reply = response time
 select e.id into v_enquiry from public.enquiries e
 where e.conversation_id = p_conversation
 and e.receiver_id = v_uid and e.first_response_at is null
 order by e.created_at desc limit 1;
 if v_enquiry is not null then
 perform public.dvn_track_response(v_enquiry, v_uid);
 end if;

 perform public.dvn_notify(v_other, 'New message',
 'DV in Nation chat new message came is — Messages open.');
 return jsonb_build_object('ok', true, 'message_id', v_id);
end $$;

-- 11) Both accept karein then number share (requirement chat for)
create or replace function public.share_contact(p_conversation uuid)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_c public.conversations;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into v_c from public.conversations where id = p_conversation;
 if v_c.id is null or (v_c.user_a <> v_uid and v_c.user_b <> v_uid)
 then raise exception 'NOT_PARTICIPANT'; end if;
 if v_c.contact_shared then
 return jsonb_build_object('ok', true, 'contact_shared', true);
 end if;
 if v_c.user_a = v_uid then
 update public.conversations set contact_accept_a = true
 where id = p_conversation;
 else
 update public.conversations set contact_accept_b = true
 where id = p_conversation;
 end if;
 select * into v_c from public.conversations where id = p_conversation;
 if v_c.contact_accept_a and v_c.contact_accept_b then
 perform public.dvn_share_contact_now(
 p_conversation, 'both_accepted');
 return jsonb_build_object('ok', true, 'contact_shared', true);
 end if;
 perform public.dvn_notify(
 case when v_c.user_a = v_uid then v_c.user_b else v_c.user_a end,
 'Number share of request',
 'Chat one member number share to do to is ready — '
 || 'you also Accept then both of number will appear.');
 return jsonb_build_object('ok', true, 'contact_shared', false,
 'waiting_for_other', true);
end $$;

-- 12) from Requirement chat -- on unlock/accept number from before share
create or replace function public.open_requirement_chat(p_req text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); v_poster uuid;
 v_conv public.conversations; v_shared boolean:= false;
 v_reason text; v_allowed boolean:= false;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 begin
 select rp.poster_id into v_poster
 from public.requirement_private rp
 where rp.requirement_id = p_req;
 exception when others then v_poster:= null;
 end;
 if v_poster is null then raise exception 'REQUIREMENT_NOT_FOUND'; end if;
 if v_poster = v_uid then raise exception 'SELF_CHAT'; end if;
 begin
 v_allowed:= exists (select 1 from public.lead_matches lm
 where lm.requirement_id = p_req and lm.member_id = v_uid)
 or exists (select 1 from public.requirement_quotes q
 where q.requirement_id = p_req and q.member_id = v_uid)
 or exists (select 1 from public.lead_unlocks u
 where u.requirement_id = p_req and u.member_id = v_uid)
 or exists (select 1 from public.community_opportunities r
 where r.id::text = p_req and r.is_open = true);
 if exists (select 1 from public.lead_unlocks u
 where u.requirement_id = p_req and u.member_id = v_uid)
 then v_shared:= true; v_reason:= 'requirement_unlock';
 elsif exists (select 1 from public.requirement_quotes q
 where q.requirement_id = p_req and q.member_id = v_uid
 and q.status = 'accepted')
 then v_shared:= true; v_reason:= 'quote_accepted';
 end if;
 exception when others then v_allowed:= false;
 end;
 if not v_allowed then raise exception 'NOT_MATCHED'; end if;
 if exists (select 1 from public.chat_blocks
 where (blocker_id = v_poster and blocked_id = v_uid)
 or (blocker_id = v_uid and blocked_id = v_poster))
 then raise exception 'BLOCKED'; end if;
 v_conv:= public.dvn_get_conversation(
 v_uid, v_poster, 'requirement', p_req);
 if v_shared and not v_conv.contact_shared then
 perform public.dvn_share_contact_now(v_conv.id, v_reason);
 end if;
 return jsonb_build_object('conversation_id', v_conv.id,
 'contact_shared', v_conv.contact_shared or v_shared);
end $$;

-- Poster quote ones from member chat khole
create or replace function public.open_member_chat(
 p_user uuid, p_req text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
 v_uid uuid:= auth.uid(); v_conv public.conversations;
 v_shared boolean:= false; v_poster uuid; v_party boolean:= false;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if p_user = v_uid then raise exception 'SELF_CHAT'; end if;
 -- Only requirement of poster only quote ones from member is raaste chat
 -- khol can is, and number tabhi share will be when poster ne yourself
 -- quote Accept did are or member ne poster did requirement unlock
 -- did are. Any third banda any and of accept/unlock of benefit
 -- uthakar number not le can.
 begin
 select rp.poster_id into v_poster
 from public.requirement_private rp
 where rp.requirement_id = p_req;
 exception when others then v_poster:= null;
 end;
 if v_poster is null or v_poster <> v_uid then
 raise exception 'NOT_PARTICIPANT'; end if;
 begin
 v_party:= exists (select 1 from public.requirement_quotes q
 where q.requirement_id = p_req and q.member_id = p_user)
 or exists (select 1 from public.lead_matches lm
 where lm.requirement_id = p_req and lm.member_id = p_user)
 or exists (select 1 from public.lead_unlocks u
 where u.requirement_id = p_req and u.member_id = p_user);
 v_shared:= exists (select 1 from public.requirement_quotes q
 where q.requirement_id = p_req and q.member_id = p_user
 and q.status = 'accepted')
 or exists (select 1 from public.lead_unlocks u
 where u.requirement_id = p_req and u.member_id = p_user);
 exception when others then v_party:= false; v_shared:= false;
 end;
 if not v_party then raise exception 'NOT_PARTICIPANT'; end if;
 if exists (select 1 from public.chat_blocks
 where (blocker_id = p_user and blocked_id = v_uid)
 or (blocker_id = v_uid and blocked_id = p_user))
 then raise exception 'BLOCKED'; end if;
 v_conv:= public.dvn_get_conversation(v_uid, p_user, 'requirement', p_req);
 if v_shared and not v_conv.contact_shared then
 perform public.dvn_share_contact_now(v_conv.id, 'quote_accepted');
 end if;
 return jsonb_build_object('conversation_id', v_conv.id,
 'contact_shared', v_conv.contact_shared or v_shared);
end $$;

-- 13) Block / Report
create or replace function public.block_user(
 p_user uuid, p_block boolean)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid();
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if coalesce(p_block, true) then
 insert into public.chat_blocks (blocker_id, blocked_id)
 values (v_uid, p_user) on conflict do nothing;
 else
 delete from public.chat_blocks
 where blocker_id = v_uid and blocked_id = p_user;
 end if;
 return jsonb_build_object('ok', true,
 'blocked', coalesce(p_block, true));
end $$;

create or replace function public.report_chat(
 p_conversation uuid, p_reason text, p_details text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_c public.conversations;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into v_c from public.conversations where id = p_conversation;
 if v_c.id is null or (v_c.user_a <> v_uid and v_c.user_b <> v_uid)
 then raise exception 'NOT_PARTICIPANT'; end if;
 insert into public.chat_reports
 (conversation_id, reporter_id, reported_id, reason, details)
 values (p_conversation, v_uid,
 case when v_c.user_a = v_uid then v_c.user_b else v_c.user_a end,
 coalesce(nullif(trim(p_reason), ''), 'other'),
 nullif(trim(coalesce(p_details, '')), ''));
 begin
 insert into public.audit_log
 (actor_id, action, entity, entity_id, details)
 values (v_uid, 'chat_report', 'conversation',
 p_conversation::text,
 jsonb_build_object('reason', p_reason));
 exception when others then null;
 end;
 return jsonb_build_object('ok', true);
end $$;

-- 14) Private file bucket: image/PDF max 10 MB, only participants
insert into storage.buckets (id, name, public, file_size_limit,
 allowed_mime_types)
values ('chat-files', 'chat-files', false, 10485760,
 array['image/jpeg', 'image/png', 'image/webp', 'image/gif',
 'application/pdf'])
on conflict (id) do update
 set public = false, file_size_limit = 10485760,
 allowed_mime_types = excluded.allowed_mime_types;

create or replace function public.dvn_can_view_chat_file(p_name text)
returns boolean language sql security definer
set search_path = public as $$
 select auth.uid() is not null and (
 (storage.foldername(p_name))[1] = auth.uid()::text
 or public.dvn_is_admin()
 or exists (
 select 1 from public.chat_messages m
 join public.conversations c on c.id = m.conversation_id
 where m.attachment_path = p_name
 and (c.user_a = auth.uid() or c.user_b = auth.uid())));
$$;

drop policy if exists "chat files member upload" on storage.objects;
create policy "chat files member upload" on storage.objects
 for insert to authenticated
 with check (bucket_id = 'chat-files'
 and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "chat files participant read" on storage.objects;
create policy "chat files participant read" on storage.objects
 for select to authenticated
 using (bucket_id = 'chat-files'
 and public.dvn_can_view_chat_file(name));

-- 15) Admin monitor + reports
create or replace function public.chat_module4_status()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 return jsonb_build_object('ok', true,
 'enquiries_total', (select count(*) from public.enquiries),
 'enquiries_today', (select count(*) from public.enquiries e
 where (e.created_at at time zone 'Asia/Kolkata')::date
 = (now() at time zone 'Asia/Kolkata')::date),
 'pending', (select count(*) from public.enquiries
 where status = 'pending'),
 'accepted', (select count(*) from public.enquiries
 where status = 'accepted'),
 'conversations', (select count(*) from public.conversations),
 'messages_today', (select count(*) from public.chat_messages m
 where (m.created_at at time zone 'Asia/Kolkata')::date
 = (now() at time zone 'Asia/Kolkata')::date),
 'contact_shares', (select count(*) from public.consents
 where consent_type = 'contact_share'),
 'pending_reports', (select count(*) from public.chat_reports
 where status = 'pending'),
 'avg_response_minutes', (select round(avg(
 extract(epoch from (first_response_at - created_at)) / 60.0))::int
 from public.enquiries where first_response_at is not null));
end $$;

create or replace function public.admin_list_chat_reports()
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 return coalesce((
 select jsonb_agg(row_to_json(x)::jsonb order by x.created_at desc)
 from (
 select r.id, r.reason, r.details, r.status, r.created_at,
 public.dvn_profile_json(r.reporter_id) as reporter,
 public.dvn_profile_json(r.reported_id) as reported
 from public.chat_reports r
 order by r.created_at desc limit 100
) x), '[]'::jsonb);
end $$;

create or replace function public.admin_resolve_chat_report(
 p_report uuid, p_action text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_r public.chat_reports;
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 select * into v_r from public.chat_reports where id = p_report;
 if v_r.id is null then raise exception 'REPORT_NOT_FOUND'; end if;
 if p_action = 'block_pair' then
 insert into public.chat_blocks (blocker_id, blocked_id)
 values (v_r.reporter_id, v_r.reported_id),
 (v_r.reported_id, v_r.reporter_id)
 on conflict do nothing;
 end if;
 update public.chat_reports
 set status = case when p_action = 'block_pair'
 then 'action_taken' else 'dismissed' end,
 resolved_at = now()
 where id = p_report;
 return jsonb_build_object('ok', true);
end $$;

-- 16) Grants: member RPCs only login to member, helpers any to not
revoke execute on function public.dvn_is_admin(),
 public.dvn_plan_of(uuid),
 public.dvn_notify(uuid, text, text),
 public.dvn_consent_people(uuid, uuid, text, text),
 public.dvn_mask_contact(text),
 public.dvn_daily_enquiry_limit(text),
 public.dvn_profile_json(uuid),
 public.dvn_get_conversation(uuid, uuid, text, text),
 public.dvn_share_contact_now(uuid, text),
 public.dvn_track_response(uuid, uuid)
 from public, anon, authenticated;
grant execute on function public.dvn_can_view_chat_file(text)
 to authenticated;
grant execute on function public.get_my_enquiry_quota(),
 public.send_direct_enquiry(text, text, text, text, text, text,
 date, boolean),
 public.respond_enquiry(uuid, text),
 public.get_my_inbox(),
 public.get_conversation(uuid),
 public.get_messages(uuid, int),
 public.mark_conversation_read(uuid),
 public.send_chat_message(uuid, text, text, text, text, bigint),
 public.share_contact(uuid),
 public.open_requirement_chat(text),
 public.open_member_chat(uuid, text),
 public.block_user(uuid, boolean),
 public.report_chat(uuid, text, text),
 public.chat_module4_status(),
 public.admin_list_chat_reports(),
 public.admin_resolve_chat_report(uuid, text)
 to authenticated;

notify pgrst, 'reload schema';
select 'Module 4 ready -- enquiries, consent, chat, block/report' as result;
