-- pgTAP tests for Part 7B: Teacher manual enrollment/removal of retake students
-- Run with: supabase test db

begin;
select plan(8);

do $$
declare
  v_dept uuid;
  v_sem1 uuid;
  v_sem2 uuid;
  v_term uuid;
  v_owner uuid := '00000000-0000-0000-0000-000000007b01';
  v_other uuid := '00000000-0000-0000-0000-000000007b02';
  v_stu_act uuid := '00000000-0000-0000-0000-000000007b03'; -- sem 2 active (retaking sem 1)
  v_stu_inact uuid := '00000000-0000-0000-0000-000000007b04'; -- pending
  v_stu_hist uuid := '00000000-0000-0000-0000-000000007b05'; -- sem 2 active, gets attendance
  v_course uuid := '00000000-0000-0000-0000-000000007b10';
  v_old_sess uuid := '00000000-0000-0000-0000-000000007b20';
begin
  select id into v_dept from public.departments where code = 'CSE' limit 1;
  select id into v_sem1 from public.semesters where number = 1 limit 1;
  select id into v_sem2 from public.semesters where number = 2 limit 1;
  select id into v_term from public.academic_terms limit 1;

  insert into auth.users (id, email)
  values
    (v_owner, 'p7b_owner@test.local'),
    (v_other, 'p7b_other@test.local'),
    (v_stu_act, 'p7b_act@test.local'),
    (v_stu_inact, 'p7b_inact@test.local'),
    (v_stu_hist, 'p7b_hist@test.local')
  on conflict (id) do nothing;

  insert into public.users (id, role, status, full_name, teacher_id, department_id, email)
  values
    (v_owner, 'teacher', 'active', 'Owner Teacher', 'T-7B1', v_dept, 'p7b_owner@test.local'),
    (v_other, 'teacher', 'active', 'Other Teacher', 'T-7B2', v_dept, 'p7b_other@test.local')
  on conflict (id) do nothing;

  insert into public.courses (id, teacher_id, code, title, department_id, semester_id, term_id, section, is_active)
  values (v_course, v_owner, 'P7B-101', 'Retake Target Course', v_dept, v_sem1, v_term, 'A', true);

  -- Closed session 3 days ago (should NOT count for students added today)
  insert into public.class_sessions (id, course_id, teacher_id, short_id, starts_at, ends_at, closed_at, status)
  values (
    v_old_sess, v_course, v_owner, 711,
    now() - interval '3 days', now() - interval '3 days' + interval '50 minutes',
    now() - interval '3 days' + interval '50 minutes', 'closed'
  );

  insert into public.users (id, role, status, full_name, student_id, department_id, current_semester_id, email)
  values
    (v_stu_act, 'student', 'active', 'Retake Student', '7B-001', v_dept, v_sem2, 'p7b_act@test.local'),
    (v_stu_inact, 'student', 'pending', 'Pending Student', '7B-002', v_dept, v_sem2, 'p7b_inact@test.local'),
    (v_stu_hist, 'student', 'active', 'History Retake', '7B-003', v_dept, v_sem2, 'p7b_hist@test.local');
end;
$$;

-- 1. Non-owner teacher cannot add a student
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000007b02', true);
select throws_ok(
  $$ select public.teacher_add_student_to_course('00000000-0000-0000-0000-000000007b10', '7B-001'); $$,
  'You do not own this course.',
  'non-owner teacher cannot add student to course'
);

-- 2. Owner teacher cannot add inactive (pending) student
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000007b01', true);
select throws_ok(
  $$ select public.teacher_add_student_to_course('00000000-0000-0000-0000-000000007b10', '7B-002'); $$,
  'Only active students can be added to a course.',
  'inactive student is rejected from manual enrollment'
);

-- 3. Owner teacher can look up & add active retake student with source='manual'
select is(
  (public.teacher_find_student('7B-001'))->>'full_name',
  'Retake Student',
  'teacher_find_student returns active student details'
);

select is(
  ((public.teacher_add_student_to_course('00000000-0000-0000-0000-000000007b10', '7B-001'))->>'added')::boolean,
  true,
  'owner teacher adds active retake student'
);

-- 4. Late-enrollment fairness holds in teacher_course_students (earlier closed session ignored)
select is(
  (select (elem->>'total_sessions')::integer
   from jsonb_array_elements(public.teacher_course_students('00000000-0000-0000-0000-000000007b10')) elem
   where elem->>'student_code' = '7B-001'),
  0,
  'teacher_course_students ignores sessions before enrolled_at - 15m'
);

-- 5. Manual enrollment survives student semester promotion (Part 7 trigger)
update public.users
set current_semester_id = (select id from public.semesters where number = 3 limit 1)
where id = '00000000-0000-0000-0000-000000007b03';

select ok(
  exists (
    select 1 from public.course_enrollments
    where course_id = '00000000-0000-0000-0000-000000007b10'
      and student_id = '00000000-0000-0000-0000-000000007b03'
      and source = 'manual'
  ),
  'manual enrollment survives semester promotion'
);

-- 6. Removing manual student with NO history succeeds
select is(
  ((public.teacher_remove_student_from_course('00000000-0000-0000-0000-000000007b10', '00000000-0000-0000-0000-000000007b03'))->>'removed')::boolean,
  true,
  'manual enrollment with no attendance history can be removed'
);

-- 7. Removing manual student WITH attendance history is blocked
select public.teacher_add_student_to_course('00000000-0000-0000-0000-000000007b10', '7B-003');
insert into public.attendance_records (session_id, student_id, status, marked_at, method, is_manual)
values ('00000000-0000-0000-0000-000000007b20', '00000000-0000-0000-0000-000000007b05', 'present', now(), 'manual', true);

select throws_ok(
  $$ select public.teacher_remove_student_from_course('00000000-0000-0000-0000-000000007b10', '00000000-0000-0000-0000-000000007b05'); $$,
  'This student has attendance history and cannot be removed.',
  'manual enrollment with attendance history cannot be removed'
);

select * from finish();
rollback;
