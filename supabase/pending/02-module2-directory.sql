-- DV Nation Community · Module 2 (Business Directory & Search)
-- Existing project: DV NATION COMMUNITY. New project/table not --
-- business_profiles + community_directory + saved_items reuse.
--
-- 28 Dec 2026 in live check received: business_profiles from before
-- in different schema thi (user_id is, owner_id/full_name not),
-- therefore Module 1 in SQL middle ruk went and public view
-- business_directory_public made only not. This SQL additive is:
-- on old table only missing columns judte are, data safe.
-- Module 1 of missing columns are in also this very -- one only baar
-- run, Module 1 + Module 2 both ready are jayenge.

-- 1) business_profiles: missing columns (Module 1 + Module 2)
alter table public.business_profiles
 add column if not exists full_name text,
 add column if not exists owner_id uuid
 references auth.users(id) on delete cascade,
 add column if not exists preferred_language text not null default 'only',
 add column if not exists looking_for_tags text[] not null default '{}',
 add column if not exists min_order_size bigint,
 add column if not exists max_order_size bigint,
 add column if not exists portfolio jsonb not null default '[]'::jsonb,
 add column if not exists past_work jsonb not null default '[]'::jsonb,
 add column if not exists verification_level text not null default 'none',
 add column if not exists phone_verified boolean not null default false,
 add column if not exists trust_score int,
 add column if not exists is_public boolean not null default false,
 add column if not exists status text not null default 'pending',
 add column if not exists plan text not null default 'free',
 add column if not exists avg_rating numeric(2,1),
 add column if not exists review_count int not null default 0,
 add column if not exists response_rate int,
 add column if not exists open_to_subcontract boolean not null default false,
 add column if not exists has_machinery_rent boolean not null default false,
 add column if not exists latitude double precision,
 add column if not exists longitude double precision,
 add column if not exists slug text;

-- owner_id old from user_id fill do (type which also are)
do $$
begin
 if exists (select 1 from information_schema.columns
 where table_schema='public'
 and table_name='business_profiles'
 and column_name='user_id') then
 execute 'update public.business_profiles
 set owner_id = user_id::text::uuid
 where owner_id is null and user_id is not null';
 end if;
exception when others then
 raise notice 'owner_id backfill skip: %', sqlerrm;
end $$;

-- verification_level / plan / status did values close
do $$
begin
 alter table public.business_profiles
 add constraint business_profiles_verification_chk
 check (verification_level in ('none','phone','documents','site'));
exception when duplicate_object then null;
end $$;
do $$
begin
 alter table public.business_profiles
 add constraint business_profiles_plan_chk
 check (plan in ('free','pro','business','enterprise'));
exception when duplicate_object then null;
end $$;
do $$
begin
 alter table public.business_profiles
 add constraint business_profiles_status_chk
 check (status in ('pending','approved','suspended','rejected'));
exception when duplicate_object then null;
end $$;

-- 2) Search/filter indexes
create unique index if not exists business_profiles_slug_uidx
 on public.business_profiles(slug) where slug is not null;
create index if not exists business_profiles_dir_idx
 on public.business_profiles(is_public, status, completeness);
create index if not exists business_profiles_city_idx
 on public.business_profiles(city);
create index if not exists business_profiles_cat_idx
 on public.business_profiles(main_category);
create index if not exists business_profiles_plan_idx
 on public.business_profiles(plan);
create index if not exists business_profiles_tags_idx
 on public.business_profiles using gin(provide_tags);
create index if not exists business_profiles_subs_idx
 on public.business_profiles using gin(sub_categories);

-- 3) consents: Module 1 code owner_id it does is
alter table public.consents
 add column if not exists owner_id uuid,
 add column if not exists text_version text not null default 'module1-v1',
 add column if not exists subject_member_id uuid,
 add column if not exists reason text;
do $$
begin
 if exists (select 1 from information_schema.columns
 where table_schema='public' and table_name='consents'
 and column_name='user_id') then
 execute 'update public.consents set owner_id = user_id::text::uuid
 where owner_id is null and user_id is not null';
 end if;
exception when others then
 raise notice 'consents backfill skip: %', sqlerrm;
end $$;

-- 4) RLS: member only your own profile; public to table ever not
alter table public.business_profiles enable row level security;
alter table public.consents enable row level security;
alter table public.saved_items enable row level security;

-- IMPORTANT: now anon business_profiles directly padh can is
-- (GST/Udyam also). Public to only below one safe view will be received.
revoke select on public.business_profiles from anon;
grant select, insert, update, delete
 on public.business_profiles to authenticated;
grant select, insert on public.consents to authenticated;
grant select, insert, delete on public.saved_items to authenticated;

drop policy if exists "own profile read" on public.business_profiles;
create policy "own profile read" on public.business_profiles
 for select to authenticated
 using (coalesce(owner_id::text, user_id::text) = auth.uid()::text);
drop policy if exists "own profile insert" on public.business_profiles;
create policy "own profile insert" on public.business_profiles
 for insert to authenticated
 with check (coalesce(owner_id::text, user_id::text) = auth.uid()::text);
drop policy if exists "own profile update" on public.business_profiles;
create policy "own profile update" on public.business_profiles
 for update to authenticated
 using (coalesce(owner_id::text, user_id::text) = auth.uid()::text)
 with check (coalesce(owner_id::text, user_id::text) = auth.uid()::text);
drop policy if exists "own profile delete" on public.business_profiles;
create policy "own profile delete" on public.business_profiles
 for delete to authenticated
 using (coalesce(owner_id::text, user_id::text) = auth.uid()::text);

drop policy if exists "own consents read" on public.consents;
create policy "own consents read" on public.consents
 for select to authenticated
 using (coalesce(owner_id::text, user_id::text) = auth.uid()::text);
drop policy if exists "own consents insert" on public.consents;
create policy "own consents insert" on public.consents
 for insert to authenticated
 with check (coalesce(owner_id::text, user_id::text) = auth.uid()::text);

-- 5) Saved businesses: existing saved_items table reuse
drop policy if exists "own saved read" on public.saved_items;
create policy "own saved read" on public.saved_items
 for select to authenticated
 using (user_id::text = auth.uid()::text);
drop policy if exists "own saved insert" on public.saved_items;
create policy "own saved insert" on public.saved_items
 for insert to authenticated
 with check (user_id::text = auth.uid()::text);
drop policy if exists "own saved delete" on public.saved_items;
create policy "own saved delete" on public.saved_items
 for delete to authenticated
 using (user_id::text = auth.uid()::text);
do $$
begin
 create unique index saved_items_unique_idx
 on public.saved_items(user_id, item_type, item_id);
exception when others then
 raise notice'saved_items unique index skip (duplicates?): %', sqlerrm;
end $$;

-- 6) Directory views -- visitor gating SERVER-side is, only
-- CSS blur not:
-- * business_directory_preview (anon): at most 10 rows,
-- only name/category/city/type/badge/plan. Tags, capability,
-- rating, response, coordinates -- some not.
-- * business_directory_public (only authenticated member):
-- complete capability detail. Phone/email/GST/Udyam is only not.
-- Coordinates 2 decimal until rounded (approximately 1 km) -- exact
-- location ever outside not goes.
create or replace view public.business_directory_public as
 select id, full_name, photo_url, cover_url, city, state,
 business_name, business_type, main_category, sub_categories,
 years_in_business, team_size, service_area, description,
 provide_tags, looking_for_tags, portfolio, past_work,
 completeness, verification_level, trust_score,
 plan, avg_rating, review_count, response_rate,
 open_to_subcontract, has_machinery_rent,
 round(latitude::numeric, 2)::double precision as latitude,
 round(longitude::numeric, 2)::double precision as longitude,
 slug, created_at
 from public.business_profiles
 where is_public = true and completeness >= 60
 and status = 'approved';
revoke select on public.business_directory_public from anon;
grant select on public.business_directory_public to authenticated;

create or replace view public.business_directory_preview as
 select id, full_name, business_name, city, state, business_type,
 main_category, verification_level, plan, created_at
 from public.business_profiles
 where is_public = true and completeness >= 60
 and status = 'approved'
 order by trust_score desc nulls last, completeness desc,
 created_at desc
 limit 10;
grant select on public.business_directory_preview to anon, authenticated;

-- community_directory (old approved members) also ab only
-- to members -- visitor to preview only will be received.
revoke select on public.community_directory from anon;
grant select on public.community_directory to authenticated;

-- 7) Cities seed (existing cities table; duplicate not will become)
insert into public.cities (name, state)
select v.name, v.state from (values
 ('Bhopal','Madhya Pradesh'),('Indore','Madhya Pradesh'),
 ('Jabalpur','Madhya Pradesh'),('Gwalior','Madhya Pradesh'),
 ('Delhi','Delhi'),('Mumbai','Maharashtra'),('Pune','Maharashtra'),
 ('Nagpur','Maharashtra'),('Jaipur','Rajasthan'),
 ('Lucknow','Uttar Pradesh'),('Kanpur','Uttar Pradesh'),
 ('Ahmedabad','Gujarat'),('Surat','Gujarat'),
 ('Hyderabad','Telangana'),('Bengaluru','Karnataka'),
 ('Chennai','Tamil Nadu'),('Kolkata','West Bengal'),
 ('Patna','Bihar'),('Raipur','Chhattisgarh'),
 ('Ranchi','Jharkhand'),('Bhubaneswar','Odisha'),
 ('Guwahati','Assam'),('Chandigarh','Chandigarh'),
 ('Ludhiana','Punjab'),('Dehradun','Uttarakhand')
) as v(name, state)
where not exists (select 1 from public.cities c
 where c.name = v.name and c.state = v.state);
grant select on public.cities to anon, authenticated;

notify pgrst, 'reload schema';
select 'Module 2 ready -- directory view, saved businesses, RLS' as result;
