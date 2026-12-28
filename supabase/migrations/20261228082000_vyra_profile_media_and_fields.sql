-- VYRA profile metadata and profile-media storage.
-- Safe to run more than once.

alter table public.profiles
  add column if not exists cover_url text,
  add column if not exists website text,
  add column if not exists location text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('profile-media', 'profile-media', true, 10485760,
  array['image/jpeg','image/png','image/webp'])
on conflict (id) do update
set public = true,
    file_size_limit = 10485760,
    allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "VYRA profile images are publicly readable" on storage.objects;
create policy "VYRA profile images are publicly readable"
on storage.objects for select to anon, authenticated
using (bucket_id = 'profile-media');

drop policy if exists "VYRA users upload own profile images" on storage.objects;
create policy "VYRA users upload own profile images"
on storage.objects for insert to authenticated
with check (bucket_id = 'profile-media' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "VYRA users update own profile images" on storage.objects;
create policy "VYRA users update own profile images"
on storage.objects for update to authenticated
using (bucket_id = 'profile-media' and (storage.foldername(name))[1] = (select auth.uid())::text)
with check (bucket_id = 'profile-media' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "VYRA users delete own profile images" on storage.objects;
create policy "VYRA users delete own profile images"
on storage.objects for delete to authenticated
using (bucket_id = 'profile-media' and (storage.foldername(name))[1] = (select auth.uid())::text);
