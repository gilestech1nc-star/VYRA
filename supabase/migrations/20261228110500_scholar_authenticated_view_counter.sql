create or replace function public.increment_scholar_lesson_view(p_lesson_id uuid)
returns void language plpgsql security definer set search_path=public
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  update public.scholar_lessons
  set views_count=views_count+1
  where id=p_lesson_id and is_published=true;
end;
$$;
revoke all on function public.increment_scholar_lesson_view(uuid) from public;
grant execute on function public.increment_scholar_lesson_view(uuid) to authenticated;