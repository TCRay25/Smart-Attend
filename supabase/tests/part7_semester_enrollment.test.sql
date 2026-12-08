-- pgTAP tests for Part 7: Semester-based enrollment, promotion sync,
-- course close guard, late-enrollment fairness, and privilege isolation.
-- Run with: supabase test db

begin;
select plan(14);

-- ---------------------------------------------------------------------------
-- 1. Client roles cannot execute sync_student_enrollments
-- ---------------------------------------------------------------------------
select is(
  has_function_privilege('anon', 'public.sync_student_enrollments(uuid)', 'EXECUTE'),
  false,
  'anon cannot execute sync_student_enrollments'
);

select is(
  has_function_privilege('authenticated', 'public.sync_student_enrollments(uuid)', 'EXECUTE'),
  false,
  'authenticated cannot execute sync_student_enrollments'
);

-- ---------------------------------------------------------------------------
-- Setup fixture users, department, semesters, terms, and courses
-- ---------------------------------------------------------------------------
do $$
declare
  v_dept uuid;
  v_sem1 uuid;
  v_sem2 uuid;
  v_term uuid;
  v_teacher uuid := '00000000-0000-0000-0000-000000007001';
  v_stu_a uuid   := '00000000-0000-0000-0000-000000007002'; -- active, session 2020-21
  v_stu_b uuid   := '00000000-0000-0000-0000-000000007003'; -- active, session 2021-22
  v_stu_pend uuid := '00000000-0000-0000-0000-000000007004'; -- pending -> approved later
  v_stu_susp uuid := '00000000-0000-0000-0000-000000007005'; -- suspended
  v_stu_late uuid := '00000000-0000-0000-0000-000000007006'; -- enrolled after closed session
  v_c_sem1_hist uuid := '00000000-0000-0000-0000-000000007101';
  v_c_sem1_nohist uuid := '00000000-0000-0000-0000-000000007102';
  v_c_sem1_manual uuid := '00000000-0000-0000-0000-000000007103';
  v_c_sem2_active uuid := '00000000-0000-0000-0000-000000007104';
  v_c_sem2_closed uuid := '00000000-0000-0000-0000-000000007105';
  v_old_session uuid := '00000000-0000-0000-0000-000000007201';
begin
  select id into v_dept from public.departments where code = 'CSE' limit 1;
  select id into v_sem1 from public.semesters where number = 1 limit 1;
  select id into v_sem2 from public.semesters where number = 2 limit 1;
  select id into v_term from public.academic_terms limit 1;

  -- Seed auth.users stubs for FK satisfaction
  insert into auth.users (id, email)
  values
    (v_teacher, 'p7_teacher@test.local'),
    (v_stu_a, 'p7_a@test.local'),
    (v_stu_b, 'p7_b@test.local'),
    (v_stu_pend, 'p7_pend@test.local'),
    (v_stu_susp, 'p7_susp@test.local'),
    (v_stu_late, 'p7_late@test.local')
  on conflict (id) do nothing;

  insert into public.users (id, role, status, full_name, teacher_id, department_id, email)
  values (v_teacher, 'teacher', 'active', 'Prof Part7', 'T-P7', v_dept, 'p7_teacher@test.local')
  on conflict (id) do nothing;

  -- Create courses in Semester 1 & Semester 2
  insert into public.courses (id, teacher_id, code, title, department_id, semester_id, term_id, section, is_active)
  values
    (v_c_sem1_hist, v_teacher, 'P7-101', 'Sem1 With History', v_dept, v_sem1, v_term, 'A', true),
    (v_c_sem1_nohist, v_teacher, 'P7-102', 'Sem1 No History', v_dept, v_sem1, v_term, 'A', true),
    (v_c_sem1_manual, v_teacher, 'P7-103', 'Sem1 Manual', v_dept, v_sem1, v_term, 'A', true),
    (v_c_sem2_active, v_teacher, 'P7-201', 'Sem2 Active', v_dept, v_sem2, v_term, 'A', true),
    (v_c_sem2_closed, v_teacher, 'P7-202', 'Sem2 Closed', v_dept, v_sem2, v_term, 'A', false);

  -- Insert active students with DIFFERENT session_label in the SAME semester
  insert into public.users (id, role, status, full_name, student_id, department_id, current_semester_id, session_label, email)
  values
    (v_stu_a, 'student', 'active', 'Student A', 'P7-001', v_dept, v_sem1, '2020-21', 'p7_a@test.local'),
    (v_stu_b, 'student', 'active', 'Student B', 'P7-002', v_dept, v_sem1, '2021-22', 'p7_b@test.local'),
    (v_stu_pend, 'student', 'pending', 'Student Pending', 'P7-003', v_dept, v_sem1, '2021-22', 'p7_pend@test.local'),
    (v_stu_susp, 'student', 'suspended', 'Student Suspended', 'P7-004', v_dept, v_sem1, '2021-22', 'p7_susp@test.local');

  -- Backdate stu_a & stu_b enrollment for P7-101 so a closed session 2 days ago counts for them
  update public.course_enrollments
  set enrolled_at = now() - interval '5 days'
  where course_id = v_c_sem1_hist and student_id in (v_stu_a, v_stu_b);

  -- Mark stu_a's enrollment in P7-103 as manual so promotion keeps it even with no history
  update public.course_enrollments
  set source = 'manual'
  where course_id = v_c_sem1_manual and student_id = v_stu_a;

  -- Create a closed session 2 days ago in P7-101 and record stu_a present
  insert into public.class_sessions (id, course_id, teacher_id, short_id, starts_at, ends_at, closed_at, status)
  values (
    v_old_session, v_c_sem1_hist, v_teacher, 701,
    now() - interval '2 days', now() - interval '2 days' + interval '50 minutes',
    now() - interval '2 days' + interval '50 minutes', 'closed'
  );

  insert into public.attendance_records (session_id, student_id, status, marked_at, method, is_manual)
  values (v_old_session, v_stu_a, 'present', now() - interval '2 days', 'indoor_location', false);

  -- Now insert a late-enrolling student (enrolled_at = now(), AFTER the closed session 2 days ago)
  insert into public.users (id, role, status, full_name, student_id, department_id, current_semester_id, session_label, email)
  values (v_stu_late, 'student', 'active', 'Student Late', 'P7-005', v_dept, v_sem1, '2021-22', 'p7_late@test.local');
end;
$$;

-- 2. Two students with different session_label in same semester are enrolled in same course
select is(
  (select count(*)::integer from public.course_enrollments
   where course_id = '00000000-0000-0000-0000-000000007101'
     and student_id in ('00000000-0000-0000-0000-000000007002', '00000000-0000-0000-0000-000000007003')),
  2,
  'students with different session_label in same semester are both enrolled'
);

-- 3. Pending & suspended students are NOT enrolled
select is(
  (select count(*)::integer from public.course_enrollments
   where student_id in ('00000000-0000-0000-0000-000000007004', '00000000-0000-0000-0000-000000007005')),
  0,
  'pending and suspended students are not auto-enrolled'
);

-- 4. Approving a pending student later triggers automatic enrollment
update public.users
set status = 'active'
where id = '00000000-0000-0000-0000-000000007004';

select ok(
  exists (
    select 1 from public.course_enrollments
    where course_id = '00000000-0000-0000-0000-000000007101'
      and student_id = '00000000-0000-0000-0000-000000007004'
      and source = 'semester'
  ),
  'pending student is auto-enrolled with source=semester when approved'
);

-- 5. Late enrollment fairness: student enrolled AFTER closed session has 0 total sessions & is NOT absent
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000007006', true);
select is(
  ((public.get_student_course_summary('00000000-0000-0000-0000-000000007101'))->>'total_sessions')::integer,
  0,
  'late-enrolled student has 0 total_sessions for earlier closed session'
);

-- 6. Student enrolled BEFORE closed session (stu_b) IS counted absent as usual
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000007003', true);
select is(
  ((public.get_student_course_summary('00000000-0000-0000-0000-000000007101'))->>'absent_count')::integer,
  1,
  'student enrolled before closed session is counted absent as usual'
);

-- 7. Promotion: move stu_a from Sem 1 -> Sem 2
update public.users
set current_semester_id = (select id from public.semesters where number = 2 limit 1)
where id = '00000000-0000-0000-0000-000000007002';

select ok(
  exists (
    select 1 from public.course_enrollments
    where course_id = '00000000-0000-0000-0000-000000007104'
      and student_id = '00000000-0000-0000-0000-000000007002'
      and source = 'semester'
  ),
  'promoted student is enrolled in new semester active course'
);

select is(
  exists (
    select 1 from public.course_enrollments
    where course_id = '00000000-0000-0000-0000-000000007105'
      and student_id = '00000000-0000-0000-0000-000000007002'
  ),
  false,
  'promoted student is NOT enrolled in inactive/closed course'
);

select ok(
  exists (
    select 1 from public.course_enrollments
    where course_id = '00000000-0000-0000-0000-000000007101'
      and student_id = '00000000-0000-0000-0000-000000007002'
  ),
  'old semester enrollment WITH attendance history is preserved on promotion'
);

select is(
  exists (
    select 1 from public.course_enrollments
    where course_id = '00000000-0000-0000-0000-000000007102'
      and student_id = '00000000-0000-0000-0000-000000007002'
  ),
  false,
  'old semester source=semester enrollment WITHOUT history is cleanly removed on promotion'
);

select ok(
  exists (
    select 1 from public.course_enrollments
    where course_id = '00000000-0000-0000-0000-000000007103'
      and student_id = '00000000-0000-0000-0000-000000007002'
      and source = 'manual'
  ),
  'old semester source=manual enrollment without history is preserved on promotion'
);

-- 8. Closed course refuses start_room_session and start_zone_session
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000007001', true);

select throws_ok(
  $$ select public.start_room_session('00000000-0000-0000-0000-000000007105'); $$,
  'This course is closed.',
  'start_room_session refuses closed course'
);

select throws_ok(
  $$ select public.start_zone_session('00000000-0000-0000-0000-000000007105', 'medium', '{}'::jsonb); $$,
  'This course is closed.',
  'start_zone_session refuses closed course'
);

select * from finish();
rollback;
