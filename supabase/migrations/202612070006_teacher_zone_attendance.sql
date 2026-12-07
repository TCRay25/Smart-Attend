-- Teacher-Location Zone Attendance Migration
-- Additive only: preserves all existing tables, columns, and RPCs.

-- 1. Extend class_sessions with teacher-location zone anchor fields
alter table public.class_sessions
  add column if not exists anchor_lat double precision,
  add column if not exists anchor_lon double precision,
  add column if not exists anchor_accuracy_m double precision,
  add column if not exists anchor_wifi jsonb not null default '[]'::jsonb,
  add column if not exists zone_size text,
  add column if not exists zone_radius_m double precision,
  add column if not exists anchor_updated_at timestamptz,
  add column if not exists ble_beacon_id text;

alter table public.class_sessions
  drop constraint if exists class_sessions_zone_size_check;

alter table public.class_sessions
  add constraint class_sessions_zone_size_check
  check (zone_size is null or zone_size in ('small', 'medium', 'large'));

-- Ensure room_id is optional for zone-based sessions without removing the column
alter table public.class_sessions
  alter column room_id drop not null;

-- 2. Periodic anchor refresh history table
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

drop policy if exists session_anchor_history_read on public.session_anchor_history;
create policy session_anchor_history_read on public.session_anchor_history
  for select using (
    teacher_id = auth.uid()
    or exists (
      select 1 from public.users u where u.id = auth.uid() and u.role = 'admin'
    )
  );

-- 3. Extend attendance_records status & method checks additively
alter table public.attendance_records
  drop constraint if exists attendance_records_status_check;

alter table public.attendance_records
  add constraint attendance_records_status_check
  check (status in ('present', 'absent', 'late', 'excused', 'under_review'));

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
      'zone_fusion',
      'teacher_zone_ble',
      'teacher_zone_wifi',
      'teacher_zone_gps',
      'assisted_manual',
      'manual',
      'roll_call'
    )
  );

-- 4. Attendance appeals table for student absence appeals
create table if not exists public.attendance_appeals (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.class_sessions(id) on delete cascade,
  student_id uuid not null references public.users(id) on delete cascade,
  reason text not null,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  reviewed_by uuid references public.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (session_id, student_id)
);

alter table public.attendance_appeals enable row level security;

drop policy if exists attendance_appeals_read on public.attendance_appeals;
create policy attendance_appeals_read on public.attendance_appeals
  for select using (
    student_id = auth.uid()
    or exists (
      select 1
      from public.class_sessions cs
      where cs.id = attendance_appeals.session_id and cs.teacher_id = auth.uid()
    )
    or exists (
      select 1 from public.users u where u.id = auth.uid() and u.role = 'admin'
    )
  );

-- 5. New RPC: start_zone_session(course_id, zone_size, anchor payload) - room_id optional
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
  from public.course_enrollments
  where course_id = p_course_id;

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

grant execute on function public.start_zone_session(
  uuid, text, jsonb, uuid, timestamptz, timestamptz
) to authenticated;

-- 6. New RPC: refresh_session_anchor(session_id, anchor payload)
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
  select * into v_user from public.users where id = auth.uid();
  if not found or v_user.role not in ('teacher', 'admin') then
    raise exception 'Only teachers or admins can refresh the session anchor.';
  end if;

  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;
  if v_user.role = 'teacher' and v_session.teacher_id <> v_user.id then
    raise exception 'You do not own this session.';
  end if;
  if v_session.status <> 'open' then
    raise exception 'Cannot refresh anchor on a closed session.';
  end if;

  v_lat := coalesce(
    nullif(p_anchor ->> 'latitude', '')::double precision,
    v_session.anchor_lat
  );
  v_lon := coalesce(
    nullif(p_anchor ->> 'longitude', '')::double precision,
    v_session.anchor_lon
  );
  v_acc := coalesce(
    nullif(p_anchor ->> 'gps_accuracy_m', '')::double precision,
    v_session.anchor_accuracy_m
  );
  v_wifi := case
    when p_anchor ? 'wifi_samples' then coalesce(p_anchor -> 'wifi_samples', '[]'::jsonb)
    else v_session.anchor_wifi
  end;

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
    'anchor_lat', v_session.anchor_lat,
    'anchor_lon', v_session.anchor_lon,
    'anchor_accuracy_m', v_session.anchor_accuracy_m,
    'anchor_updated_at', v_session.anchor_updated_at
  );
end;
$$;

grant execute on function public.refresh_session_anchor(uuid, jsonb) to authenticated;

-- 7. New RPC: submit_attendance_appeal(session_id, reason)
create or replace function public.submit_attendance_appeal(
  p_session_id uuid,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_reason text;
  v_appeal public.attendance_appeals%rowtype;
begin
  v_reason := trim(coalesce(p_reason, ''));
  if length(v_reason) < 3 then
    raise exception 'Please provide a brief reason for your appeal.';
  end if;

  select * into v_session from public.class_sessions where id = p_session_id;
  if not found then
    raise exception 'Session not found.';
  end if;

  if not exists (
    select 1 from public.course_enrollments
    where course_id = v_session.course_id and student_id = auth.uid()
  ) then
    raise exception 'You are not enrolled in this course.';
  end if;

  insert into public.attendance_appeals (session_id, student_id, reason, status)
  values (p_session_id, auth.uid(), v_reason, 'pending')
  on conflict (session_id, student_id) do update set
    reason = excluded.reason,
    status = 'pending',
    created_at = now()
  returning * into v_appeal;

  insert into public.attendance_records (
    session_id, student_id, status, marked_at, method, is_manual
  )
  values (
    p_session_id, auth.uid(), 'under_review', now(), 'manual', false
  )
  on conflict (session_id, student_id) do update set
    status = 'under_review'
  where public.attendance_records.status = 'absent';

  return to_jsonb(v_appeal);
end;
$$;

grant execute on function public.submit_attendance_appeal(uuid, text) to authenticated;
