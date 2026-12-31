-- DV Nation Community · Module 1 (Master Prompt 0 + Profiles)
-- Existing project: DV NATION COMMUNITY. New project not.
-- Only missing tables; which is (community_members, profiles,
-- business_categories, enquiries, referrals, saved_items,
-- audit_log...) like that only reuse will be.

create table if not exists public.cities (
 id bigint generated always as identity primary key,
 name text not null, state text not null,
 unique (name, state)
);

create table if not exists public.business_profiles (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references auth.users(id) on delete cascade,
 full_name text not null,
 photo_url text, cover_url text,
 city text, state text,
 preferred_language text not null default 'only'
 check (preferred_language in ('en','only')),
 business_name text, business_type text,
 main_category text, sub_categories text[] not null default '{}',
 years_in_business int, team_size text, service_area text,
 description text check (char_length(coalesce(description,'')) <= 500),
 provide_tags text[] not null default '{}',
 looking_for_tags text[] not null default '{}',
 min_order_size bigint, max_order_size bigint,
 gst_number text, udyam_number text, -- private, ever public not
 portfolio jsonb not null default '[]'::jsonb, -- [{url,caption}] max 20
 past_work jsonb not null default '[]'::jsonb, -- [{name,location,year,value_range}]
 completeness int not null default 0 check (completeness between 0 and 100),
 verification_level text not null default 'none'
 check (verification_level in ('none','phone','documents','site')),
 phone_verified boolean not null default false,
 trust_score int, -- in Module 5 calculate will be
 is_public boolean not null default false, -- directory opt-in
 status text not null default 'pending'
 check (status in ('pending','approved','suspended','rejected')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists business_profiles_owner_idx
 on public.business_profiles(owner_id);
create index if not exists business_profiles_public_idx
 on public.business_profiles(is_public, completeness, city, main_category);

create table if not exists public.consents (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references auth.users(id) on delete cascade,
 consent_type text not null, -- terms / directory / whatsapp / contact_share
 granted boolean not null,
 text_version text not null default 'module1-v1',
 subject_member_id uuid, -- in contact share: kiska number
 reason text,
 created_at timestamptz not null default now()
);

alter table public.cities enable row level security;
alter table public.business_profiles enable row level security;
alter table public.consents enable row level security;

drop policy if exists "cities public read" on public.cities;
create policy "cities public read" on public.cities
 for select to anon, authenticated using (true);

drop policy if exists "own profile read" on public.business_profiles;
create policy "own profile read" on public.business_profiles
 for select to authenticated using (owner_id = auth.uid());
drop policy if exists "own profile insert" on public.business_profiles;
create policy "own profile insert" on public.business_profiles
 for insert to authenticated with check (owner_id = auth.uid());
drop policy if exists "own profile update" on public.business_profiles;
create policy "own profile update" on public.business_profiles
 for update to authenticated
 using (owner_id = auth.uid()) with check (owner_id = auth.uid());
drop policy if exists "own profile delete" on public.business_profiles;
create policy "own profile delete" on public.business_profiles
 for delete to authenticated using (owner_id = auth.uid());

drop policy if exists "own consents read" on public.consents;
create policy "own consents read" on public.consents
 for select to authenticated using (owner_id = auth.uid());
drop policy if exists "own consents insert" on public.consents;
create policy "own consents insert" on public.consents
 for insert to authenticated with check (owner_id = auth.uid());

-- Public directory view: only safe fields, only opt-in + 60%+ + approved.
-- Phone/email/GST/Udyam is in is view only not.
create or replace view public.business_directory_public as
 select id, full_name, photo_url, cover_url, city, state,
 business_name, business_type, main_category, sub_categories,
 years_in_business, team_size, service_area, description,
 provide_tags, looking_for_tags, portfolio, past_work,
 completeness, verification_level, trust_score, created_at
 from public.business_profiles
 where is_public = true and completeness >= 60 and status = 'approved';

grant select on public.cities to anon, authenticated;
grant select, insert, update, delete on public.business_profiles to authenticated;
grant select, insert on public.consents to authenticated;
grant select on public.business_directory_public to anon, authenticated;

insert into public.cities (name, state) values
 ('Bhopal','Madhya Pradesh'),('Indore','Madhya Pradesh'),
 ('Delhi','Delhi'),('Mumbai','Maharashtra'),('Pune','Maharashtra'),
 ('Jaipur','Rajasthan'),('Lucknow','Uttar Pradesh'),
 ('Ahmedabad','Gujarat'),('Hyderabad','Telangana'),
 ('Bengaluru','Karnataka'),('Chennai','Tamil Nadu'),
 ('Kolkata','West Bengal')
on conflict (name, state) do nothing;

select 'Module 1 tables ready — business_profiles, consents, cities' as result;
