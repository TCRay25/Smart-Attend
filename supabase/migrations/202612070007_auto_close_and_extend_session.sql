-- Task A: Auto-close expired attendance sessions via pg_cron + extend_session RPC
-- Additive only: preserves all existing tables, columns, and functions.

-- 1. Enable pg_cron when available on the PostgreSQL instance
do $$
begin
  create extension if not exists pg_cron;
exception when others then
  -- Allow migration to succeed in local environments without pg_cron installed.
  null;
end;
$$;

-- 2. Server-only function to finalize and close expired open sessions
create or replace function public.auto_close_expired_sessions()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_closed_count integer := 0;
  v_present integer;
  v_absent integer;
begin
  for v_session in
    select *
    from public.class_sessions
    where status = 'open'
      and ends_at is not null
      and ends_at < now()
    for update skip locked
  loop
    -- Write present for detected students (keep existing manual marks)
    insert into public.attendance_records (
      session_id, student_id, status, marked_at, method, is_manual
    )
    select
      v_session.id,
      e.student_id,
      'present',
      coalesce(d.detected_at, now()),
      coalesce(nullif(d.positioning_method, ''), 'zone_fusion'),
      false
    from public.course_enrollments e
    join public.session_device_detections d
      on d.session_id = v_session.id
     and d.student_id = e.student_id
    where e.course_id = v_session.course_id
      and d.presence_state = 'detected'
    on conflict (session_id, student_id) do nothing;

    -- Write absent for remaining enrolled students (keep existing manual/present marks)
    insert into public.attendance_records (
      session_id, student_id, status, marked_at, method, is_manual
    )
    select
      v_session.id,
      e.student_id,
      'absent',
      now(),
      'indoor_location',
      false
    from public.course_enrollments e
    where e.course_id = v_session.course_id
    on conflict (session_id, student_id) do nothing;

    update public.class_sessions
    set status = 'closed',
        closed_at = now(),
        finalized_at = coalesce(finalized_at, now())
    where id = v_session.id;

    select
      count(*) filter (where status in ('present', 'late', 'excused')),
      count(*) filter (where status = 'absent')
    into v_present, v_absent
    from public.attendance_records
    where session_id = v_session.id;

    -- Insert directly into audit_logs (no auth.uid() required in cron context)
    insert into public.audit_logs (actor_id, action, details, created_at)
    values (
      v_session.teacher_id,
      'session_auto_closed',
      jsonb_build_object(
        'session_id', v_session.id,
        'course_id', v_session.course_id,
        'ends_at', v_session.ends_at,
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

-- 3. Schedule auto_close_expired_sessions() every minute if pg_cron is active
do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.unschedule(jobid)
    from cron.job
    where jobname = 'auto-close-expired-sessions';

    perform cron.schedule(
      'auto-close-expired-sessions',
      '* * * * *',
      'select public.auto_close_expired_sessions();'
    );
  end if;
exception when others then
  null;
end;
$$;

-- 4. RPC: extend_session(session_id, extra_minutes) — owner teacher or admin only
create or replace function public.extend_session(
  p_session_id uuid,
  p_extra_minutes integer
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
  v_session public.class_sessions%rowtype;
  v_course public.courses%rowtype;
  v_new_ends_at timestamptz;
begin
  select * into v_user from public.users where id = auth.uid();
  if not found or v_user.role not in ('teacher', 'admin') then
    raise exception 'Only the session owner or an admin can extend a session.';
  end if;

  if p_extra_minutes is null or p_extra_minutes < 1 or p_extra_minutes > 60 then
    raise exception 'Extra minutes must be between 1 and 60.';
  end if;

  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;

  if v_user.role = 'teacher' and v_session.teacher_id <> v_user.id then
    raise exception 'You do not own this session.';
  end if;

  if v_session.status <> 'open' then
    raise exception 'Cannot extend a closed session.';
  end if;

  v_new_ends_at := greatest(coalesce(v_session.ends_at, now()), now())
    + make_interval(mins => p_extra_minutes);

  update public.class_sessions
  set ends_at = v_new_ends_at
  where id = p_session_id
  returning * into v_session;

  insert into public.audit_logs (actor_id, action, details, created_at)
  values (
    v_user.id,
    'session_extended',
    jsonb_build_object(
      'session_id', v_session.id,
      'extra_minutes', p_extra_minutes,
      'new_ends_at', v_new_ends_at
    ),
    now()
  );

  select * into v_course from public.courses where id = v_session.course_id;

  return to_jsonb(v_session) || jsonb_build_object(
    'courses', jsonb_build_object(
      'code', coalesce(v_course.code, ''),
      'title', coalesce(v_course.title, ''),
      'room', coalesce(v_course.room, '')
    )
  );
end;
$$;

grant execute on function public.extend_session(uuid, integer) to authenticated;
