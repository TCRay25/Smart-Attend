-- Phase 1: Isolate class_sessions.session_secret from client-readable RLS
-- and remove unused legacy BLE token RPCs.

-- 1. Create private session_secrets table with zero client access
create table if not exists public.session_secrets (
  session_id uuid primary key references public.class_sessions(id) on delete cascade,
  session_secret text not null,
  created_at timestamptz not null default now()
);

alter table public.session_secrets enable row level security;
revoke all on public.session_secrets from anon, authenticated;

-- 2. Backfill existing secrets from class_sessions before dropping the column
do $$
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'class_sessions'
      and column_name = 'session_secret'
  ) then
    insert into public.session_secrets (session_id, session_secret)
    select id, session_secret
    from public.class_sessions
    where coalesce(session_secret, '') <> ''
    on conflict (session_id) do nothing;

    alter table public.class_sessions drop column session_secret;
  end if;
end $$;

-- 3. Remove unused legacy BLE RPCs that referenced class_sessions.session_secret
drop function if exists public.get_session_tokens(uuid, integer);
drop function if exists public.submit_ble_checkin(uuid, text, integer, text, text);
drop function if exists public.make_ble_token(text, integer, bigint);
drop function if exists public.start_session(uuid);

-- 4. Update session_json() so it never includes secrets and uses two-status counts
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
      (select count(*) from public.course_enrollments e where e.course_id = s.course_id)
      - (select count(*) from public.attendance_records a where a.session_id = s.id and a.status = 'present'),
      0
    ),
    'enrolled_count', (
      select count(*) from public.course_enrollments e where e.course_id = s.course_id
    )
  )
  from public.class_sessions s
  join public.courses c on c.id = s.course_id
  where s.id = p_session_id;
$$;

-- 5. Update start_room_session to store secrets in public.session_secrets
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
grant execute on function public.start_room_session(uuid, uuid, timestamptz, timestamptz) to authenticated;
