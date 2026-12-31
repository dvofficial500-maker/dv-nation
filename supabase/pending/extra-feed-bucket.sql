-- DV Nation Community - feed-media bucket (posts + stories photo/video)
-- Run once in Supabase SQL Editor. Safe to run again.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('feed-media', 'feed-media', true, 52428800, array['image/*', 'video/*'])
on conflict (id) do update
  set public = true,
      file_size_limit = 52428800,
      allowed_mime_types = array['image/*', 'video/*'];

drop policy if exists "feed media public read" on storage.objects;
create policy "feed media public read" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'feed-media');

drop policy if exists "feed media member upload" on storage.objects;
create policy "feed media member upload" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'feed-media'
    and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "feed media owner update" on storage.objects;
create policy "feed media owner update" on storage.objects
  for update to authenticated
  using (bucket_id = 'feed-media'
    and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'feed-media'
    and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "feed media owner delete" on storage.objects;
create policy "feed media owner delete" on storage.objects
  for delete to authenticated
  using (bucket_id = 'feed-media'
    and (storage.foldername(name))[1] = auth.uid()::text);
