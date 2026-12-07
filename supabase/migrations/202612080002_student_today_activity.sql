-- Smart Attend: Student "Recent" tab RPC returning today's open and closed
-- sessions for the authenticated active student in the institution timezone.

create or replace function public.get_student_today_activity()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user public.users%rowtype;
  v_tz text;
  v_result jsonb;
begin
  select * into v_user
  from public.users
  where id = auth.uid();

  if not found or v_user.role <> 'student' or v_user.status <> 'active' then
    raise exception 'Only active students can access today activity.';
  end if;

  select coalesce(
    nullif((select to_jsonb(st)->>'timezone' from public.settings st limit 1), ''),
    'Asia/Dhaka'
  ) into v_tz;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'session_id', s.id,
        'course_id', c.id,
        'course_code', c.code,
        'course_title', c.title,
        'starts_at', s.starts_at,
        'ends_at', s.ends_at,
        'session_status', case when s.status = 'open' then 'open' else 'closed' end,
        'student_status', case
          when ar.status = 'present' then 'present'
          when ar.status is not null then 'absent'
          when s.status = 'closed' then 'absent'
          else null
        end,
        'marked_at', ar.marked_at,
        'detected', coalesce(d.presence_state = 'detected', false)
      )
      order by s.starts_at desc
    ),
    '[]'::jsonb
  )
  into v_result
  from public.class_sessions s
  join public.courses c
    on c.id = s.course_id
  join public.course_enrollments e
    on e.course_id = c.id
   and e.student_id = v_user.id
  left join public.attendance_records ar
    on ar.session_id = s.id
   and ar.student_id = v_user.id
  left join public.session_device_detections d
    on d.session_id = s.id
   and d.student_id = v_user.id
  where (s.starts_at at time zone v_tz)::date = (now() at time zone v_tz)::date;

  return v_result;
end;
$$;

revoke all on function public.get_student_today_activity() from public, anon;
grant execute on function public.get_student_today_activity() to authenticated;
