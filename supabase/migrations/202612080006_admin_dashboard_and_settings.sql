-- Part 8: Admin dashboard stats RPC, editable settings RPC, and admin courses listing
-- Additive only: never edits or deletes existing migrations, tables, or columns.

-- 1. Add default_session_minutes column to public.settings (nullable-safe)
alter table public.settings
  add column if not exists default_session_minutes integer not null default 50;

alter table public.settings
  drop constraint if exists settings_default_session_minutes_check;

alter table public.settings
  add constraint settings_default_session_minutes_check
  check (default_session_minutes between 5 and 240);

-- 2. Single-call RPC: admin_dashboard_stats() — admin only, no N+1 queries
create or replace function public.admin_dashboard_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_tz text;
  v_pending_approvals integer := 0;
  v_pending_phone_requests integer := 0;
  v_active_students integer := 0;
  v_teachers integer := 0;
  v_active_courses integer := 0;
  v_today_sessions integer := 0;
  v_today_present integer := 0;
  v_today_total integer := 0;
  v_today_pct numeric := 0;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;

  select coalesce(
    nullif((select to_jsonb(st)->>'timezone' from public.settings st limit 1), ''),
    'Asia/Dhaka'
  ) into v_tz;

  select
    count(*) filter (where status = 'pending'),
    count(*) filter (where role = 'student' and status = 'active'),
    count(*) filter (where role = 'teacher' and status = 'active')
  into v_pending_approvals, v_active_students, v_teachers
  from public.users;

  select count(*)
  into v_pending_phone_requests
  from public.device_change_requests
  where status = 'pending';

  select count(*)
  into v_active_courses
  from public.courses
  where is_active = true;

  select count(*)
  into v_today_sessions
  from public.class_sessions s
  where (s.starts_at at time zone v_tz)::date = (now() at time zone v_tz)::date;

  select
    count(*) filter (where ar.status = 'present'),
    count(*)
  into v_today_present, v_today_total
  from public.attendance_records ar
  join public.class_sessions s on s.id = ar.session_id
  where (s.starts_at at time zone v_tz)::date = (now() at time zone v_tz)::date;

  if v_today_total > 0 then
    v_today_pct := round((v_today_present::numeric / v_today_total) * 100, 1);
  end if;

  return jsonb_build_object(
    'pending_approvals', coalesce(v_pending_approvals, 0),
    'pending_phone_requests', coalesce(v_pending_phone_requests, 0),
    'active_students', coalesce(v_active_students, 0),
    'teachers', coalesce(v_teachers, 0),
    'active_courses', coalesce(v_active_courses, 0),
    'today_sessions', coalesce(v_today_sessions, 0),
    'today_attendance_pct', coalesce(v_today_pct, 0)
  );
end;
$$;

revoke all on function public.admin_dashboard_stats() from public, anon;
grant execute on function public.admin_dashboard_stats() to authenticated;

-- 3. RPC: admin_update_settings(...) — admin only, validated, audited
create or replace function public.admin_update_settings(
  p_attendance_threshold integer,
  p_default_session_minutes integer default 50,
  p_offline_grace_seconds integer default 300
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row public.settings%rowtype;
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;

  if p_attendance_threshold is null or p_attendance_threshold < 0 or p_attendance_threshold > 100 then
    raise exception 'Attendance threshold must be between 0 and 100.';
  end if;

  if p_default_session_minutes is null or p_default_session_minutes < 5 or p_default_session_minutes > 240 then
    raise exception 'Default session duration must be between 5 and 240 minutes.';
  end if;

  if p_offline_grace_seconds is null or p_offline_grace_seconds < 30 or p_offline_grace_seconds > 3600 then
    raise exception 'Offline grace period must be between 30 and 3600 seconds.';
  end if;

  update public.settings
  set attendance_threshold = p_attendance_threshold,
      default_session_minutes = p_default_session_minutes,
      offline_grace_seconds = p_offline_grace_seconds
  where id = 1
  returning * into v_row;

  perform public.log_audit(
    'admin_settings_updated',
    jsonb_build_object(
      'attendance_threshold', v_row.attendance_threshold,
      'default_session_minutes', v_row.default_session_minutes,
      'offline_grace_seconds', v_row.offline_grace_seconds,
      'updated_by', auth.uid()
    )
  );

  return jsonb_build_object(
    'attendance_threshold', v_row.attendance_threshold,
    'default_session_minutes', v_row.default_session_minutes,
    'offline_grace_seconds', v_row.offline_grace_seconds
  );
end;
$$;

revoke all on function public.admin_update_settings(integer, integer, integer) from public, anon;
grant execute on function public.admin_update_settings(integer, integer, integer) to authenticated;

-- 4. RPC: admin_list_courses() — admin only, for Semesters tab
create or replace function public.admin_list_courses()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Admin access is required.';
  end if;

  return coalesce(
    (
      select jsonb_agg(
        to_jsonb(c) || jsonb_build_object(
          'departments', jsonb_build_object('name', coalesce(d.name, '')),
          'semesters', jsonb_build_object('name', coalesce(s.name, '')),
          'academic_terms', jsonb_build_object('name', coalesce(t.name, '')),
          'users', jsonb_build_object('full_name', coalesce(u.full_name, ''))
        )
        order by s.number, c.code
      )
      from public.courses c
      left join public.departments d on d.id = c.department_id
      left join public.semesters s on s.id = c.semester_id
      left join public.academic_terms t on t.id = c.term_id
      left join public.users u on u.id = c.teacher_id
    ),
    '[]'::jsonb
  );
end;
$$;

revoke all on function public.admin_list_courses() from public, anon;
grant execute on function public.admin_list_courses() to authenticated;
