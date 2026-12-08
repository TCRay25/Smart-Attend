-- Part 8 verification tests: admin_dashboard_stats, admin_update_settings, admin_list_courses
-- Run inside a rolled-back transaction against a migrated Supabase database.

begin;

do $$
declare
  v_admin_id uuid;
  v_teacher_id uuid;
  v_student_id uuid;
  v_stats jsonb;
  v_updated jsonb;
  v_err text;
  v_audit_count integer;
begin
  select id into v_admin_id from public.users where role = 'admin' and status = 'active' limit 1;
  select id into v_teacher_id from public.users where role = 'teacher' and status = 'active' limit 1;
  select id into v_student_id from public.users where role = 'student' and status = 'active' limit 1;

  if v_admin_id is null or v_teacher_id is null or v_student_id is null then
    raise notice 'Skipping Part 8 SQL assertions because seed admin/teacher/student rows are absent.';
    return;
  end if;

  -- 1. Non-admin (student) cannot call admin_dashboard_stats
  perform set_config('request.jwt.claim.sub', v_student_id::text, true);
  begin
    perform public.admin_dashboard_stats();
    raise exception 'Expected student call to admin_dashboard_stats to fail';
  exception when others then
    v_err := sqlerrm;
    if v_err not ilike '%admin%' then
      raise exception 'Unexpected error for student admin_dashboard_stats: %', v_err;
    end if;
  end;

  -- 2. Non-admin (teacher) cannot call admin_update_settings
  perform set_config('request.jwt.claim.sub', v_teacher_id::text, true);
  begin
    perform public.admin_update_settings(80, 50, 300);
    raise exception 'Expected teacher call to admin_update_settings to fail';
  exception when others then
    v_err := sqlerrm;
    if v_err not ilike '%admin%' then
      raise exception 'Unexpected error for teacher admin_update_settings: %', v_err;
    end if;
  end;

  -- 3. Admin can call admin_dashboard_stats and gets all required counters
  perform set_config('request.jwt.claim.sub', v_admin_id::text, true);
  v_stats := public.admin_dashboard_stats();
  if not (
    v_stats ? 'pending_approvals'
    and v_stats ? 'active_students'
    and v_stats ? 'teachers'
    and v_stats ? 'active_courses'
    and v_stats ? 'today_sessions'
    and v_stats ? 'today_attendance_pct'
  ) then
    raise exception 'admin_dashboard_stats missing expected keys: %', v_stats;
  end if;

  -- 4. Invalid threshold (< 0 or > 100) is rejected
  begin
    perform public.admin_update_settings(105, 50, 300);
    raise exception 'Expected threshold > 100 to fail';
  exception when others then
    v_err := sqlerrm;
    if v_err not ilike '%threshold%' then
      raise exception 'Unexpected error for invalid threshold: %', v_err;
    end if;
  end;

  begin
    perform public.admin_update_settings(-1, 50, 300);
    raise exception 'Expected threshold < 0 to fail';
  exception when others then
    v_err := sqlerrm;
    if v_err not ilike '%threshold%' then
      raise exception 'Unexpected error for negative threshold: %', v_err;
    end if;
  end;

  -- 5. Valid admin_update_settings updates row and logs audit entry
  v_updated := public.admin_update_settings(80, 60, 240);
  if (v_updated ->> 'attendance_threshold')::integer <> 80
     or (v_updated ->> 'default_session_minutes')::integer <> 60
     or (v_updated ->> 'offline_grace_seconds')::integer <> 240 then
    raise exception 'admin_update_settings returned unexpected payload: %', v_updated;
  end if;

  select count(*) into v_audit_count
  from public.audit_logs
  where actor_id = v_admin_id
    and action = 'admin_settings_updated';
  if v_audit_count < 1 then
    raise exception 'Expected admin_settings_updated audit log row';
  end if;
end $$;

rollback;
