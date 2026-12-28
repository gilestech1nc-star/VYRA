-- Scholar creator tools and first Live Classroom database foundation.
alter table public.scholar_lessons drop constraint if exists scholar_lessons_category_check;
alter table public.scholar_lessons add constraint scholar_lessons_category_check
  check (category in ('Coding','Design','Business','School','Languages','Money','Tech','Exams/WASSCE','Music','Health'));
alter table public.scholar_lessons
  add column if not exists level text not null default 'Beginner' check(level in ('Beginner','Intermediate','Advanced')),
  add column if not exists access_type text not null default 'Free' check(access_type in ('Free','Paid')),
  add column if not exists views_count bigint not null default 0 check(views_count>=0);

create table if not exists public.lesson_likes(
 user_id uuid not null references public.profiles(id) on delete cascade,
 lesson_id uuid not null references public.scholar_lessons(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(user_id,lesson_id));
create table if not exists public.lesson_comments(
 id uuid primary key default gen_random_uuid(),
 lesson_id uuid not null references public.scholar_lessons(id) on delete cascade,
 author_id uuid not null references public.profiles(id) on delete cascade,
 body text not null check(char_length(btrim(body)) between 1 and 2000),
 created_at timestamptz not null default now());
create table if not exists public.scholar_notes(
 user_id uuid not null references public.profiles(id) on delete cascade,
 lesson_id uuid not null references public.scholar_lessons(id) on delete cascade,
 body text not null default '', updated_at timestamptz not null default now(),
 primary key(user_id,lesson_id));
create table if not exists public.enrollments(
 user_id uuid not null references public.profiles(id) on delete cascade,
 lesson_id uuid not null references public.scholar_lessons(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(user_id,lesson_id));

alter table public.lesson_likes enable row level security;
alter table public.lesson_comments enable row level security;
alter table public.scholar_notes enable row level security;
alter table public.enrollments enable row level security;
drop policy if exists "Lesson likes are visible" on public.lesson_likes;
create policy "Lesson likes are visible" on public.lesson_likes for select to anon,authenticated using(true);
drop policy if exists "Users like lessons as themselves" on public.lesson_likes;
create policy "Users like lessons as themselves" on public.lesson_likes for insert to authenticated with check(user_id=(select auth.uid()));
drop policy if exists "Users remove own lesson likes" on public.lesson_likes;
create policy "Users remove own lesson likes" on public.lesson_likes for delete to authenticated using(user_id=(select auth.uid()));
drop policy if exists "Lesson comments are visible" on public.lesson_comments;
create policy "Lesson comments are visible" on public.lesson_comments for select to anon,authenticated using(true);
drop policy if exists "Users comment as themselves" on public.lesson_comments;
create policy "Users comment as themselves" on public.lesson_comments for insert to authenticated with check(author_id=(select auth.uid()));
drop policy if exists "Users delete own lesson comments" on public.lesson_comments;
create policy "Users delete own lesson comments" on public.lesson_comments for delete to authenticated using(author_id=(select auth.uid()));
drop policy if exists "Users read own Scholar notes" on public.scholar_notes;
create policy "Users read own Scholar notes" on public.scholar_notes for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists "Users manage own Scholar notes" on public.scholar_notes;
create policy "Users manage own Scholar notes" on public.scholar_notes for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
drop policy if exists "Users read own enrollments" on public.enrollments;
create policy "Users read own enrollments" on public.enrollments for select to authenticated using(user_id=(select auth.uid()));
drop policy if exists "Users enroll themselves" on public.enrollments;
create policy "Users enroll themselves" on public.enrollments for insert to authenticated with check(user_id=(select auth.uid()));
drop policy if exists "Users unenroll themselves" on public.enrollments;
create policy "Users unenroll themselves" on public.enrollments for delete to authenticated using(user_id=(select auth.uid()));

create index if not exists lesson_comments_lesson_created_idx on public.lesson_comments(lesson_id,created_at desc);
create index if not exists scholar_lessons_popular_idx on public.scholar_lessons(is_published,views_count desc);

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('scholar-media','scholar-media',true,524288000,array['video/mp4','video/quicktime','video/webm','image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=true,file_size_limit=524288000,
 allowed_mime_types=array['video/mp4','video/quicktime','video/webm','image/jpeg','image/png','image/webp'];
drop policy if exists "Public can view Scholar media" on storage.objects;
create policy "Public can view Scholar media" on storage.objects for select to anon,authenticated using(bucket_id='scholar-media');
drop policy if exists "Signed-in creators upload Scholar media" on storage.objects;
create policy "Signed-in creators upload Scholar media" on storage.objects for insert to authenticated
with check(bucket_id='scholar-media' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Creators update own Scholar media" on storage.objects;
create policy "Creators update own Scholar media" on storage.objects for update to authenticated
using(bucket_id='scholar-media' and (storage.foldername(name))[1]=(select auth.uid())::text)
with check(bucket_id='scholar-media' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Creators delete own Scholar media" on storage.objects;
create policy "Creators delete own Scholar media" on storage.objects for delete to authenticated
using(bucket_id='scholar-media' and (storage.foldername(name))[1]=(select auth.uid())::text);

create table if not exists public.live_classes(
 id uuid primary key default gen_random_uuid(),
 host_id uuid not null references public.profiles(id) on delete cascade,
 title text not null check(char_length(btrim(title)) between 3 and 120),
 category text not null default 'School', description text not null default '',
 room_type text not null default 'class' check(room_type in ('public','class','private')),
 status text not null default 'scheduled' check(status in ('scheduled','live','ended')),
 join_code text unique, thumbnail_url text, starts_at timestamptz not null default now(),
 ended_at timestamptz, recording_lesson_id uuid references public.scholar_lessons(id) on delete set null,
 allow_recording boolean not null default false, created_at timestamptz not null default now());
create table if not exists public.live_participants(
 id uuid primary key default gen_random_uuid(),
 live_class_id uuid not null references public.live_classes(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 role text not null default 'viewer' check(role in ('host','teacher','student','viewer')),
 status text not null default 'joined' check(status in ('waiting','joined','left')),
 hand_raised boolean not null default false, can_speak boolean not null default false,
 joined_at timestamptz not null default now(), left_at timestamptz,
 unique(live_class_id,user_id));
create table if not exists public.live_chat_messages(
 id uuid primary key default gen_random_uuid(),
 live_class_id uuid not null references public.live_classes(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 body text not null check(char_length(btrim(body)) between 1 and 1000),
 message_type text not null default 'comment' check(message_type in ('comment','heart','question','system')),
 created_at timestamptz not null default now());
alter table public.live_classes enable row level security;
alter table public.live_participants enable row level security;
alter table public.live_chat_messages enable row level security;
drop policy if exists "Live classes are visible to signed in users" on public.live_classes;
create policy "Live classes are visible to signed in users" on public.live_classes for select to authenticated using(status in ('live','scheduled') or host_id=(select auth.uid()));
drop policy if exists "Users create their own live classes" on public.live_classes;
create policy "Users create their own live classes" on public.live_classes for insert to authenticated with check(host_id=(select auth.uid()));
drop policy if exists "Hosts update their own live classes" on public.live_classes;
create policy "Hosts update their own live classes" on public.live_classes for update to authenticated using(host_id=(select auth.uid())) with check(host_id=(select auth.uid()));
drop policy if exists "Hosts delete their own live classes" on public.live_classes;
create policy "Hosts delete their own live classes" on public.live_classes for delete to authenticated using(host_id=(select auth.uid()));
drop policy if exists "Participants visible to class members" on public.live_participants;
create policy "Participants visible to class members" on public.live_participants for select to authenticated
using(exists(select 1 from public.live_classes c where c.id=live_class_id and (c.status='live' or c.host_id=(select auth.uid()))));
drop policy if exists "Users join as themselves" on public.live_participants;
create policy "Users join as themselves" on public.live_participants for insert to authenticated with check(user_id=(select auth.uid()));
drop policy if exists "Users update own participation" on public.live_participants;
create policy "Users update own participation" on public.live_participants for update to authenticated
using(user_id=(select auth.uid()) or exists(select 1 from public.live_classes c where c.id=live_class_id and c.host_id=(select auth.uid())))
with check(user_id=(select auth.uid()) or exists(select 1 from public.live_classes c where c.id=live_class_id and c.host_id=(select auth.uid())));
drop policy if exists "Users leave own participation" on public.live_participants;
create policy "Users leave own participation" on public.live_participants for delete to authenticated
using(user_id=(select auth.uid()) or exists(select 1 from public.live_classes c where c.id=live_class_id and c.host_id=(select auth.uid())));
drop policy if exists "Live chat visible to signed in users" on public.live_chat_messages;
create policy "Live chat visible to signed in users" on public.live_chat_messages for select to authenticated
using(exists(select 1 from public.live_classes c where c.id=live_class_id and c.status='live'));
drop policy if exists "Users send live chat as themselves" on public.live_chat_messages;
create policy "Users send live chat as themselves" on public.live_chat_messages for insert to authenticated
with check(user_id=(select auth.uid()) and exists(select 1 from public.live_classes c where c.id=live_class_id and c.status='live'));
create index if not exists live_classes_status_start_idx on public.live_classes(status,starts_at);
create index if not exists live_participants_room_status_idx on public.live_participants(live_class_id,status);
create index if not exists live_chat_room_created_idx on public.live_chat_messages(live_class_id,created_at desc);

create or replace function public.increment_scholar_lesson_view(p_lesson_id uuid)
returns void language plpgsql security definer set search_path=public as $$
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 update public.scholar_lessons set views_count=views_count+1 where id=p_lesson_id and is_published=true;
end; $$;
revoke all on function public.increment_scholar_lesson_view(uuid) from public;
grant execute on function public.increment_scholar_lesson_view(uuid) to authenticated;