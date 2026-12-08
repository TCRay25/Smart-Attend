-- Part 7B: Teacher manual enrollment / removal of retake students
-- Prerequisite: Part 7 (202612080004_semester_enrollment.sql) added course_enrollments.source.
-- Additive only: never edits or deletes existing migrations, tables, or columns.

-- 1. teacher_find_student(p_student_id text)
create or replace function public.teacher_find_student(p_student_id text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_caller public.users%rowtype;
  v_student record;
  v_code text;
begin
  select * into v_caller from public.users where id = auth.uid();
  if not found or v_caller.role not in ('teacher', 'admin') then
    raise exception 'Only teachers or admins can look up students.';
  end if;

  v_code := trim(coalesce(p_student_id, ''));
  if v_code = '' then
    raise exception 'Enter a student ID to search.';
  end if;

  select
    u.id,
    u.full_name,
    u.student_id,
    u.status,
    coalesce(d.name, '') as department,
    coalesce(s.name, '') as semester
  into v_student
  from public.users u
  left join public.departments d on d.id = u.department_id
  left join public.semesters s on s.id = u.current_semester_id
  where u.role = 'student'
    and u.status = 'active'
    and lower(trim(u.student_id)) = lower(v_code)
  limit 1;

  if not found then
    raise exception 'Active student not found.';
  end if;

  perform public.log_audit(
    'teacher_find_student',
    jsonb_build_object(
      'student_id', v_student.id,
      'student_code', v_student.student_id
    )
  );

  return jsonb_build_object(
    'id', v_student.id,
    'full_name', v_student.full_name,
    'student_id', v_student.student_id,
    'department', v_student.department,
    'semester', v_student.semester,
    'status', v_student.status
  );
end;
$$;

revoke all on function public.teacher_find_student(text) from public, anon;
grant execute on function public.teacher_find_student(text) to authenticated;

-- 2. teacher_add_student_to_course(p_course_id uuid, p_student_id text)
create or replace function public.teacher_add_student_to_course(
  p_course_id uuid,
  p_student_id text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_course public.courses%rowtype;
  v_student public.users%rowtype;
  v_code text;
  v_inserted integer := 0;
begin
  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if v_course.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this course.';
  end if;

  v_code := trim(coalesce(p_student_id, ''));
  if v_code = '' then
    raise exception 'Student ID is required.';
  end if;

  select * into v_student
  from public.users
  where role = 'student'
    and lower(trim(student_id)) = lower(v_code)
  limit 1;

  if not found or v_student.status <> 'active' then
    raise exception 'Only active students can be added to a course.';
  end if;

  insert into public.course_enrollments (course_id, student_id, source)
  values (p_course_id, v_student.id, 'manual')
  on conflict (course_id, student_id) do nothing;

  get diagnostics v_inserted = row_count;

  perform public.log_audit(
    'teacher_student_added',
    jsonb_build_object(
      'course_id', p_course_id,
      'student_id', v_student.id,
      'student_code', v_student.student_id,
      'inserted', (v_inserted > 0)
    )
  );

  return jsonb_build_object(
    'added', (v_inserted > 0),
    'student_id', v_student.id,
    'student_code', v_student.student_id,
    'full_name', v_student.full_name,
    'message', case
      when v_inserted > 0 then v_student.full_name || ' added to ' || v_course.code || '.'
      else v_student.full_name || ' is already enrolled in ' || v_course.code || '.'
    end
  );
end;
$$;

revoke all on function public.teacher_add_student_to_course(uuid, text) from public, anon;
grant execute on function public.teacher_add_student_to_course(uuid, text) to authenticated;

-- 3. teacher_remove_student_from_course(p_course_id uuid, p_student_id uuid)
create or replace function public.teacher_remove_student_from_course(
  p_course_id uuid,
  p_student_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_course public.courses%rowtype;
  v_enrollment public.course_enrollments%rowtype;
begin
  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if v_course.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this course.';
  end if;

  select * into v_enrollment
  from public.course_enrollments
  where course_id = p_course_id and student_id = p_student_id;

  if not found then
    raise exception 'Student is not enrolled in this course.';
  end if;

  if v_enrollment.source <> 'manual' then
    raise exception 'Only manually added students can be removed.';
  end if;

  if exists (
    select 1
    from public.attendance_records ar
    join public.class_sessions cs on cs.id = ar.session_id
    where cs.course_id = p_course_id
      and ar.student_id = p_student_id
  ) then
    raise exception 'This student has attendance history and cannot be removed.';
  end if;

  delete from public.course_enrollments
  where id = v_enrollment.id;

  perform public.log_audit(
    'teacher_student_removed',
    jsonb_build_object(
      'course_id', p_course_id,
      'student_id', p_student_id
    )
  );

  return jsonb_build_object(
    'removed', true,
    'student_id', p_student_id,
    'message', 'Student removed from course.'
  );
end;
$$;

revoke all on function public.teacher_remove_student_from_course(uuid, uuid) from public, anon;
grant execute on function public.teacher_remove_student_from_course(uuid, uuid) to authenticated;

-- 4. teacher_course_students(p_course_id uuid)
-- Respects Part 7 late-enrollment fairness: sessions before enrolled_at - 15m do not count.
create or replace function public.teacher_course_students(p_course_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_course public.courses%rowtype;
  v_rows jsonb;
begin
  select * into v_course from public.courses where id = p_course_id;
  if not found then
    raise exception 'Course not found.';
  end if;
  if v_course.teacher_id <> auth.uid() and not public.is_admin() then
    raise exception 'You do not own this course.';
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'student_id', u.id,
        'student_code', u.student_id,
        'full_name', u.full_name,
        'department', coalesce(d.name, ''),
        'semester', coalesce(s.name, ''),
        'source', e.source,
        'enrolled_at', e.enrolled_at,
        'total_sessions', stats.total_sessions,
        'present_count', stats.present_count,
        'percentage', case
          when stats.total_sessions = 0 then 0
          else round((stats.present_count::numeric / stats.total_sessions) * 100, 2)
        end,
        'has_attendance_history', stats.has_history,
        'can_remove', (e.source = 'manual' and not stats.has_history)
      )
      order by u.student_id
    ),
    '[]'::jsonb
  )
  into v_rows
  from public.course_enrollments e
  join public.users u on u.id = e.student_id
  left join public.departments d on d.id = u.department_id
  left join public.semesters s on s.id = u.current_semester_id
  cross join lateral (
    select
      count(cs.id)::integer as total_sessions,
      count(ar.id) filter (where ar.status = 'present')::integer as present_count,
      exists (
        select 1
        from public.attendance_records ar2
        join public.class_sessions cs2 on cs2.id = ar2.session_id
        where cs2.course_id = p_course_id
          and ar2.student_id = e.student_id
      ) as has_history
    from public.class_sessions cs
    left join public.attendance_records ar
      on ar.session_id = cs.id
     and ar.student_id = e.student_id
    where cs.course_id = p_course_id
      and cs.status = 'closed'
      and cs.starts_at >= e.enrolled_at - interval '15 minutes'
  ) stats
  where e.course_id = p_course_id;

  perform public.log_audit(
    'teacher_course_students_viewed',
    jsonb_build_object('course_id', p_course_id)
  );

  return v_rows;
end;
$$;

revoke all on function public.teacher_course_students(uuid) from public, anon;
grant execute on function public.teacher_course_students(uuid) to authenticated;
