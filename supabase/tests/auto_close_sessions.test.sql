-- pgTAP tests for public.auto_close_expired_sessions()
-- Run with: supabase test db

begin;
select plan(7);

do $$
declare
  v_dept uuid := gen_random_uuid();
  v_sem uuid := gen_random_uuid();
  v_term uuid := gen_random_uuid();
  v_teacher uuid := gen_random_uuid();
  v_s_detected uuid := gen_random_uuid();
  v_s_absent uuid := gen_random_uuid();
  v_s_manual uuid := gen_random_uuid();
  v_course uuid := gen_random_uuid();
  v_expired_session uuid := gen_random_uuid();
  v_active_session uuid := gen_random_uuid();
  v_closed_count integer;
begin
  insert into public.departments(id, name, code) values (v_dept, 'AutoClose Dept', 'ACD');
  insert into public.semesters(id, number, name) values (v_sem, 98, 'Sem 98');
  insert into public.academic_terms(id, name) values (v_term, '2026-AutoClose');

  insert into auth.users(id, email) values
    (v_teacher, 'teacher-ac@test.local'),
    (v_s_detected, 's1-ac@test.local'),
    (v_s_absent, 's2-ac@test.local'),
    (v_s_manual, 's3-ac@test.local');

  insert into public.users(id, role, status, full_name, teacher_id, department_id, email)
  values (v_teacher, 'teacher', 'active', 'Teacher AC', 'T-AC', v_dept, 'teacher-ac@test.local');

  insert into public.users(id, role, status, full_name, student_id, department_id, current_semester_id, email)
  values
    (v_s_detected, 'student', 'active', 'Detected Student', 'AC-001', v_dept, v_sem, 's1-ac@test.local'),
    (v_s_absent, 'student', 'active', 'Absent Student', 'AC-002', v_dept, v_sem, 's2-ac@test.local'),
    (v_s_manual, 'student', 'active', 'Manual Student', 'AC-003', v_dept, v_sem, 's3-ac@test.local');

  insert into public.courses(id, teacher_id, code, title, department_id, semester_id, term_id, section, room, schedule)
  values (v_course, v_teacher, 'AC101', 'Auto Close Test', v_dept, v_sem, v_term, 'A', '301', 'Sun 10:00');

  insert into public.course_enrollments(course_id, student_id)
  values
    (v_course, v_s_detected),
    (v_course, v_s_absent),
    (v_course, v_s_manual);

  -- Expired open session (ends_at in the past)
  insert into public.class_sessions(id, course_id, teacher_id, short_id, starts_at, ends_at, status)
  values (v_expired_session, v_course, v_teacher, 9001, now() - interval '1 hour', now() - interval '5 minutes', 'open');

  -- Unexpired open session (ends_at in the future)
  insert into public.class_sessions(id, course_id, teacher_id, short_id, starts_at, ends_at, status)
  values (v_active_session, v_course, v_teacher, 9002, now(), now() + interval '30 minutes', 'open');

  -- Detections for expired session: s1 detected, s2 undetected, s3 undetected
  insert into public.session_device_detections(session_id, student_id, presence_state, positioning_method, confidence_score)
  values
    (v_expired_session, v_s_detected, 'detected', 'wifi_rtt', 0.95),
    (v_expired_session, v_s_absent, 'undetected', 'geofence', 0.20),
    (v_expired_session, v_s_manual, 'undetected', 'geofence', 0.15);

  -- Existing manual mark for s3 must be preserved
  insert into public.attendance_records(session_id, student_id, status, marked_at, method, is_manual, override_reason)
  values (v_expired_session, v_s_manual, 'present', now() - interval '10 minutes', 'manual', true, 'Marked by teacher');

  v_closed_count := public.auto_close_expired_sessions();

  perform set_config('test.closed_count', v_closed_count::text, true);
  perform set_config('test.expired_session', v_expired_session::text, true);
  perform set_config('test.active_session', v_active_session::text, true);
  perform set_config('test.s_detected', v_s_detected::text, true);
  perform set_config('test.s_absent', v_s_absent::text, true);
  perform set_config('test.s_manual', v_s_manual::text, true);
end $$;

select is(current_setting('test.closed_count')::integer >= 1, true, 'auto_close_expired_sessions closes expired open session');

select is(
  (select status from public.class_sessions where id = current_setting('test.expired_session')::uuid),
  'closed',
  'expired session status becomes closed'
);

select is(
  (select status from public.class_sessions where id = current_setting('test.active_session')::uuid),
  'open',
  'unexpired open session remains open'
);

select is(
  (select status from public.attendance_records where session_id = current_setting('test.expired_session')::uuid and student_id = current_setting('test.s_detected')::uuid),
  'present',
  'detected student becomes present'
);

select is(
  (select status from public.attendance_records where session_id = current_setting('test.expired_session')::uuid and student_id = current_setting('test.s_absent')::uuid),
  'absent',
  'undetected student becomes absent'
);

select is(
  (select status || ':' || is_manual::text from public.attendance_records where session_id = current_setting('test.expired_session')::uuid and student_id = current_setting('test.s_manual')::uuid),
  'present:true',
  'existing manual mark is kept untouched'
);

select is(
  (select count(*) >= 1 from public.audit_logs where action = 'session_auto_closed' and details->>'session_id' = current_setting('test.expired_session')),
  true,
  'audit_logs records session_auto_closed'
);

select * from finish();
rollback;
