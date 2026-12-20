-- ============================================================================
-- VICTORIA MOTORS - Esquema de Base de Datos para Supabase (PostgreSQL)
-- Script idempotente: puedes ejecutarlo varias veces sin errores.
--
-- IMPORTANTE (seguridad):
--  * Ser "admin" se decide AQUÍ, en la base de datos (tabla public.admins),
--    no en el JavaScript. Cualquier usuario registrado es solo cliente.
--  * Los pedidos se crean con la función create_order(), que recalcula
--    precios, envío, total y folio en el servidor.
--  * En Supabase: Authentication -> Providers -> Email -> activa
--    "Confirm email" para que nadie registre un correo que no es suyo.
-- ============================================================================

create extension if not exists "pgcrypto";

-- 1. Tabla de Proveedores (USO INTERNO - solo Admin)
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
  hidden boolean not null default false,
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

-- 5. Pedidos
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  folio text not null,
  user_id uuid references auth.users(id) on delete set null,
  customer_name text not null default '',
  customer_phone text not null default '',
  customer_email text default '',
  shipping_method text not null default 'envio_nacional',
  postal_code text default '',
  state text default '',
  city text default '',
  address text default '',
  payment_method text not null default 'whatsapp',
  payment_status text not null default 'pendiente',
  order_status text not null default 'nuevo',
  subtotal numeric(10,2) not null default 0,
  shipping_cost numeric(10,2) not null default 0,
  total numeric(10,2) not null default 0,
  items jsonb not null default '[]'::jsonb,
  carrier text default '',
  tracking_number text default '',
  tracking_url text default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Por si la tabla ya existía con menos columnas
alter table public.orders add column if not exists user_id uuid references auth.users(id) on delete set null;
alter table public.orders add column if not exists customer_email text default '';
alter table public.orders add column if not exists carrier text default '';
alter table public.orders add column if not exists tracking_number text default '';
alter table public.orders add column if not exists tracking_url text default '';
alter table public.orders add column if not exists updated_at timestamptz not null default now();

create index if not exists idx_orders_user on public.orders (user_id, created_at desc);
create index if not exists idx_orders_folio on public.orders (folio);

-- Folio único (si ya hubiera folios repetidos de la versión anterior, solo avisa)
do $$
begin
  create unique index if not exists uq_orders_folio on public.orders (folio);
exception when others then
  raise notice 'No se pudo crear el índice único de folio (hay folios repetidos): %', sqlerrm;
end $$;

-- 6. Administradores (decide quién es admin de verdad)
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text not null unique
);

alter table public.admins enable row level security;
-- Sin políticas: nadie la lee desde la API; solo is_admin() (security definer).
revoke all on public.admins from anon, authenticated;

-- Alta de administradores: se crean a partir de usuarios YA registrados y con correo confirmado.
-- Si agregas otro correo o creas el usuario después, vuelve a ejecutar este script.
insert into public.admins (user_id, email)
select u.id, lower(u.email)
from auth.users u
where lower(u.email) in (
  'hernandezsalasoscareduardo1@gmail.com',
  'sarmando_87@outlook.com'
)
and u.email_confirmed_at is not null
on conflict (user_id) do nothing;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.admins a where a.user_id = auth.uid());
$$;

revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- 7. Vista Pública para la Tienda (oculta cost_price, supplier_id y barcode interno)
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
  hidden,
  created_at
from public.parts
where coalesce(hidden, false) = false;

grant select on public.public_parts to anon, authenticated;

-- 8. Row Level Security (RLS)
alter table public.suppliers enable row level security;
alter table public.parts enable row level security;
alter table public.part_price_history enable row level security;
alter table public.part_vehicles enable row level security;
alter table public.orders enable row level security;

-- Elimina TODAS las políticas anteriores de estas tablas (incluidas las "authenticated using (true)")
do $$
declare r record;
begin
  for r in
    select policyname, tablename
    from pg_policies
    where schemaname = 'public'
      and tablename in ('suppliers','parts','part_price_history','part_vehicles','orders')
  loop
    execute format('drop policy if exists %I on public.%I', r.policyname, r.tablename);
  end loop;
end $$;

-- Defensa extra: el rol anónimo no toca tablas internas directamente
revoke all on public.suppliers, public.parts, public.part_price_history, public.orders from anon;

-- Proveedores, refacciones, historial: SOLO admin
create policy "Admin gestiona proveedores"
  on public.suppliers for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy "Admin gestiona refacciones"
  on public.parts for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

create policy "Admin gestiona historial de precios"
  on public.part_price_history for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Compatibilidad: lectura pública, escritura admin
create policy "Publico lee compatibilidad"
  on public.part_vehicles for select to anon, authenticated using (true);

create policy "Admin gestiona compatibilidad"
  on public.part_vehicles for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Pedidos: el cliente ve solo los suyos; el admin ve y edita todos.
-- Nadie inserta directo: se crean con create_order().
create policy "Cliente lee sus pedidos"
  on public.orders for select to authenticated
  using (user_id = auth.uid());

create policy "Admin gestiona pedidos"
  on public.orders for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- 9. Crear pedido (precios, envío, total y folio se calculan AQUÍ)
create or replace function public.create_order(
  p_customer_name text,
  p_customer_phone text,
  p_customer_email text,
  p_shipping_method text,
  p_postal_code text,
  p_state text,
  p_city text,
  p_address text,
  p_payment_method text,
  p_items jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text := left(trim(coalesce(p_customer_name, '')), 120);
  v_phone text := regexp_replace(coalesce(p_customer_phone, ''), '\D', '', 'g');
  v_email text := left(trim(coalesce(p_customer_email, '')), 200);
  v_ship text := coalesce(p_shipping_method, '');
  v_pay text := coalesce(p_payment_method, '');
  v_cp text; v_state text; v_city text; v_addr text;
  v_items jsonb := '[]'::jsonb;
  v_subtotal numeric(10,2) := 0;
  v_shipping numeric(10,2) := 0;
  v_total numeric(10,2);
  v_folio text;
  v_tries int := 0;
  v_row record;
  v_part record;
  v_qty int;
  v_count int := 0;
  v_center text[] := array['Puebla','Ciudad de México','Estado de México','Tlaxcala','Veracruz','Hidalgo','Morelos','Oaxaca'];
  v_ext text[] := array['Baja California','Baja California Sur','Sonora','Chihuahua','Quintana Roo','Yucatán','Campeche'];
begin
  if v_name = '' then raise exception 'Nombre requerido'; end if;
  if length(v_phone) < 10 or length(v_phone) > 15 then raise exception 'Teléfono inválido'; end if;
  if v_email <> '' and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'Correo inválido'; end if;
  if v_ship not in ('envio_nacional','recoger_tienda') then raise exception 'Método de envío inválido'; end if;
  if v_pay not in ('whatsapp','transferencia','mercadopago') then raise exception 'Método de pago inválido'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 50 then
    raise exception 'Carrito inválido';
  end if;

  if v_ship = 'recoger_tienda' then
    v_cp := '75040'; v_state := 'Puebla'; v_city := 'Guadalupe Victoria'; v_addr := 'Mostrador Victoria Motors';
  else
    v_cp := left(trim(coalesce(p_postal_code, '')), 10);
    v_state := left(trim(coalesce(p_state, '')), 60);
    v_city := left(trim(coalesce(p_city, '')), 100);
    v_addr := left(trim(coalesce(p_address, '')), 300);
    if v_cp = '' or v_city = '' or v_addr = '' or v_state = '' then raise exception 'Dirección de envío incompleta'; end if;
  end if;

  -- Reconstruye cada partida con datos REALES de la base (ignora precios del navegador)
  for v_row in select value from jsonb_array_elements(p_items) loop
    begin
      v_qty := (v_row.value->>'qty')::int;
      select id, part_number, name, price, image_url into v_part
      from public.parts where id = (v_row.value->>'id')::uuid;
    exception when others then
      raise exception 'Producto inválido';
    end;
    if v_part.id is null then raise exception 'Producto no disponible'; end if;
    if v_qty is null or v_qty < 1 or v_qty > 99 then raise exception 'Cantidad inválida'; end if;

    v_subtotal := v_subtotal + v_part.price * v_qty;
    v_items := v_items || jsonb_build_array(jsonb_build_object(
      'id', v_part.id,
      'partNumber', v_part.part_number,
      'name', v_part.name,
      'qty', v_qty,
      'price', v_part.price,
      'image', coalesce(nullif(v_part.image_url, ''), './assets/part_oil_filter.jpg')
    ));
    v_count := v_count + 1;
  end loop;

  -- Envío (misma regla que la tienda)
  if v_ship = 'recoger_tienda' or v_subtotal >= 1999 then
    v_shipping := 0;
  elsif v_state = any (v_center) then
    v_shipping := 129;
  elsif v_state = any (v_ext) then
    v_shipping := 219;
  else
    v_shipping := 179;
  end if;
  v_total := v_subtotal + v_shipping;

  -- Folio único generado en servidor
  loop
    v_folio := 'VM-' || (floor(100000 + random() * 900000))::int::text;
    exit when not exists (select 1 from public.orders where folio = v_folio);
    v_tries := v_tries + 1;
    if v_tries > 25 then raise exception 'No se pudo generar folio, intenta de nuevo'; end if;
  end loop;

  insert into public.orders (
    folio, user_id, customer_name, customer_phone, customer_email,
    shipping_method, postal_code, state, city, address,
    payment_method, payment_status, order_status,
    subtotal, shipping_cost, total, items
  ) values (
    v_folio, auth.uid(), v_name, v_phone, v_email,
    v_ship, v_cp, v_state, v_city, v_addr,
    v_pay, 'pendiente', 'nuevo',
    v_subtotal, v_shipping, v_total, v_items
  );

  return jsonb_build_object(
    'folio', v_folio,
    'subtotal', v_subtotal,
    'shipping_cost', v_shipping,
    'total', v_total,
    'items', v_items
  );
end;
$$;

revoke all on function public.create_order(text,text,text,text,text,text,text,text,text,jsonb) from public;
grant execute on function public.create_order(text,text,text,text,text,text,text,text,text,jsonb) to anon, authenticated;

-- 10. Rastreo por folio + teléfono (devuelve solo lo necesario, sin dirección ni correo)
drop function if exists public.track_order(text, text);

create function public.track_order(p_folio text, p_phone text)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'folio', o.folio,
    'created_at', o.created_at,
    'order_status', o.order_status,
    'shipping_method', o.shipping_method,
    'city', o.city,
    'state', o.state,
    'total', o.total,
    'items', o.items,
    'carrier', o.carrier,
    'tracking_number', o.tracking_number,
    'tracking_url', o.tracking_url
  )
  from public.orders o
  where o.folio = upper(trim(p_folio))
    and length(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g')) >= 10
    and right(regexp_replace(o.customer_phone, '\D', '', 'g'), 10)
      = right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 10)
  limit 1;
$$;

revoke all on function public.track_order(text, text) from public;
grant execute on function public.track_order(text, text) to anon, authenticated;

-- 11. Bucket de Storage para fotos de refacciones (lectura pública, escritura SOLO admin)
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
  with check (bucket_id = 'parts-images' and public.is_admin());

-- Necesaria porque la app sube con upsert: true
drop policy if exists "Admin puede actualizar imágenes" on storage.objects;
create policy "Admin puede actualizar imágenes"
  on storage.objects for update to authenticated
  using (bucket_id = 'parts-images' and public.is_admin())
  with check (bucket_id = 'parts-images' and public.is_admin());

drop policy if exists "Admin puede eliminar imágenes" on storage.objects;
create policy "Admin puede eliminar imágenes"
  on storage.objects for delete to authenticated
  using (bucket_id = 'parts-images' and public.is_admin());
