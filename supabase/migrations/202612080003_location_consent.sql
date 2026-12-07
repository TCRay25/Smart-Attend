-- Smart Attend: Store per-user location permission consent timestamp on users
-- and expose record_location_consent() RPC for the authenticated user.

alter table public.users
  add column if not exists location_consent_at timestamptz;

create or replace function public.record_location_consent()
returns timestamptz
language plpgsql
security definer
set search_path = public
as $$
declare
  v_consent_at timestamptz;
begin
  if auth.uid() is null then
    raise exception 'Authentication required.';
  end if;

  update public.users
  set location_consent_at = coalesce(location_consent_at, now())
  where id = auth.uid()
  returning location_consent_at into v_consent_at;

  if not found then
    raise exception 'User profile not found.';
  end if;

  return v_consent_at;
end;
$$;

revoke all on function public.record_location_consent() from public, anon;
grant execute on function public.record_location_consent() to authenticated;
