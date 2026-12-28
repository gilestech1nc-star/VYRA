alter table public.post_comments add column if not exists edited_at timestamptz;
alter table public.classroom_comments add column if not exists edited_at timestamptz;
drop policy if exists "Users edit own comments" on public.post_comments;
create policy "Users edit own comments" on public.post_comments for update to authenticated
using (author_id=(select auth.uid())) with check (author_id=(select auth.uid()));
drop policy if exists "Users edit own classroom comments" on public.classroom_comments;
create policy "Users edit own classroom comments" on public.classroom_comments for update to authenticated
using (user_id=(select auth.uid())) with check (user_id=(select auth.uid()));
create table if not exists public.study_meetings (
 id uuid primary key default gen_random_uuid(),
 host_id uuid not null references public.profiles(id) on delete cascade,
 title text not null check(char_length(btrim(title)) between 3 and 120),
 agenda text not null default '' check(char_length(agenda)<=1000),
 starts_at timestamptz not null,
 meeting_url text,
 created_at timestamptz not null default now()
);
create index if not exists study_meetings_starts_at_idx on public.study_meetings(starts_at);
alter table public.study_meetings enable row level security;
drop policy if exists "Authenticated users can view study meetings" on public.study_meetings;
create policy "Authenticated users can view study meetings" on public.study_meetings for select to authenticated using(true);
drop policy if exists "Users create own study meetings" on public.study_meetings;
create policy "Users create own study meetings" on public.study_meetings for insert to authenticated with check(host_id=(select auth.uid()));
drop policy if exists "Hosts update own study meetings" on public.study_meetings;
create policy "Hosts update own study meetings" on public.study_meetings for update to authenticated using(host_id=(select auth.uid())) with check(host_id=(select auth.uid()));
drop policy if exists "Hosts delete own study meetings" on public.study_meetings;
create policy "Hosts delete own study meetings" on public.study_meetings for delete to authenticated using(host_id=(select auth.uid()));
