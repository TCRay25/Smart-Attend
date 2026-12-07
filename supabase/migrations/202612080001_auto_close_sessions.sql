-- Smart Attend: Server-side auto-close of expired attendance sessions + server_now() RPC.
-- Additive only: preserves all previous migrations, tables, and functions.

do $$
begin
  create extension if not exists pg_cron;
exception when others then
  -- Allow migration to succeed in local environments without pg_cron installed.
  null;
end;
$$;

create or replace function public.server_now()
returns timestamptz
language sql
stable
security definer
set search_path = public
as $$
  select now();
$$;

grant execute on function public.server_now() to anon, authenticated;

create or replace function public.auto_close_expired_sessions()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_closed_count integer := 0;
  v_present integer := 0;
  v_absent integer := 0;
begin
  for v_session in
    select *
    from public.class_sessions
    where status = 'open'
      and ends_at is not null
      and ends_at < now()
    for update skip locked
  loop
    -- Insert attendance_records for all enrolled students using the same
    -- two-status finalize rules as finalize_room_session, while preserving
    -- any manual marks or existing records via ON CONFLICT DO NOTHING.
    insert into public.attendance_records (
      session_id, student_id, status, marked_at, method, is_manual
    )
    select
      v_session.id,
      e.student_id,
      case
        when d.presence_state = 'detected' then 'present'
        else 'absent'
      end,
      now(),
      case
        when d.presence_state = 'detected'
          then coalesce(nullif(d.positioning_method, ''), 'indoor_location')
        else 'indoor_location'
      end,
      false
    from public.course_enrollments e
    left join public.session_device_detections d
      on d.session_id = v_session.id
     and d.student_id = e.student_id
    where e.course_id = v_session.course_id
    on conflict (session_id, student_id) do nothing;

    update public.session_device_detections d
    set teacher_decision = case
      when d.presence_state = 'detected' then 'confirmed'
      else 'rejected'
    end
    where d.session_id = v_session.id
      and d.teacher_decision = 'pending';

    update public.class_sessions
    set status = 'closed',
        closed_at = coalesce(closed_at, now()),
        finalized_at = coalesce(finalized_at, now())
    where id = v_session.id;

    select
      count(*) filter (where status = 'present'),
      count(*) filter (where status = 'absent')
    into v_present, v_absent
    from public.attendance_records
    where session_id = v_session.id;

    -- Insert directly into audit_logs (no auth.uid() required in pg_cron context).
    insert into public.audit_logs (actor_id, action, details, created_at)
    values (
      v_session.teacher_id,
      'session_auto_closed',
      jsonb_build_object(
        'session_id', v_session.id,
        'course_id', v_session.course_id,
        'starts_at', v_session.starts_at,
        'ends_at', v_session.ends_at,
        'closed_at', now(),
        'present_count', coalesce(v_present, 0),
        'absent_count', coalesce(v_absent, 0)
      ),
      now()
    );

    v_closed_count := v_closed_count + 1;
  end loop;

  return v_closed_count;
end;
$$;

revoke all on function public.auto_close_expired_sessions() from public, anon, authenticated;
grant execute on function public.auto_close_expired_sessions() to service_role;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.unschedule(jobid)
    from cron.job
    where jobname in ('auto-close-sessions', 'auto-close-expired-sessions');

    perform cron.schedule(
      'auto-close-sessions',
      '* * * * *',
      $$ select public.auto_close_expired_sessions(); $$
    );
  end if;
exception when others then
  null;
end;
$$;
