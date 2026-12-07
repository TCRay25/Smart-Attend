-- Smart Attend - Server-side room boundary & building perimeter verification,
-- configurable attendance window, and detection timestamp exposure.

drop function if exists public.start_room_session(uuid, uuid);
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
  v_settings public.settings%rowtype;
  v_room_id uuid;
  v_open record;
  v_start timestamptz;
  v_end timestamptz;
begin
  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if v_course.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this course.';
  end if;

  v_room_id := coalesce(p_room_id, v_course.room_id);
  if v_room_id is not null and not exists (select 1 from public.rooms where id = v_room_id) then
    raise exception 'Selected room not found.';
  end if;

  select * into v_settings from public.settings where id = 1;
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
    course_id, teacher_id, room_id, short_id, session_secret, starts_at, ends_at,
    status, token_ttl_seconds, late_after_minutes, rssi_threshold
  )
  values (
    p_course_id, v_course.teacher_id, v_room_id, 0,
    encode(extensions.gen_random_bytes(16), 'hex'),
    v_start, v_end, 'open',
    30, 0, -70
  )
  returning * into v_session;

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
grant execute on function public.start_room_session(uuid, uuid, timestamptz, timestamptz) to authenticated;

create or replace function public.submit_room_presence_probe(
  p_session_id uuid,
  p_room_id uuid,
  p_presence_state text,
  p_positioning_method text,
  p_confidence_score numeric,
  p_computed_x_m double precision default null,
  p_computed_y_m double precision default null,
  p_distance_from_room_m double precision default null,
  p_signal_summary jsonb default '{}'::jsonb,
  p_device_signature text default '',
  p_client_request_id text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_room public.rooms%rowtype;
  v_building public.buildings%rowtype;
  v_device public.devices%rowtype;
  v_expected_signature text;
  v_verified_state text;
  v_message text;
  v_settings public.settings%rowtype;
  v_lat double precision;
  v_lon double precision;
  v_gps_acc double precision;
  v_dist_m double precision;
  v_inside_rect boolean;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated.';
  end if;

  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_session.status <> 'open' then
    raise exception 'This attendance session is closed.';
  end if;
  if v_session.ends_at is not null and now() > v_session.ends_at then
    raise exception 'The attendance detection window has ended.';
  end if;
  if not exists (
    select 1 from public.course_enrollments
    where course_id = v_session.course_id and student_id = auth.uid()
  ) then
    raise exception 'You are not enrolled in this course.';
  end if;

  if v_session.room_id is not null then
    select * into v_room from public.rooms where id = v_session.room_id;
    if found then
      select * into v_building from public.buildings where id = v_room.building_id;
    end if;
  end if;

  -- Strict room isolation: probe must target the active session's room when set
  if v_session.room_id is not null and p_room_id is not null and v_session.room_id <> p_room_id then
    v_verified_state := 'undetected';
    v_message := 'Detected in a different room; not inside selected classroom.';
  end if;

  select * into v_device from public.devices
  where user_id = auth.uid() and status = 'approved';
  if not found then
    raise exception 'Device is not approved. Bind this phone first.';
  end if;

  v_expected_signature := encode(
    extensions.hmac(
      convert_to(
        p_session_id::text || ':' || coalesce(p_room_id::text, '') || ':' || coalesce(p_client_request_id, ''),
        'UTF8'
      ),
      convert_to(v_device.device_secret, 'UTF8'),
      'sha256'
    ),
    'hex'
  );
  if lower(v_expected_signature) <> lower(coalesce(p_device_signature, '')) then
    raise exception 'Device signature is invalid.';
  end if;

  select * into v_settings from public.settings where id = 1;

  -- Server-side building perimeter check when GPS coordinates are provided
  if v_verified_state is null and v_building.id is not null
     and v_building.latitude <> 0 and v_building.longitude <> 0
     and (p_signal_summary ? 'latitude') and (p_signal_summary ? 'longitude') then
    v_lat := (p_signal_summary->>'latitude')::double precision;
    v_lon := (p_signal_summary->>'longitude')::double precision;
    v_gps_acc := coalesce((p_signal_summary->>'gps_accuracy_m')::double precision, 25.0);
    v_dist_m := 6371000.0 * 2.0 * asin(sqrt(
      power(sin(radians(v_lat - v_building.latitude) / 2.0), 2) +
      cos(radians(v_building.latitude)) * cos(radians(v_lat)) *
      power(sin(radians(v_lon - v_building.longitude) / 2.0), 2)
    ));
    if v_gps_acc <= 35.0 and v_dist_m > (v_building.geofence_radius_m + v_gps_acc) then
      v_verified_state := 'undetected';
      v_message := 'Device is outside the building perimeter (' || round(v_dist_m)::text || 'm away).';
    end if;
  end if;

  -- Server-side floor-plan boundary check when 2D coordinates are provided
  if v_verified_state is null and v_room.id is not null
     and p_computed_x_m is not null and p_computed_y_m is not null then
    v_inside_rect :=
      p_computed_x_m >= v_room.origin_x_m and
      p_computed_x_m <= (v_room.origin_x_m + v_room.width_m) and
      p_computed_y_m >= v_room.origin_y_m and
      p_computed_y_m <= (v_room.origin_y_m + v_room.length_m);
    if not v_inside_rect then
      v_verified_state := 'undetected';
      v_message := 'Reported indoor coordinates are outside the selected classroom boundary.';
    end if;
  end if;

  if v_verified_state is null then
    if p_positioning_method in ('wifi_rtt', 'wifi_fingerprint')
       and p_confidence_score >= coalesce(v_settings.min_confidence_score, 0.65)
       and p_presence_state = 'detected' then
      v_verified_state := 'detected';
      v_message := 'Detected inside selected classroom. Marked Present automatically.';
    elsif p_presence_state = 'undetected' then
      v_verified_state := 'undetected';
      v_message := 'Outside selected classroom boundary.';
    else
      v_verified_state := 'uncertain';
      v_message := 'Room location unknown or uncertain. Not marked Present.';
    end if;
  end if;

  insert into public.session_device_detections (
    session_id, student_id, device_id, presence_state, positioning_method,
    confidence_score, computed_x_m, computed_y_m, distance_from_room_m,
    signal_summary, consent_granted_at, client_request_id, detected_at, teacher_decision
  )
  values (
    p_session_id, auth.uid(), v_device.id, v_verified_state,
    coalesce(p_positioning_method, 'uncalibrated'),
    least(greatest(coalesce(p_confidence_score, 0), 0), 1),
    p_computed_x_m, p_computed_y_m, p_distance_from_room_m,
    coalesce(p_signal_summary, '{}'::jsonb), now(),
    nullif(p_client_request_id, ''), now(),
    case when v_verified_state = 'detected' then 'confirmed' else 'pending' end
  )
  on conflict (session_id, student_id) do update set
    device_id = excluded.device_id,
    presence_state = excluded.presence_state,
    positioning_method = excluded.positioning_method,
    confidence_score = excluded.confidence_score,
    computed_x_m = excluded.computed_x_m,
    computed_y_m = excluded.computed_y_m,
    distance_from_room_m = excluded.distance_from_room_m,
    signal_summary = excluded.signal_summary,
    consent_granted_at = now(),
    detected_at = now(),
    teacher_decision = case
      when excluded.presence_state = 'detected' then 'confirmed'
      else public.session_device_detections.teacher_decision
    end;

  -- Automatically mark Present when validly detected inside the classroom during the active window.
  if v_verified_state = 'detected' and not exists (
    select 1 from public.attendance_records
    where session_id = p_session_id and student_id = auth.uid() and is_manual = true
  ) then
    insert into public.attendance_records (
      session_id, student_id, status, marked_at, method, is_manual
    )
    values (
      p_session_id, auth.uid(), 'present', now(),
      coalesce(nullif(p_positioning_method, ''), 'indoor_location'), false
    )
    on conflict (session_id, student_id) do update set
      status = 'present',
      marked_at = excluded.marked_at,
      method = excluded.method
    where public.attendance_records.is_manual = false;
  end if;

  return jsonb_build_object(
    'status', case when v_verified_state = 'detected' then 'present' else 'absent' end,
    'presence_state', v_verified_state,
    'confidence_score', p_confidence_score,
    'positioning_method', p_positioning_method,
    'message', v_message,
    'duplicate', false
  );
end;
$$;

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
  where e.course_id = v_session.course_id;

  select
    count(*) filter (where d.presence_state = 'detected'),
    count(*) filter (where d.presence_state = 'uncertain'),
    count(*) filter (where d.presence_state = 'undetected'),
    count(*) filter (where d.id is null or d.presence_state = 'offline')
  into v_detected, v_uncertain, v_undetected, v_offline
  from public.course_enrollments e
  left join public.session_device_detections d
    on d.session_id = p_session_id and d.student_id = e.student_id
  where e.course_id = v_session.course_id;

  select count(*) filter (where a.status = 'present')
  into v_present
  from public.attendance_records a
  where a.session_id = p_session_id;

  v_absent := greatest(
    (select count(*) from public.course_enrollments where course_id = v_session.course_id)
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
