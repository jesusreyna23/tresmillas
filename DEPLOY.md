# Guía de Despliegue: Railway + Render + Cloudflare Pages

## 1. Base de Datos MySQL en Railway
1. Crea un proyecto en **Railway** y agrega el servicio **MySQL**.
2. En la pestaña **Variables** (o **Connect** → *Public Network*) de MySQL, copia tu `MYSQL_URL` pública (formato `mysql://root:PASSWORD@HOST:PORT/railway`) o las variables individuales (`MYSQLHOST`, `MYSQLUSER`, `MYSQLPASSWORD`, `MYSQLDATABASE`, `MYSQLPORT`).
3. **No necesitas importar SQL manualmente**: al iniciar el backend en Render, `db/conection.js` crea automáticamente todas las tablas (`usuarios`, `puestos`, `pagos_mercadopago`, `productos`, `ordenes`, `notificaciones`) y carga los datos iniciales si están vacías.

---

## 2. Backend Node.js en Render
1. Sube este repositorio a GitHub (`.gitignore` ya excluye `.env`, `.env1` y `node_modules/`).
2. En **Render**, crea un nuevo **Web Service** conectado al repositorio (o usa **New → Blueprint** para leer `render.yaml` automáticamente):
   - **Build Command**: `npm install`
   - **Start Command**: `npm start`
   - **Health Check Path**: `/health`
3. En **Environment Variables** del servicio en Render agrega:
   - `MYSQL_URL`: pega la URL pública de Railway (o `DB_HOST`, `DB_USER`, `DB_PASSWORD`, `DB_NAME`, `DB_PORT` + `DB_SSL=true`).
   - `MERCADOPAGO_ACCESS_TOKEN`: tu token de Mercado Pago.
   - `MERCADOPAGO_PUBLIC_KEY`: tu public key de Mercado Pago.
   - `CORS_ORIGIN`: `*` (o la URL de Cloudflare Pages, ej. `https://tu-app.pages.dev`).
4. Una vez desplegado, copia tu URL de Render (ej. `https://tres-millas-api.onrender.com`) y verifica `/health` en el navegador.

---

## 3. Frontend Flutter Web en Cloudflare Pages
Compila el frontend pasando la URL real de tu backend en Render mediante `--dart-define=API_URL=...`:

```bash
cd flutter_application_1
flutter build web --release --dart-define=API_URL=https://tres-millas-api.onrender.com
```

Luego sube la carpeta `flutter_application_1/build/web` a **Cloudflare Pages**:
- **Opción A (CLI con Wrangler)**:
  ```bash
  npx wrangler pages deploy flutter_application_1/build/web --project-name=tres-millas
  ```
- **Opción B (Panel de Cloudflare Pages → Direct Upload)**:
  Arrastra y suelta el contenido de `flutter_application_1/build/web`. El archivo `_redirects` incluido maneja las rutas SPA automáticamente.
