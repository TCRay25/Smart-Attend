-- Part 9C: Student automatic check-in hardening
-- 1. Revoke execute on legacy submit_room_presence_probe from authenticated (keep function).
-- 2. Add settings.min_detected_probes (default 1) and enforce multi-probe rule
--    in finalize_room_session and auto_close_expired_sessions.

-- ---------------------------------------------------------------------------
-- 1. Revoke client execution on legacy client-trusted submit_room_presence_probe
-- ---------------------------------------------------------------------------
do $$
declare
  v_sig regprocedure;
begin
  for v_sig in
    select p.oid::regprocedure
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'submit_room_presence_probe'
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', v_sig);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 2. Multi-probe setting (default 1)
-- ---------------------------------------------------------------------------
alter table public.settings
  add column if not exists min_detected_probes integer not null default 1
  check (min_detected_probes >= 1 and min_detected_probes <= 20);

-- ---------------------------------------------------------------------------
-- 3. finalize_room_session (latest: 202612080004_semester_enrollment.sql)
--    Enforces settings.min_detected_probes when p_confirmed_student_ids is null.
-- ---------------------------------------------------------------------------
create or replace function public.finalize_room_session(
  p_session_id uuid,
  p_confirmed_student_ids uuid[] default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_student record;
  v_status text;
  v_method text;
  v_min_probes integer;
  v_detected_count integer;
  v_present_count integer := 0;
  v_absent_count integer := 0;
begin
  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_session.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this session.';
  end if;

  select coalesce(min_detected_probes, 1) into v_min_probes
  from public.settings
  where id = 1;
  v_min_probes := greatest(coalesce(v_min_probes, 1), 1);

  for v_student in
    select e.student_id, d.presence_state, d.positioning_method
    from public.course_enrollments e
    left join public.session_device_detections d
      on d.session_id = p_session_id and d.student_id = e.student_id
    where e.course_id = v_session.course_id
      and v_session.starts_at >= e.enrolled_at - interval '15 minutes'
  loop
    if exists (
      select 1 from public.attendance_records
      where session_id = p_session_id and student_id = v_student.student_id and is_manual = true
    ) then
      continue;
    end if;

    select count(*) into v_detected_count
    from public.presence_probe_log pl
    where pl.session_id = p_session_id
      and pl.student_id = v_student.student_id
      and pl.presence_state = 'detected';

    if v_detected_count = 0 and v_student.presence_state = 'detected' then
      v_detected_count := 1;
    end if;

    if p_confirmed_student_ids is not null and v_student.student_id = any(p_confirmed_student_ids) then
      v_status := 'present';
      v_method := coalesce(nullif(v_student.positioning_method, ''), 'indoor_location');
    elsif p_confirmed_student_ids is null and v_detected_count >= v_min_probes then
      v_status := 'present';
      v_method := coalesce(nullif(v_student.positioning_method, ''), 'indoor_location');
    else
      v_status := 'absent';
      v_method := 'indoor_location';
    end if;

    insert into public.attendance_records (
      session_id, student_id, status, marked_at, method, is_manual
    )
    values (p_session_id, v_student.student_id, v_status, now(), v_method, false)
    on conflict (session_id, student_id) do update set
      status = excluded.status,
      marked_at = excluded.marked_at,
      method = excluded.method;

    update public.session_device_detections
    set teacher_decision = case when v_status = 'present' then 'confirmed' else 'rejected' end
    where session_id = p_session_id and student_id = v_student.student_id;
  end loop;

  update public.class_sessions
  set status = 'closed',
      closed_at = coalesce(closed_at, now()),
      finalized_at = now()
  where id = p_session_id
  returning * into v_session;

  select
    count(*) filter (where status = 'present'),
    count(*) filter (where status = 'absent')
  into v_present_count, v_absent_count
  from public.attendance_records
  where session_id = p_session_id;

  perform public.log_audit(
    'room_session_finalized',
    jsonb_build_object(
      'session_id', p_session_id,
      'finalized_by', auth.uid(),
      'starts_at', v_session.starts_at,
      'ends_at', v_session.ends_at,
      'finalized_at', v_session.finalized_at,
      'min_detected_probes', v_min_probes,
      'present_count', v_present_count,
      'absent_count', v_absent_count
    )
  );
  return public.session_json(p_session_id);
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. auto_close_expired_sessions (latest: 202612080004_semester_enrollment.sql)
--    Enforces settings.min_detected_probes; preserves manual marks.
-- ---------------------------------------------------------------------------
create or replace function public.auto_close_expired_sessions()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_min_probes integer;
  v_closed_count integer := 0;
  v_present integer := 0;
  v_absent integer := 0;
begin
  select coalesce(min_detected_probes, 1) into v_min_probes
  from public.settings
  where id = 1;
  v_min_probes := greatest(coalesce(v_min_probes, 1), 1);

  for v_session in
    select *
    from public.class_sessions
    where status = 'open'
      and ends_at is not null
      and ends_at < now()
    for update skip locked
  loop
    insert into public.attendance_records (
      session_id, student_id, status, marked_at, method, is_manual
    )
    select
      v_session.id,
      e.student_id,
      case
        when greatest(
          coalesce(pl.detected_count, 0),
          case when d.presence_state = 'detected' then 1 else 0 end
        ) >= v_min_probes then 'present'
        else 'absent'
      end,
      now(),
      case
        when greatest(
          coalesce(pl.detected_count, 0),
          case when d.presence_state = 'detected' then 1 else 0 end
        ) >= v_min_probes
          then coalesce(nullif(d.positioning_method, ''), 'indoor_location')
        else 'indoor_location'
      end,
      false
    from public.course_enrollments e
    left join public.session_device_detections d
      on d.session_id = v_session.id
     and d.student_id = e.student_id
    left join lateral (
      select count(*)::integer as detected_count
      from public.presence_probe_log p
      where p.session_id = v_session.id
        and p.student_id = e.student_id
        and p.presence_state = 'detected'
    ) pl on true
    where e.course_id = v_session.course_id
      and v_session.starts_at >= e.enrolled_at - interval '15 minutes'
    on conflict (session_id, student_id) do nothing;

    update public.session_device_detections d
    set teacher_decision = case
      when greatest(
        coalesce((
          select count(*)::integer
          from public.presence_probe_log p
          where p.session_id = v_session.id
            and p.student_id = d.student_id
            and p.presence_state = 'detected'
        ), 0),
        case when d.presence_state = 'detected' then 1 else 0 end
      ) >= v_min_probes then 'confirmed'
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
        'min_detected_probes', v_min_probes,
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
