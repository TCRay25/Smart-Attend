-- pgTAP tests for Phase 1 & Phase 2 server-side presence verification
-- Run with: supabase test db

begin;
select plan(9);

-- 1. session_secrets is not readable by authenticated role
select is(
  has_table_privilege('authenticated', 'public.session_secrets', 'SELECT'),
  false,
  'authenticated role cannot SELECT from public.session_secrets'
);

-- 2. class_sessions no longer exposes session_secret column
select hasnt_column(
  'public',
  'class_sessions',
  'session_secret',
  'class_sessions must not have session_secret column'
);

-- 3. Legacy client-trusted submit_room_presence_probe is revoked from authenticated
select is(
  has_function_privilege(
    'authenticated',
    'public.submit_room_presence_probe(uuid, uuid, text, text, numeric, double precision, double precision, double precision, jsonb, text, text)',
    'EXECUTE'
  ),
  false,
  'authenticated cannot execute legacy submit_room_presence_probe'
);

-- 4. record_verified_presence is revoked from authenticated and granted to service_role
select is(
  has_function_privilege(
    'authenticated',
    'public.record_verified_presence(uuid, uuid, uuid, text, text, numeric, double precision, double precision, double precision, jsonb, text)',
    'EXECUTE'
  ),
  false,
  'authenticated cannot execute record_verified_presence directly'
);

select is(
  has_function_privilege(
    'service_role',
    'public.record_verified_presence(uuid, uuid, uuid, text, text, numeric, double precision, double precision, double precision, jsonb, text)',
    'EXECUTE'
  ),
  true,
  'service_role can execute record_verified_presence'
);

-- 5. Setup test fixtures for RPC behavior checks
do $$
declare
  v_dept uuid := gen_random_uuid();
  v_sem uuid := gen_random_uuid();
  v_term uuid := gen_random_uuid();
  v_teacher uuid := gen_random_uuid();
  v_student uuid := gen_random_uuid();
  v_outsider uuid := gen_random_uuid();
  v_device uuid := gen_random_uuid();
  v_course uuid := gen_random_uuid();
  v_session uuid := gen_random_uuid();
  v_closed_session uuid := gen_random_uuid();
begin
  insert into public.departments(id, name, code) values (v_dept, 'Test Dept', 'TST');
  insert into public.semesters(id, number, name) values (v_sem, 99, 'Sem 99');
  insert into public.academic_terms(id, name) values (v_term, '2026-Test');

  insert into auth.users(id, email) values
    (v_teacher, 't-pgtap@test.local'),
    (v_student, 's-pgtap@test.local'),
    (v_outsider, 'o-pgtap@test.local');

  insert into public.users(id, role, status, full_name, teacher_id, department_id, email)
  values (v_teacher, 'teacher', 'active', 'Prof Test', 'T-PGTAP', v_dept, 't-pgtap@test.local');

  insert into public.users(id, role, status, full_name, student_id, department_id, current_semester_id, email)
  values
    (v_student, 'student', 'active', 'Student Enrolled', 'S-PGTAP-1', v_dept, v_sem, 's-pgtap@test.local'),
    (v_outsider, 'student', 'active', 'Student Outsider', 'S-PGTAP-2', v_dept, v_sem, 'o-pgtap@test.local');

  insert into public.devices(id, user_id, fingerprint_hash, device_secret, status)
  values (v_device, v_student, 'fp-pgtap', 'sec-pgtap', 'approved');

  insert into public.courses(id, code, title, department_id, semester_id, term_id, teacher_id)
  values (v_course, 'TST-101', 'Test Course', v_dept, v_sem, v_term, v_teacher);

  insert into public.course_enrollments(course_id, student_id) values (v_course, v_student);

  insert into public.class_sessions(id, course_id, teacher_id, short_id, starts_at, ends_at, status)
  values
    (v_session, v_course, v_teacher, 1, now(), now() + interval '1 hour', 'open'),
    (v_closed_session, v_course, v_teacher, 2, now() - interval '2 hours', now() - interval '1 hour', 'closed');

  perform set_config('test.student_id', v_student::text, true);
  perform set_config('test.outsider_id', v_outsider::text, true);
  perform set_config('test.device_id', v_device::text, true);
  perform set_config('test.session_id', v_session::text, true);
  perform set_config('test.closed_session_id', v_closed_session::text, true);
end $$;

-- 6. Valid verified presence marks student Present automatically
select is(
  (public.record_verified_presence(
    current_setting('test.student_id')::uuid,
    current_setting('test.session_id')::uuid,
    current_setting('test.device_id')::uuid,
    'detected', 'wifi_rtt', 0.92, 5.0, 5.0, 0.0, '{}'::jsonb, 'nonce-unique-001'
  )->>'status'),
  'present',
  'valid server-verified presence marks student present'
);

-- 7. Replayed nonce is rejected
select throws_ok(
  $$
  select public.record_verified_presence(
    current_setting('test.student_id')::uuid,
    current_setting('test.session_id')::uuid,
    current_setting('test.device_id')::uuid,
    'detected', 'wifi_rtt', 0.92, 5.0, 5.0, 0.0, '{}'::jsonb, 'nonce-unique-001'
  );
  $$,
  '23505',
  null,
  'replayed nonce is rejected with unique_violation'
);

-- 8. Non-enrolled student is rejected
select throws_ok(
  $$
  select public.record_verified_presence(
    current_setting('test.outsider_id')::uuid,
    current_setting('test.session_id')::uuid,
    current_setting('test.device_id')::uuid,
    'detected', 'wifi_rtt', 0.92, 5.0, 5.0, 0.0, '{}'::jsonb, 'nonce-unique-002'
  );
  $$,
  null,
  'Student is not enrolled in this course.',
  'non-enrolled student is rejected'
);

-- 9. Closed session is rejected
select throws_ok(
  $$
  select public.record_verified_presence(
    current_setting('test.student_id')::uuid,
    current_setting('test.closed_session_id')::uuid,
    current_setting('test.device_id')::uuid,
    'detected', 'wifi_rtt', 0.92, 5.0, 5.0, 0.0, '{}'::jsonb, 'nonce-unique-003'
  );
  $$,
  null,
  'This attendance session is closed.',
  'closed session is rejected'
);

select * from finish();
rollback;
