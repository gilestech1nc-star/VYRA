create table if not exists public.scholar_lessons (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 3 and 140),
  description text not null default '',
  category text not null default 'School' check (category in ('Tech','Business','School','Coding','Money')),
  video_url text,
  thumbnail_url text,
  duration_seconds integer not null default 0 check (duration_seconds >= 0),
  is_published boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.scholar_saves (
  user_id uuid not null references public.profiles(id) on delete cascade,
  lesson_id uuid not null references public.scholar_lessons(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, lesson_id)
);

create table if not exists public.scholar_progress (
  user_id uuid not null references public.profiles(id) on delete cascade,
  lesson_id uuid not null references public.scholar_lessons(id) on delete cascade,
  watched_seconds integer not null default 0 check (watched_seconds >= 0),
  updated_at timestamptz not null default now(),
  primary key (user_id, lesson_id)
);

alter table public.scholar_lessons enable row level security;
alter table public.scholar_saves enable row level security;
alter table public.scholar_progress enable row level security;

drop policy if exists "Published Scholar lessons are readable" on public.scholar_lessons;
create policy "Published Scholar lessons are readable" on public.scholar_lessons
for select to anon, authenticated using (is_published = true or creator_id = (select auth.uid()));

drop policy if exists "Creators manage own Scholar lessons" on public.scholar_lessons;
create policy "Creators manage own Scholar lessons" on public.scholar_lessons
for all to authenticated using (creator_id = (select auth.uid()))
with check (creator_id = (select auth.uid()));

drop policy if exists "Users read own Scholar saves" on public.scholar_saves;
create policy "Users read own Scholar saves" on public.scholar_saves
for select to authenticated using (user_id = (select auth.uid()));

drop policy if exists "Users save own Scholar lessons" on public.scholar_saves;
create policy "Users save own Scholar lessons" on public.scholar_saves
for insert to authenticated with check (user_id = (select auth.uid()));

drop policy if exists "Users unsave own Scholar lessons" on public.scholar_saves;
create policy "Users unsave own Scholar lessons" on public.scholar_saves
for delete to authenticated using (user_id = (select auth.uid()));

drop policy if exists "Users read own Scholar progress" on public.scholar_progress;
create policy "Users read own Scholar progress" on public.scholar_progress
for select to authenticated using (user_id = (select auth.uid()));

drop policy if exists "Users update own Scholar progress" on public.scholar_progress;
create policy "Users update own Scholar progress" on public.scholar_progress
for all to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

create index if not exists scholar_lessons_published_created_idx
on public.scholar_lessons (is_published, created_at desc);
create index if not exists scholar_lessons_category_idx
on public.scholar_lessons (category);
