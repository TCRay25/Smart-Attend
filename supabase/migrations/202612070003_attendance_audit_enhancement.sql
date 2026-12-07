-- Smart Attend - Enrich attendance finalization audit logs with
-- finalized_by, starts_at, ends_at, finalized_at, present_count, and absent_count.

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

  for v_student in
    select e.student_id, d.presence_state, d.positioning_method
    from public.course_enrollments e
    left join public.session_device_detections d
      on d.session_id = p_session_id and d.student_id = e.student_id
    where e.course_id = v_session.course_id
  loop
    if exists (
      select 1 from public.attendance_records
      where session_id = p_session_id and student_id = v_student.student_id and is_manual = true
    ) then
      continue;
    end if;

    if p_confirmed_student_ids is not null and v_student.student_id = any(p_confirmed_student_ids) then
      v_status := 'present';
      v_method := coalesce(nullif(v_student.positioning_method, ''), 'indoor_location');
    elsif p_confirmed_student_ids is null and v_student.presence_state = 'detected' then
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
      'present_count', v_present_count,
      'absent_count', v_absent_count
    )
  );
  return public.session_json(p_session_id);
end;
$$;
