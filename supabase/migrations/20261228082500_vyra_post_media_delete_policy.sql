-- Allow a signed-in user to remove only post media stored in their own folder.
-- The posts table already has a matching owner-only DELETE policy.

drop policy if exists "VYRA users delete own post media" on storage.objects;
create policy "VYRA users delete own post media"
on storage.objects for delete to authenticated
using (
  bucket_id = 'post-media'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);
