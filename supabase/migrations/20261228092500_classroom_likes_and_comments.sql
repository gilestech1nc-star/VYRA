create table if not exists public.classroom_likes (
  classroom_id uuid not null references public.classrooms(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (classroom_id, user_id)
);
create index if not exists classroom_likes_classroom_id_idx
  on public.classroom_likes(classroom_id);

create table if not exists public.classroom_comments (
  id uuid primary key default gen_random_uuid(),
  classroom_id uuid not null references public.classrooms(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists classroom_comments_classroom_created_idx
  on public.classroom_comments(classroom_id, created_at desc);

alter table public.classroom_likes enable row level security;
alter table public.classroom_comments enable row level security;

drop policy if exists "Classroom likes visible to members" on public.classroom_likes;
create policy "Classroom likes visible to members"
on public.classroom_likes for select to authenticated
using (public.is_classroom_member(classroom_id) or exists (
  select 1 from public.classrooms c
  where c.id = classroom_id and c.owner_id = (select auth.uid())
));

drop policy if exists "Members like classrooms" on public.classroom_likes;
create policy "Members like classrooms"
on public.classroom_likes for insert to authenticated
with check (user_id = (select auth.uid()) and (
  public.is_classroom_member(classroom_id) or exists (
    select 1 from public.classrooms c
    where c.id = classroom_id and c.owner_id = (select auth.uid())
  )
));

drop policy if exists "Users remove own classroom likes" on public.classroom_likes;
create policy "Users remove own classroom likes"
on public.classroom_likes for delete to authenticated
using (user_id = (select auth.uid()));

drop policy if exists "Classroom comments visible to members" on public.classroom_comments;
create policy "Classroom comments visible to members"
on public.classroom_comments for select to authenticated
using (public.is_classroom_member(classroom_id) or exists (
  select 1 from public.classrooms c
  where c.id = classroom_id and c.owner_id = (select auth.uid())
));

drop policy if exists "Members comment on classrooms" on public.classroom_comments;
create policy "Members comment on classrooms"
on public.classroom_comments for insert to authenticated
with check (user_id = (select auth.uid()) and (
  public.is_classroom_member(classroom_id) or exists (
    select 1 from public.classrooms c
    where c.id = classroom_id and c.owner_id = (select auth.uid())
  )
));

drop policy if exists "Users delete own classroom comments" on public.classroom_comments;
create policy "Users delete own classroom comments"
on public.classroom_comments for delete to authenticated
using (user_id = (select auth.uid()));
