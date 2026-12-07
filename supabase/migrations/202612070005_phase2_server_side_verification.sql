-- Phase 2: Server-side presence verification, nonce replay protection,
-- rate limiting, service-role-only write RPC, and revoking legacy client-trusted RPC.

-- 1. Nonce & rate-limit tracking table (service_role only)
create table if not exists public.presence_nonces (
  nonce text primary key,
  student_id uuid not null references public.users(id) on delete cascade,
  session_id uuid not null references public.class_sessions(id) on delete cascade,
  created_at timestamptz not null default now()
);

create index if not exists presence_nonces_rate_idx
  on public.presence_nonces(student_id, session_id, created_at desc);

alter table public.presence_nonces enable row level security;
revoke all on public.presence_nonces from anon, authenticated;

-- 2. Revoke direct client execution on legacy client-trusted submit_room_presence_probe
revoke execute on function public.submit_room_presence_probe(
  uuid, uuid, text, text, numeric, double precision, double precision, double precision, jsonb, text, text
) from public, anon, authenticated;

-- 3. Service-role-only RPC invoked by the submit-presence Edge Function
create or replace function public.record_verified_presence(
  p_student_id uuid,
  p_session_id uuid,
  p_device_id uuid,
  p_presence_state text,
  p_positioning_method text,
  p_confidence_score numeric,
  p_computed_x_m double precision default null,
  p_computed_y_m double precision default null,
  p_distance_from_room_m double precision default null,
  p_signal_summary jsonb default '{}'::jsonb,
  p_nonce text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session public.class_sessions%rowtype;
  v_recent_count integer;
begin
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
    where course_id = v_session.course_id and student_id = p_student_id
  ) then
    raise exception 'Student is not enrolled in this course.';
  end if;
  if coalesce(trim(p_nonce), '') = '' then
    raise exception 'Nonce is required.';
  end if;

  -- Rate limit: max 6 probes per student per session per 60 seconds
  select count(*) into v_recent_count
  from public.presence_nonces
  where student_id = p_student_id
    and session_id = p_session_id
    and created_at >= now() - interval '60 seconds';
  if v_recent_count >= 6 then
    raise exception 'Rate limit exceeded. Wait before retrying.';
  end if;

  -- Reject replayed nonces via primary key constraint
  insert into public.presence_nonces (nonce, student_id, session_id)
  values (trim(p_nonce), p_student_id, p_session_id);

  insert into public.session_device_detections (
    session_id, student_id, device_id, presence_state, positioning_method,
    confidence_score, computed_x_m, computed_y_m, distance_from_room_m,
    signal_summary, consent_granted_at, client_request_id, detected_at, teacher_decision
  )
  values (
    p_session_id, p_student_id, p_device_id, p_presence_state,
    coalesce(p_positioning_method, 'uncalibrated'),
    least(greatest(coalesce(p_confidence_score, 0), 0), 1),
    p_computed_x_m, p_computed_y_m, p_distance_from_room_m,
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
    where session_id = p_session_id and student_id = p_student_id and is_manual = true
  ) then
    insert into public.attendance_records (
      session_id, student_id, status, marked_at, method, is_manual
    )
    values (
      p_session_id, p_student_id, 'present', now(),
      coalesce(nullif(p_positioning_method, ''), 'indoor_location'), false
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
    'confidence_score', p_confidence_score,
    'positioning_method', p_positioning_method,
    'duplicate', false
  );
end;
$$;

revoke all on function public.record_verified_presence(
  uuid, uuid, uuid, text, text, numeric, double precision, double precision, double precision, jsonb, text
) from public, anon, authenticated;
grant execute on function public.record_verified_presence(
  uuid, uuid, uuid, text, text, numeric, double precision, double precision, double precision, jsonb, text
) to service_role;
