-- Shared schedule: expose only the times of other active instructors' slots.
-- The existing policies for lessons, participants, clients and finance stay in place.
create or replace function private.team_schedule_busy_slots(p_start timestamptz, p_end timestamptz)
returns table(instructor_id uuid, starts_at timestamptz, ends_at timestamptz, status text)
language plpgsql stable security definer set search_path to ''
as $$
declare
  own_instructor uuid;
begin
  if p_start is null or p_end is null or not isfinite(p_start) or not isfinite(p_end)
     or p_end <= p_start or p_end - p_start > interval '26 hours' then
    raise invalid_parameter_value using message = 'Запрашивайте расписание на один день';
  end if;
  select u.instructor_id into own_instructor
  from public.app_users u
  join public.instructors own on own.id=u.instructor_id and own.status='active'
  join public.access_grants g on g.user_id=u.id and g.instructor_id=u.instructor_id and g.role='instructor'
  where u.id=(select auth.uid()) and u.role='instructor'
    and lower(g.email)=lower(coalesce((select auth.jwt()->>'email'),''));
  if own_instructor is null then raise insufficient_privilege; end if;
  return query
    select l.instructor_id,l.starts_at,l.ends_at,l.status::text
    from public.lessons l
    join public.instructors i on i.id=l.instructor_id and i.status='active'
    where l.instructor_id<>own_instructor and l.starts_at>=p_start and l.starts_at<p_end
    order by l.starts_at,l.instructor_id,l.ends_at;
end;
$$;
revoke all on function private.team_schedule_busy_slots(timestamptz,timestamptz) from public, anon, authenticated;
grant execute on function private.team_schedule_busy_slots(timestamptz,timestamptz) to authenticated;

create or replace function public.get_team_schedule_busy_slots(p_start timestamptz, p_end timestamptz)
returns table(instructor_id uuid, starts_at timestamptz, ends_at timestamptz, status text)
language sql stable security invoker set search_path to ''
as $$
  select * from private.team_schedule_busy_slots(p_start,p_end);
$$;
revoke all on function public.get_team_schedule_busy_slots(timestamptz,timestamptz) from public, anon, authenticated;
grant execute on function public.get_team_schedule_busy_slots(timestamptz,timestamptz) to authenticated;
notify pgrst,'reload schema';
