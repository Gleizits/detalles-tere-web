# ARQUITECTURA — sistema DetallesTere (versión PHP)

Descripción de la arquitectura del sistema **DetallesTere** en la rama
`php`: migración de la versión Java/Servlet-JSP a **PHP 8.2 puro sin
frameworks**, con patrón **Modelo–Vista–Controlador** y front controller.
El código vive en `DetallesTerePHP/` y `public/` es el único directorio
expuesto al navegador.

Documentos hermanos: `SEGURIDAD.md` (protecciones y hallazgos) y
`HOSTING.md` (despliegue de la variante TypeScript, referencia).

---

## 1. Capas

```mermaid
flowchart TD
    N[Navegador] --> A[Apache + .htaccess<br/>mod_rewrite → index.php]
    A --> B[public/index.php<br/>front controller]
    B --> C[app/bootstrap.php<br/>.env, autoloader, sesión, errores]
    C --> D[Seguridad::cabecerasSeguridad<br/>CSP y cabeceras]
    D --> E{Enrutador<br/>app/rutas.php}
    E -->|pública /login| G[Seguridad::exigirLogin]
    E -->|soloAdmin| H[Seguridad::exigirAdmin]
    E -->|cualquiera| F[Seguridad::verificarCsrf]
    F --> G --> H --> I[Controlador concreto<br/>index() | procesar()]
    I --> J[(DAO<br/>app/dao/*.php)]
    J --> K[(MySQL/MariaDB<br/>PDO · consultas preparadas)]
    I --> L[Vista::mostrar<br/>app/vista/*.php + comunes/]
    L --> N
```

| Capa MVC | Carpeta | Contenido (n.º de archivos) |
|---|---|---|
| **Modelo** (dominio) | `DetallesTerePHP/app/modelo/` | 24 clases de negocio: `Usuario`, `Caja`, `Venta`, `Pedido`, `InventarioItem`, `Pagina`… Sin SQL ni dependencias de controladores. |
| **Modelo** (persistencia) | `DetallesTerePHP/app/dao/` | 17 DAO (`UsuarioDAO`, `VentaDAO`, `PedidoDAO`…): **único** lugar donde vive el SQL de lectura/escritura. |
| **Vista** | `DetallesTerePHP/app/vista/` | 13 vistas PHP + `comunes/` (`cabecera.php`, `pie.php`, `paginacion.php`). Sin SQL ni acceso a la BD: solo HTML, `e()`, bucles y condicionales. |
| **Controlador** | `DetallesTerePHP/app/controlador/` | 11 controladores concretos + `ControladorBase`. Dos métodos por módulo: `index()` (GET) y `procesar()` (POST). |
| **Seguridad** (transversal) | `app/lib/Seguridad.php` + `app/bootstrap.php` + `public/index.php` | Sustituye a los 4 filtros y al listener de `web.xml` (cabeceras, CSRF, autenticación, rol). |
| **Utilerías** | `DetallesTerePHP/app/lib/` | `Enrutador`, `ConexionDB`, `Vista`, `helpers.php`, `Entorno`, `Paginacion`, `ExcepcionHttp`, `ExcepcionNegocio`. |

Las vistas viven **fuera de `public/`**: la URL nunca puede abrirlas
directamente (`Vista::rutaVista()` además valida el nombre con
`[^a-z0-9_]`).

---

## 2. Flujo de una petición, paso a paso

1. **Apache** recibe la petición. Si el fichero no existe
   (`RewriteCond %{REQUEST_FILENAME} !-f`), `public/.htaccess` reescribe a
   `index.php` (`QSA`). Los ficheros de `public/assets/**` los sirve el
   propio servidor.
2. **`public/index.php`** incluye `app/bootstrap.php`:
   define `APP_RUTA`, `PUBLIC_RUTA`, `BASE_URL`; carga `.env` con
   `Entorno::cargar()`; registra el autoloader (`Modelo\`, `Dao\`,
   `Controlador\`, resto → `app/lib/`); aplica la zona horaria; configura
   y **arranca la sesión** (`DETALLESTERESESS`); configura `display_errors` según `APP_PRODUCTION`,
   registra errores y activa el manejador de errores.
3. **Ruta**: se calcula con `parse_url(REQUEST_URI)` y se le quita
   `BASE_URL` (`public/index.php:20-27`).
4. **Paso 1 de seguridad**: `Seguridad::cabecerasSeguridad($ruta)` emite
   CSP, anti-clickjacking y `Cache-Control`.
5. **Enrutado**: se instancia `Enrutador` y se ejecuta `rutas()`
   (`app/rutas.php`), que declara las rutas públicas, las de sesión y las
   `soloAdmin`.
6. **Recursos estáticos**: `/assets/**` se sirve con
   `servirRecursoEstatico()` (validación con `realpath()` contra
   `public/`) y termina la petición.
7. **`/`** redirige a `/panel` o `/login`.
8. **Paso 2 — CSRF**: `Seguridad::verificarCsrf()` (403 en cualquier POST
   sin token válido).
9. **Paso 3 — autenticación**: si la ruta no es pública,
   `Seguridad::exigirLogin()` redirige a `/login?destino=…`.
10. **Paso 4 — rol**: si la ruta está en `soloAdmin`,
    `Seguridad::exigirAdmin()` lanza `ExcepcionHttp(403)` si la sesión no
    es `admin`.
11. **Despacho**: `Enrutador::resolver($ruta, $metodo)` devuelve
    `[claseControlador, metodo]`, o `null` (404) o `ExcepcionHttp(405)`
    si la ruta existe con otro verbo.
12. **Controlador**: valida parámetros (`valorParam`/`enteroParam`/
    `decimalParam`), aplica reglas de negocio, llama al DAO y decide la
    respuesta: `ver()` (pinta), `ir()` (redirect 302) o `verSuelta()`
    (login, sin plantilla).
13. **DAO → PDO** (`ConexionDB::obtener()`) → MySQL/MariaDB. Las
    transacciones se manejan con `beginTransaction()`/`commit()`/
    `rollBack()`.
14. **Vista**: `Vista::mostrar($vista, $titulo, $seccion, $datos)` inyecta
    `$usuario`, `$csrfToken` y `$mensajesFlash`,     hace `extract($datos, EXTR_SKIP)`
    y hace `require` de `comunes/cabecera.php` + la vista +
    `comunes/pie.php`.
15. **Errores**: `ExcepcionHttp` → `pintarError()` (`public/error.php`);
    cualquier otro `Throwable` → `error_log` + mensaje genérico
    (`public/index.php:82-87`).

---

## 3. Mapa de módulos (`app/rutas.php`)

| URL | Verbo → controlador::método | Vista(s) | Rol |
|---|---|---|---|
| `/login` | GET `LoginControlador::mostrar` · POST `procesar` | `login.php` (página suelta) | público |
| `/logout` | GET/POST `LogoutControlador::procesar` | — (redirect) | sesión |
| `/` | — | redirect a `/panel` o `/login` | — |
| `/panel` | GET `PanelControlador::index` | `panel.php` | ambos |
| `/caja` | GET `CajaControlador::index` · POST `procesar` (abrir/cerrar) | `caja.php` | ambos |
| `/venta` | GET `VentaControlador::index` · POST `procesar` (agregar, eliminar, cotizar, cobrar…) | `venta.php` | ambos |
| `/pedidos` | GET `PedidoControlador::index` (`?id=`, `?nuevo=1`) · POST `procesar` | `pedidos.php`, `pedido_form.php`, `pedido_detalle.php` | ambos (cada quien lo suyo) |
| `/inventario` | GET `InventarioControlador::index` (`?nuevo=1`, `?editar=id`) · POST `procesar` (crear/editar/ajustar) | `inventario.php`, `inventario_form.php` | ambos (costos: solo admin) |
| `/ingresos` | GET/POST `IngresoControlador` | `ingresos.php` | **solo admin** |
| `/terminos` | GET/POST `TerminoControlador` | `terminos.php` | **solo admin** |
| `/reportes` | GET/POST `ReporteControlador` (+ descarga CSV) | `reportes.php` | **solo admin** |
| `/usuarios` | GET/POST `UsuarioControlador` | `usuarios.php` | **solo admin** |
| `/assets/**` | estáticos | `public/assets/{css,js,img,fonts}` | — |

El mapa de rutas **sustituye a las anotaciones `@WebServlet` y a los
`<filter-mapping>` de `web.xml`**: `Enrutador::publica()` equivale a
“sin autenticación”, `Enrutador::soloAdmin()` a
`RequiereAdministradorFilter`. Las acciones concretas de cada módulo se
resuelven dentro del controlador con el parámetro `accion`, igual que en
los servlets.

---

## 4. Estructura de carpetas

```
DetallesTerePHP/
├── app/
│   ├── bootstrap.php        # rutas base, .env, autoloader, sesión, errores
│   ├── config.php           # configuración compuesta desde Entorno
│   ├── rutas.php            # mapa de rutas (públicas / sesión / soloAdmin)
│   ├── controlador/         # ControladorBase + 11 controladores
│   ├── dao/                 # 17 DAO: todo el SQL de datos
│   ├── modelo/              # 24 entidades (sin dependencias)
│   ├── vista/               # 13 vistas + comunes/{cabecera,pie,paginacion}.php
│   └── lib/                 # Enrutador, Seguridad, Vista, ConexionDB,
│                            # Entorno, helpers.php, Paginacion, Excepcion*
├── db/
│   ├── mysql/               # motor de esta versión: MySQL/MariaDB
│   ├── pg/                  # variante histórica PostgreSQL/Neon
│   └── *.sql                # variante histórica SQL Server
├── public/                  # DocumentRoot: index.php, error.php, .htaccess, assets/
├── var/                     # logs y estado (NO versionado, ver deuda)
├── .env / .env.example
├── Dockerfile · docker-compose.yml · README.md
```

---

## 5. Capa de datos

- **Conector**: `app/lib/ConexionDB.php` → **PDO + `pdo_mysql`**, DSN con
  `charset=utf8mb4`, `ERRMODE_EXCEPTION`, `FETCH_ASSOC` y
  **`ATTR_EMULATE_PREPARES => false`**. Conexión perezosa y singleton por
  petición; `insertarId()` devuelve `lastInsertId()` en la misma conexión;
  `cerrar()` libera el PDO.
- **Patrón DAO**: cada tabla de negocio tiene su clase en `app/dao/`
  (`UsuarioDAO`, `CajaDAO`, `VentaDAO`, `PedidoDAO`, `InventarioDAO`,
  `ReporteDAO`…). Los controladores no construyen ni ejecutan SQL.
- **Transacciones**: `PedidoDAO::crear/abono/cancelar`,
  `VentaDAO::confirmarVenta…`, `IngresoDAO`, `InventarioDAO` usan
  `beginTransaction()` con `rollBack()` en `catch` y bloqueos de fila
  (`FOR UPDATE`) para los cruces de estado.
- **Scripts SQL**: viven en `DetallesTerePHP/db/mysql/`
  (`00_create_database`, `01_schema`, `02_seed`, `03_seed_500`,
  `04_consultas_powerbi`, `05_usuarios_y_permisos`, más `README.md`) en
  **dialecto MySQL/MariaDB**, que es lo que la configuración apunta y lo
  único que ofrecen los hosting PHP compartidos. Como referencia histórica
  quedan `db/` (**SQL Server**) y `db/pg/` (**PostgreSQL**), que no deben
  importarse en MySQL.
- **Zona horaria**: `ConexionDB` alinea `SET time_zone` con la de la app
  para que `NOW()` coincida con `date_default_timezone_set()`.

---

## 6. Manejo de estado

### Sesión

La sesión se arranca una sola vez en `app/bootstrap.php` (30 min de
inactividad, cookie `HttpOnly` + `SameSite=Lax` + `Secure` condicional).
Claves usadas:

| Clave | Contenido | Quién la escribe |
|---|---|---|
| `usuario` | `Modelo\Usuario` completo (id, nombre, rol…) | `LoginControlador::procesar()`, `UsuarioControlador::actualizarSesionSiCorresponde()` |
| `csrfToken` | token actual (32 bytes en hex) | `Seguridad::tokenCsrf()` / `rotarCsrf()` |
| `carrito` / `cotizacionId` | líneas de venta y cotización cargada | `VentaControlador` |
| `pedidoCarrito` | líneas de la reserva en curso | `PedidoControlador` |
| `_flash` | mensajes para la siguiente petición | `flash()` |

### Mensajes flash

- `flash($clave, $mensaje, $error, $titulo)` (`app/lib/helpers.php`)
  añade a `$_SESSION['_flash']`.
- `Vista::recogerFlash()` los **lee y borra** en una sola pasada antes de
  pintar, así cada mensaje se muestra una vez (equivalente a los atributos
  de sesión que ponían los servlets).
- Se pintan en `app/vista/comunes/cabecera.php` con `e()`.

### Otros estados

- Los carritos viven en sesión, **no** en base de datos: el stock solo se
  descuenta al cobrar (`VentaControlador::cobrar()`) o al crear la reserva
  (`PedidoControlador::crear()` → `PedidoDAO::crear()`).
- Las cotizaciones se persisten en `VENTA` con `ESTADO='COTIZACION'` y
  vencen a las 24 h; la limpieza está implementada en
  `VentaDAO::eliminarExpiradas()` y se ejecuta al abrir `/venta` mediante
  `LimpiezaCotizaciones`.

---

## 7. Validación de entrada y errores

| Herramienta | Uso | Dónde |
|---|---|---|
| `valorParam()` / `enteroParam()` / `decimalParam()` | lectura de `$_POST`/`$_GET` con `trim`, formato entero/decimal validado | `app/lib/helpers.php`, usados en los 9 controladores con formularios |
| `ExcepcionNegocio` | reglas de negocio que el usuario debe ver (stock insuficiente, “solo tus pedidos”, “abono supera el saldo”) | DAO y controladores; traducida a flash por `mensajeAmigable()`/`mensajeDe()` |
| `InvalidArgumentException` | errores de formulario: el controlador **repinta la vista conservando lo capturado** | `InventarioControlador::leerCampos()`, `UsuarioControlador::leerUsuario()` |
| `ExcepcionHttp(403/404/405)` | errores HTTP con mensaje controlado | `Seguridad`, `Enrutador`, `Vista::rutaVista()`, `public/index.php` |
| `Throwable` genérico | `error_log` + mensaje neutro en pantalla | `public/index.php`, `catch` de cada controlador |

Validaciones típicas de dominio: montos entre 0 y 1 000 000, cantidades
enteras > 0, stock no negativo (`UPDATE … WHERE STOCK_ACT + ? >= 0`),
fechas `Y-m-d` con `DateTimeImmutable::createFromFormat`, rol restringido
a `admin|empleado`, contraseña de 6 a 100 caracteres, adelanto mínimo del
50 % salvo admin.

---

## 8. Qué cambió respecto a la versión Java/JSP

| Java / JSP (rama `JSP`) | PHP (rama `php`) |
|---|---|
| `web.xml` + anotaciones `@WebServlet` | `app/rutas.php` + `Enrutador` |
| Servlets (`PedidoServlet`, `VentaServlet`…) | `app/controlador/*Controlador.php` (`index()`/`procesar()`) |
| JSP en `WEB-INF/vistas/*.jsp` | `app/vista/*.php` (no públicos) |
| JSTL (`c:out`, `fmt:formatNumber`, `fmt:formatDate`) y EL `${…}` | helpers `e()`, `num()`, `numJs()`, `fecha()`, `url()` + `extract()` de datos |
| Scriptlets / `request.setAttribute` | `$this->ver(..., ['clave' => valor])` y variables PHP en la vista |
| `RequestDispatcher.forward` | `Vista::mostrar()` (`require` de cabecera + vista + pie) |
| `sendRedirect()` | `redirigir()` → `header('Location')` + `exit` |
| Filtros (`CabecerasSeguridad`, `Csrf`, `Autenticacion`, `RequiereAdministrador`) | `Seguridad::cabecerasSeguridad()`, `verificarCsrf()`, `exigirLogin()`, `exigirAdmin()` en ese orden, llamados desde `public/index.php` |
| `util/Sesion.java` | `Seguridad::usuarioEnSesion()` / `cerrarSesion()` + `ControladorBase::usuario()`/`esAdmin()` |
| `util/ConexionDB` + pool JNDI (`context.xml`) | `ConexionDB::obtener()` (PDO singleton perezoso) |
| SQL Server vía `java.sql` | PDO con consultas preparadas |
| `cookie-config` de `web.xml` (`http-only`, `secure`) | `session_set_cookie_params()` en `bootstrap.php` |
| `error-page` → `error.jsp` | `pintarError()` + `public/error.php` |
| `web.xml` (`timeout`, `TrustServerCertificate`) | `Entorno` (`.env`) + `config.php` |
| `Timer` cada 15 min (limpieza de cotizaciones) | limpieza oportunista en `/venta` (`LimpiezaCotizaciones`) |
| Reportes PDF con iText | CSV con BOM UTF-8 (`ReporteControlador::descargarCsv()`) |
| `icacls`/`keytool` para secretos y TLS | `.env` + certificado del hosting (ver `SEGURIDAD.md`) |
| Login con backoff en `LoginServlet` | mismo algoritmo en `LoginControlador` (estado persistido en `INTENTO_LOGIN`) |
| Pools de conexiones por contenedor | conexión por petición (hosting compartido no ofrece pool) |

---

## 9. Decisiones de diseño y por qué

1. **Front controller único** (`public/index.php`): centraliza cabeceras,
   CSRF, autenticación y rol en el mismo orden que los filtros de Java; no
   hay forma de olvidar una comprobación al añadir un módulo.
2. **Sin framework ni Composer**: requisito del hosting compartido (sin
   shell, sin instalación de dependencias) y del encargo académico; solo
   código propio en `app/lib/`.
3. **`public/` como único docroot**: el código, los DAO y `.env` quedan
   fuera del alcance de la URL; `.htaccess` añade un bloqueo extra para
   `.env`.
4. **Tabla de rutas declarativa** en lugar de anotaciones: hace visible de
   un vistazo qué rutas son públicas y cuáles requieren admin (equivalente
   a leer `web.xml`).
5. **Dos métodos por controlador** (`index`/`procesar`) y acciones por
   parámetro `accion`: conserva el modelo de los servlets y evita una ruta
   por botón.
6. **Vistas sin SQL y sin sesión a mano**: todo llega preparado desde el
   controlador; el escape se hace con `e()` en el punto de impresión.
7. **Defensa en profundidad del rol**: el filtro de rutas (obligatorio) y
   comprobaciones `esAdmin()` dentro de controladores y vistas; lo mismo
   para la propiedad de los pedidos.
8. **Carrito en sesión**: evita escrituras intermedias en BD y simplifica
   el flujo de venta/reserva; el stock se toca solo en el commit del
   cobro, con transacción.
9. **Errores de negocio ≠ errores HTTP**: `ExcepcionNegocio` /
   `InvalidArgumentException` devuelven el formulario con el mensaje y lo
   capturado; `ExcepcionHttp` pinta la página de error; el resto va al log
   con mensaje neutro.
10. **CSV en lugar de PDF**: no hay librerías PDF ni Composer permitidos;
    el CSV conserva todos los datos y abre en Excel/Calc.

---

## 10. Deuda técnica y pendientes conocidos

| # | Pendiente | Impacto | Referencia |
|---|---|---|---|
| 1 | ~~Completar la migración de dialecto SQL Server → MySQL~~ | **Hecho** — 57 consultas preparadas verificadas contra MariaDB | `db/mysql/README.md` (tabla de equivalencias) |
| 2 | ~~Crear `db/mysql/`~~ | **Hecho** — `00`…`05` + `README.md`, esquema y seed probados | `DetallesTerePHP/db/mysql/` |
| 3 | ~~Mover el límite de intentos de login de `var/*.json` a tablas de BD~~ | **Hecho** — tabla `INTENTO_LOGIN` + `Dao\IntentoLoginDAO` | Hallazgo N1 (`SEGURIDAD.md` §7) |
| 4 | ~~Cablear `VentaDAO::eliminarExpiradas()`~~ | **Hecho** — limpieza oportunista al entrar a `/venta`, sin depender de cron | `app/lib/LimpiezaCotizaciones.php`, `VentaControlador::index()` |
| 5 | ~~Sacar el SQL de inventario y usuarios de los controladores~~ | **Hecho** — operaciones y paginación centralizadas en DAO | `InventarioDAO`, `UsuarioDAO`, controladores MVC |
| 6 | ~~Cablear paginación en listados y catálogos~~ | **Hecho** — inventario, usuarios, términos, pedidos, venta y reserva usan `LIMIT/OFFSET` | `app/dao/*DAO.php`, vistas `paginacion.php` |
| 7 | ~~Aplicar `APP_PRODUCTION`~~ | **Hecho** — errores visibles solo en desarrollo; producción los oculta por defecto | `app/bootstrap.php`, `app/config.php` |
| 8 | ~~`.gitignore` no cubre `var/` completo~~ | **Hecho** — `var/` entero ignorado | Hallazgo N7 |
| 9 | ~~Actualizar Docker local y README a MySQL~~ | **Hecho** — MariaDB 11.4 + `pdo_mysql`; SQL Server queda como variante histórica | `DetallesTerePHP/Dockerfile`, `docker-compose.yml`, `README.md` |
| 10 | La aplicación no fuerza HTTP→HTTPS automáticamente | El TLS/redirect se configura en el hosting; HSTS solo se envía en solicitudes HTTPS | Hallazgo N6, `Seguridad::cabecerasSeguridad()` |
| 11 | `GET /logout` cierra sesión sin token CSRF | Logout por GET (inofensivo, pero fuera de la política de POST) | `app/rutas.php:51` |

---

## Documentos relacionados

- `SEGURIDAD.md` — modelo de amenazas, cabeceras/CSRF/sesión, límite de
  login y checklist de producción.
- `DetallesTerePHP/README.md` — estructura, montaje local y despliegue.
- `DetallesTerePHP/db/pg/README.md` — scripts de la variante PostgreSQL.
