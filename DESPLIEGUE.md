# Despliegue en InfinityFree — DetallesTere (PHP)

Guía completa y ejecutable de la aplicación `DetallesTerePHP/` en **InfinityFree** (hosting PHP compartido, plan gratuito), con foco en la **base de datos**.

**Entorno verificado (no contradecir):**

- PHP 8.4, MySQL 8.0 / MariaDB 11.4, phpMyAdmin incluido, `.htaccess` soportado (mod_rewrite), SSL gratis.
- Sin SSH, sin cron en el plan gratuito, ~5 GB de disco, subdominios gratis y dominio propio, hasta ~400 bases de datos por cuenta.
- El host **no** ofrece SQL Server ni PostgreSQL ni `pdo_sqlsrv`: la app ya fue migrada a **PDO + `pdo_mysql`**.
- Los datos de conexión MySQL **no** son `localhost`: el panel entrega un hostname tipo `sqlXXX.infinityfree.com`, un nombre de base y un usuario con prefijo `if0_...`; la contraseña la eliges tú en el panel.

> Reglas del código (respetarlas tal cual): el `.env` se lee de la **raíz del proyecto** (`app/lib/Entorno.php` → `APP_RUTA/.env`); la raíz web debe ser `public/` (front controller `public/index.php` + reescrituras de `public/.htaccess`); `BASE_URL` se calcula solo a partir de `SCRIPT_NAME` (no hay que configurarla).

---

## Requisitos previos

| Requisito | Detalle |
|---|---|
| Cuenta InfinityFree | Plan gratuito creada en <https://www.infinityfree.com> y activada desde el panel (VistaPanel). |
| Dominio o subdominio | Subdominio gratis (`algo.infinityfreeapp.com`) o dominio propio ya añadido en el panel. Si es dominio propio, apunta los nameservers que indica el panel y espera a que propague (si no, verás la página por defecto del host). |
| PHP 8.x | El panel sirve **PHP 8.4**. La app usa sintaxis PHP 8.1+ (`match`, `str_contains`, tipos `readonly`, retorno `never`): no funciona en PHP 7. |
| Extensión `pdo_mysql` | Viene activa por defecto en InfinityFree; es la única extensión de BD que la app necesita. No hay ni hará falta `pdo_sqlsrv`/ODBC. |
| Sin SSH ni cron | La limpieza de cotizaciones es **oportunista** por peticiones (`CLEANUP_MINUTES`): el plan gratuito no necesita cron para nada. |
| Paquete local | La carpeta `DetallesTerePHP/` de este repositorio (rama `php`), incluida la carpeta de scripts `DetallesTerePHP/db/mysql/`. |

---

## Paso 1 — Crear la base de datos

1. En el panel: **Databases → MySQL Databases** (según la versión del panel: *MySQL Databases* o *Bases de datos*).
2. **Create New Database**: pon un nombre (el panel le antepondrá el prefijo de tu cuenta, p. ej. `if0_12345678_`) y elige/define la contraseña. El panel crea a la vez la base, el usuario y le asigna la contraseña.
3. **Guarda estos 4 valores** (pestaña *Account Details* / la propia sección de BD los muestra siempre):

| Valor | Ejemplo (NO uses estos) | Origen |
|---|---|---|
| Hostname | `sql309.infinityfree.com` | panel (nunca `localhost`) |
| Base de datos | `if0_12345678_DetallesTereDB` | al crear la BD |
| Usuario | `if0_12345678_app` | al crear la BD (usuario con prefijo) |
| Contraseña | la que elegiste tú | la definiste en el panel |

> ⚠️ **Advertencia de seguridad:** estos 4 valores **solo** viven en el `.env` del servidor (Paso 4). No los pegues en ningún archivo del código que vayas a subir (`config.php`, vistas, scripts `db/*.sql`...), no los subas al repositorio (`.gitignore` ya excluye `.env`) y no los compartas por correo o chat.

El plan permite hasta ~400 bases de datos por cuenta; para esta app usa **una sola**.

---

## Paso 2 — Importar el esquema y los datos

### 2.1 De dónde salen los scripts

Usa **exclusivamente** la carpeta del paquete de despliegue:

```text
DetallesTerePHP/db/mysql/
├── 01_schema_DetallesTereDB.sql
├── 02_seed_DetallesTereDB.sql
├── 03_seed_500_registros.sql      (opcional)
├── 04_consultas_powerbi.sql       (opcional)
└── 05_usuarios_y_permisos.sql     (usuario MySQL de mínimos privilegios)
```

> ❌ **No importes** `DetallesTerePHP/db/*.sql` (raíz de `db/`: son de **SQL Server**, traen `dbo.` y `GO` y fallarán en MySQL) ni `DetallesTerePHP/db/pg/` (**PostgreSQL**).

### 2.2 Orden exacto de importación

En **phpMyAdmin** (panel → **Databases → phpMyAdmin**), repite estos pasos **en este orden**:

1. En el panel izquierdo, **selecciona la base creada en el Paso 1** (si no la seleccionas, importarás en la base equivocada).
2. Pestaña **Importar** → **Seleccionar archivo** → elige el `.sql` → **Continuar**.
3. Espera el mensaje de «La importación se ha ejecutado correctamente».
4. Repite con el siguiente archivo.

| Orden | Archivo | Qué hace | Obligatorio |
|---|---|---|---|
| 1 | `01_schema_DetallesTereDB.sql` | Crea las tablas del esquema | **Sí** |
| 2 | `02_seed_DetallesTereDB.sql` | Usuario `admin` inicial + categoría «Sin categoría» | **Sí** |
| 3 | `03_seed_500_registros.sql` | Datos de demostración (cientos de filas por tabla, hasta ~500) | Opcional |
| 4 | `04_consultas_powerbi.sql` | Consultas/vistas para Power BI | Opcional |
| 5 | `05_usuarios_y_permisos.sql` | Usuario MySQL de mínimos privilegios (ver Paso 3) | Ver Paso 3 |

### 2.3 Errores que son normales

- **`#1050 - Table '...' already exists`** o avisos de claves duplicadas: significa que ese paso ya se ejecutó antes. Es inofensivo; para rehacer desde cero, elimina todas las tablas (o crea una BD nueva en el Paso 1) y vuelve a empezar por el `01`.
- **«El archivo supera el tamaño máximo de subida»**: usa la pestaña **SQL** de phpMyAdmin y pega el contenido del archivo por partes.
- **`Access denied` al importar**: no debería pasar (el usuario del panel es dueño de su base). Revisa que seleccionaste la BD correcta en el panel izquierdo.
- **Fallo en `05` con «Access denied to create user»**: normal en hosts compartidos → sigue adelante y usa el usuario del panel (Paso 3, Opción A).

### 2.4 Verificación final

En la pestaña **SQL** de phpMyAdmin, con la base seleccionada:

```sql
SHOW TABLES;
SELECT COUNT(*) FROM USUARIO;
```

- `SHOW TABLES` debe listar 23 tablas: 22 tablas de negocio más `INTENTO_LOGIN`.
- `SELECT COUNT(*) FROM USUARIO;` → **1** (el `admin` del seed). Con el `03` cargado, el resto de tablas tendrán cientos de filas.
- Extra: `SELECT COUNT(*) FROM CATEGORIA;` → ≥ 1 («Sin categoría»).

---

## Paso 3 — Usuario MySQL de mínimos privilegios

**Cómo funciona en InfinityFree:** el usuario de BD **lo crea el panel** junto con la base (no existe un formulario libre de «crear usuario» como en un servidor propio). Ese usuario ya tiene privilegios **sobre esa base concreta y solo esa base**, que es el aislamiento real posible en hosting compartido.

**Privilegios que la app necesita (verificado en el código):** solo DML sobre las tablas de la app —

- `SELECT`, `INSERT`, `UPDATE`, `DELETE`
- **Nada de** `DROP`, `ALTER`, `GRANT`, `CREATE DATABASE`, ni acceso a otras bases. (El código solo ejecuta consultas preparadas de lectura/escritura y un `SET time_zone` de sesión.)

Dos formas de conseguirlo:

| Opción | Cómo | Cuándo |
|---|---|---|
| **A — Usuario del panel (recomendada)** | Usa directamente el usuario y la contraseña del panel en `DB_USER` / `DB_PASSWORD` del `.env`. Ya cumple mínimos privilegios a nivel de base. | Siempre; es lo más simple y estable en InfinityFree. |
| **B — Usuario dedicado de la app** | Importa `db/mysql/05_usuarios_y_permisos.sql` en phpMyAdmin: crea un usuario de aplicación con `GRANT SELECT, INSERT, UPDATE, DELETE ON <tu_base>.* TO '...'@'%'` (sin `DROP`/`GRANT`). Después usa **ese** usuario en `.env`. | Si tu entorno permite `CREATE USER`. Si el script falla con «Access denied to create user», es normal en hosts compartidos: vuelve a la Opción A y deja el `05` para entornos donde sí se permita. |

> Regla de oro: las credenciales del usuario de BD solo se guardan en el `.env` del servidor; nunca en el repositorio, nunca en los scripts SQL que se suben al sitio.

---

## Paso 4 — Configurar `.env`

**Dónde va en el servidor:** en la **raíz del proyecto**, junto a `app/`, `public/` y `db/`, **fuera de `public/`**. La app lo lee como `APP_RUTA/.env` (raíz del proyecto), nunca desde la raíz web.

**Cómo crearlo:** en el File Manager, crea el archivo `.env` en la raíz del proyecto con formato `CLAVE=valor` (sin espacios alrededor del `=`). Truco si el gestor no deja crear archivos ocultos: sube `.env.example` y **renómbralo a `.env`**, luego edita los valores. Si una contraseña contiene espacios o símbolos raros, entrecomíllala (`DB_PASSWORD="mi pasa$sw0rd"`): el lector admite comillas.

**Todas las claves con su valor en InfinityFree** (plantilla: `DetallesTerePHP/.env.example`):

| Clave | Valor en InfinityFree | Notas |
|---|---|---|
| `DB_HOST` | `sqlXXX.infinityfree.com` (el del panel) | **No** es `localhost` ni `127.0.0.1` |
| `DB_PORT` | `3306` | Puerto MySQL estándar |
| `DB_NAME` | Nombre exacto de la BD del panel | p. ej. `if0_12345678_DetallesTereDB` |
| `DB_USER` | Usuario exacto del panel (o el del `05`, Opción B) | Lleva prefijo `if0_...` |
| `DB_PASSWORD` | La contraseña que elegiste en el panel | Entrecomíllala si tiene espacios/símbolos |
| `DB_CHARSET` | `utf8mb4` | |
| `SESSION_MINUTES` | `30` | Minutos de inactividad antes de cerrar sesión |
| `CLEANUP_MINUTES` | `15` | Limpieza oportunista de cotizaciones vencidas (sin cron) |
| `APP_TIMEZONE` | `America/Lima` | Zona horaria de la app y de `NOW()` en MySQL |
| `COOKIE_SECURE` | `true` | Solo con HTTPS activo (Paso 6); si aún no lo tienes, déjalo `false` hasta activarlo |
| `APP_PRODUCTION` | `true` | En producción: no se vuelcan trazas en pantalla |

**Por qué `.env` nunca se sube al repositorio ni queda público:**

- `.env` está en `DetallesTerePHP/.gitignore`: **nunca** se versiona ni se sube por git/FTP como parte del código; se crea directamente en el servidor.
- En el servidor queda **fuera de `public/`**, así que la raíz web no lo sirve.
- Red de seguridad adicional: `public/.htaccess` ya bloquea los archivos `<FilesMatch "^\.env">` por si la raíz web apuntara por error a la raíz del proyecto, y el `.htaccess` raíz del Paso 5 lo bloquea también en la raíz del proyecto.

---

## Paso 5 — Subir los archivos

### 5.1 Qué subir y qué NO subir

| Subir | NO subir |
|---|---|
| `app/` (todo) | `.env` local (se crea en el servidor: Paso 4) |
| `public/` (todo, **incluido su `.htaccess`**) | `.git/` |
| `db/mysql/` (opcional pero recomendado, para reimportar) | `docker-compose.yml`, `Dockerfile` |
| `README.md`, `.env.example` (opcional) | `db/pg/` y los `db/*.sql` de raíz de `db/` (SQL Server/PostgreSQL) |
| | `var/log/*.log` locales (se regeneran) |

### 5.2 Cómo subirlo

- **File Manager** (panel → *Files* → *File Manager*): sube el contenido de `DetallesTerePHP/` dentro de la carpeta `htdocs/` (verás `htdocs/app`, `htdocs/public`, `htdocs/db`, …).
- **FTP** (alternativa): los datos FTP (host, usuario, contraseña) están en el panel, en *Account Details* / *Files → FTP Accounts*. Al conectarte llegas a la raíz de la cuenta, donde está `htdocs/`.

### 5.3 DocumentRoot: `public/` debe ser la raíz web

En el plan gratuito de InfinityFree **no se puede cambiar la DocumentRoot del dominio principal**: siempre es `htdocs/`. Hay dos formas válidas:

#### Opción A — raíz web real en `public/` (la más limpia)

1. Sube el proyecto completo a `htdocs/DetallesTerePHP/`.
2. Crea un **subdominio** gratis (panel → *Domains → Subdomains*). Si el formulario muestra un campo de carpeta/directorio, apúntalo a `htdocs/DetallesTerePHP/public`.
3. La app queda en `https://app.tudominio.com/`: `public/` **es** la raíz web, `BASE_URL` queda vacía y `.env`, `app/` y `db/` quedan **fuera** de la raíz web (accesibles solo vía File Manager/FTP).

#### Opción B — `public/` como carpeta visible (la estándar en InfinityFree)

1. Sube el proyecto completo a `htdocs/` (contenido directo de `DetallesTerePHP/`).
2. Entra **siempre** por `https://tudominio.com/public/`.
3. El `.htaccess` que ya trae `public/.htaccess` hace todo el trabajo sin tocar nada:
   - reescribe todo lo que no sea archivo ni carpeta a `index.php` (front controller) — el enrutado `/login`, `/panel`, `/inventario`… funciona dentro de `/public/`;
   - `Options -Indexes -MultiViews`, cabeceras de seguridad, compresión y caché de estáticos;
   - bloqueo de `.env` dentro de `public/`.
4. `BASE_URL` se calcula sola (`/public`) desde `SCRIPT_NAME`, así que CSS, JS y enlaces (`url('/assets/...')`, `url('/panel')`) apuntan a `/public/...` y funcionan **sin configurar nada**.
5. **Obligatorio:** bloquea lo sensible en la raíz del proyecto. Crea este `.htaccess` en la raíz del proyecto (junto a `app/` y `public/`, es decir `htdocs/.htaccess`):

```apache
# Raíz del proyecto cuando public/ es carpeta visible (Opción B)
Options -Indexes

# Nunca servir archivos de configuración ni ocultos (.env, .git, .user.ini...)
<FilesMatch "^\.">
    Require all denied
</FilesMatch>

<IfModule mod_rewrite.c>
    RewriteEngine On
    # Código y datos: jamás por HTTP
    RewriteRule ^(app|db|var)/ - [F,L]
    RewriteRule ^(Dockerfile|docker-compose\.yml)$ - [F,L]
</IfModule>
```

> Si al subir esto recibieras un **500**, comenta la línea `Options -Indexes`: algunos hosts no permiten `Options` en `.htaccess` (ver tabla de errores).

**Opcional (URLs sin `/public`):** para que funcione escribiendo `https://tudominio.com/login` (sin `/public`), añade al final del `.htaccess` raíz, **después** de las reglas de bloqueo anteriores:

```apache
<IfModule mod_rewrite.c>
    RewriteEngine On
    RewriteRule ^$ /public/ [R=301,L]
    RewriteCond %{REQUEST_FILENAME} !-f
    RewriteCond %{REQUEST_FILENAME} !-d
    RewriteRule ^ public/index.php [QSA,L]
</IfModule>
```

(`BASE_URL` sigue saliendo `/public`, así que tras el login todos los enlaces llevan `/public/…` de forma coherente.)

### 5.4 Permisos de `var/`

La app escribe en `var/log/app.log` (los intentos de login viven en la tabla `INTENTO_LOGIN` de la BD) y crea esos directorios sola. Si algo fallara por permisos, crea la carpeta `var/` manualmente en el File Manager.

---

## Paso 6 — HTTPS

1. En el panel, busca **SSL/TLS Certificates** (o *Free SSL*, en la sección de seguridad/dominio): añade tu dominio/subdominio, emite el certificado gratis (Let's Encrypt) y **espera a que aparezca activo** (puede tardar unos minutos). Si tu dominio temporal no admite SSL, usa un subdominio o dominio propio.
2. Fuerza `https://` añadiendo esto **al principio** de `public/.htaccess` (y también al `.htaccess` raíz si usas la Opción B). Debe ir **antes** de la reescritura al front controller, o la petición se resolvería en `http://`:

```apache
<IfModule mod_rewrite.c>
    RewriteEngine On
    RewriteCond %{HTTPS} off
    RewriteRule ^(.*)$ https://%{HTTP_HOST}%{REQUEST_URI} [R=301,L]
</IfModule>
```

3. Comprueba: `http://...` redirige (301) a `https://...` y el candado aparece. **Actives el SSL antes que el redirect**: si rediriges a `https://` sin certificado aún, el navegador mostrará error de seguridad o un bucle.
4. Con HTTPS activo, `COOKIE_SECURE=true` (Paso 4) ya es correcto: la cookie de sesión `DETALLESTERESESS` se emite marcada `Secure`.

---

## Paso 7 — Primera ejecución y verificación

### Lista de comprobación

1. Abre la URL canónica (`https://tudominio.com/public/` en Opción B, `https://app.tudominio.com/` en Opción A) → debe redirigir al login.
2. Entra con el usuario del seed: **`admin` / `Admin123!`**.
3. Abre **`/panel`** → se muestra el saludo y el panel.
4. Ve a **Inventario → Nuevo artículo** → rellena los datos y guarda → el artículo aparece en el listado.
5. Busca/filtra el listado y comprueba su paginación si hay más de una página.
6. Verifica en phpMyAdmin que el dato llegó a **tu** base: `SELECT COUNT(*) FROM PRODUCTO;` (el conteo debe reflejar el artículo creado).
7. **Cierra sesión** y comprueba que entrar a `/panel` sin sesión vuelve al login.
8. **Cambia de inmediato la contraseña del admin seed** (*Usuarios* → editar) y repite el paso 2 con la nueva contraseña.

### Cómo comprobar que la conexión a BD funciona

- **Si funciona:** el login entra, el listado muestra datos y los conteos de phpMyAdmin cambian al usar la app.
- **Si falla:** verás una página **500** con el mensaje exacto:

  > *«No se pudo contactar con la base de datos. Revisa la configuración del .env.»*

  Ese mensaje lo emite `public/index.php` cuando hay un `PDOException`: significa que PHP **no pudo abrir la conexión** con los datos del `.env` — contraseña/usuario/BD/host incorrectos, `.env` ausente (se usaría `localhost` por defecto y fallaría) o `pdo_mysql` deshabilitada.
- El detalle técnico real (p. ej. `Access denied for user ...`, `Unknown database ...`) queda en el log **`var/log/app.log`** (ábrelo con el File Manager). Con `APP_PRODUCTION=true`, `display_errors` está apagado y el detalle solo va al log. Corrige el `.env` y recarga.

---

## Errores frecuentes

| Síntoma | Causa probable | Solución |
|---|---|---|
| **`500 Internal Server Error`** | PHP fatal (versión < 8.1), directiva `.htaccess` no permitida en el host (p. ej. `Options`), o `var/` no escribible | Revisa `var/log/app.log`. Si el log está vacío, comenta `Options -Indexes -MultiViews` en `public/.htaccess` (y en el `.htaccess` raíz) y recarga; verifica la versión de PHP en el panel |
| **«No se pudo contactar con la base de datos…»** o `Access denied for user 'X'@'Y'` | `.env` con datos incorrectos: `DB_HOST` ≠ `localhost`, usuario con prefijo `if0_...`, o contraseña distinta de la del panel; o `.env` no existe | Reescribe el `.env` con los 4 valores exactos del Paso 1; el detalle está en `var/log/app.log` |
| **`Unknown database '...'`** | `DB_NAME` mal escrito o la base fue eliminada | Corrige `DB_NAME` en `.env`, o recrea la BD y repite el Paso 2 |
| **«The page you requested was not found»** | Dominio/subdominio aún sin propagar o apuntando mal; o ruta inexistente en la raíz web (en Opción B la app vive en `/public/`) | Espera la propagación/nameservers del panel; entra por `/public/`; confirma que subiste a `htdocs/` |
| **CSS/JS en 404 / página sin estilos** | `BASE_URL` no coincide con la estructura real: entras por una URL distinta de la prevista (doble `/public/public`, mezcla de subdominio y dominio, cambio de Opción B a A sin limpiar) | Entra siempre por la misma URL canónica; `BASE_URL` se calcula sola de `SCRIPT_NAME`, no se configura; purga la caché del navegador o actualiza el sufijo `?v=` de `app.css` en `app/vista/comunes/cabecera.php` |
| **Login que no persiste / cookies no guardadas** | `COOKIE_SECURE=true` sin HTTPS activo (la cookie `Secure` no se envía por `http://`), o mezcla de `http` y `https` | Activa el SSL (Paso 6); mientras tanto puedes dejar `COOKIE_SECURE=false`; permite las cookies del sitio |
| **Sesión que no persiste** (te devuelve al login) | Accedes con URLs distintas (con/sin `www`, con/sin `https`, con/sin `/public`): la cookie se emite para otro host/ruta (`path=BASE_URL`) | Elige **una** URL canónica con HTTPS y úsala siempre; revisa en DevTools que exista la cookie `DETALLESTERESESS` con `Secure` e `HttpOnly` |
| **Lentitudes, «Resource limit exceeded», «account suspended»** | Límites del plan gratuito (CPU/día, visitas) o incumplimiento de las condiciones de uso | Revisa los avisos y el uso de recursos en el panel; reduce tráfico/peticiones innecesarias, espera al reinicio diario de cuota; si la suspensión es por contenido, contacta al soporte de InfinityFree |

---

## Checklist de seguridad post-despliegue

- [ ] `.env` **no** está en `public/` ni es accesible por URL: prueba `https://dominio/.env` y `https://dominio/public/.env` → deben dar **403/404**, nunca el contenido.
- [ ] `.env` **no** está en el repositorio (`.gitignore` lo excluye) y no se subió `.git/` al servidor.
- [ ] `APP_PRODUCTION=true` (sin trazas de errores en pantalla).
- [ ] `COOKIE_SECURE=true` **y** HTTPS activo + forzado con 301.
- [ ] Usuario de BD con mínimos privilegios: `SELECT, INSERT, UPDATE, DELETE` únicamente, sin `DROP`/`GRANT`, y aislado en su base (Opción A del Paso 3 ya lo garantiza a nivel de base).
- [ ] Contraseña del usuario seed `admin` cambiada tras el primer login.
- [ ] Directorios sensibles no accesibles por HTTP: `/app`, `/db`, `/var`, `/.env`, `/.git`, `/Dockerfile`, `/docker-compose.yml` → **403/404** (Paso 5, `.htaccess` raíz).
- [ ] `Options -Indexes` activo: ninguna carpeta muestra listado de archivos.
- [ ] Copias de seguridad programadas de la BD exportadas periódicamente desde phpMyAdmin (sin cron en el plan gratuito, hazlo manualmente; ver abajo).

---

## Actualizaciones futuras

Para volver a subir código **sin perder `.env` ni la BD**:

1. **Antes de nada:** exporta la BD (ver sección siguiente) y guarda una copia local de la versión actual de `app/` + `public/` (un zip sirve para volver atrás).
2. Sube **solo** `app/` y `public/` (sobrescribiendo). **No** subas tu `.env` local, **no** borres `var/` y **no** toques la BD salvo que cambie el esquema.
3. Si cambió el esquema: importa **solo** el/los script nuevo(s) en phpMyAdmin. Nunca reimportes `01_schema...` sobre una base con datos sin tener copia.
4. Si cambias CSS/JS: actualiza el sufijo `?v=` de `app.css` en `app/vista/comunes/cabecera.php` para forzar recarga (`public/.htaccess` pone 7 días de caché a css/js).
5. Verifica tras cada subida: login, crear un artículo y mirar `var/log/app.log` si algo falla.

---

## Rollback / copias de seguridad

**Exportar (backup) desde phpMyAdmin:**

1. Panel izquierdo → selecciona la base de la app.
2. Pestaña **Exportar** → método **Rápida** → formato **SQL** → **Continuar/Descargar**.
3. Guarda el archivo con fecha, p. ej. `DetallesTereDB_2026-12-05.sql`. Guárdalo fuera del repositorio (contiene todos los datos).

**Restaurar (rollback):**

1. phpMyAdmin → pestaña **Importar** → selecciona el archivo de backup → **Continuar**.
2. Si la base ya tiene tablas y aparecen errores «table already exists», **elimina antes todas las tablas** (seleccionarlas en el panel izquierdo → *Eliminar*) o exporta con la opción de incluir `DROP TABLE` y vuelve a importar.
3. Si el rollback es de **código**: re-sube el zip de la versión anterior de `app/` + `public/` (el `.env` y la BD no se tocan).

> Recomendación: exporta la BD antes de cada actualización de esquema y, como mínimo, una copia mensual mientras la app esté en producción.
