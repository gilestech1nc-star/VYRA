drop policy if exists "Live classes are visible to signed in users" on public.live_classes;
create policy "Live classes are visible to signed in users" on public.live_classes
for select to authenticated
using (
  host_id=(select auth.uid())
  or (room_type <> 'private' and status in ('live','scheduled'))
);

create or replace function public.find_live_room_by_code(p_join_code text)
returns setof public.live_classes
language sql stable security definer set search_path=public
as $$
  select * from public.live_classes
  where join_code=upper(trim(p_join_code)) and status='live'
  limit 1;
$$;
revoke all on function public.find_live_room_by_code(text) from public;
grant execute on function public.find_live_room_by_code(text) to authenticated;