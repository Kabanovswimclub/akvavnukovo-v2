-- Restore the lesson-card estimate without changing the ledger or RLS.
create or replace function private.lesson_subscription_projection(p_lesson_id uuid)
returns table(client_id uuid, balance_after numeric)
language sql stable security definer set search_path = ''
as $$
  with selected as (
    select l.id, l.starts_at
    from public.lessons l
    where l.id = p_lesson_id
      and l.status = 'scheduled'
      and l.ends_at > now()
      and not coalesce(l.first_visit_complimentary,false)
      and (
        (select public.has_access('manager'::public.app_role))
        or exists (
          select 1 from public.app_users u
          join public.access_grants g on g.user_id = u.id and g.instructor_id = u.instructor_id and g.role = 'instructor'
          where u.id = (select auth.uid()) and u.role = 'instructor'
            and u.instructor_id = l.instructor_id
            and lower(g.email) = lower(coalesce((select auth.jwt()->>'email'),''))
        )
      )
  ), participants as (
    select p.client_id, p.subscription_id, s.starts_at
    from selected s
    join public.lesson_participants p on p.lesson_id = s.id
    join public.subscriptions sub on sub.id = p.subscription_id
    where (select public.has_access('manager'::public.app_role))
       or exists (
         select 1 from public.app_users u
         join public.client_instructors ci on ci.instructor_id = u.instructor_id
         where u.id = (select auth.uid()) and u.role = 'instructor'
           and (ci.client_id = sub.client_id or exists (
             select 1 from public.subscription_group_members gm
             where gm.group_id = sub.group_id and gm.client_id = ci.client_id
           ))
       )
  ), package_targets as (
    select distinct subscription_id, starts_at from participants
  ), pending_by_lesson as (
    select pt.subscription_id, l.id as lesson_id, count(*)::numeric as visits
    from package_targets pt
    join public.lesson_participants p on p.subscription_id = pt.subscription_id
    join public.lessons l on l.id = p.lesson_id
    where l.ends_at > now() and l.starts_at <= pt.starts_at
      and l.status = 'scheduled' and not coalesce(l.first_visit_complimentary,false)
    group by pt.subscription_id, l.id
  ), pending as (
    select p.subscription_id, sum(greatest(0, p.visits - greatest(0, coalesce(c.net,0)))) as visits
    from pending_by_lesson p
    left join lateral (
      select sum(case o.operation when 'lesson_charge' then o.quantity
                      when 'lesson_refund' then -o.quantity else 0 end) as net
      from public.subscription_operations o
      where o.subscription_id = p.subscription_id and o.lesson_id = p.lesson_id
    ) c on true
    group by p.subscription_id
  )
  select p.client_id, b.balance - coalesce(d.visits,0)
  from participants p
  join public.subscription_balances b on b.subscription_id = p.subscription_id
  left join pending d on d.subscription_id = p.subscription_id;
$$;
revoke all on function private.lesson_subscription_projection(uuid) from public, anon, authenticated;
grant execute on function private.lesson_subscription_projection(uuid) to authenticated;

create or replace function public.get_lesson_subscription_projection(p_lesson_id uuid)
returns table(client_id uuid, balance_after numeric)
language sql stable security invoker set search_path = ''
as $$ select * from private.lesson_subscription_projection(p_lesson_id); $$;
revoke all on function public.get_lesson_subscription_projection(uuid) from public, anon, authenticated;
grant execute on function public.get_lesson_subscription_projection(uuid) to authenticated;
notify pgrst,'reload schema';
