-- Part 9A verification tests: zone model RPC permissions & behavior
-- Run inside a rolled-back transaction against a migrated Supabase database.

begin;

do $$
declare
  v_teacher_id uuid;
  v_student_id uuid;
  v_course_id uuid;
  v_session jsonb;
  v_session_id uuid;
  v_ble_id text;
  v_open jsonb;
  v_entry jsonb;
  v_err text;
begin
  select id into v_teacher_id from public.users where role = 'teacher' and status = 'active' limit 1;
  select id into v_student_id from public.users where role = 'student' and status = 'active' limit 1;
  select id into v_course_id from public.courses where teacher_id = v_teacher_id and is_active = true limit 1;

  if v_teacher_id is null or v_student_id is null or v_course_id is null then
    raise notice 'Skipping Part 9A SQL assertions because seed teacher/student/course rows are absent.';
    return;
  end if;

  -- Close any existing open sessions for the test course
  update public.class_sessions
  set status = 'closed', closed_at = now()
  where course_id = v_course_id and status = 'open';

  -- Ensure student is enrolled before session start
  insert into public.course_enrollments (course_id, student_id, source, enrolled_at)
  values (v_course_id, v_student_id, 'semester', now() - interval '1 day')
  on conflict (course_id, student_id) do update set enrolled_at = now() - interval '1 day';

  -- 1. Student cannot call start_zone_session
  perform set_config('request.jwt.claim.sub', v_student_id::text, true);
  begin
    perform public.start_zone_session(v_course_id, 'medium', 45, '{"lat":23.0184,"lon":89.8324,"accuracy":8}'::jsonb);
    raise exception 'Expected student start_zone_session to fail';
  exception when others then
    v_err := sqlerrm;
    if v_err not ilike '%teacher%' then
      raise exception 'Unexpected error for student start_zone_session: %', v_err;
    end if;
  end;

  -- 2. Owning teacher starts zone session; generates 16-hex anchor_ble_id
  perform set_config('request.jwt.claim.sub', v_teacher_id::text, true);
  v_session := public.start_zone_session(
    v_course_id,
    'small',
    45,
    '{"lat":23.0184,"lon":89.8324,"accuracy":6,"wifi":[{"bssid":"aa:bb:cc:dd:ee:01","rssi":-55}]}'::jsonb
  );
  v_session_id := (v_session ->> 'id')::uuid;
  v_ble_id := v_session ->> 'anchor_ble_id';
  if length(coalesce(v_ble_id, '')) <> 16 then
    raise exception 'Expected 16-hex anchor_ble_id, got %', v_ble_id;
  end if;

  -- 3. Duplicate open session for same course is blocked
  begin
    perform public.start_zone_session(v_course_id, 'small', 45, '{}'::jsonb);
    raise exception 'Expected duplicate open session to fail';
  exception when others then
    v_err := sqlerrm;
    if v_err not ilike '%open session%' then
      raise exception 'Unexpected error for duplicate open session: %', v_err;
    end if;
  end;

  -- 4. refresh_session_anchor stores history for owning teacher
  perform public.refresh_session_anchor(
    v_session_id,
    '{"lat":23.01845,"lon":89.83245,"accuracy":5,"wifi":[{"bssid":"aa:bb:cc:dd:ee:01","rssi":-54}]}'::jsonb
  );
  if (select count(*) from public.session_anchor_history where session_id = v_session_id) < 2 then
    raise exception 'Expected at least 2 anchor history rows after refresh';
  end if;

  -- 5. Student get_my_open_sessions returns session WITHOUT anchor coords or Wi-Fi
  perform set_config('request.jwt.claim.sub', v_student_id::text, true);
  v_open := public.get_my_open_sessions();
  if jsonb_array_length(v_open) < 1 then
    raise exception 'Expected at least 1 open session for enrolled student';
  end if;
  v_entry := v_open -> 0;
  if (v_entry ? 'anchor_lat') or (v_entry ? 'anchor_lon') or (v_entry ? 'anchor_wifi') then
    raise exception 'get_my_open_sessions leaked anchor coordinates or Wi-Fi: %', v_entry;
  end if;

  -- 6. record_presence_result is NOT executable by authenticated role
  if has_function_privilege(
    'authenticated',
    'public.record_presence_result(uuid,uuid,uuid,text,text,numeric,double precision,double precision,double precision,jsonb,text,boolean)',
    'EXECUTE'
  ) then
    raise exception 'authenticated must NOT have EXECUTE on record_presence_result';
  end if;
end $$;

rollback;
