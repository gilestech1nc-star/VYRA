-- Private Realtime topics for room signalling.
-- Topic format: live:<live_class_uuid>
drop policy if exists "Live participants can receive room signals" on realtime.messages;
create policy "Live participants can receive room signals"
on realtime.messages for select to authenticated
using (
  realtime.messages.extension = 'broadcast'
  and exists (
    select 1 from public.live_participants p
    where p.live_class_id::text = split_part((select realtime.topic()), ':', 2)
      and p.user_id = (select auth.uid()) and p.status = 'joined'
  )
);
drop policy if exists "Live participants can send room signals" on realtime.messages;
create policy "Live participants can send room signals"
on realtime.messages for insert to authenticated
with check (
  realtime.messages.extension = 'broadcast'
  and exists (
    select 1 from public.live_participants p
    where p.live_class_id::text = split_part((select realtime.topic()), ':', 2)
      and p.user_id = (select auth.uid()) and p.status = 'joined'
  )
);