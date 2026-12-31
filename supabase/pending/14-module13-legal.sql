-- DV Nation Community · Module 13
-- Legal pages: identity, legal requests, consent centre (Run once)
-- Project: DV NATION COMMUNITY (mwhkizwooqhrnrnqtjfn). New project not.
--
-- REUSE (from before are, again not bante):
-- consents (consent log: owner_id, consent_type, granted,
-- text_version, subject_member_id, reason), community_complaints
-- (support / complaint), support_tickets, business_profiles,
-- notifications, audit_log, user_roles (get_my_access that very reads is).
-- Only these are created:
-- dvn_legal_settings (public legal identity: entity, address, GSTIN,
-- Grievance Officer -- Admin -> Legal from then bharta is),
-- legal_requests (grievance / download / delete / sudhaar tracking).
--
-- Additive SQL is, some delete not does. on Again chalane is safe.
-- NOTE: Run Module 12 SQL after then admin role helpers firm
-- will stay. Run Before then below one fallback helper ban will go,
-- and Module 12 SQL in it after correct role from check badal will give.

-- 0) Admin helper fallback (only then, when from before not are)
do $$
begin
 if not exists (select 1 from pg_proc p
 join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'public' and p.proname = 'dvn_is_admin') then
 execute $fn$
 create function public.dvn_is_admin()
 returns boolean language sql security definer
 set search_path = public as $body$
 select exists (select 1 from public.user_roles
 where user_id = auth.uid()
 and role in ('super_admin','admin'))
 $body$;
 $fn$;
 end if;
exception when others then
 raise notice 'dvn_is_admin fallback skip: %', sqlerrm;
end $$;

-- 1) Public legal identity (one only row, id = 1)
create table if not exists public.dvn_legal_settings (
 id int primary key check (id = 1),
 entity_name text,
 entity_type text,
 address text,
 support_email text,
 support_phone text,
 gstin text check (gstin is null or gstin ~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$'),
 support_hours text,
 grievance_officer text,
 grievance_email text,
 updated_at timestamptz not null default now(),
 updated_by uuid
);
insert into public.dvn_legal_settings (id) values (1)
on conflict (id) do nothing;
alter table public.dvn_legal_settings enable row level security;
drop policy if exists "legal settings public read" on public.dvn_legal_settings;
create policy "legal settings public read" on public.dvn_legal_settings
 for select to anon, authenticated using (true);
drop policy if exists "legal settings admin write" on public.dvn_legal_settings;
create policy "legal settings admin write" on public.dvn_legal_settings
 for all to authenticated
 using (public.dvn_is_admin())
 with check (public.dvn_is_admin());

-- 2) Legal requests: grievance / download / delete / sudhaar
create table if not exists public.legal_requests (
 id uuid primary key default gen_random_uuid(),
 user_id uuid references auth.users(id) on delete set null,
 request_type text not null check (request_type in
 ('grievance','data_download','account_delete','correction',
 'consent_withdraw','other')),
 name text check (name is null or char_length(name) <= 120),
 contact text check (contact is null or char_length(contact) <= 160),
 topic text check (topic is null or char_length(topic) <= 120),
 reference_id text check (reference_id is null or char_length(reference_id) <= 120),
 detail text not null check (char_length(detail) between 5 and 4000),
 status text not null default 'open' check (status in
 ('open','acknowledged','in_progress','resolved','rejected')),
 admin_note text,
 created_at timestamptz not null default now(),
 acknowledged_at timestamptz,
 resolved_at timestamptz
);
create index if not exists legal_requests_status_idx
 on public.legal_requests (status, created_at desc);
create index if not exists legal_requests_user_idx
 on public.legal_requests (user_id, created_at desc);
alter table public.legal_requests enable row level security;
-- Any also complaint/request bhej can is (login are or not are),
-- on padh only your own request can is; admin all sees is.
drop policy if exists "legal requests insert" on public.legal_requests;
create policy "legal requests insert" on public.legal_requests
 for insert to anon, authenticated
 with check (user_id is null or user_id = auth.uid());
drop policy if exists "legal requests own read" on public.legal_requests;
create policy "legal requests own read" on public.legal_requests
 for select to authenticated
 using (user_id = auth.uid() or public.dvn_is_admin());
drop policy if exists "legal requests admin update" on public.legal_requests;
create policy "legal requests admin update" on public.legal_requests
 for update to authenticated
 using (public.dvn_is_admin())
 with check (public.dvn_is_admin());

-- 3) Consents: View your own consent yourself, yourself back take (append-only people)
-- Table from before is (Module 1/4/11). Only index + clear policies judti are.
create index if not exists consents_owner_type_idx
 on public.consents (owner_id, consent_type, created_at desc);
alter table public.consents enable row level security;
drop policy if exists "consents own read m13" on public.consents;
create policy "consents own read m13" on public.consents
 for select to authenticated
 using (owner_id = auth.uid() or public.dvn_is_admin());
drop policy if exists "consents own insert m13" on public.consents;
create policy "consents own insert m13" on public.consents
 for insert to authenticated
 with check (owner_id = auth.uid());

-- 4) Consent back to take / to give: always new entry, old ever edit not
create or replace function public.dvn_set_consent(
 p_type text, p_granted boolean, p_reason text default null)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid();
begin
 if v_uid is null then
 return jsonb_build_object('ok', false, 'error', 'login_required');
 end if;
 if p_type not in ('terms','directory','whatsapp','marketing',
 'partner_callback','cookies_analytics',
 'cookies_marketing','contact_share') then
 return jsonb_build_object('ok', false, 'error', 'bad_consent_type');
 end if;
 insert into public.consents
 (owner_id, consent_type, granted, text_version, reason)
 values (v_uid, p_type, p_granted, 'module13-v1', p_reason);
 -- Directory consent back = profile immediately from directory outside.
 if p_type = 'directory' then
 update public.business_profiles
 set is_public = p_granted, updated_at = now()
 where owner_id = v_uid;
 end if;
 return jsonb_build_object('ok', true, 'consent_type', p_type,
 'granted', p_granted);
end $$;
revoke execute on function public.dvn_set_consent(text, boolean, text)
 from public, anon;
grant execute on function public.dvn_set_consent(text, boolean, text)
 to authenticated;

-- 5) Account delete request: before request, then admin identity firm
-- by doing delete/will anonymise. Invoice/tax record law of accounts
-- from saved will stay -- this function yourself some delete not does.
create or replace function public.dvn_request_account_delete(p_reason text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_uid uuid:= auth.uid(); v_id uuid;
begin
 if v_uid is null then
 return jsonb_build_object('ok', false, 'error', 'login_required');
 end if;
 insert into public.legal_requests
 (user_id, request_type, detail)
 values (v_uid, 'account_delete',
 coalesce(nullif(trim(p_reason), ''),
 'Account and data delete did request (My Data from page).'))
 returning id into v_id;
 -- from Directory immediately hatao, so that request process hone until
 -- profile public not appears.
 update public.business_profiles
 set is_public = false, updated_at = now()
 where owner_id = v_uid;
 insert into public.consents
 (owner_id, consent_type, granted, text_version, reason)
 values (v_uid, 'directory', false, 'module13-v1', 'account_delete_request');
 return jsonb_build_object('ok', true, 'request_id', v_id);
end $$;
revoke execute on function public.dvn_request_account_delete(text)
 from public, anon;
grant execute on function public.dvn_request_account_delete(text)
 to authenticated;

select 'Module 13 Legal is ready' as result;
