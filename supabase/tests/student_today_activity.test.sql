-- pgTAP tests for public.get_student_today_activity()
-- Run with: supabase test db

begin;
select plan(6);

do $$
declare
  v_dept uuid := gen_random_uuid();
  v_sem uuid := gen_random_uuid();
  v_term uuid := gen_random_uuid();
  v_teacher uuid := gen_random_uuid();
  v_s1 uuid := gen_random_uuid();
  v_s2 uuid := gen_random_uuid();
  v_c_enrolled uuid := gen_random_uuid();
  v_c_other uuid := gen_random_uuid();
  v_open_session uuid := gen_random_uuid();
  v_closed_norec uuid := gen_random_uuid();
  v_yesterday_session uuid := gen_random_uuid();
  v_other_course_session uuid := gen_random_uuid();
  v_payload jsonb;
begin
  insert into public.departments(id, name, code) values (v_dept, 'Recent Dept', 'RCD');
  insert into public.semesters(id, number, name) values (v_sem, 97, 'Sem 97');
  insert into public.academic_terms(id, name) values (v_term, '2026-Recent');

  insert into auth.users(id, email) values
    (v_teacher, 't-recent@test.local'),
    (v_s1, 's1-recent@test.local'),
    (v_s2, 's2-recent@test.local');

  insert into public.users(id, role, status, full_name, teacher_id, department_id, email)
  values (v_teacher, 'teacher', 'active', 'Teacher Recent', 'T-REC', v_dept, 't-recent@test.local');

  insert into public.users(id, role, status, full_name, student_id, department_id, current_semester_id, email)
  values
    (v_s1, 'student', 'active', 'Student One', 'REC-001', v_dept, v_sem, 's1-recent@test.local'),
    (v_s2, 'student', 'active', 'Student Two', 'REC-002', v_dept, v_sem, 's2-recent@test.local');

  insert into public.courses(id, teacher_id, code, title, department_id, semester_id, term_id, section, room, schedule)
  values
    (v_c_enrolled, v_teacher, 'REC101', 'Enrolled Course', v_dept, v_sem, v_term, 'A', '301', 'Mon 10:00'),
    (v_c_other, v_teacher, 'REC999', 'Other Course', v_dept, v_sem, v_term, 'A', '302', 'Mon 12:00');

  -- Only s1 enrolled in REC101; only s2 enrolled in REC999
  insert into public.course_enrollments(course_id, student_id)
  values
    (v_c_enrolled, v_s1),
    (v_c_other, v_s2);

  -- Today open session (s1 detected, s2 has unrelated record in other session)
  insert into public.class_sessions(id, course_id, teacher_id, short_id, starts_at, ends_at, status)
  values (v_open_session, v_c_enrolled, v_teacher, 9101, now(), now() + interval '40 minutes', 'open');

  -- Today closed session with NO attendance_records row for s1 -> should map to 'absent'
  insert into public.class_sessions(id, course_id, teacher_id, short_id, starts_at, ends_at, closed_at, status)
  values (v_closed_norec, v_c_enrolled, v_teacher, 9102, now() - interval '2 hours', now() - interval '1 hour', now() - interval '1 hour', 'closed');

  -- Yesterday session -> must NOT appear
  insert into public.class_sessions(id, course_id, teacher_id, short_id, starts_at, ends_at, closed_at, status)
  values (v_yesterday_session, v_c_enrolled, v_teacher, 9103, now() - interval '1 day', now() - interval '23 hours', now() - interval '23 hours', 'closed');

  -- Today session in unenrolled course -> must NOT appear for s1
  insert into public.class_sessions(id, course_id, teacher_id, short_id, starts_at, ends_at, status)
  values (v_other_course_session, v_c_other, v_teacher, 9104, now(), now() + interval '40 minutes', 'open');

  insert into public.session_device_detections(session_id, student_id, presence_state, positioning_method, confidence_score)
  values
    (v_open_session, v_s1, 'detected', 'wifi_rtt', 0.90),
    (v_other_course_session, v_s2, 'detected', 'wifi_rtt', 0.92);

  insert into public.attendance_records(session_id, student_id, status, marked_at, method, is_manual)
  values (v_other_course_session, v_s2, 'present', now(), 'manual', true);

  perform set_config('request.jwt.claims', json_build_object('sub', v_s1::text, 'role', 'authenticated')::text, true);
  v_payload := public.get_student_today_activity();

  perform set_config('test.payload', v_payload::text, true);
  perform set_config('test.open_id', v_open_session::text, true);
  perform set_config('test.closed_id', v_closed_norec::text, true);
end $$;

select is(jsonb_array_length(current_setting('test.payload')::jsonb), 2, 'returns exactly 2 today sessions for enrolled course');

select is(
  (select elem->>'session_id' from jsonb_array_elements(current_setting('test.payload')::jsonb) elem where elem->>'session_id' = current_setting('test.open_id')),
  current_setting('test.open_id'),
  'today open session is included'
);

select is(
  (select elem->>'detected' from jsonb_array_elements(current_setting('test.payload')::jsonb) elem where elem->>'session_id' = current_setting('test.open_id')),
  'true',
  'open session reflects detected=true for caller'
);

select is(
  (select (elem->>'student_status') is null from jsonb_array_elements(current_setting('test.payload')::jsonb) elem where elem->>'session_id' = current_setting('test.open_id')),
  true,
  'open session with no attendance_records row has null student_status'
);

select is(
  (select elem->>'student_status' from jsonb_array_elements(current_setting('test.payload')::jsonb) elem where elem->>'session_id' = current_setting('test.closed_id')),
  'absent',
  'closed session with no attendance_records row maps to absent'
);

select is(
  (select count(*) = 0 from jsonb_array_elements(current_setting('test.payload')::jsonb) elem where elem->>'course_code' = 'REC999'),
  true,
  'other student / unenrolled course never appears'
);

select * from finish();
rollback;
