-- Task B: Fixed zone layouts, fixed zone devices, and allowed campus IP/CIDR list
-- Additive only: preserves all existing tables, columns, and functions.

-- 1. Zone layouts (rectangular classroom / zone geometry for fixed devices)
create table if not exists public.zone_layouts (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  width_m double precision not null default 12.0 check (width_m > 0),
  length_m double precision not null default 14.0 check (length_m > 0),
  created_at timestamptz not null default now()
);

alter table public.zone_layouts enable row level security;

drop policy if exists zone_layouts_read on public.zone_layouts;
create policy zone_layouts_read on public.zone_layouts
  for select using (auth.role() = 'authenticated');

drop policy if exists zone_layouts_admin_write on public.zone_layouts;
create policy zone_layouts_admin_write on public.zone_layouts
  for all using (
    exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'admin')
  )
  with check (
    exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'admin')
  );

-- 2. Fixed zone devices (BLE beacons / Wi-Fi AP anchors with IP & position)
create table if not exists public.zone_devices (
  id uuid primary key default gen_random_uuid(),
  layout_id uuid references public.zone_layouts(id) on delete set null,
  name text not null,
  ip_address inet,
  mac text not null default '',
  kind text not null check (kind in ('ble', 'wifi')),
  x_m double precision not null default 0.0,
  y_m double precision not null default 0.0,
  tx_power_dbm double precision not null default -59.0,
  path_loss_n double precision not null default 2.4 check (path_loss_n > 0.5),
  last_seen_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create index if not exists zone_devices_layout_idx
  on public.zone_devices(layout_id, is_active);
create index if not exists zone_devices_ip_idx
  on public.zone_devices(ip_address);

alter table public.zone_devices enable row level security;

drop policy if exists zone_devices_read on public.zone_devices;
create policy zone_devices_read on public.zone_devices
  for select using (auth.role() = 'authenticated');

drop policy if exists zone_devices_admin_write on public.zone_devices;
create policy zone_devices_admin_write on public.zone_devices
  for all using (
    exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'admin')
  )
  with check (
    exists (select 1 from public.users u where u.id = auth.uid() and u.role = 'admin')
  );

-- 3. Optional link from class_sessions to a zone_layout
alter table public.class_sessions
  add column if not exists zone_layout_id uuid references public.zone_layouts(id) on delete set null;

-- 4. Soft campus public IP / CIDR allowlist in settings
alter table public.settings
  add column if not exists allowed_campus_cidrs text[] not null default '{}'::text[];
