# Victoria Motors — Tienda en Línea y Panel de Administrador

Aplicación web lista para desplegar en **GitHub Pages / Vercel / Netlify** conectada a **Supabase** y a un catálogo externo de vehículos en JSON (`/data/vehicles-mx.json`).

## Estructura del proyecto
- `index.html` — Aplicación principal (Tienda + Panel Admin).
- `data/vehicles-mx.json` — Catálogo externo ligero de marcas, modelos, años y motores en México.
- `assets/` — Logotipo e imágenes base de refacciones.
- `supabase_schema.sql` — Script SQL para crear tablas, vista pública, políticas RLS y bucket de Storage en Supabase.

## Pasos para conectar Supabase
1. Crea un proyecto gratuito en [Supabase](https://supabase.com).
2. Abre **SQL Editor → New query**, pega el contenido de `supabase_schema.sql` y presiona **Run**.
3. Ve a **Authentication → Users → Add user** y crea tu cuenta de Administrador (correo y contraseña).
4. Ve a **Project Settings → API** y copia tu **Project URL** y tu **anon public key**.
5. Abre `index.html`, busca las constantes `SUPABASE_URL` y `SUPABASE_ANON_KEY` y pega tus datos.
6. Sube el proyecto a GitHub y publícalo en **Vercel**, **Netlify** o **GitHub Pages**.
