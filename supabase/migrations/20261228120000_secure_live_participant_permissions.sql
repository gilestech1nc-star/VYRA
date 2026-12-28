drop policy if exists "Users join as themselves" on public.live_participants;
create policy "Users join as themselves" on public.live_participants
for insert to authenticated
with check (
  user_id=(select auth.uid())
  and exists (
    select 1 from public.live_classes c
    where c.id=live_class_id and c.status='live'
      and (c.host_id=(select auth.uid()) or role in ('student','viewer'))
  )
);

create or replace function public.guard_live_participant_permissions()
returns trigger language plpgsql security definer set search_path=public
as $$
declare room_host uuid;
begin
  if new.can_speak is distinct from old.can_speak
     or new.role is distinct from old.role then
    select host_id into room_host from public.live_classes where id=new.live_class_id;
    if room_host is distinct from auth.uid() then
      raise exception 'Only the room host can change speaking permissions.';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists guard_live_participant_permissions on public.live_participants;
create trigger guard_live_participant_permissions
before update on public.live_participants
for each row execute function public.guard_live_participant_permissions();