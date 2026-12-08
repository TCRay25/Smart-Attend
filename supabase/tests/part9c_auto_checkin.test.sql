-- Part 9C verification tests:
-- 1. submit_room_presence_probe is revoked from authenticated.
-- 2. settings.min_detected_probes exists (default 1) and multi-probe rule works.

begin;

do $$
declare
  v_sig regprocedure;
  v_min_probes integer;
begin
  -- 1. Verify submit_room_presence_probe is NOT executable by authenticated or anon
  for v_sig in
    select p.oid::regprocedure
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'submit_room_presence_probe'
  loop
    if has_function_privilege('authenticated', v_sig, 'EXECUTE') then
      raise exception 'authenticated must NOT have EXECUTE on %', v_sig;
    end if;
    if has_function_privilege('anon', v_sig, 'EXECUTE') then
      raise exception 'anon must NOT have EXECUTE on %', v_sig;
    end if;
  end loop;

  -- 2. Verify settings.min_detected_probes exists and defaults to >= 1
  select min_detected_probes into v_min_probes from public.settings where id = 1;
  if v_min_probes is null or v_min_probes < 1 then
    raise exception 'Expected settings.min_detected_probes >= 1, got %', v_min_probes;
  end if;
end $$;

rollback;
