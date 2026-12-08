-- Part 7: Semester-based enrollment sync trigger, promotion cleanup, course close RPC,
-- and late-enrollment fairness (starts_at >= enrolled_at - interval '15 minutes').
-- Additive / replace-only migration: never edits or deletes existing migrations, tables, or records.

-- ===========================================================================
-- A) course_enrollments.source + sync_student_enrollments + users trigger
-- ===========================================================================

alter table public.course_enrollments
  add column if not exists source text not null default 'semester';

alter table public.course_enrollments
  drop constraint if exists course_enrollments_source_check;

alter table public.course_enrollments
  add constraint course_enrollments_source_check
  check (source in ('semester', 'manual'));

create or replace function public.sync_student_enrollments(p_student_id uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
  v_inserted integer := 0;
begin
  select * into v_user
  from public.users
  where id = p_student_id;

  if not found
     or v_user.role <> 'student'
     or v_user.status <> 'active'
     or v_user.department_id is null
     or v_user.current_semester_id is null then
    return 0;
  end if;

  insert into public.course_enrollments (course_id, student_id, source)
  select c.id, v_user.id, 'semester'
  from public.courses c
  where c.is_active = true
    and c.department_id = v_user.department_id
    and c.semester_id = v_user.current_semester_id
  on conflict (course_id, student_id) do nothing;

  get diagnostics v_inserted = row_count;
  return v_inserted;
end;
$$;

revoke all on function public.sync_student_enrollments(uuid) from public, anon, authenticated;
grant execute on function public.sync_student_enrollments(uuid) to service_role;

-- ===========================================================================
-- B) Trigger on public.users (handles activation, department/semester change, promotion)
-- ===========================================================================

create or replace function public._trg_sync_student_enrollments()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.role <> 'student' then
    return new;
  end if;

  -- When current_semester_id changes, cleanly remove old-semester 'semester'
  -- enrollments that have zero attendance history. Keep 'manual' ones and any
  -- enrollment that has attendance history.
  if tg_op = 'UPDATE'
     and old.current_semester_id is not null
     and old.current_semester_id is distinct from new.current_semester_id then
    delete from public.course_enrollments e
    using public.courses c
    where e.course_id = c.id
      and e.student_id = new.id
      and e.source = 'semester'
      and c.semester_id = old.current_semester_id
      and not exists (
        select 1
        from public.attendance_records ar
        join public.class_sessions cs on cs.id = ar.session_id
        where cs.course_id = e.course_id
          and ar.student_id = new.id
      );
  end if;

  -- Idempotently enroll active student into matching active courses
  if new.status = 'active' then
    perform public.sync_student_enrollments(new.id);
  end if;

  return new;
end;
$$;

revoke all on function public._trg_sync_student_enrollments() from public, anon, authenticated;

drop trigger if exists trg_users_sync_student_enrollments on public.users;
create trigger trg_users_sync_student_enrollments
  after insert or update of status, department_id, current_semester_id
  on public.users
  for each row
  when (new.role = 'student')
  execute function public._trg_sync_student_enrollments();

-- ===========================================================================
-- B.2) Close / reopen course RPC + enforce courses.is_active in session start RPCs
-- ===========================================================================

create or replace function public.set_course_active(
  p_course_id uuid,
  p_active boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_course public.courses%rowtype;
begin
  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if v_course.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this course.';
  end if;

  update public.courses
  set is_active = coalesce(p_active, false)
  where id = p_course_id
  returning * into v_course;

  perform public.log_audit(
    case when v_course.is_active then 'course_reopened' else 'course_closed' end,
    jsonb_build_object(
      'course_id', p_course_id,
      'is_active', v_course.is_active,
      'updated_by', auth.uid()
    )
  );

  return public.course_json(p_course_id);
end;
$$;

revoke all on function public.set_course_active(uuid, boolean) from public, anon;
grant execute on function public.set_course_active(uuid, boolean) to authenticated;

-- Latest: 202612020001_initial_schema.sql (adapted for session_secrets from 202612070004)
create or replace function public.start_session(p_course_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_course public.courses%rowtype;
  v_session public.class_sessions%rowtype;
  v_settings public.settings%rowtype;
  v_bytes bytea;
  v_short integer;
  v_open record;
begin
  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if not v_course.is_active then
    raise exception 'This course is closed.';
  end if;
  if v_course.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this course.';
  end if;

  select * into v_settings from public.settings where id = 1;

  for v_open in
    select id from public.class_sessions
    where course_id = p_course_id and status = 'open'
  loop
    perform public._close_session(v_open.id);
  end loop;

  v_bytes := extensions.gen_random_bytes(3);
  v_short := (get_byte(v_bytes, 0)::integer << 16)
    | (get_byte(v_bytes, 1)::integer << 8)
    | get_byte(v_bytes, 2)::integer;

  insert into public.class_sessions (
    course_id, teacher_id, short_id, starts_at, ends_at,
    status, token_ttl_seconds, late_after_minutes, rssi_threshold
  )
  values (
    p_course_id, v_course.teacher_id, v_short,
    now(), now() + interval '3 hours', 'open',
    coalesce(v_settings.token_ttl_seconds, 30),
    coalesce(v_settings.late_after_minutes, 10),
    coalesce(v_settings.rssi_threshold, -70)
  )
  returning * into v_session;

  insert into public.session_secrets (session_id, session_secret)
  values (v_session.id, encode(extensions.gen_random_bytes(32), 'hex'));

  perform public.log_audit(
    'session_started',
    jsonb_build_object('session_id', v_session.id, 'course_id', p_course_id)
  );

  return public.session_json(v_session.id);
end;
$$;

-- Latest: 202612070004_phase1_session_secret_and_ble_cleanup.sql
create or replace function public.start_room_session(
  p_course_id uuid,
  p_room_id uuid default null,
  p_starts_at timestamptz default null,
  p_ends_at timestamptz default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_course public.courses%rowtype;
  v_session public.class_sessions%rowtype;
  v_room_id uuid;
  v_open record;
  v_start timestamptz;
  v_end timestamptz;
begin
  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if not v_course.is_active then
    raise exception 'This course is closed.';
  end if;
  if v_course.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this course.';
  end if;

  v_room_id := coalesce(p_room_id, v_course.room_id);
  if v_room_id is not null and not exists (select 1 from public.rooms where id = v_room_id) then
    raise exception 'Selected room not found.';
  end if;

  v_start := coalesce(p_starts_at, now());
  v_end := coalesce(p_ends_at, v_start + interval '50 minutes');
  if v_end <= v_start then
    v_end := v_start + interval '50 minutes';
  end if;

  for v_open in
    select id from public.class_sessions
    where course_id = p_course_id and status = 'open'
  loop
    perform public._close_session(v_open.id);
  end loop;

  insert into public.class_sessions (
    course_id, teacher_id, room_id, short_id, starts_at, ends_at,
    status, token_ttl_seconds, late_after_minutes, rssi_threshold
  )
  values (
    p_course_id, v_course.teacher_id, v_room_id, 0,
    v_start, v_end, 'open',
    30, 0, -70
  )
  returning * into v_session;

  insert into public.session_secrets (session_id, session_secret)
  values (v_session.id, encode(extensions.gen_random_bytes(32), 'hex'));

  perform public.log_audit(
    'room_session_started',
    jsonb_build_object(
      'session_id', v_session.id,
      'course_id', p_course_id,
      'room_id', v_room_id,
      'starts_at', v_start,
      'ends_at', v_end
    )
  );

  return public.session_json(v_session.id);
end;
$$;

-- Latest: 202612070006_teacher_zone_attendance.sql
create or replace function public.start_zone_session(
  p_course_id uuid,
  p_zone_size text default 'medium',
  p_anchor jsonb default '{}'::jsonb,
  p_room_id uuid default null,
  p_starts_at timestamptz default now(),
  p_ends_at timestamptz default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
  v_course public.courses%rowtype;
  v_zone text;
  v_radius double precision;
  v_lat double precision;
  v_lon double precision;
  v_acc double precision;
  v_wifi jsonb;
  v_beacon text;
  v_session public.class_sessions%rowtype;
  v_enrolled integer;
begin
  select * into v_user from public.users where id = auth.uid();
  if not found or v_user.role not in ('teacher', 'admin') then
    raise exception 'Only teachers or admins can start a class session.';
  end if;

  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if not v_course.is_active then
    raise exception 'This course is closed.';
  end if;
  if v_user.role = 'teacher' and v_course.teacher_id <> v_user.id then
    raise exception 'You are not assigned to this course.';
  end if;

  v_zone := lower(coalesce(nullif(trim(p_zone_size), ''), 'medium'));
  if v_zone not in ('small', 'medium', 'large') then
    raise exception 'Invalid zone_size. Use small, medium, or large.';
  end if;

  v_radius := coalesce(
    nullif((p_anchor ->> 'zone_radius_m')::double precision, 0),
    case v_zone
      when 'small' then 12.0
      when 'large' then 38.0
      else 22.0
    end
  );

  v_lat := nullif(p_anchor ->> 'latitude', '')::double precision;
  v_lon := nullif(p_anchor ->> 'longitude', '')::double precision;
  v_acc := nullif(p_anchor ->> 'gps_accuracy_m', '')::double precision;
  v_wifi := coalesce(p_anchor -> 'wifi_samples', '[]'::jsonb);
  v_beacon := nullif(trim(coalesce(p_anchor ->> 'ble_beacon_id', '')), '');

  insert into public.class_sessions (
    course_id,
    teacher_id,
    room_id,
    starts_at,
    ends_at,
    status,
    anchor_lat,
    anchor_lon,
    anchor_accuracy_m,
    anchor_wifi,
    zone_size,
    zone_radius_m,
    anchor_updated_at,
    ble_beacon_id
  )
  values (
    p_course_id,
    v_course.teacher_id,
    p_room_id,
    coalesce(p_starts_at, now()),
    coalesce(p_ends_at, coalesce(p_starts_at, now()) + interval '50 minutes'),
    'open',
    v_lat,
    v_lon,
    v_acc,
    v_wifi,
    v_zone,
    v_radius,
    now(),
    coalesce(v_beacon, 'SA-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 10))
  )
  returning * into v_session;

  insert into public.session_anchor_history (
    session_id,
    teacher_id,
    anchor_lat,
    anchor_lon,
    anchor_accuracy_m,
    anchor_wifi,
    captured_at
  )
  values (
    v_session.id,
    v_course.teacher_id,
    v_lat,
    v_lon,
    v_acc,
    v_wifi,
    now()
  );

  select count(*) into v_enrolled
  from public.course_enrollments e
  where e.course_id = p_course_id
    and v_session.starts_at >= e.enrolled_at - interval '15 minutes';

  return to_jsonb(v_session) || jsonb_build_object(
    'present_count', 0,
    'absent_count', v_enrolled,
    'enrolled_count', v_enrolled,
    'courses', jsonb_build_object(
      'code', v_course.code,
      'title', v_course.title,
      'room', v_course.room
    )
  );
end;
$$;

-- ===========================================================================
-- C) Late enrollment fairness: session.starts_at >= enrollment.enrolled_at - interval '15 minutes'
-- ===========================================================================

-- 1. Latest: 202612020001_initial_schema.sql
create or replace function public._close_session(p_session_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
begin
  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    return;
  end if;

  insert into public.attendance_records (
    session_id, student_id, status, method, marked_at
  )
  select p_session_id, e.student_id, 'absent', 'roll_call', now()
  from public.course_enrollments e
  where e.course_id = v_session.course_id
    and v_session.starts_at >= e.enrolled_at - interval '15 minutes'
  on conflict (session_id, student_id) do nothing;

  update public.class_sessions
  set status = 'closed', closed_at = coalesce(closed_at, now())
  where id = p_session_id and status = 'open';
end;
$$;

-- 2. Latest: 202612070003_attendance_audit_enhancement.sql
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
      and v_session.starts_at >= e.enrolled_at - interval '15 minutes'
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

-- 3. Latest: 202612080001_auto_close_sessions.sql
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
      and v_session.starts_at >= e.enrolled_at - interval '15 minutes'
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

-- 4. Latest: 202612040002_smart_attend_two_status.sql
create or replace function public.get_student_course_summary(p_course_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_settings public.settings%rowtype;
  v_enrolled_at timestamptz;
  v_total integer := 0;
  v_present integer := 0;
  v_sessions jsonb := '[]'::jsonb;
  v_session record;
  v_status text;
  v_percentage numeric := 0;
begin
  select e.enrolled_at into v_enrolled_at
  from public.course_enrollments e
  where e.course_id = p_course_id and e.student_id = auth.uid();

  if not found then
    raise exception 'You are not enrolled in this course.';
  end if;

  select * into v_settings from public.settings where id = 1;

  for v_session in
    select * from public.class_sessions
    where course_id = p_course_id
      and status = 'closed'
      and starts_at >= v_enrolled_at - interval '15 minutes'
    order by starts_at
  loop
    v_total := v_total + 1;
    select status into v_status from public.attendance_records
    where session_id = v_session.id and student_id = auth.uid();
    if v_status = 'present' then v_present := v_present + 1; end if;
    v_sessions := v_sessions || jsonb_build_array(jsonb_build_object(
      'session_id', v_session.id,
      'starts_at', v_session.starts_at,
      'status', coalesce(v_status, 'absent')
    ));
  end loop;

  if v_total > 0 then
    v_percentage := (v_present::numeric / v_total) * 100;
  end if;

  return jsonb_build_object(
    'course', public.course_json(p_course_id),
    'total_sessions', v_total,
    'present_count', v_present,
    'absent_count', greatest(v_total - v_present, 0),
    'percentage', round(v_percentage, 2),
    'threshold', coalesce(v_settings.attendance_threshold, 75),
    'sessions', v_sessions
  );
end;
$$;

-- 5. Latest: 202612080002_student_today_activity.sql
create or replace function public.get_student_today_activity()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
  v_tz text;
  v_result jsonb;
begin
  select * into v_user
  from public.users
  where id = auth.uid();

  if not found or v_user.role <> 'student' or v_user.status <> 'active' then
    raise exception 'Only active students can access today activity.';
  end if;

  select coalesce(
    nullif((select to_jsonb(st)->>'timezone' from public.settings st limit 1), ''),
    'Asia/Dhaka'
  ) into v_tz;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'session_id', s.id,
        'course_id', c.id,
        'course_code', c.code,
        'course_title', c.title,
        'starts_at', s.starts_at,
        'ends_at', s.ends_at,
        'session_status', case when s.status = 'open' then 'open' else 'closed' end,
        'student_status', case
          when ar.status = 'present' then 'present'
          when ar.status is not null then 'absent'
          when s.status = 'closed' then 'absent'
          else null
        end,
        'marked_at', ar.marked_at,
        'detected', coalesce(d.presence_state = 'detected', false)
      )
      order by s.starts_at desc
    ),
    '[]'::jsonb
  )
  into v_result
  from public.class_sessions s
  join public.courses c
    on c.id = s.course_id
  join public.course_enrollments e
    on e.course_id = c.id
   and e.student_id = v_user.id
   and s.starts_at >= e.enrolled_at - interval '15 minutes'
  left join public.attendance_records ar
    on ar.session_id = s.id
   and ar.student_id = v_user.id
  left join public.session_device_detections d
    on d.session_id = s.id
   and d.student_id = v_user.id
  where (s.starts_at at time zone v_tz)::date = (now() at time zone v_tz)::date;

  return v_result;
end;
$$;

revoke all on function public.get_student_today_activity() from public, anon;
grant execute on function public.get_student_today_activity() to authenticated;

-- 6. Latest: 202612040002_smart_attend_two_status.sql
create or replace function public.get_attendance_sheet(p_course_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_settings public.settings%rowtype;
  v_sessions jsonb := '[]'::jsonb;
  v_rows jsonb := '[]'::jsonb;
  v_session record;
  v_student record;
  v_status text;
  v_statuses jsonb;
  v_present integer;
  v_absent integer;
  v_student_total integer;
  v_percentage numeric;
begin
  if not public.is_admin() and not public.is_course_teacher(p_course_id) then
    raise exception 'You do not own this course.';
  end if;

  select * into v_settings from public.settings where id = 1;

  for v_session in
    select * from public.class_sessions
    where course_id = p_course_id and status = 'closed'
    order by starts_at
  loop
    v_sessions := v_sessions || jsonb_build_array(jsonb_build_object(
      'id', v_session.id,
      'starts_at', v_session.starts_at,
      'status', v_session.status,
      'short_id', v_session.short_id
    ));
  end loop;

  for v_student in
    select u.id, u.student_id, u.full_name, e.enrolled_at
    from public.course_enrollments e
    join public.users u on u.id = e.student_id
    where e.course_id = p_course_id
    order by u.student_id
  loop
    v_statuses := '{}'::jsonb;
    v_present := 0;
    v_student_total := 0;

    for v_session in
      select id, starts_at from public.class_sessions
      where course_id = p_course_id and status = 'closed'
      order by starts_at
    loop
      if v_session.starts_at < v_student.enrolled_at - interval '15 minutes' then
        continue;
      end if;
      v_student_total := v_student_total + 1;
      select status into v_status from public.attendance_records
      where session_id = v_session.id and student_id = v_student.id;
      v_statuses := v_statuses || jsonb_build_object(
        v_session.id::text,
        case when v_status = 'present' then 'present' else 'absent' end
      );
      if v_status = 'present' then v_present := v_present + 1; end if;
    end loop;

    v_absent := greatest(v_student_total - v_present, 0);
    v_percentage := case when v_student_total = 0 then 0
      else round((v_present::numeric / v_student_total) * 100, 2)
    end;

    v_rows := v_rows || jsonb_build_array(jsonb_build_object(
      'student_id', v_student.id,
      'student_code', v_student.student_id,
      'full_name', v_student.full_name,
      'statuses', v_statuses,
      'present_count', v_present,
      'absent_count', v_absent,
      'percentage', v_percentage,
      'at_risk', v_student_total > 0 and v_percentage < coalesce(v_settings.attendance_threshold, 75)
    ));
  end loop;

  return jsonb_build_object(
    'course', public.course_json(p_course_id),
    'sessions', v_sessions,
    'rows', v_rows,
    'threshold', coalesce(v_settings.attendance_threshold, 75)
  );
end;
$$;

-- 7. Latest: 202612070004_phase1_session_secret_and_ble_cleanup.sql
create or replace function public.session_json(p_session_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select to_jsonb(s) || jsonb_build_object(
    'courses', jsonb_build_object('code', c.code, 'title', c.title),
    'present_count', (
      select count(*) from public.attendance_records a
      where a.session_id = s.id and a.status = 'present'
    ),
    'absent_count', greatest(
      (select count(*) from public.course_enrollments e
       where e.course_id = s.course_id
         and s.starts_at >= e.enrolled_at - interval '15 minutes')
      - (select count(*) from public.attendance_records a
         where a.session_id = s.id and a.status = 'present'),
      0
    ),
    'enrolled_count', (
      select count(*) from public.course_enrollments e
      where e.course_id = s.course_id
        and s.starts_at >= e.enrolled_at - interval '15 minutes'
    )
  )
  from public.class_sessions s
  join public.courses c on c.id = s.course_id
  where s.id = p_session_id;
$$;

-- 8. Latest: 202612070001_server_location_verification.sql
create or replace function public.get_session_detection_roster(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_entries jsonb;
  v_detected integer;
  v_uncertain integer;
  v_undetected integer;
  v_offline integer;
  v_present integer;
  v_absent integer;
begin
  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_session.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this session.';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'student_id', u.id,
    'student_code', u.student_id,
    'full_name', u.full_name,
    'status', a.status,
    'marked_at', a.marked_at,
    'detected_at', d.detected_at,
    'method', coalesce(a.method, d.positioning_method, ''),
    'presence_state', coalesce(d.presence_state, 'offline'),
    'positioning_method', coalesce(d.positioning_method, ''),
    'confidence_score', coalesce(d.confidence_score, 0),
    'teacher_decision', coalesce(d.teacher_decision, 'pending'),
    'is_device_bound', (dv.id is not null and dv.status = 'approved')
  ) order by u.student_id), '[]'::jsonb)
  into v_entries
  from public.course_enrollments e
  join public.users u on u.id = e.student_id
  left join public.devices dv on dv.user_id = u.id
  left join public.session_device_detections d
    on d.session_id = p_session_id and d.student_id = e.student_id
  left join public.attendance_records a
    on a.session_id = p_session_id and a.student_id = e.student_id
  where e.course_id = v_session.course_id
    and v_session.starts_at >= e.enrolled_at - interval '15 minutes';

  select
    count(*) filter (where d.presence_state = 'detected'),
    count(*) filter (where d.presence_state = 'uncertain'),
    count(*) filter (where d.presence_state = 'undetected'),
    count(*) filter (where d.id is null or d.presence_state = 'offline')
  into v_detected, v_uncertain, v_undetected, v_offline
  from public.course_enrollments e
  left join public.session_device_detections d
    on d.session_id = p_session_id and d.student_id = e.student_id
  where e.course_id = v_session.course_id
    and v_session.starts_at >= e.enrolled_at - interval '15 minutes';

  select count(*) filter (where a.status = 'present')
  into v_present
  from public.attendance_records a
  where a.session_id = p_session_id;

  v_absent := greatest(
    (select count(*) from public.course_enrollments e
     where e.course_id = v_session.course_id
       and v_session.starts_at >= e.enrolled_at - interval '15 minutes')
      - v_present,
    0
  );

  return jsonb_build_object(
    'session', public.session_json(p_session_id),
    'entries', v_entries,
    'present_count', v_present,
    'absent_count', v_absent,
    'detected_count', v_detected,
    'uncertain_count', v_uncertain,
    'undetected_count', v_undetected,
    'offline_count', v_offline
  );
end;
$$;

-- 9. Latest: 202612020001_initial_schema.sql
create or replace function public.get_live_roster(p_session_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_entries jsonb;
  v_present integer;
  v_late integer;
  v_absent integer;
begin
  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_session.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this session.';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'student_id', u.id,
    'student_code', u.student_id,
    'full_name', u.full_name,
    'status', a.status,
    'marked_at', a.marked_at,
    'rssi', a.rssi,
    'method', a.method
  ) order by u.student_id), '[]'::jsonb)
  into v_entries
  from public.course_enrollments e
  join public.users u on u.id = e.student_id
  left join public.attendance_records a
    on a.session_id = p_session_id and a.student_id = e.student_id
  where e.course_id = v_session.course_id
    and v_session.starts_at >= e.enrolled_at - interval '15 minutes';

  select count(*) filter (where a.status = 'present'),
         count(*) filter (where a.status = 'late')
  into v_present, v_late
  from public.attendance_records a
  where a.session_id = p_session_id;

  v_absent := greatest(
    (select count(*) from public.course_enrollments e
     where e.course_id = v_session.course_id
       and v_session.starts_at >= e.enrolled_at - interval '15 minutes')
      - v_present - v_late,
    0
  );

  return jsonb_build_object(
    'session', public.session_json(p_session_id),
    'entries', v_entries,
    'present_count', v_present,
    'late_count', v_late,
    'absent_count', v_absent
  );
end;
$$;

-- ===========================================================================
-- A.last) One-time backfill: heal enrollments for every existing active student
-- ===========================================================================

do $$
declare
  v_student record;
begin
  for v_student in
    select id
    from public.users
    where role = 'student'
      and status = 'active'
  loop
    perform public.sync_student_enrollments(v_student.id);
  end loop;
end;
$$;
