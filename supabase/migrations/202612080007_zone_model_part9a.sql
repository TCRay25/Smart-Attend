-- Part 9A: Teacher-location zone model (database & server verification)
-- Additive only: preserves all existing tables, columns, and RPCs.
-- Does NOT revoke submit_room_presence_probe (reserved for Part 9C).

-- ---------------------------------------------------------------------------
-- 1. Extend class_sessions with anchor_ble_id and ensure zone columns exist
-- ---------------------------------------------------------------------------
alter table public.class_sessions
  add column if not exists zone_size text,
  add column if not exists zone_radius_m double precision,
  add column if not exists anchor_lat double precision,
  add column if not exists anchor_lon double precision,
  add column if not exists anchor_accuracy_m double precision,
  add column if not exists anchor_wifi jsonb not null default '[]'::jsonb,
  add column if not exists anchor_ble_id text,
  add column if not exists anchor_updated_at timestamptz;

alter table public.class_sessions
  drop constraint if exists class_sessions_zone_size_check;

alter table public.class_sessions
  add constraint class_sessions_zone_size_check
  check (zone_size is null or zone_size in ('small', 'medium', 'large'));

-- Keep room_id optional for room-less zone sessions
alter table public.class_sessions
  alter column room_id drop not null;

-- Backfill anchor_ble_id for any existing zone sessions that lack one
update public.class_sessions
set anchor_ble_id = encode(extensions.gen_random_bytes(8), 'hex')
where anchor_ble_id is null
  and zone_size is not null;

-- ---------------------------------------------------------------------------
-- 2. Ensure session_device_detections works cleanly without a room_id
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'session_device_detections'
      and column_name = 'room_id'
      and is_nullable = 'NO'
  ) then
    execute 'alter table public.session_device_detections alter column room_id drop not null';
  end if;
end $$;

-- Allow 'zone_anchor' in attendance_records.method check constraint
alter table public.attendance_records
  drop constraint if exists attendance_records_method_check;

alter table public.attendance_records
  add constraint attendance_records_method_check
  check (
    method in (
      'ble',
      'indoor_location',
      'wifi_rtt',
      'wifi_fingerprint',
      'zone_anchor',
      'zone_fusion',
      'teacher_zone_ble',
      'teacher_zone_wifi',
      'teacher_zone_gps',
      'assisted_manual',
      'manual',
      'roll_call'
    )
  );

-- ---------------------------------------------------------------------------
-- 3. Supporting tables: session_anchor_history, presence_nonces, presence_probe_log
-- ---------------------------------------------------------------------------
create table if not exists public.session_anchor_history (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.class_sessions(id) on delete cascade,
  teacher_id uuid not null references public.users(id),
  anchor_lat double precision,
  anchor_lon double precision,
  anchor_accuracy_m double precision,
  anchor_wifi jsonb not null default '[]'::jsonb,
  captured_at timestamptz not null default now()
);

create index if not exists session_anchor_history_session_idx
  on public.session_anchor_history(session_id, captured_at desc);

alter table public.session_anchor_history enable row level security;

create table if not exists public.presence_nonces (
  nonce text primary key,
  session_id uuid not null references public.class_sessions(id) on delete cascade,
  student_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create index if not exists presence_nonces_rate_idx
  on public.presence_nonces(student_id, session_id, created_at desc);

alter table public.presence_nonces enable row level security;
revoke all on public.presence_nonces from public, anon, authenticated;

create table if not exists public.presence_probe_log (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.class_sessions(id) on delete cascade,
  student_id uuid not null references public.users(id) on delete cascade,
  presence_state text,
  is_offline boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists presence_probe_log_rate_idx
  on public.presence_probe_log(student_id, session_id, created_at desc);

alter table public.presence_probe_log enable row level security;
revoke all on public.presence_probe_log from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. Settings: per-size BLE RSSI thresholds, radii, and score weights
-- ---------------------------------------------------------------------------
alter table public.settings
  add column if not exists zone_ble_rssi_small integer not null default -65,
  add column if not exists zone_ble_rssi_medium integer not null default -72,
  add column if not exists zone_ble_rssi_large integer not null default -78,
  add column if not exists zone_radius_small_m numeric(6, 2) not null default 6.00,
  add column if not exists zone_radius_medium_m numeric(6, 2) not null default 9.00,
  add column if not exists zone_radius_large_m numeric(6, 2) not null default 14.00,
  add column if not exists zone_weight_gps numeric(4, 3) not null default 0.350,
  add column if not exists zone_weight_wifi numeric(4, 3) not null default 0.350,
  add column if not exists zone_weight_ble numeric(4, 3) not null default 0.300;

-- ---------------------------------------------------------------------------
-- 5. RPC: start_zone_session(p_course_id, p_zone_size, p_minutes, p_anchor)
--    Keeps the existing 6-arg start_zone_session and old start functions intact.
-- ---------------------------------------------------------------------------
create or replace function public.start_zone_session(
  p_course_id uuid,
  p_zone_size text,
  p_minutes integer,
  p_anchor jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
  v_course public.courses%rowtype;
  v_settings public.settings%rowtype;
  v_zone text;
  v_minutes integer;
  v_radius double precision;
  v_lat double precision;
  v_lon double precision;
  v_acc double precision;
  v_wifi jsonb;
  v_ble_id text;
  v_session public.class_sessions%rowtype;
  v_enrolled integer;
begin
  select * into v_user from public.users where id = auth.uid() and status = 'active';
  if not found or v_user.role not in ('teacher', 'admin') then
    raise exception 'Only active teachers or admins can start a zone session.';
  end if;

  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if not v_course.is_active then
    raise exception 'This course is closed.';
  end if;
  if v_user.role = 'teacher' and v_course.teacher_id <> v_user.id then
    raise exception 'Only the owning teacher can start a session for this course.';
  end if;

  if exists (
    select 1
    from public.class_sessions cs
    where cs.course_id = p_course_id
      and cs.status = 'open'
      and (cs.ends_at is null or cs.ends_at > now())
  ) then
    raise exception 'An open session already exists for this course.';
  end if;

  v_zone := lower(coalesce(nullif(trim(p_zone_size), ''), 'medium'));
  if v_zone not in ('small', 'medium', 'large') then
    raise exception 'Invalid zone_size. Use small, medium, or large.';
  end if;

  select * into v_settings from public.settings where id = 1;

  v_minutes := coalesce(p_minutes, v_settings.default_session_minutes, 50);
  if v_minutes < 5 or v_minutes > 240 then
    raise exception 'Session duration must be between 5 and 240 minutes.';
  end if;

  v_radius := coalesce(
    nullif((p_anchor ->> 'zone_radius_m')::double precision, 0),
    case v_zone
      when 'small' then coalesce(v_settings.zone_radius_small_m::double precision, 6.0)
      when 'large' then coalesce(v_settings.zone_radius_large_m::double precision, 14.0)
      else coalesce(v_settings.zone_radius_medium_m::double precision, 9.0)
    end
  );

  v_lat := coalesce(
    nullif(p_anchor ->> 'lat', '')::double precision,
    nullif(p_anchor ->> 'latitude', '')::double precision
  );
  v_lon := coalesce(
    nullif(p_anchor ->> 'lon', '')::double precision,
    nullif(p_anchor ->> 'longitude', '')::double precision
  );
  v_acc := coalesce(
    nullif(p_anchor ->> 'accuracy', '')::double precision,
    nullif(p_anchor ->> 'gps_accuracy_m', '')::double precision
  );
  v_wifi := coalesce(
    p_anchor -> 'wifi',
    p_anchor -> 'wifi_samples',
    '[]'::jsonb
  );
  v_ble_id := encode(extensions.gen_random_bytes(8), 'hex');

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
    anchor_ble_id,
    ble_beacon_id,
    anchor_updated_at
  )
  values (
    p_course_id,
    v_course.teacher_id,
    null,
    now(),
    now() + make_interval(mins => v_minutes),
    'open',
    v_lat,
    v_lon,
    v_acc,
    v_wifi,
    v_zone,
    v_radius,
    v_ble_id,
    v_ble_id,
    now()
  )
  returning * into v_session;

  insert into public.session_secrets (session_id, session_secret)
  values (v_session.id, encode(extensions.gen_random_bytes(32), 'hex'))
  on conflict (session_id) do nothing;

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

  perform public.log_audit(
    'zone_session_started',
    jsonb_build_object(
      'session_id', v_session.id,
      'course_id', p_course_id,
      'zone_size', v_zone,
      'zone_radius_m', v_radius,
      'minutes', v_minutes,
      'anchor_ble_id', v_ble_id
    )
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

revoke all on function public.start_zone_session(uuid, text, integer, jsonb) from public, anon;
grant execute on function public.start_zone_session(uuid, text, integer, jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- 6. RPC: refresh_session_anchor(p_session_id, p_anchor jsonb)
-- ---------------------------------------------------------------------------
create or replace function public.refresh_session_anchor(
  p_session_id uuid,
  p_anchor jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
  v_session public.class_sessions%rowtype;
  v_lat double precision;
  v_lon double precision;
  v_acc double precision;
  v_wifi jsonb;
begin
  select * into v_user from public.users where id = auth.uid() and status = 'active';
  if not found or v_user.role not in ('teacher', 'admin') then
    raise exception 'Only active teachers or admins can refresh a session anchor.';
  end if;

  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_user.role = 'teacher' and v_session.teacher_id <> v_user.id then
    raise exception 'You do not own this session.';
  end if;
  if v_session.status <> 'open' then
    raise exception 'Cannot refresh anchor for a closed session.';
  end if;

  v_lat := coalesce(
    nullif(p_anchor ->> 'lat', '')::double precision,
    nullif(p_anchor ->> 'latitude', '')::double precision,
    v_session.anchor_lat
  );
  v_lon := coalesce(
    nullif(p_anchor ->> 'lon', '')::double precision,
    nullif(p_anchor ->> 'longitude', '')::double precision,
    v_session.anchor_lon
  );
  v_acc := coalesce(
    nullif(p_anchor ->> 'accuracy', '')::double precision,
    nullif(p_anchor ->> 'gps_accuracy_m', '')::double precision,
    v_session.anchor_accuracy_m
  );
  v_wifi := coalesce(
    p_anchor -> 'wifi',
    p_anchor -> 'wifi_samples',
    v_session.anchor_wifi,
    '[]'::jsonb
  );

  update public.class_sessions
  set anchor_lat = v_lat,
      anchor_lon = v_lon,
      anchor_accuracy_m = v_acc,
      anchor_wifi = v_wifi,
      anchor_updated_at = now()
  where id = p_session_id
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
    v_session.teacher_id,
    v_lat,
    v_lon,
    v_acc,
    v_wifi,
    now()
  );

  return jsonb_build_object(
    'session_id', v_session.id,
    'anchor_updated_at', v_session.anchor_updated_at,
    'zone_size', v_session.zone_size,
    'zone_radius_m', v_session.zone_radius_m
  );
end;
$$;

revoke all on function public.refresh_session_anchor(uuid, jsonb) from public, anon;
grant execute on function public.refresh_session_anchor(uuid, jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- 7. RPC: get_my_open_sessions()
--    Returns open sessions of enrolled courses for the signed-in student.
--    Respects Part 7 enrolled_at rule; NEVER exposes anchor coords or Wi-Fi.
-- ---------------------------------------------------------------------------
create or replace function public.get_my_open_sessions()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
  v_result jsonb;
begin
  select * into v_user from public.users where id = auth.uid() and status = 'active';
  if not found or v_user.role <> 'student' then
    raise exception 'Active student access is required.';
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'session_id', s.id,
        'course_id', c.id,
        'course_code', c.code,
        'course_title', c.title,
        'zone_size', coalesce(s.zone_size, 'medium'),
        'anchor_ble_id', coalesce(s.anchor_ble_id, s.ble_beacon_id, ''),
        'starts_at', s.starts_at,
        'ends_at', s.ends_at
      )
      order by s.starts_at desc
    ),
    '[]'::jsonb
  )
  into v_result
  from public.course_enrollments e
  join public.courses c on c.id = e.course_id
  join public.class_sessions s on s.course_id = c.id
  where e.student_id = auth.uid()
    and s.status = 'open'
    and (s.ends_at is null or s.ends_at > now())
    and s.starts_at >= e.enrolled_at - interval '15 minutes';

  return v_result;
end;
$$;

revoke all on function public.get_my_open_sessions() from public, anon;
grant execute on function public.get_my_open_sessions() to authenticated;

-- ---------------------------------------------------------------------------
-- 8. Service-role-only RPC: record_presence_result(...)
--    Upserts session_device_detections, enforces nonce replay & 6/min rate limit.
-- ---------------------------------------------------------------------------
create or replace function public.record_presence_result(
  p_student_id uuid,
  p_session_id uuid,
  p_device_id uuid,
  p_presence_state text,
  p_positioning_method text default 'zone_anchor',
  p_confidence_score numeric default 0,
  p_distance_m double precision default null,
  p_computed_x_m double precision default null,
  p_computed_y_m double precision default null,
  p_signal_summary jsonb default '{}'::jsonb,
  p_nonce text default '',
  p_is_offline boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_settings public.settings%rowtype;
  v_recent_count integer;
  v_grace_seconds integer;
  v_method text;
begin
  if p_presence_state not in ('detected', 'uncertain', 'undetected', 'offline') then
    raise exception 'Invalid presence_state.';
  end if;

  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;

  select * into v_settings from public.settings where id = 1;
  v_grace_seconds := coalesce(v_settings.offline_grace_seconds, 300);

  if v_session.status <> 'open' then
    if not p_is_offline or v_session.ends_at is null or now() > v_session.ends_at + make_interval(secs => v_grace_seconds) then
      raise exception 'This attendance session is closed.';
    end if;
  elsif v_session.ends_at is not null then
    if p_is_offline then
      if now() > v_session.ends_at + make_interval(secs => v_grace_seconds) then
        raise exception 'Offline grace window has expired for this session.';
      end if;
    elsif now() > v_session.ends_at then
      raise exception 'The attendance detection window has ended.';
    end if;
  end if;

  -- Verify enrollment respecting Part 7 enrolled_at rule
  if not exists (
    select 1
    from public.course_enrollments e
    where e.course_id = v_session.course_id
      and e.student_id = p_student_id
      and v_session.starts_at >= e.enrolled_at - interval '15 minutes'
  ) then
    raise exception 'Student is not eligible for this session.';
  end if;

  if coalesce(trim(p_nonce), '') = '' then
    raise exception 'Nonce is required.';
  end if;

  -- Rate limit: max 6 probes per student per session per 60 seconds
  select count(*) into v_recent_count
  from public.presence_probe_log
  where student_id = p_student_id
    and session_id = p_session_id
    and created_at >= now() - interval '60 seconds';

  if v_recent_count >= 6 then
    raise exception 'Rate limit exceeded. Maximum 6 probes per minute.';
  end if;

  -- Reject replayed nonces via PK constraint
  insert into public.presence_nonces (nonce, session_id, student_id)
  values (trim(p_nonce), p_session_id, p_student_id);

  insert into public.presence_probe_log (session_id, student_id, presence_state, is_offline)
  values (p_session_id, p_student_id, p_presence_state, coalesce(p_is_offline, false));

  v_method := coalesce(nullif(trim(p_positioning_method), ''), 'zone_anchor');

  insert into public.session_device_detections (
    session_id, student_id, device_id, presence_state, positioning_method,
    confidence_score, computed_x_m, computed_y_m, distance_from_room_m,
    signal_summary, consent_granted_at, client_request_id, detected_at, teacher_decision
  )
  values (
    p_session_id, p_student_id, p_device_id, p_presence_state, v_method,
    least(greatest(coalesce(p_confidence_score, 0), 0), 1),
    p_computed_x_m, p_computed_y_m, p_distance_m,
    coalesce(p_signal_summary, '{}'::jsonb), now(),
    trim(p_nonce), now(),
    case when p_presence_state = 'detected' then 'confirmed' else 'pending' end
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

  if p_presence_state = 'detected' and not exists (
    select 1 from public.attendance_records
    where session_id = p_session_id
      and student_id = p_student_id
      and is_manual = true
  ) then
    insert into public.attendance_records (
      session_id, student_id, status, marked_at, method, is_manual
    )
    values (
      p_session_id, p_student_id, 'present', now(), v_method, false
    )
    on conflict (session_id, student_id) do update set
      status = 'present',
      marked_at = excluded.marked_at,
      method = excluded.method
    where public.attendance_records.is_manual = false;
  end if;

  return jsonb_build_object(
    'status', case when p_presence_state = 'detected' then 'present' else 'absent' end,
    'presence_state', p_presence_state,
    'confidence_score', round(least(greatest(coalesce(p_confidence_score, 0), 0), 1)::numeric, 3),
    'positioning_method', v_method,
    'offline', coalesce(p_is_offline, false),
    'duplicate', false
  );
end;
$$;

revoke all on function public.record_presence_result(
  uuid, uuid, uuid, text, text, numeric, double precision, double precision, double precision, jsonb, text, boolean
) from public, anon, authenticated;
grant execute on function public.record_presence_result(
  uuid, uuid, uuid, text, text, numeric, double precision, double precision, double precision, jsonb, text, boolean
) to service_role;
