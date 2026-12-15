-- ============================================================================
-- VICTORIA MOTORS - Esquema de Base de Datos para Supabase (PostgreSQL)
-- Script idempotente: puedes ejecutarlo varias veces sin errores.
-- ============================================================================

create extension if not exists "pgcrypto";

-- 1. Tabla de Proveedores (USO INTERNO - solo Admin autenticado)
create table if not exists public.suppliers (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  contact text default '',
  phone text default '',
  notes text default '',
  created_at timestamptz not null default now()
);

-- 2. Tabla de Refacciones
create table if not exists public.parts (
  id uuid primary key default gen_random_uuid(),
  part_number text not null,
  oem_codes text[] not null default '{}',
  barcode text default '',
  name text not null,
  brand text not null,
  category text not null,
  cost_price numeric(10,2) not null default 0,
  price numeric(10,2) not null,
  supplier_id uuid references public.suppliers(id) on delete set null,
  image_url text default '',
  description text default '',
  featured boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_parts_part_number on public.parts (part_number);
create index if not exists idx_parts_barcode on public.parts (barcode);
create index if not exists idx_parts_category on public.parts (category);

-- 3. Historial de Costos y Precios de Venta (USO INTERNO)
create table if not exists public.part_price_history (
  id uuid primary key default gen_random_uuid(),
  part_id uuid not null references public.parts(id) on delete cascade,
  cost_price numeric(10,2) not null,
  price numeric(10,2) not null,
  note text default '',
  changed_at timestamptz not null default now()
);

create index if not exists idx_price_history_part on public.part_price_history (part_id, changed_at desc);

-- 4. Compatibilidad por Vehículo
create table if not exists public.part_vehicles (
  id uuid primary key default gen_random_uuid(),
  part_id uuid not null references public.parts(id) on delete cascade,
  make text not null,
  model text not null,
  years int[] not null default '{}',
  engines text[] not null default '{}'
);

create index if not exists idx_part_vehicles_make_model on public.part_vehicles (make, model);

-- 5. Vista Pública para la Tienda (oculta cost_price, supplier_id y barcode interno)
create or replace view public.public_parts as
select
  id,
  part_number,
  oem_codes,
  name,
  brand,
  category,
  price,
  image_url,
  description,
  featured,
  created_at
from public.parts;

grant select on public.public_parts to anon, authenticated;

-- 6. Row Level Security (RLS)
alter table public.suppliers enable row level security;
alter table public.parts enable row level security;
alter table public.part_price_history enable row level security;
alter table public.part_vehicles enable row level security;

-- Políticas para Proveedores: SOLO Admin autenticado
drop policy if exists "Admin puede leer proveedores" on public.suppliers;
create policy "Admin puede leer proveedores"
  on public.suppliers for select to authenticated using (true);

drop policy if exists "Admin puede insertar proveedores" on public.suppliers;
create policy "Admin puede insertar proveedores"
  on public.suppliers for insert to authenticated with check (true);

drop policy if exists "Admin puede actualizar proveedores" on public.suppliers;
create policy "Admin puede actualizar proveedores"
  on public.suppliers for update to authenticated using (true);

drop policy if exists "Admin puede eliminar proveedores" on public.suppliers;
create policy "Admin puede eliminar proveedores"
  on public.suppliers for delete to authenticated using (true);

-- Políticas para Refacciones: Admin autenticado tiene control total
drop policy if exists "Admin puede gestionar refacciones" on public.parts;
create policy "Admin puede gestionar refacciones"
  on public.parts for all to authenticated using (true) with check (true);

-- Políticas para Historial de Precios: SOLO Admin autenticado
drop policy if exists "Admin puede gestionar historial de precios" on public.part_price_history;
create policy "Admin puede gestionar historial de precios"
  on public.part_price_history for all to authenticated using (true) with check (true);

-- Políticas para Compatibilidad de Vehículos: lectura pública, escritura Admin
drop policy if exists "Público puede leer compatibilidad" on public.part_vehicles;
create policy "Público puede leer compatibilidad"
  on public.part_vehicles for select to anon, authenticated using (true);

drop policy if exists "Admin puede gestionar compatibilidad" on public.part_vehicles;
create policy "Admin puede gestionar compatibilidad"
  on public.part_vehicles for all to authenticated using (true) with check (true);

-- 7. Bucket de Storage para fotos de refacciones
insert into storage.buckets (id, name, public)
values ('parts-images', 'parts-images', true)
on conflict (id) do nothing;

drop policy if exists "Imágenes públicas visibles para todos" on storage.objects;
create policy "Imágenes públicas visibles para todos"
  on storage.objects for select to public
  using (bucket_id = 'parts-images');

drop policy if exists "Admin puede subir imágenes" on storage.objects;
create policy "Admin puede subir imágenes"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'parts-images');

drop policy if exists "Admin puede eliminar imágenes" on storage.objects;
create policy "Admin puede eliminar imágenes"
  on storage.objects for delete to authenticated
  using (bucket_id = 'parts-images');
