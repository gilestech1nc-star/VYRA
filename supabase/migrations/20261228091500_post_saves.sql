create table if not exists public.post_saves (
  user_id uuid not null references public.profiles(id) on delete cascade,
  post_id uuid not null references public.posts(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, post_id)
);
alter table public.post_saves enable row level security;
drop policy if exists "Users read own saved posts" on public.post_saves;
create policy "Users read own saved posts" on public.post_saves
for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "Users save posts" on public.post_saves;
create policy "Users save posts" on public.post_saves
for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "Users unsave posts" on public.post_saves;
create policy "Users unsave posts" on public.post_saves
for delete to authenticated using (user_id = (select auth.uid()));
create index if not exists post_saves_post_id_idx on public.post_saves(post_id);
