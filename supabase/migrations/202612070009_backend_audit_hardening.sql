-- Task 4: Backend audit hardening — hot-path indexes, explicit PUBLIC/anon RPC revokes,
-- defense-in-depth table write revokes, and presence_nonces retention cleanup.
-- Additive only: never edits or deletes existing migrations or tables.

-- 1. Hot-path indexes for student Recent tab, calendar, auto-close cron, and online zone devices
create index if not exists attendance_records_student_status_marked_idx
  on public.attendance_records(student_id, status, marked_at desc);

create index if not exists class_sessions_open_ends_at_idx
  on public.class_sessions(ends_at)
  where status = 'open';

create index if not exists zone_devices_active_last_seen_idx
  on public.zone_devices(last_seen_at desc)
  where is_active = true;

create index if not exists presence_nonces_created_at_idx
  on public.presence_nonces(created_at);

-- 2. Explicit REVOKE from PUBLIC and anon on newly added RPCs (PostgreSQL grants PUBLIC by default)
revoke execute on function public.start_zone_session(
  uuid, text, jsonb, uuid, timestamptz, timestamptz
) from public, anon;
grant execute on function public.start_zone_session(
  uuid, text, jsonb, uuid, timestamptz, timestamptz
) to authenticated;

revoke execute on function public.refresh_session_anchor(uuid, jsonb) from public, anon;
grant execute on function public.refresh_session_anchor(uuid, jsonb) to authenticated;

revoke execute on function public.extend_session(uuid, integer) from public, anon;
grant execute on function public.extend_session(uuid, integer) to authenticated;

revoke execute on function public.submit_attendance_appeal(uuid, text) from public, anon;
grant execute on function public.submit_attendance_appeal(uuid, text) to authenticated;

-- 3. Explicit defense-in-depth write revokes on RPC-managed tables
revoke insert, update, delete on public.session_anchor_history from anon, authenticated;
revoke insert, update, delete on public.attendance_appeals from anon, authenticated;

-- 4. Retention cleanup for presence_nonces (> 24 hours old) to prevent unbounded table growth
create or replace function public.cleanup_old_presence_nonces()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_deleted integer;
begin
  delete from public.presence_nonces
  where created_at < now() - interval '24 hours';
  get diagnostics v_deleted = row_count;
  return v_deleted;
end;
$$;

revoke all on function public.cleanup_old_presence_nonces() from public, anon, authenticated;
grant execute on function public.cleanup_old_presence_nonces() to service_role;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.unschedule(jobid)
    from cron.job
    where jobname = 'cleanup-old-presence-nonces';

    perform cron.schedule(
      'cleanup-old-presence-nonces',
      '0 3 * * *',
      'select public.cleanup_old_presence_nonces();'
    );
  end if;
exception when others then
  null;
end;
$$;
