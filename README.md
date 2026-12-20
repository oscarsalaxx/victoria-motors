# Victoria Motors — Tienda en Línea y Panel de Administrador

Aplicación web lista para desplegar en **GitHub Pages / Vercel / Netlify** conectada a **Supabase** y a un catálogo externo de vehículos en JSON (`/data/vehicles-mx.json`).

## Estructura del proyecto
- `index.html` — Aplicación principal (Tienda + Panel Admin).
- `data/vehicles-mx.json` — Catálogo externo ligero de marcas, modelos, años y motores en México.
- `assets/` — Logotipo e imágenes base de refacciones.
- `supabase_schema.sql` — Script SQL: tablas, administradores, pedidos, funciones `create_order` y `track_order`, políticas RLS y bucket de Storage.

## Pasos para conectar Supabase
1. Crea un proyecto gratuito en [Supabase](https://supabase.com).
2. Ve a **Authentication → Providers → Email** y activa **Confirm email**.
3. Ve a **Authentication → Users → Add user** y crea las cuentas de Administrador (correo y contraseña). Los correos deben ser los que aparecen en `supabase_schema.sql` (sección "Administradores") y estar confirmados.
4. Abre **SQL Editor → New query**, pega el contenido de `supabase_schema.sql` y presiona **Run**. Ejecútalo después de crear a los administradores; si agregas otro más tarde, vuelve a ejecutarlo.
5. Ve a **Project Settings → API** y copia tu **Project URL** y tu **anon public key**.
6. Abre `index.html`, busca las constantes `SUPABASE_URL` y `SUPABASE_ANON_KEY` y pega tus datos.
7. Sube el proyecto a GitHub y publícalo en **Vercel**, **Netlify** o **GitHub Pages**.

## Seguridad
- El permiso de administrador se decide en la base de datos (tabla `public.admins`), no en `index.html`. La lista `ADMIN_EMAILS` del HTML solo muestra u oculta la interfaz.
- Los pedidos se crean con `create_order()`, que recalcula precios, envío, total y folio en el servidor.
- Ejecuta siempre la versión actual de `supabase_schema.sql`: una versión anterior deja datos internos expuestos.
