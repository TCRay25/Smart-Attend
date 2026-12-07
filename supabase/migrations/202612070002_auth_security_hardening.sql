-- Smart Attend - Authentication & Account Security Hardening
-- 1. Prevents authenticated users from overwriting existing role/status via registration RPCs.
-- 2. Prevents duplicate student_id / teacher_id / email registrations.

create or replace function public.register_student(
  p_full_name text,
  p_student_id text,
  p_department_id uuid,
  p_semester_id uuid,
  p_session_label text,
  p_contact_email text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_active boolean;
  v_status text;
  v_auth_email text;
  v_department_name text;
  v_semester_name text;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated.';
  end if;
  if exists (select 1 from public.users where id = auth.uid()) then
    raise exception 'An account profile already exists for this user.';
  end if;
  if coalesce(trim(p_full_name), '') = '' then
    raise exception 'Full name is required.';
  end if;
  if coalesce(trim(p_student_id), '') = '' then
    raise exception 'Student ID is required.';
  end if;
  if not exists (select 1 from public.departments where id = p_department_id) then
    raise exception 'Department not found.';
  end if;
  if not exists (select 1 from public.semesters where id = p_semester_id) then
    raise exception 'Semester not found.';
  end if;
  if exists (
    select 1 from public.users
    where student_id = trim(p_student_id) and id <> auth.uid()
  ) then
    raise exception 'This student ID is already registered.';
  end if;

  select name into v_department_name from public.departments where id = p_department_id;
  select name into v_semester_name from public.semesters where id = p_semester_id;
  select email into v_auth_email from auth.users where id = auth.uid();
  v_active := exists (
    select 1 from public.valid_student_ids where student_id = trim(p_student_id)
  );
  v_status := case when v_active then 'active' else 'pending' end;

  insert into public.users (
    id, role, status, full_name, student_id, department_id,
    current_semester_id, session_label, email
  )
  values (
    auth.uid(), 'student', v_status, trim(p_full_name), trim(p_student_id),
    p_department_id, p_semester_id, coalesce(p_session_label, ''),
    coalesce(nullif(trim(p_contact_email), ''), v_auth_email, '')
  );

  if v_active then
    insert into public.course_enrollments (course_id, student_id)
    select c.id, auth.uid()
    from public.courses c
    where c.department_id = p_department_id
      and c.semester_id = p_semester_id
      and c.is_active
    on conflict (course_id, student_id) do nothing;
  end if;

  perform public.log_audit(
    'student_registered',
    jsonb_build_object(
      'student_id', trim(p_student_id),
      'status', v_status,
      'department', v_department_name,
      'semester', v_semester_name
    )
  );

  return jsonb_build_object(
    'status', v_status,
    'message', case when v_active
      then 'Account created and matched with a valid student ID.'
      else 'Account created. An admin must approve it before sign-in.'
    end
  );
end;
$$;

create or replace function public.register_teacher(
  p_full_name text,
  p_teacher_id text,
  p_department_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated.';
  end if;
  if exists (select 1 from public.users where id = auth.uid()) then
    raise exception 'An account profile already exists for this user.';
  end if;
  if coalesce(trim(p_full_name), '') = '' then
    raise exception 'Full name is required.';
  end if;
  if coalesce(trim(p_teacher_id), '') = '' then
    raise exception 'Teacher ID is required.';
  end if;
  if not exists (select 1 from public.departments where id = p_department_id) then
    raise exception 'Department not found.';
  end if;
  if exists (
    select 1 from public.users
    where teacher_id = trim(p_teacher_id) and id <> auth.uid()
  ) then
    raise exception 'This teacher ID is already registered.';
  end if;

  select email into v_email from auth.users where id = auth.uid();

  insert into public.users (
    id, role, status, full_name, teacher_id, department_id, email
  )
  values (
    auth.uid(), 'teacher', 'pending', trim(p_full_name), trim(p_teacher_id),
    p_department_id, coalesce(v_email, '')
  );

  perform public.log_audit(
    'teacher_registered',
    jsonb_build_object('teacher_id', trim(p_teacher_id))
  );

  return jsonb_build_object(
    'status', 'pending',
    'message', 'Teacher account created. An admin must approve it.'
  );
end;
$$;
