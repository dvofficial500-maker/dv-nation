-- DV Nation Community · Module 11
-- Notifications: in-app / email / browser push / WhatsApp
-- REUSE: notifications, consents, audit_log, platform_settings.
-- Missing only preferences, event catalogue, provider config,
-- templates, push subscriptions, delivery outbox, digest batches.
-- Rule database enforce does is:
-- * bahari channel only opt-in + approved template + provider on
-- * transactional/security always on
-- * quiet hours 21:00-08:00, security except bahari ping rukega
-- * daily digest option, transactional/security digest not rukega
-- * API key/secret is SQL or in config table ever not

create extension if not exists pgcrypto;

-- 1) Existing Grow notifications table to ahead (old data safe)
alter table public.notifications
 alter column id set default gen_random_uuid(),
 alter column created_at set default now(),
 add column if not exists event_key text,
 add column if not exists category text,
 add column if not exists priority text not null default 'normal',
 add column if not exists metadata jsonb not null default '{}'::jsonb,
 add column if not exists dedupe_key text,
 add column if not exists expires_at timestamptz;

create index if not exists notifications_user_created_idx
 on public.notifications(user_id, created_at desc);
create index if not exists notifications_user_unread_idx
 on public.notifications(user_id, read_at)
 where read_at is null;
create unique index if not exists notifications_dedupe_uidx
 on public.notifications(user_id, dedupe_key)
 where dedupe_key is not null and dedupe_key <> '';

-- Consent people reuse; if Module 1 one table not are then here made
create table if not exists public.consents (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references auth.users(id) on delete cascade,
 consent_type text not null,
 granted boolean not null,
 text_version text not null default 'module11-v1',
 subject_member_id uuid,
 reason text,
 created_at timestamptz not null default now()
);

-- 2) Member preferences
create table if not exists public.notification_preferences (
 user_id uuid primary key references auth.users(id) on delete cascade,
 in_app_opt_in boolean not null default false,
 email_opt_in boolean not null default false,
 email_address text,
 email_opted_at timestamptz,
 browser_push_opt_in boolean not null default false,
 browser_push_opted_at timestamptz,
 whatsapp_opt_in boolean not null default false,
 whatsapp_phone text,
 whatsapp_opted_at timestamptz,
 marketing_opt_in boolean not null default false,
 delivery_mode text not null default 'instant'
 check (delivery_mode in ('instant','digest','both')),
 digest_time time not null default '08:00',
 digest_channels text[] not null default array['in_app','email'],
 quiet_enabled boolean not null default true,
 quiet_start time not null default '21:00',
 quiet_end time not null default '08:00',
 timezone text not null default 'Asia/Kolkata',
 consent_version text not null default 'module11-v1',
 consented_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

create table if not exists public.notification_event_preferences (
 user_id uuid not null references auth.users(id) on delete cascade,
 event_key text not null,
 enabled boolean not null default true,
 channels text[] not null default array['in_app'],
 frequency text not null default 'instant'
 check (frequency in ('instant','digest','off')),
 updated_at timestamptz not null default now(),
 primary key (user_id, event_key)
);

-- 3) Event catalogue
create table if not exists public.notification_events (
 event_key text primary key,
 label text not null,
 description text not null default '',
 category text not null
 check (category in ('security','transactional','activity','marketing')),
 default_channels text[] not null default array['in_app'],
 allowed_channels text[] not null default array['in_app'],
 transactional boolean not null default false,
 quiet_bypass boolean not null default false,
 digest_eligible boolean not null default true,
 enabled boolean not null default true,
 sort_order int not null default 100,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

insert into public.notification_events
 (event_key,label,description,category,default_channels,
 allowed_channels,transactional,quiet_bypass,digest_eligible,sort_order)
values
 ('security_alert','Security alert','Password, login or account security did essential news.','security',array['in_app','email','browser_push','whatsapp'],array['in_app','email','browser_push','whatsapp'],true,true,false,10),
 ('payment_success','Payment successful','Plan, credits or order payment did receipt/status.','transactional',array['in_app','email','whatsapp'],array['in_app','email','browser_push','whatsapp'],true,false,false,20),
 ('payment_failed','Payment did not go through','Payment fail or pending hone did news.','transactional',array['in_app','email','browser_push','whatsapp'],array['in_app','email','browser_push','whatsapp'],true,false,false,30),
 ('refund_update','Refund update','Refund request, approval and money back hone of status.','transactional',array['in_app','email','whatsapp'],array['in_app','email','browser_push','whatsapp'],true,false,false,40),
 ('order_update','Order update','Guide/order delivery and entitlement of status.','transactional',array['in_app','email'],array['in_app','email','browser_push','whatsapp'],true,false,false,50),
 ('plan_renewal','Plan renewal','Membership renewal, expiry and credit reset did news.','transactional',array['in_app','email'],array['in_app','email','browser_push','whatsapp'],true,false,true,60),
 ('verification_update','Verification update','Phone/document/site verification of decision and badge expiry.','transactional',array['in_app','email','browser_push'],array['in_app','email','browser_push','whatsapp'],true,false,false,70),
 ('support_ticket_update','Support update','Support ticket of answer and status.','transactional',array['in_app','email'],array['in_app','email','browser_push'],true,false,true,80),
 ('enquiry_received','New enquiry','Any member ne your to business enquiry sent.','activity',array['in_app','browser_push'],array['in_app','email','browser_push','whatsapp'],false,false,true,90),
 ('chat_message','New chat message','in Chat new message came; message of private text on bahari channel not will go.','activity',array['in_app','browser_push'],array['in_app','browser_push'],false,false,true,100),
 ('quote_received','New quote','on Requirement new quote came.','activity',array['in_app','browser_push','whatsapp'],array['in_app','email','browser_push','whatsapp'],false,false,true,110),
 ('requirement_match','Matching requirement','Your from work is received requirement received, max 5 to members.','activity',array['in_app','browser_push','whatsapp'],array['in_app','email','browser_push','whatsapp'],false,false,true,120),
 ('referral_update','Referral update','Referral status, meeting, deal and thank-you update.','activity',array['in_app','browser_push'],array['in_app','email','browser_push','whatsapp'],false,false,true,130),
 ('partner_callback_update','Partner callback update','Finance/insurance/CA/legal/software callback of status.','activity',array['in_app','browser_push','whatsapp'],array['in_app','email','browser_push','whatsapp'],false,false,true,140),
 ('event_rsvp_update','Event seat update','RSVP, waitlist promotion and ticket status.','activity',array['in_app','email','browser_push'],array['in_app','email','browser_push','whatsapp'],false,false,true,150),
 ('event_reminder','Event reminder','from Event 24 hours and 1 hours before reminder.','activity',array['in_app','browser_push','whatsapp'],array['in_app','email','browser_push','whatsapp'],false,false,false,160),
 ('chapter_update','Chapter update','City chapter meeting, seat and leader update.','activity',array['in_app','browser_push'],array['in_app','email','browser_push','whatsapp'],false,false,true,170),
 ('guide_update','New guide / catalogue update','New guide or catalogue did news, only on marketing opt-in.','marketing',array['in_app','email'],array['in_app','email','browser_push','whatsapp'],false,false,true,180),
 ('community_announcement','Community announcement','DV Nation Community did announcement, only on marketing opt-in.','marketing',array['in_app','email'],array['in_app','email','browser_push','whatsapp'],false,false,true,190),
 ('offer_update','Offer update','Bundle or plan offer, only on marketing opt-in.','marketing',array['email'],array['in_app','email','browser_push','whatsapp'],false,false,true,200),
 ('daily_digest','Daily digest','The day’s selected updates, together.','activity',array['in_app','email'],array['in_app','email','browser_push','whatsapp'],false,false,false,210),
 ('activity_update','Account activity','Old modules did general account news.','activity',array['in_app'],array['in_app','email','browser_push'],false,false,true,220)
on conflict (event_key) do update set
 label=excluded.label,
 description=excluded.description,
 category=excluded.category,
 default_channels=excluded.default_channels,
 allowed_channels=excluded.allowed_channels,
 transactional=excluded.transactional,
 quiet_bypass=excluded.quiet_bypass,
 digest_eligible=excluded.digest_eligible,
 sort_order=excluded.sort_order,
 updated_at=now();

-- 4) Provider config (secret ever not)
create table if not exists public.notification_provider_configs (
 channel text primary key
 check (channel in ('in_app','email','browser_push','whatsapp')),
 provider text not null default 'none',
 enabled boolean not null default false,
 mode text not null default 'test' check (mode in ('test','live')),
 sender text,
 endpoint_url text,
 config jsonb not null default '{}'::jsonb,
 updated_by uuid,
 updated_at timestamptz not null default now()
);

insert into public.notification_provider_configs
 (channel,provider,enabled,mode,config)
values
 ('in_app','internal',true,'live','{}'::jsonb),
 ('email','none',false,'test','{}'::jsonb),
 ('browser_push','none',false,'test','{}'::jsonb),
 ('whatsapp','none',false,'test','{}'::jsonb)
on conflict (channel) do nothing;

-- 5) Approved templates
create table if not exists public.notification_templates (
 id uuid primary key default gen_random_uuid(),
 event_key text not null references public.notification_events(event_key),
 channel text not null
 check (channel in ('in_app','email','browser_push','whatsapp')),
 provider text not null default 'internal',
 template_name text not null,
 language text not null default 'only' check (language in ('only','en')),
 category text not null default 'utility'
 check (category in ('transactional','utility','authentication','marketing')),
 status text not null default 'draft'
 check (status in ('draft','pending','approved','rejected','paused')),
 subject text,
 body text not null default '',
 variables jsonb not null default '[]'::jsonb,
 version int not null default 1,
 approved_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique (event_key,channel,provider,template_name,language)
);

-- In-app internal templates approved; bahari templates from draft start.
-- on Provider approve hone after from Admin Approved.
insert into public.notification_templates
 (event_key,channel,provider,template_name,language,category,
 status,subject,body,variables,approved_at)
select e.event_key,'in_app','internal','dvn_'||e.event_key,'only',
 case when e.category='marketing' then 'marketing'
 when e.transactional then 'transactional' else 'utility' end,
 'approved','{{title}}','{{body}}',
 '["title","body","link"]'::jsonb,now()
from public.notification_events e
on conflict (event_key,channel,provider,template_name,language)
do nothing;

insert into public.notification_templates
 (event_key,channel,provider,template_name,language,category,
 status,subject,body,variables)
select e.event_key,c.channel,
 case c.channel when 'email' then 'resend'
 when 'browser_push' then 'web_push'
 else 'meta_cloud' end,
 'dvn_'||e.event_key,'only',
 case when e.category='marketing' then 'marketing'
 when e.category='security' then 'authentication'
 when e.transactional then 'transactional' else 'utility' end,
 'draft','DV Nation update',
 'Namaste {{1}}, {{2}} View on DV Nation: {{3}}',
 '["name","message","link"]'::jsonb
from public.notification_events e
cross join (values ('email'),('browser_push'),('whatsapp')) c(channel)
where c.channel = any(e.allowed_channels)
on conflict (event_key,channel,provider,template_name,language)
do nothing;

-- 6) Browser push subscriptions (private)
create table if not exists public.notification_push_subscriptions (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 endpoint text not null unique,
 keys jsonb not null default '{}'::jsonb,
 user_agent text,
 enabled boolean not null default true,
 last_seen_at timestamptz not null default now(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists notification_push_user_idx
 on public.notification_push_subscriptions(user_id,enabled);

-- 7) Delivery outbox + digest batches
create table if not exists public.notification_digest_batches (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 channel text not null
 check (channel in ('in_app','email','browser_push','whatsapp')),
 digest_date date not null,
 status text not null default 'building'
 check (status in ('building','queued','sent','failed','blocked')),
 item_count int not null default 0,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique (user_id,channel,digest_date)
);

create table if not exists public.notification_deliveries (
 id uuid primary key default gen_random_uuid(),
 notification_id uuid references public.notifications(id) on delete set null,
 user_id uuid not null references auth.users(id) on delete cascade,
 event_key text not null,
 channel text not null
 check (channel in ('in_app','email','browser_push','whatsapp')),
 provider text,
 template_id uuid references public.notification_templates(id),
 destination text,
 destination_masked text,
 status text not null default 'queued'
 check (status in ('queued','scheduled','digest_pending','sending',
 'sent','failed','blocked','cancelled')),
 scheduled_for timestamptz not null default now(),
 digest_date date,
 digest_batch_id uuid references public.notification_digest_batches(id),
 attempts int not null default 0,
 provider_message_id text,
 last_error text,
 payload jsonb not null default '{}'::jsonb,
 dedupe_key text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 sent_at timestamptz
);
create index if not exists notification_deliveries_due_idx
 on public.notification_deliveries(status,scheduled_for);
create index if not exists notification_deliveries_user_idx
 on public.notification_deliveries(user_id,created_at desc);
create unique index if not exists notification_deliveries_dedupe_uidx
 on public.notification_deliveries(user_id,channel,dedupe_key)
 where dedupe_key is not null and dedupe_key <> '';

-- Global defaults in existing platform_settings
do $$
begin
 update public.platform_settings
 set value='{"quiet_start":"21:00","quiet_end":"08:00","timezone":"Asia/Kolkata","digest_time":"08:00","transactional_always_on":true,"external_opt_in_required":true,"approved_template_required":true}'::jsonb,
 updated_at=now()
 where key='notification_defaults';
 if not found then
 insert into public.platform_settings(key,value,updated_at)
 values ('notification_defaults',
 '{"quiet_start":"21:00","quiet_end":"08:00","timezone":"Asia/Kolkata","digest_time":"08:00","transactional_always_on":true,"external_opt_in_required":true,"approved_template_required":true}'::jsonb,
 now());
 end if;
exception when others then null;
end $$;

-- 8) RLS: direct table access closed, all from RPC
alter table public.notifications enable row level security;
alter table public.notification_preferences enable row level security;
alter table public.notification_event_preferences enable row level security;
alter table public.notification_events enable row level security;
alter table public.notification_provider_configs enable row level security;
alter table public.notification_templates enable row level security;
alter table public.notification_push_subscriptions enable row level security;
alter table public.notification_digest_batches enable row level security;
alter table public.notification_deliveries enable row level security;

revoke all on public.notification_preferences,
 public.notification_event_preferences,
 public.notification_events,
 public.notification_provider_configs,
 public.notification_templates,
 public.notification_push_subscriptions,
 public.notification_digest_batches,
 public.notification_deliveries
from anon, authenticated;

-- In-app inbox member directly padh can is, only your own.
drop policy if exists "notifications own read" on public.notifications;
create policy "notifications own read" on public.notifications
 for select to authenticated using (user_id = auth.uid());
drop policy if exists "notifications own mark read" on public.notifications;
create policy "notifications own mark read" on public.notifications
 for update to authenticated
 using (user_id = auth.uid()) with check (user_id = auth.uid());
revoke insert,update,delete on public.notifications from anon, authenticated;
grant select,update(read_at) on public.notifications to authenticated;

-- 9) Helpers
create or replace function public.dvn_is_admin()
returns boolean language plpgsql security definer
set search_path=public as $$
declare v boolean;
begin
 select (to_jsonb(x) ->> 'is_super_admin')::boolean
 into v from public.get_my_access() x limit 1;
 return coalesce(v,false);
exception when others then
 return false;
end $$;

create or replace function public.dvn_notification_audit(
 p_actor uuid,p_action text,p_record text,p_details jsonb)
returns void language plpgsql security definer
set search_path=public as $$
begin
 begin
 insert into public.audit_log
 (actor,action,table_name,record_id,new_data)
 values (p_actor,p_action,'notifications',p_record,
 coalesce(p_details,'{}'::jsonb));
 exception when others then null;
 end;
end $$;

create or replace function public.dvn_notification_mask(
 p_channel text,p_destination text)
returns text language sql immutable as $$
 select case
 when p_destination is null or p_destination='' then null
 when p_channel='email' then
 left(split_part(p_destination,'@',1),2)||'***@'||
 split_part(p_destination,'@',2)
 when p_channel='whatsapp' then
 '******'||right(regexp_replace(p_destination,'\D','','g'),4)
 when p_channel='browser_push' then 'Browser device'
 else 'In-app inbox' end;
$$;

create or replace function public.dvn_notification_next_time(
 p_timezone text,p_time time,p_from timestamptz default now())
returns timestamptz language plpgsql stable as $$
declare
 v_local timestamp:= (p_from at time zone coalesce(p_timezone,'Asia/Kolkata'));
 v_candidate timestamp:= date_trunc('day',v_local) + p_time;
begin
 if v_candidate <= v_local then
 v_candidate:= v_candidate + interval '1 day';
 end if;
 return v_candidate at time zone coalesce(p_timezone,'Asia/Kolkata');
end $$;

create or replace function public.dvn_notification_schedule(
 p_pref public.notification_preferences,
 p_event public.notification_events,
 p_channel text,p_frequency text)
returns table(status text,scheduled_for timestamptz,digest_date date)
language plpgsql stable as $$
declare
 v_tz text:= coalesce(p_pref.timezone,'Asia/Kolkata');
 v_local timestamp:= now() at time zone v_tz;
 v_now_time time:= v_local::time;
 v_quiet boolean:= false;
 v_digest boolean:= false;
begin
 if p_channel='in_app' then
 return query select 'sent'::text,now(),null::date;
 return;
 end if;

 v_digest:= p_event.digest_eligible
 and not p_event.transactional
 and (p_frequency='digest'
 or (p_pref.delivery_mode='digest' and p_frequency<>'instant'));

 if v_digest then
 declare
 v_when timestamptz:= public.dvn_notification_next_time(
 v_tz,coalesce(p_pref.digest_time,'08:00'::time));
 v_when_time time:= (v_when at time zone v_tz)::time;
 v_in_quiet boolean:= false;
 begin
 if coalesce(p_pref.quiet_enabled,true)
 and not p_event.quiet_bypass then
 if p_pref.quiet_start > p_pref.quiet_end then
 v_in_quiet:= v_when_time >= p_pref.quiet_start
 or v_when_time < p_pref.quiet_end;
 elsif p_pref.quiet_start < p_pref.quiet_end then
 v_in_quiet:= v_when_time >= p_pref.quiet_start
 and v_when_time < p_pref.quiet_end;
 end if;
 end if;
 if v_in_quiet then
 v_when:= public.dvn_notification_next_time(
 v_tz,p_pref.quiet_end,v_when - interval '1 second');
 end if;
 return query select 'digest_pending'::text,v_when,
 ((v_when at time zone v_tz)::date);
 return;
 end;
 end if;

 if coalesce(p_pref.quiet_enabled,true)
 and not p_event.quiet_bypass then
 if p_pref.quiet_start > p_pref.quiet_end then
 v_quiet:= v_now_time >= p_pref.quiet_start
 or v_now_time < p_pref.quiet_end;
 elsif p_pref.quiet_start < p_pref.quiet_end then
 v_quiet:= v_now_time >= p_pref.quiet_start
 and v_now_time < p_pref.quiet_end;
 end if;
 end if;

 if v_quiet then
 return query select 'scheduled'::text,
 public.dvn_notification_next_time(v_tz,p_pref.quiet_end),
 null::date;
 else
 return query select 'queued'::text,now(),null::date;
 end if;
end $$;

-- 10) Core sender: old and new modules from here news will send
create or replace function public.dvn_notify_event(
 p_user uuid,p_event text,p_title text,p_body text,
 p_link text default null,p_metadata jsonb default '{}'::jsonb,
 p_dedupe text default null,p_force_channel text default null)
returns jsonb language plpgsql security definer
set search_path=public as $$
declare
 v_event public.notification_events%rowtype;
 v_pref public.notification_preferences%rowtype;
 v_ep public.notification_event_preferences%rowtype;
 v_has_pref boolean:= false;
 v_has_ep boolean:= false;
 v_notification_id uuid;
 v_channels text[];
 v_channel text;
 v_provider public.notification_provider_configs%rowtype;
 v_template public.notification_templates%rowtype;
 v_destination text;
 v_status text;
 v_scheduled timestamptz;
 v_digest_date date;
 v_blocked text;
 v_created int:= 0;
 v_in_app boolean:= false;
begin
 if p_user is null then
 return jsonb_build_object('ok',false,'error','USER_REQUIRED');
 end if;

 select * into v_event from public.notification_events
 where event_key=coalesce(nullif(p_event,''),'activity_update');
 if not found then
 select * into v_event from public.notification_events
 where event_key='activity_update';
 end if;
 if not v_event.enabled and not v_event.transactional then
 return jsonb_build_object('ok',false,'error','EVENT_DISABLED',
 'event_key',v_event.event_key);
 end if;

 select * into v_pref from public.notification_preferences
 where user_id=p_user;
 v_has_pref:= found;
 if not v_has_pref then
 v_pref.user_id:= p_user;
 v_pref.in_app_opt_in:= false;
 v_pref.email_opt_in:= false;
 v_pref.browser_push_opt_in:= false;
 v_pref.whatsapp_opt_in:= false;
 v_pref.marketing_opt_in:= false;
 v_pref.delivery_mode:= 'instant';
 v_pref.digest_time:= '08:00'::time;
 v_pref.digest_channels:= array['in_app','email'];
 v_pref.quiet_enabled:= true;
 v_pref.quiet_start:= '21:00'::time;
 v_pref.quiet_end:= '08:00'::time;
 v_pref.timezone:= 'Asia/Kolkata';
 end if;

 select * into v_ep from public.notification_event_preferences
 where user_id=p_user and event_key=v_event.event_key;
 v_has_ep:= found;

 if v_event.category='marketing' and not v_pref.marketing_opt_in then
 return jsonb_build_object('ok',true,'skipped','MARKETING_NOT_OPTED_IN',
 'event_key',v_event.event_key);
 end if;
 if v_has_ep and not v_ep.enabled and not v_event.transactional then
 return jsonb_build_object('ok',true,'skipped','EVENT_NOT_OPTED_IN',
 'event_key',v_event.event_key);
 end if;
 if v_has_ep and v_ep.frequency='off' and not v_event.transactional then
 return jsonb_build_object('ok',true,'skipped','EVENT_OFF',
 'event_key',v_event.event_key);
 end if;

 v_channels:= case
 when nullif(p_force_channel,'') is not null
 then array[p_force_channel]
 when v_has_ep then v_ep.channels
 else v_event.default_channels end;
 -- Transactional/security in-app always; without preference row of
 -- old modules did activity news also will arrive in in-app.
 if v_event.transactional or not v_has_pref or v_pref.in_app_opt_in then
 if not ('in_app' = any(v_channels)) then
 v_channels:= array_append(v_channels,'in_app');
 end if;
 end if;

 v_in_app:= 'in_app' = any(v_channels)
 and (v_event.transactional or not v_has_pref or v_pref.in_app_opt_in);

 if v_in_app then
 insert into public.notifications
 (user_id,kind,title,body,link,event_key,category,priority,
 metadata,dedupe_key)
 values
 (p_user,v_event.event_key,left(coalesce(p_title,'DV Nation update'),180),
 left(coalesce(p_body,''),1200),nullif(p_link,''),
 v_event.event_key,v_event.category,
 case when v_event.category='security' then 'high' else 'normal' end,
 coalesce(p_metadata,'{}'::jsonb),nullif(p_dedupe,''))
 on conflict (user_id,dedupe_key)
 where dedupe_key is not null and dedupe_key <> ''
 do nothing
 returning id into v_notification_id;

 if v_notification_id is null and nullif(p_dedupe,'') is not null then
 select id into v_notification_id from public.notifications
 where user_id=p_user and dedupe_key=p_dedupe
 order by created_at desc limit 1;
 end if;

 insert into public.notification_deliveries
 (notification_id,user_id,event_key,channel,provider,
 destination_masked,status,scheduled_for,sent_at,payload,dedupe_key)
 values
 (v_notification_id,p_user,v_event.event_key,'in_app','internal',
 'In-app inbox','sent',now(),now(),
 jsonb_build_object('title',p_title,'body',p_body,'link',p_link,
 'metadata',coalesce(p_metadata,'{}'::jsonb)),
 nullif(p_dedupe,''))
 on conflict (user_id,channel,dedupe_key)
 where dedupe_key is not null and dedupe_key <> ''
 do nothing;
 v_created:= v_created + 1;
 end if;

 foreach v_channel in array coalesce(v_channels,array[]::text[])
 loop
 if v_channel='in_app' then continue; end if;
 if not (v_channel = any(v_event.allowed_channels)) then continue; end if;

 v_blocked:= null;
 v_destination:= null;
 if v_channel='email' then
 if not v_pref.email_opt_in then v_blocked:='EMAIL_NOT_OPTED_IN';
 elsif coalesce(v_pref.email_address,'')='' then
 v_blocked:='EMAIL_MISSING';
 else v_destination:=v_pref.email_address; end if;
 elsif v_channel='browser_push' then
 if not v_pref.browser_push_opt_in then
 v_blocked:='PUSH_NOT_OPTED_IN';
 elsif not exists(
 select 1 from public.notification_push_subscriptions s
 where s.user_id=p_user and s.enabled) then
 v_blocked:='PUSH_SUBSCRIPTION_MISSING';
 else v_destination:='push-subscriptions'; end if;
 elsif v_channel='whatsapp' then
 if not v_pref.whatsapp_opt_in then
 v_blocked:='WHATSAPP_NOT_OPTED_IN';
 elsif coalesce(v_pref.whatsapp_phone,'')='' then
 v_blocked:='WHATSAPP_NUMBER_MISSING';
 else v_destination:=v_pref.whatsapp_phone; end if;
 end if;

 select * into v_provider
 from public.notification_provider_configs where channel=v_channel;
 if v_blocked is null and (not found or not v_provider.enabled
 or coalesce(v_provider.provider,'none')='none') then
 v_blocked:= 'PROVIDER_NOT_CONFIGURED';
 end if;

 v_template:= null;
 if v_blocked is null then
 select * into v_template from public.notification_templates t
 where t.event_key=v_event.event_key
 and t.channel=v_channel
 and t.provider=v_provider.provider
 and t.status='approved'
 order by case when t.language='only' then 0 else 1 end,
 t.version desc
 limit 1;
 if not found then v_blocked:='APPROVED_TEMPLATE_MISSING'; end if;
 end if;

 if v_blocked is not null then
 -- Blocked record only then when member ne channel chosen are;
 -- opt-in only not is then spam people also not will become.
 if v_blocked not like '%NOT_OPTED_IN' then
 insert into public.notification_deliveries
 (notification_id,user_id,event_key,channel,provider,
 destination,destination_masked,status,scheduled_for,
 last_error,payload,dedupe_key)
 values
 (v_notification_id,p_user,v_event.event_key,v_channel,
 v_provider.provider,v_destination,
 public.dvn_notification_mask(v_channel,v_destination),
 'blocked',now(),v_blocked,
 jsonb_build_object('title',p_title,'body',p_body,'link',p_link,
 'metadata',coalesce(p_metadata,'{}'::jsonb)),
 nullif(p_dedupe,''))
 on conflict (user_id,channel,dedupe_key)
 where dedupe_key is not null and dedupe_key <> ''
 do nothing;
 end if;
 continue;
 end if;

 select s.status,s.scheduled_for,s.digest_date
 into v_status,v_scheduled,v_digest_date
 from public.dvn_notification_schedule(
 v_pref,v_event,v_channel,
 case when v_has_ep then v_ep.frequency else 'instant' end) s;

 -- both mode: immediately with digest summary also
 if v_pref.delivery_mode='both' and v_event.digest_eligible
 and not v_event.transactional
 and v_channel = any(coalesce(v_pref.digest_channels,array[]::text[]))
 and v_status in ('queued','scheduled') then
 insert into public.notification_deliveries
 (notification_id,user_id,event_key,channel,provider,template_id,
 destination,destination_masked,status,scheduled_for,digest_date,
 payload,dedupe_key)
 values
 (v_notification_id,p_user,v_event.event_key,v_channel,
 v_provider.provider,v_template.id,v_destination,
 public.dvn_notification_mask(v_channel,v_destination),
 'digest_pending',
 (select s.scheduled_for from public.dvn_notification_schedule(
 v_pref,v_event,v_channel,'digest') s),
 (select s.digest_date from public.dvn_notification_schedule(
 v_pref,v_event,v_channel,'digest') s),
 jsonb_build_object('title',p_title,'body',p_body,'link',p_link,
 'metadata',coalesce(p_metadata,'{}'::jsonb),
 'digest_summary',true),
 case when nullif(p_dedupe,'') is null then null
 else p_dedupe||':digest' end)
 on conflict (user_id,channel,dedupe_key)
 where dedupe_key is not null and dedupe_key <> ''
 do nothing;
 end if;

 insert into public.notification_deliveries
 (notification_id,user_id,event_key,channel,provider,template_id,
 destination,destination_masked,status,scheduled_for,digest_date,
 payload,dedupe_key)
 values
 (v_notification_id,p_user,v_event.event_key,v_channel,
 v_provider.provider,v_template.id,v_destination,
 public.dvn_notification_mask(v_channel,v_destination),
 v_status,v_scheduled,v_digest_date,
 jsonb_build_object('title',p_title,'body',p_body,'link',p_link,
 'metadata',coalesce(p_metadata,'{}'::jsonb)),
 nullif(p_dedupe,''))
 on conflict (user_id,channel,dedupe_key)
 where dedupe_key is not null and dedupe_key <> ''
 do nothing;
 v_created:= v_created + 1;
 end loop;

 return jsonb_build_object('ok',true,'event_key',v_event.event_key,
 'notification_id',v_notification_id,'deliveries_created',v_created);
end $$;

revoke execute on function public.dvn_notify_event(
 uuid,text,text,text,text,jsonb,text,text) from public,anon,authenticated;

-- Old modules of helper ab correct kind/body columns will it
create or replace function public.dvn_notify(
 p_uid uuid,p_title text,p_body text)
returns void language plpgsql security definer
set search_path=public as $$
begin
 perform public.dvn_notify_event(
 p_uid,'activity_update',p_title,p_body,null,'{}'::jsonb,null);
exception when others then null;
end $$;
revoke execute on function public.dvn_notify(uuid,text,text)
 from public,anon,authenticated;

-- 11) Public catalogue + member state
create or replace function public.notification_catalog()
returns jsonb language sql security definer
set search_path=public as $$
 select jsonb_build_object(
 'events',coalesce((
 select jsonb_agg(to_jsonb(e) order by e.sort_order)
 from public.notification_events e where e.enabled), '[]'::jsonb),
 'providers',coalesce((
 select jsonb_agg(jsonb_build_object(
 'channel',p.channel,'provider',p.provider,
 'enabled',p.enabled,'mode',p.mode,
 'vapid_public_key',p.config->>'vapid_public_key',
 'approved_templates',(
 select count(*) from public.notification_templates t
 where t.channel=p.channel and t.provider=p.provider
 and t.status='approved'))
 order by p.channel)
 from public.notification_provider_configs p),'[]'::jsonb),
 'defaults',jsonb_build_object(
 'quiet_start','21:00','quiet_end','08:00',
 'timezone','Asia/Kolkata','digest_time','08:00',
 'transactional_always_on',true));
$$;

create or replace function public.notification_my_state()
returns jsonb language plpgsql security definer
set search_path=public as $$
declare v_uid uuid:= auth.uid();
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 return jsonb_build_object(
 'preferences',(
 select to_jsonb(p) - 'whatsapp_phone' ||
 jsonb_build_object('whatsapp_masked',
 public.dvn_notification_mask('whatsapp',p.whatsapp_phone),
 'has_whatsapp_phone',coalesce(p.whatsapp_phone,'')<>'')
 from public.notification_preferences p where p.user_id=v_uid),
 'event_preferences',coalesce((
 select jsonb_agg(to_jsonb(ep) order by ep.event_key)
 from public.notification_event_preferences ep
 where ep.user_id=v_uid),'[]'::jsonb),
 'inbox',coalesce((
 select jsonb_agg(to_jsonb(n) order by n.created_at desc)
 from (
 select id,kind,title,body,link,read_at,created_at,
 event_key,category,priority,metadata
 from public.notifications
 where user_id=v_uid
 and (expires_at is null or expires_at>now())
 order by created_at desc limit 50) n),'[]'::jsonb),
 'unread_count',(
 select count(*) from public.notifications
 where user_id=v_uid and read_at is null),
 'push_subscriptions',(
 select count(*) from public.notification_push_subscriptions
 where user_id=v_uid and enabled),
 'catalog',public.notification_catalog());
end $$;

-- 12) Member settings save + consent log
create or replace function public.notification_save_preferences(
 p_data jsonb)
returns jsonb language plpgsql security definer
set search_path=public as $$
declare
 v_uid uuid:= auth.uid();
 v_old public.notification_preferences%rowtype;
 v_has_old boolean:= false;
 v_email text:= lower(trim(coalesce(p_data->>'email_address','')));
 v_phone text:= regexp_replace(
 coalesce(p_data->>'whatsapp_phone',''),'\D','','g');
 v_event jsonb;
 v_event_key text;
 v_channels text[];
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 select * into v_old from public.notification_preferences
 where user_id=v_uid;
 v_has_old:= found;

 if length(v_phone)=12 and left(v_phone,2)='91' then
 v_phone:= right(v_phone,10);
 end if;
 if v_phone='' and v_has_old then v_phone:=coalesce(v_old.whatsapp_phone,''); end if;
 if v_email='' and v_has_old then v_email:=coalesce(v_old.email_address,''); end if;

 if coalesce((p_data->>'email_opt_in')::boolean,false)
 and v_email!~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
 raise exception 'EMAIL_INVALID';
 end if;
 if coalesce((p_data->>'whatsapp_opt_in')::boolean,false)
 and v_phone!~ '^[6-9][0-9]{9}$' then
 raise exception 'WHATSAPP_INVALID';
 end if;
 if coalesce(p_data->>'delivery_mode','instant')
 not in ('instant','digest','both') then
 raise exception 'BAD_DELIVERY_MODE';
 end if;

 insert into public.notification_preferences as p (
 user_id,in_app_opt_in,email_opt_in,email_address,email_opted_at,
 browser_push_opt_in,browser_push_opted_at,
 whatsapp_opt_in,whatsapp_phone,whatsapp_opted_at,
 marketing_opt_in,delivery_mode,digest_time,digest_channels,
 quiet_enabled,quiet_start,quiet_end,timezone,
 consent_version,consented_at,updated_at)
 values (
 v_uid,
 coalesce((p_data->>'in_app_opt_in')::boolean,false),
 coalesce((p_data->>'email_opt_in')::boolean,false),
 nullif(v_email,''),
 case when coalesce((p_data->>'email_opt_in')::boolean,false)
 then coalesce(v_old.email_opted_at,now()) end,
 coalesce((p_data->>'browser_push_opt_in')::boolean,false),
 case when coalesce((p_data->>'browser_push_opt_in')::boolean,false)
 then coalesce(v_old.browser_push_opted_at,now()) end,
 coalesce((p_data->>'whatsapp_opt_in')::boolean,false),
 nullif(v_phone,''),
 case when coalesce((p_data->>'whatsapp_opt_in')::boolean,false)
 then coalesce(v_old.whatsapp_opted_at,now()) end,
 coalesce((p_data->>'marketing_opt_in')::boolean,false),
 coalesce(p_data->>'delivery_mode','instant'),
 coalesce(nullif(p_data->>'digest_time','')::time,'08:00'::time),
 coalesce(array(select jsonb_array_elements_text(
 coalesce(p_data->'digest_channels','["in_app","email"]'::jsonb))),
 array['in_app','email']),
 coalesce((p_data->>'quiet_enabled')::boolean,true),
 coalesce(nullif(p_data->>'quiet_start','')::time,'21:00'::time),
 coalesce(nullif(p_data->>'quiet_end','')::time,'08:00'::time),
 coalesce(nullif(p_data->>'timezone',''),'Asia/Kolkata'),
 'module11-v1',now(),now())
 on conflict (user_id) do update set
 in_app_opt_in=excluded.in_app_opt_in,
 email_opt_in=excluded.email_opt_in,
 email_address=excluded.email_address,
 email_opted_at=excluded.email_opted_at,
 browser_push_opt_in=excluded.browser_push_opt_in,
 browser_push_opted_at=excluded.browser_push_opted_at,
 whatsapp_opt_in=excluded.whatsapp_opt_in,
 whatsapp_phone=excluded.whatsapp_phone,
 whatsapp_opted_at=excluded.whatsapp_opted_at,
 marketing_opt_in=excluded.marketing_opt_in,
 delivery_mode=excluded.delivery_mode,
 digest_time=excluded.digest_time,
 digest_channels=excluded.digest_channels,
 quiet_enabled=excluded.quiet_enabled,
 quiet_start=excluded.quiet_start,
 quiet_end=excluded.quiet_end,
 timezone=excluded.timezone,
 consent_version='module11-v1',
 consented_at=now(),updated_at=now();

 -- Event-wise preferences; transactional/security closed not will be
 if jsonb_typeof(coalesce(p_data->'event_preferences','[]'::jsonb))='array' then
 for v_event in
 select value from jsonb_array_elements(p_data->'event_preferences')
 loop
 v_event_key:= v_event->>'event_key';
 if not exists(select 1 from public.notification_events e
 where e.event_key=v_event_key) then
 continue;
 end if;
 v_channels:= coalesce(array(
 select c from jsonb_array_elements_text(
 coalesce(v_event->'channels','["in_app"]'::jsonb)) c
 where c in ('in_app','email','browser_push','whatsapp')),
 array['in_app']);
 insert into public.notification_event_preferences as ep
 (user_id,event_key,enabled,channels,frequency,updated_at)
 values (
 v_uid,v_event_key,
 case when exists(select 1 from public.notification_events e
 where e.event_key=v_event_key
 and e.transactional)
 then true
 else coalesce((v_event->>'enabled')::boolean,true) end,
 v_channels,
 case when exists(select 1 from public.notification_events e
 where e.event_key=v_event_key
 and e.transactional)
 then 'instant'
 else coalesce(nullif(v_event->>'frequency',''),'instant') end,
 now())
 on conflict (user_id,event_key) do update set
 enabled=excluded.enabled,channels=excluded.channels,
 frequency=excluded.frequency,updated_at=now();
 end loop;
 end if;

 begin
 insert into public.consents
 (owner_id,consent_type,granted,text_version,reason)
 values
 (v_uid,'notification_in_app',
 coalesce((p_data->>'in_app_opt_in')::boolean,false),
 'module11-v1','Module 11 channel setting'),
 (v_uid,'notification_email',
 coalesce((p_data->>'email_opt_in')::boolean,false),
 'module11-v1','Module 11 channel setting'),
 (v_uid,'notification_browser_push',
 coalesce((p_data->>'browser_push_opt_in')::boolean,false),
 'module11-v1','Module 11 channel setting'),
 (v_uid,'notification_whatsapp',
 coalesce((p_data->>'whatsapp_opt_in')::boolean,false),
 'module11-v1','Approved template only'),
 (v_uid,'notification_marketing',
 coalesce((p_data->>'marketing_opt_in')::boolean,false),
 'module11-v1','Module 11 marketing setting');
 exception when others then null;
 end;

 perform public.dvn_notification_audit(
 v_uid,'notification_preferences_saved',v_uid::text,
 jsonb_build_object('delivery_mode',p_data->>'delivery_mode',
 'quiet_enabled',p_data->>'quiet_enabled'));
 return public.notification_my_state();
end $$;

create or replace function public.notification_mark_read(
 p_id uuid default null)
returns jsonb language plpgsql security definer
set search_path=public as $$
declare v_uid uuid:=auth.uid(); v_count int;
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 update public.notifications set read_at=now()
 where user_id=v_uid and read_at is null
 and (p_id is null or id=p_id);
 get diagnostics v_count=row_count;
 return jsonb_build_object('ok',true,'marked',v_count,
 'unread_count',(select count(*) from public.notifications
 where user_id=v_uid and read_at is null));
end $$;

create or replace function public.notification_register_push(
 p_subscription jsonb,p_user_agent text default null)
returns jsonb language plpgsql security definer
set search_path=public as $$
declare v_uid uuid:=auth.uid(); v_endpoint text:=p_subscription->>'endpoint';
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 if coalesce(v_endpoint,'')!~ '^https://' then
 raise exception 'PUSH_ENDPOINT_INVALID';
 end if;
 insert into public.notification_push_subscriptions as s
 (user_id,endpoint,keys,user_agent,enabled,last_seen_at,updated_at)
 values (v_uid,v_endpoint,coalesce(p_subscription->'keys','{}'::jsonb),
 left(coalesce(p_user_agent,''),300),true,now(),now())
 on conflict (endpoint) do update set
 user_id=excluded.user_id,keys=excluded.keys,
 user_agent=excluded.user_agent,enabled=true,
 last_seen_at=now(),updated_at=now();
 update public.notification_preferences
 set browser_push_opt_in=true,
 browser_push_opted_at=coalesce(browser_push_opted_at,now()),
 updated_at=now()
 where user_id=v_uid;
 return jsonb_build_object('ok',true,'push_subscriptions',
 (select count(*) from public.notification_push_subscriptions
 where user_id=v_uid and enabled));
end $$;

create or replace function public.notification_unregister_push(
 p_endpoint text)
returns jsonb language plpgsql security definer
set search_path=public as $$
declare v_uid uuid:=auth.uid();
begin
 if v_uid is null then raise exception 'LOGIN_REQUIRED'; end if;
 update public.notification_push_subscriptions
 set enabled=false,updated_at=now()
 where user_id=v_uid and endpoint=p_endpoint;
 return jsonb_build_object('ok',true,'push_subscriptions',
 (select count(*) from public.notification_push_subscriptions
 where user_id=v_uid and enabled));
end $$;

-- 13) Daily digest builder
create or replace function public.notification_build_digests()
returns jsonb language plpgsql security definer
set search_path=public as $$
declare
 r record; v_batch uuid; v_items jsonb; v_count int;
 v_batches int:=0; v_template uuid; v_provider text;
begin
 if auth.uid() is not null and not public.dvn_is_admin() then
 raise exception 'ADMIN_ONLY';
 end if;

 for r in
 select d.user_id,d.channel,d.digest_date,
 max(d.destination) as destination,
 max(d.destination_masked) as destination_masked
 from public.notification_deliveries d
 where d.status='digest_pending'
 and d.scheduled_for<=now()
 and d.digest_batch_id is null
 group by d.user_id,d.channel,d.digest_date
 loop
 select coalesce(jsonb_agg(jsonb_build_object(
 'event_key',d.event_key,'title',d.payload->>'title',
 'body',d.payload->>'body','link',d.payload->>'link')
 order by d.created_at),'[]'::jsonb),count(*)
 into v_items,v_count
 from public.notification_deliveries d
 where d.user_id=r.user_id and d.channel=r.channel
 and d.digest_date=r.digest_date
 and d.status='digest_pending' and d.digest_batch_id is null;

 insert into public.notification_digest_batches as b
 (user_id,channel,digest_date,status,item_count,updated_at)
 values (r.user_id,r.channel,r.digest_date,'queued',v_count,now())
 on conflict (user_id,channel,digest_date) do update set
 status='queued',item_count=b.item_count+excluded.item_count,
 updated_at=now()
 returning id into v_batch;

 update public.notification_deliveries
 set digest_batch_id=v_batch,status='cancelled',
 last_error='DIGEST_BATCHED',updated_at=now()
 where user_id=r.user_id and channel=r.channel
 and digest_date=r.digest_date
 and status='digest_pending' and digest_batch_id is null;

 select p.provider into v_provider
 from public.notification_provider_configs p
 where p.channel=r.channel and p.enabled;
 select t.id into v_template
 from public.notification_templates t
 where t.event_key='daily_digest' and t.channel=r.channel
 and t.provider=v_provider and t.status='approved'
 order by t.version desc limit 1;

 insert into public.notification_deliveries
 (user_id,event_key,channel,provider,template_id,destination,
 destination_masked,status,scheduled_for,digest_date,
 digest_batch_id,payload,dedupe_key)
 values
 (r.user_id,'daily_digest',r.channel,v_provider,v_template,
 r.destination,r.destination_masked,
 case when r.channel='in_app' then 'sent'
 when v_provider is null or v_template is null then 'blocked'
 else 'queued' end,
 now(),r.digest_date,v_batch,
 jsonb_build_object('title','DV Nation daily digest',
 'body',v_count||' new news for you is ready.',
 'link','#notifications','items',v_items),
 'digest:'||r.digest_date::text)
 on conflict (user_id,channel,dedupe_key)
 where dedupe_key is not null and dedupe_key <> ''
 do nothing;

 if r.channel='in_app' then
 insert into public.notifications
 (user_id,kind,title,body,link,event_key,category,metadata,dedupe_key)
 values (r.user_id,'daily_digest','DV Nation daily digest',
 v_count||' new news for you is ready.',
 '#notifications','daily_digest','activity',
 jsonb_build_object('items',v_items),
 'digest:'||r.digest_date::text)
 on conflict (user_id,dedupe_key)
 where dedupe_key is not null and dedupe_key <> ''
 do nothing;
 end if;
 v_batches:=v_batches+1;
 end loop;
 return jsonb_build_object('ok',true,'batches',v_batches);
end $$;

-- 14) Admin
create or replace function public.notification_module11_status()
returns jsonb language sql security definer
set search_path=public as $$
 select jsonb_build_object(
 'events',(select count(*) from public.notification_events where enabled),
 'approved_templates',(select count(*) from public.notification_templates
 where status='approved'),
 'providers_enabled',(select count(*) from public.notification_provider_configs
 where enabled),
 'queued',(select count(*) from public.notification_deliveries
 where status in ('queued','scheduled','digest_pending')),
 'sent',(select count(*) from public.notification_deliveries
 where status='sent'),
 'failed',(select count(*) from public.notification_deliveries
 where status in ('failed','blocked')));
$$;

create or replace function public.notification_admin_overview()
returns jsonb language plpgsql security definer
set search_path=public as $$
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 return jsonb_build_object(
 'status',public.notification_module11_status(),
 'opt_ins',jsonb_build_object(
 'members',(select count(*) from public.notification_preferences),
 'in_app',(select count(*) from public.notification_preferences
 where in_app_opt_in),
 'email',(select count(*) from public.notification_preferences
 where email_opt_in),
 'browser_push',(select count(*) from public.notification_preferences
 where browser_push_opt_in),
 'whatsapp',(select count(*) from public.notification_preferences
 where whatsapp_opt_in),
 'marketing',(select count(*) from public.notification_preferences
 where marketing_opt_in),
 'digest',(select count(*) from public.notification_preferences
 where delivery_mode in ('digest','both'))),
 'providers',coalesce((
 select jsonb_agg(to_jsonb(p) order by p.channel)
 from public.notification_provider_configs p),'[]'::jsonb),
 'templates',coalesce((
 select jsonb_agg(to_jsonb(t) order by t.channel,t.event_key,t.language)
 from public.notification_templates t),'[]'::jsonb),
 'events',coalesce((
 select jsonb_agg(to_jsonb(e) order by e.sort_order)
 from public.notification_events e),'[]'::jsonb),
 'deliveries',coalesce((
 select jsonb_agg(to_jsonb(d) - 'destination'
 order by d.created_at desc)
 from (
 select * from public.notification_deliveries
 order by created_at desc limit 100) d),'[]'::jsonb));
end $$;

create or replace function public.notification_admin_save_provider(
 p_data jsonb)
returns jsonb language plpgsql security definer
set search_path=public as $$
declare v_channel text:=p_data->>'channel';
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 if v_channel not in ('in_app','email','browser_push','whatsapp') then
 raise exception 'BAD_CHANNEL';
 end if;
 if coalesce(p_data->>'endpoint_url','')<>''
 and (p_data->>'endpoint_url')!~ '^https://' then
 raise exception 'ENDPOINT_MUST_BE_HTTPS';
 end if;
 -- Secret like in name config came then reject
 if coalesce(p_data->'config','{}'::jsonb)::text
 ~* '(api[_-]?key|secret|access[_-]?token|password)' then
 raise exception 'SECRET_NOT_ALLOWED_IN_CONFIG';
 end if;
 update public.notification_provider_configs set
 provider=coalesce(nullif(p_data->>'provider',''),'none'),
 enabled=coalesce((p_data->>'enabled')::boolean,false),
 mode=case when p_data->>'mode'='live' then 'live' else 'test' end,
 sender=nullif(p_data->>'sender',''),
 endpoint_url=nullif(p_data->>'endpoint_url',''),
 config=coalesce(p_data->'config','{}'::jsonb),
 updated_by=auth.uid(),updated_at=now()
 where channel=v_channel;
 perform public.dvn_notification_audit(
 auth.uid(),'notification_provider_saved',v_channel,
 jsonb_build_object('provider',p_data->>'provider',
 'enabled',p_data->>'enabled','mode',p_data->>'mode'));
 return public.notification_admin_overview();
end $$;

create or replace function public.notification_admin_save_template(
 p_data jsonb)
returns jsonb language plpgsql security definer
set search_path=public as $$
declare v_id uuid:=nullif(p_data->>'id','')::uuid;
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 if not exists(select 1 from public.notification_events
 where event_key=p_data->>'event_key') then
 raise exception 'BAD_EVENT';
 end if;
 if coalesce(p_data->>'template_name','')='' then
 raise exception 'TEMPLATE_NAME_REQUIRED';
 end if;
 insert into public.notification_templates as t (
 id,event_key,channel,provider,template_name,language,category,
 status,subject,body,variables,version,approved_at,updated_at)
 values (
 coalesce(v_id,gen_random_uuid()),p_data->>'event_key',
 p_data->>'channel',coalesce(nullif(p_data->>'provider',''),'internal'),
 p_data->>'template_name',coalesce(nullif(p_data->>'language',''),'only'),
 coalesce(nullif(p_data->>'category',''),'utility'),
 coalesce(nullif(p_data->>'status',''),'draft'),
 nullif(p_data->>'subject',''),coalesce(p_data->>'body',''),
 coalesce(p_data->'variables','[]'::jsonb),
 greatest(1,coalesce((p_data->>'version')::int,1)),
 case when p_data->>'status'='approved' then now() end,now())
 on conflict (id) do update set
 event_key=excluded.event_key,channel=excluded.channel,
 provider=excluded.provider,template_name=excluded.template_name,
 language=excluded.language,category=excluded.category,
 status=excluded.status,subject=excluded.subject,body=excluded.body,
 variables=excluded.variables,version=excluded.version,
 approved_at=case when excluded.status='approved'
 then coalesce(t.approved_at,now()) end,
 updated_at=now();
 perform public.dvn_notification_audit(
 auth.uid(),'notification_template_saved',p_data->>'template_name',
 jsonb_build_object('event_key',p_data->>'event_key',
 'channel',p_data->>'channel','status',p_data->>'status'));
 return public.notification_admin_overview();
end $$;

create or replace function public.notification_admin_save_event(
 p_data jsonb)
returns jsonb language plpgsql security definer
set search_path=public as $$
declare v_event public.notification_events%rowtype;
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 select * into v_event from public.notification_events
 where event_key=p_data->>'event_key';
 if not found then raise exception 'BAD_EVENT'; end if;
 update public.notification_events set
 enabled=case when v_event.transactional then true
 else coalesce((p_data->>'enabled')::boolean,true) end,
 default_channels=coalesce(array(
 select c from jsonb_array_elements_text(
 coalesce(p_data->'default_channels','["in_app"]'::jsonb)) c
 where c in ('in_app','email','browser_push','whatsapp')),
 array['in_app']),
 allowed_channels=coalesce(array(
 select c from jsonb_array_elements_text(
 coalesce(p_data->'allowed_channels','["in_app"]'::jsonb)) c
 where c in ('in_app','email','browser_push','whatsapp')),
 array['in_app']),
 updated_at=now()
 where event_key=v_event.event_key;
 return public.notification_admin_overview();
end $$;

create or replace function public.notification_admin_retry(
 p_id uuid)
returns jsonb language plpgsql security definer
set search_path=public as $$
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 update public.notification_deliveries
 set status='queued',scheduled_for=now(),last_error=null,
 attempts=0,updated_at=now()
 where id=p_id and status in ('failed','blocked');
 if not found then raise exception 'DELIVERY_NOT_RETRYABLE'; end if;
 return public.notification_admin_overview();
end $$;

create or replace function public.notification_admin_test(
 p_event text,p_channel text,p_title text,p_body text)
returns jsonb language plpgsql security definer
set search_path=public as $$
declare v_result jsonb;
begin
 if not public.dvn_is_admin() then raise exception 'ADMIN_ONLY'; end if;
 -- Test for event preference on to channel majboor not do;
 -- before in your own setting channel opt-in firm do.
 v_result:=public.dvn_notify_event(
 auth.uid(),p_event,p_title,p_body,'#notifications',
 jsonb_build_object('test',true,'requested_channel',p_channel),
 'admin-test:'||gen_random_uuid()::text,p_channel);
 return jsonb_build_object('result',v_result,
 'overview',public.notification_admin_overview());
end $$;

-- 15) Worker claim/complete: only service_role
create or replace function public.notification_claim_deliveries(
 p_limit int default 50)
returns jsonb language plpgsql security definer
set search_path=public as $$
declare v_rows jsonb;
begin
 perform public.notification_build_digests();
 with due as (
 select d.id from public.notification_deliveries d
 where d.status in ('queued','scheduled')
 and d.scheduled_for<=now()
 and d.channel<>'in_app'
 order by d.scheduled_for,d.created_at
 limit greatest(1,least(coalesce(p_limit,50),200))
 for update skip locked
), claimed as (
 update public.notification_deliveries d
 set status='sending',attempts=d.attempts+1,updated_at=now()
 from due where d.id=due.id
 returning d.*
)
 select coalesce(jsonb_agg(jsonb_build_object(
 'id',c.id,'user_id',c.user_id,'event_key',c.event_key,
 'channel',c.channel,'provider',c.provider,
 'destination',c.destination,'payload',c.payload,
 'attempts',c.attempts,
 'provider_config',(
 select to_jsonb(p) from public.notification_provider_configs p
 where p.channel=c.channel),
 'template',(
 select to_jsonb(t) from public.notification_templates t
 where t.id=c.template_id),
 'push_subscriptions',case when c.channel='browser_push' then
 coalesce((select jsonb_agg(jsonb_build_object(
 'endpoint',s.endpoint,'keys',s.keys))
 from public.notification_push_subscriptions s
 where s.user_id=c.user_id and s.enabled),'[]'::jsonb)
 else '[]'::jsonb end)
 order by c.scheduled_for),'[]'::jsonb)
 into v_rows from claimed c;
 return v_rows;
end $$;

create or replace function public.notification_complete_delivery(
 p_id uuid,p_status text,p_provider_message_id text default null,
 p_error text default null)
returns jsonb language plpgsql security definer
set search_path=public as $$
declare v_attempts int;
begin
 select attempts into v_attempts
 from public.notification_deliveries where id=p_id;
 if not found then raise exception 'DELIVERY_NOT_FOUND'; end if;
 update public.notification_deliveries set
 status=case
 when p_status='sent' then 'sent'
 when v_attempts>=5 then 'failed'
 else 'scheduled' end,
 scheduled_for=case
 when p_status='sent' or v_attempts>=5 then scheduled_for
 else now() + (interval '5 minutes' * power(2,v_attempts)) end,
 provider_message_id=nullif(p_provider_message_id,''),
 last_error=nullif(left(coalesce(p_error,''),500),''),
 sent_at=case when p_status='sent' then now() else sent_at end,
 updated_at=now()
 where id=p_id;
 return jsonb_build_object('ok',true,'id',p_id);
end $$;

-- 16) Grants
revoke execute on function public.dvn_notification_audit(uuid,text,text,jsonb),
 public.dvn_notification_mask(text,text),
 public.dvn_notification_next_time(text,time,timestamptz),
 public.dvn_notification_schedule(
 public.notification_preferences,public.notification_events,text,text)
from public,anon,authenticated;

revoke execute on function public.notification_catalog(),
 public.notification_my_state(),
 public.notification_save_preferences(jsonb),
 public.notification_mark_read(uuid),
 public.notification_register_push(jsonb,text),
 public.notification_unregister_push(text),
 public.notification_build_digests(),
 public.notification_module11_status(),
 public.notification_admin_overview(),
 public.notification_admin_save_provider(jsonb),
 public.notification_admin_save_template(jsonb),
 public.notification_admin_save_event(jsonb),
 public.notification_admin_retry(uuid),
 public.notification_admin_test(text,text,text,text),
 public.notification_claim_deliveries(int),
 public.notification_complete_delivery(uuid,text,text,text)
from public,anon,authenticated;

grant execute on function public.notification_catalog(),
 public.notification_module11_status()
to anon,authenticated;

grant execute on function public.notification_my_state(),
 public.notification_save_preferences(jsonb),
 public.notification_mark_read(uuid),
 public.notification_register_push(jsonb,text),
 public.notification_unregister_push(text),
 public.notification_build_digests(),
 public.notification_admin_overview(),
 public.notification_admin_save_provider(jsonb),
 public.notification_admin_save_template(jsonb),
 public.notification_admin_save_event(jsonb),
 public.notification_admin_retry(uuid),
 public.notification_admin_test(text,text,text,text)
to authenticated;

grant execute on function public.notification_claim_deliveries(int),
 public.notification_complete_delivery(uuid,text,text,text),
 public.notification_build_digests()
to service_role;

select 'Module 11 Notifications is ready' as result;
