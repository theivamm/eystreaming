begin;

create or replace function public.get_profile_task_stats(p_user_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with assigned as (
    select * from public.tasks where assignee_id=p_user_id
  ), status_counts as (
    select coalesce(jsonb_object_agg(status, amount), '{}'::jsonb) value
    from (select status, count(*) amount from assigned where archived_at is null group by status) grouped
  ), weekly_stats as (
    select
      date_trunc('week', completed_at)::date as week_start,
      (date_trunc('week', completed_at) + interval '6 days')::date as week_end,
      count(*) as tasks,
      coalesce(sum(completed_reels), 0) as reels,
      coalesce(sum(completed_segments), 0) as segments
    from assigned
    where completed_at is not null
    group by date_trunc('week', completed_at)
  ), weekly_json as (
    select coalesce(
      jsonb_agg(jsonb_build_object(
        'week_start', week_start,
        'week_end', week_end,
        'tasks', tasks,
        'reels', reels,
        'segments', segments
      ) order by week_start desc),
      '[]'::jsonb
    ) value
    from weekly_stats
  )
  select case when auth.uid() is null then null else jsonb_build_object(
    'total_tasks', (select count(*) from assigned where archived_at is null),
    'archived_tasks', (select count(*) from assigned where archived_at is not null),
    'by_status', (select value from status_counts),
    'completed_today', (select count(*) from assigned where completed_at >= date_trunc('day', now())),
    'completed_week', (select count(*) from assigned where completed_at >= date_trunc('week', now())),
    'completed_month', (select count(*) from assigned where completed_at >= date_trunc('month', now())),
    'total_reels', (select coalesce(sum(completed_reels),0) from assigned where completed_at is not null),
    'total_segments', (select coalesce(sum(completed_segments),0) from assigned where completed_at is not null),
    'weekly', (select value from weekly_json)
  ) end;
$$;

revoke all on function public.get_profile_task_stats(uuid) from public,anon;
grant execute on function public.get_profile_task_stats(uuid) to authenticated;

commit;
