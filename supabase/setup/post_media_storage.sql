-- VYRA public post media storage.
-- Files are publicly readable because posts in this bucket are public.
-- Each authenticated user may upload only into their own UUID folder.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'post-media',
  'post-media',
  true,
  104857600,
  array[
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/gif',
    'video/mp4',
    'video/quicktime',
    'video/webm',
    'video/x-m4v'
  ]
)
on conflict (id) do update
set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

do $$
begin
  if not exists (
    select 1
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and policyname = 'VYRA users upload media to own folder'
  ) then
    create policy "VYRA users upload media to own folder"
    on storage.objects
    for insert
    to authenticated
    with check (
      bucket_id = 'post-media'
      and (storage.foldername(name))[1] = (select auth.uid())::text
    );
  end if;
end
$$;
