# SEGURIDAD — sistema DetallesTere (versión PHP)

Estado de las protecciones y de los hallazgos de la auditoría en la **rama
`php`** del repositorio `detalles-tere-web`: migración de la versión
Java/JSP a **PHP puro MVC** (`DetallesTerePHP/`), sin frameworks, con
front controller en `public/index.php`.

Todo lo que sigue está verificado contra el código. Las rutas son relativas
a la raíz del repositorio; entre paréntesis se indica el método o la línea
aproximada al momento de escribir este documento.

> Las credenciales reales **no** aparecen aquí ni en el repositorio: viven
> en `DetallesTerePHP/.env` (fuera de versión de control) o en las variables
> de entorno del servidor.

---

## 1. Modelo de amenazas y protecciones

| Amenaza | Protección implementada | Evidencia |
|---|---|---|
| XSS reflejado/almacenado | Escape de toda salida con `e()` (`htmlspecialchars`, `ENT_QUOTES`, UTF-8) en vistas y mensajes | `app/lib/helpers.php` → `e()` |
| XSS vía CSP | Cabecera `Content-Security-Policy` sin `unsafe-*` en scripts (`'self'`), sin inline scripts | `app/lib/Seguridad.php` → `cabecerasSeguridad()` |
| CSRF | Token por sesión, `random_bytes(32)`, comparación con `hash_equals` en **todos** los POST, rotación tras login | `Seguridad::tokenCsrf()`, `verificarCsrf()`, `rotarCsrf()` |
| Clickjacking | `X-Frame-Options: DENY` + `frame-ancestors 'none'` | `Seguridad::cabecerasSeguridad()` y `public/.htaccess` |
| MIME sniffing | `X-Content-Type-Options: nosniff` (PHP + `.htaccess`) | igual que arriba |
| Session fixation | `session.use_strict_mode` + `session_regenerate_id(true)` al autenticar | `app/bootstrap.php`, `LoginControlador::procesar()` |
| Fuerza bruta en login | 5 fallos por usuario+IP y 20 por IP en 15 min, con backoff exponencial | `LoginControlador` (§7) |
| Fuga de usuario existente | `UsuarioDAO::login()` compara contra un hash ficticio cuando el usuario no existe (mismo tiempo de respuesta) | `app/dao/UsuarioDAO.php` → `hashDummy()` |
| Open redirect tras login | Destino validado contra lista blanca de rutas internas (sin `//`, `:`, `\`, `..`) | `LoginControlador::destinoValido()` |
| IDOR sobre pedidos | Validación de propiedad en servidor antes de leer/modificar; admin puede todo | `PedidoControlador::validarPropiedadPedido()` (§6) |
| Abono mayor al saldo | Tope calculado **en el servidor** dentro de la transacción | `PedidoDAO::abono()` |
| SQL injection | Consultas preparadas en todos los DAO/controladores; sin concatenar datos del usuario; sin emulación de prepares | `ConexionDB::obtener()`, DAOs |
| Path traversal en vistas | Nombre de vista validado con `preg_match('/[^a-z0-9_]/i')` y `is_file()` dentro de `app/vista/` | `Vista::rutaVista()` |
| Path traversal en estáticos | `realpath()` + prefijo de `public/` antes de `readfile()` | `public/index.php` → `servirRecursoEstatico()` |
| Fuga de secretos | `.env` fuera de `public/`, fuera de git y bloqueado en Apache; `.env.example` sin claves | `public/.htaccess`, `.gitignore` |
| Fuga de datos en caché | `Cache-Control: no-store` en respuestas de negocio | `Seguridad::cabecerasSeguridad()` |
| Fuga de errores internos | `display_errors=0` en producción; excepciones traducidas a mensajes genéricos | `APP_PRODUCTION` en `app/bootstrap.php`, `public/index.php` → `mensajeParaUsuario()` |
| Exposición de directorios | `Options -Indexes -MultiViews` en Apache | `public/.htaccess` |
| Rol no autorizado | Doble capa: filtro de rutas (`soloAdmin`) + comprobaciones `esAdmin()` dentro del controlador | `app/rutas.php`, `Seguridad::exigirAdmin()` (§5) |

---

## 2. Cabeceras HTTP y CSP

Se generan en **`DetallesTerePHP/app/lib/Seguridad.php` →
`cabecerasSeguridad(string $ruta)`**, invocada como **primer paso** desde
`public/index.php:32` (antes del enrutado y también en las respuestas de
error). El orden replica la cadena de filtros de `web.xml` del proyecto
Java.

Cabeceras emitidas:

| Cabecera | Valor |
|---|---|
| `Content-Security-Policy` | `default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; font-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'self'; form-action 'self'` |
| `X-Content-Type-Options` | `nosniff` |
| `X-Frame-Options` | `DENY` |
| `Referrer-Policy` | `strict-origin-when-cross-origin` |
| `Permissions-Policy` | `geolocation=(), microphone=(), camera=(), payment=()` |
| `Cache-Control` | `/assets/**` → `no-cache`; resto → `no-store, no-cache, must-revalidate` (+ `Pragma`) |

Notas:

- El CSP permite `'unsafe-inline'` **solo en CSS** (estilos de Bootstrap y
  clases de la app). Los JS viven en `public/assets/js/*.js` y se enlazan
  desde las vistas, por eso `script-src` no necesita nada más.
- Las cabeceras se saltan si `headers_sent()` (defensa contra respuestas ya
  emitidas).
- **Red de seguridad en Apache**: `public/.htaccess` repite
  `X-Content-Type-Options`, `X-Frame-Options` y `Referrer-Policy` con
  `Header set` por si PHP no corre o el `.htaccess` es lo único que aplica.
- `Strict-Transport-Security: max-age=31536000` se envía solo cuando PHP
  detecta HTTPS. La redirección HTTP→HTTPS se configura en el hosting, no
  en la aplicación (ver §12 y hallazgo N6).

---

## 3. Protección CSRF

| Fase | Cómo funciona | Evidencia |
|---|---|---|
| Generación | `Seguridad::tokenCsrf()` toma `$_SESSION['csrfToken']`; si no existe, crea uno con `bin2hex(random_bytes(32))` | `app/lib/Seguridad.php` → `tokenCsrf()` |
| Envío | Cada formulario POST incluye `<input type="hidden" name="csrfToken" value="<?= e($csrfToken) ?>">`. La variable la inyecta `Vista::mostrar()` / `Vista::suelta()` | `app/lib/Vista.php`, `app/vista/comunes/cabecera.php`, `app/vista/login.php` y el resto de vistas |
| Validación | `public/index.php:52` llama `Seguridad::verificarCsrf()` **antes** de despachar: solo actúa en `REQUEST_METHOD = POST`, exige token presente y lo compara con `hash_equals()`; cualquier fallo lanza `ExcepcionHttp(403)` | `Seguridad::verificarCsrf()` |
| Rotación | Tras autenticarse se llama `Seguridad::rotarCsrf()` (`unset` del token) para que la siguiente petición emita otro (anti session fixation) | `LoginControlador::procesar()` |

Cobertura: todos los POST de la aplicación pasan por el validador porque
está en el front controller, no en cada controlador. Los GET (por ejemplo
`/logout` con `GET`) **no** llevan token: `LogoutControlador` solo cierra
sesión, y cerrar sesión por GET es una acción no destructiva (ver deuda
técnica en `ARQUITECTURA.md`).

---

## 4. Sesión

Toda la configuración está en **`app/bootstrap.php`** (no hay
`app/lib/Sesion.php`: la lógica de sesión vive en `bootstrap` +
`Seguridad`).

| Parámetro | Valor | Origen |
|---|---|---|
| Nombre de cookie | `DETALLESTERESESS` | `session_name()` en `bootstrap.php` |
| Vida de inactividad | 30 min (`SESSION_MINUTES`) | `config.php` → `sesion_minutos`; `session.gc_maxlifetime = min*60` |
| Cookie `lifetime` | `0` (hasta cerrar el navegador) | `session_set_cookie_params()` |
| Cookie `HttpOnly` | `true` (+ `session.cookie_httponly`) | `bootstrap.php` |
| Cookie `Secure` | `true` si `COOKIE_SECURE=true` **o** si la petición llega por HTTPS (`$_SERVER['HTTPS']`) | `bootstrap.php` → `$cookieSegura` |
| Cookie `SameSite` | `Lax` | `session_set_cookie_params()` |
| `use_strict_mode` / `use_only_cookies` | `1` / `1` | `bootstrap.php` |
| `path` de la cookie | `BASE_URL` (o `/`) | `bootstrap.php` |

Operaciones:

- **Regeneración del ID**: `session_regenerate_id(true)` inmediatamente
  después de validar credenciales en `LoginControlador::procesar()`.
- **Cierre**: `Seguridad::cerrarSesion()` vacía `$_SESSION`, borra la cookie
  (mismos `path`/`domain`/`secure`/`httponly`/`samesite`, expiración en el
  pasado) y llama `session_destroy()`. Lo invoca `LogoutControlador`.
- **Contenido de la sesión**: `usuario` (objeto `Modelo\Usuario`),
  `csrfToken`, `carrito` y `cotizacionId` (venta), `pedidoCarrito`
  (reserva), `_flash` (mensajes).
- **Rol y estado revalidados por petición**: `Seguridad::usuarioEnSesion()`
  vuelve a consultar el usuario en la BD y actualiza el objeto de sesión.
  Si la cuenta fue desactivada o ya no existe, invalida la sesión; si cambió
  el rol, la autorización usa el rol actualizado (hallazgo N9 resuelto).

Límite conocido: no hay expiración absoluta por tiempo de sesión, solo la
inactividad (`gc_maxlifetime`), y el borrado real depende del recolector de
PHP del hosting.

---

## 5. Autenticación y autorización

### Roles

Roles `admin` y `empleado` (columna `ROL` de `USUARIO`, con `CHECK` en el
esquema). Se leen en `Modelo\Usuario::esAdmin()`
(`strtolower($rol) === 'admin'`).

### Autenticación

- `UsuarioDAO::login()` consulta `USUARIO WHERE USERNAME = ? AND ESTADO = 1`
  con consulta preparada y valida con `password_verify()` (BCrypt,
  compatibles con los hashes `$2a$` de la versión Java).
- Contraseñas nuevas se guardan con
  `password_hash($password, PASSWORD_BCRYPT, ['cost' => 10])`
  (`UsuarioControlador::crearUsuario()` / `actualizarUsuario()`);
  longitud exigida entre 6 y 100 caracteres (`UsuarioControlador::password()`).
- Usuario inexistente → `password_verify()` contra un hash ficticio
  generado en `UsuarioDAO::hashDummy()` para no revelar cuentas por tiempo
  de respuesta.
- Sin sesión → `Seguridad::exigirLogin($ruta)` redirige a
  `/login?destino=<ruta>` preservando la query string.

### Autorización (dónde se comprueba cada cosa)

| Dónde | Qué se comprueba | Evidencia |
|---|---|---|
| Mapa de rutas | `/ingresos`, `/terminos`, `/reportes`, `/usuarios` marcadas `soloAdmin` | `app/rutas.php` → `Enrutador::soloAdmin()` |
| Front controller | Si `requiereAdmin($ruta)` → `Seguridad::exigirAdmin()` (403 si no es admin) | `public/index.php:64-66` |
| Pedidos | Empleado solo ve/modifica **sus** pedidos; admin ve todos | `PedidoControlador::mostrarLista()`, `mostrarDetalle()`, `validarPropiedadPedido()` |
| Costos de compra | El empleado nunca recibe `precioCompra` (se pone a `null` en el servidor antes de pintar) | `VentaControlador::index()`, `InventarioControlador::index()`, `PedidoControlador::mostrarFormulario()` |
| Edición de precios/estado | Solo admin actualiza `PRECIO_COMPRA`, `PRECIO_VENTA` y `ESTADO`; el empleado recibe una sentencia UPDATE reducida | `InventarioDAO::actualizar()` |
| Baja de usuarios | No se puede desactivar el propio usuario; debe quedar ≥1 admin activo | `UsuarioControlador::protegerSesionPropia()`, `UsuarioDAO::actualizar()` |
| Sesión de cuenta desactivada/degradada | El usuario y el rol se vuelven a consultar en BD por petición; la sesión se invalida si está desactivado | `Seguridad::usuarioEnSesion()` |
| Menú | Los enlaces de administración se omiten si no es admin | `app/vista/comunes/cabecera.php` |
| Defensa en profundidad | `ControladorBase::esAdmin()` / `usuario()` (403 si no hay sesión) dentro de los controladores | `app/controlador/ControladorBase.php` |

---

## 6. Control de acceso a recursos ajenos (H4)

Los pedidos solo los ve y toca su dueño, salvo el administrador. Se
comprueba **en el servidor**, nunca se confía en el id que manda el
formulario:

- **Lectura** (`GET /pedidos?id=N`):
  `PedidoControlador::mostrarDetalle()` → `PedidoDAO::buscarPorId()` y luego
  `if (!$this->esAdmin() && $pedido->idUsuario !== $this->usuario()->id)`
  → flash de error y redirect a `/pedidos` (línea ~92).
- **Escritura** (`POST /pedidos` con `accion = abono|hecho|cancelar|recoger`):
  cada caso llama `validarPropiedadPedidoId($id)` antes de tocar la BD
  (`PedidoControlador::procesar()`), que resuelve en
  `validarPropiedadPedido()` → `ExcepcionNegocio` si el pedido no existe o
  no es del usuario.
- **Listado**: `PedidoControlador::mostrarLista()` pasa `idUsuario` al DAO
  cuando no es admin; el DAO lo aplica como parámetro
  (`AND (? IS NULL OR pd.ID_USUARIO = ?)`).
- **Topes de dinero** (también H4): `PedidoDAO::abono()` calcula
  `saldo = TOTAL - ADELANTO` dentro de la transacción y lanza
  `'El abono supera el saldo pendiente del pedido'` si el monto lo supera;
  `PedidoControlador::crear()` valida `0 <= monto <= total` y que el
  adelanto alcance el 50 % (solo el admin puede bajarlo).

---

## 7. Límite de intentos de login (H9) y **dónde vive el estado**

Todo está en **`app/controlador/LoginControlador.php`**:

| Constante | Valor |
|---|---|
| `MAX_INTENTOS` | 5 fallos por `usuario|ip` |
| `MAX_POR_IP` | 20 fallos por IP (atacante que rota usuarios) |
| `VENTANA_SEG` | 900 s (15 min) |
| `FALLOS_SIN_BACKOFF` | 3 (el backoff empieza en el 4.º fallo) |
| `BACKOFF_INICIAL_SEG` / `BACKOFF_MAX_SEG` | 2 s → 60 s (2, 4, 8 … 60) |

Flujo en `POST /login`:

1. `mensajeDeBloqueo($username, $ip)` → si la IP superó 20 fallos o el
   usuario+IP superó 5, devuelve el aviso **sin consultar las
   credenciales**; si el backoff aún no venció, informa los segundos a
   esperar.
2. Fallan las credenciales → `registrarFallo()` incrementa **los dos**
   contadores (usuario+IP e IP agregada).
3. Éxito → `IntentoLoginDAO::olvidar()` borra la fila del usuario+IP y se
   regenera el token CSRF.

**Dónde vive el estado**: en la tabla **`INTENTO_LOGIN`** de la propia
base de datos (esquema `db/mysql/01_schema_DetallesTereDB.sql`, bloque
23), gestionada por **`app/dao/IntentoLoginDAO.php`**. Dos tipos de fila
con clave única (`CLAVE`):

| Forma de `CLAVE` | Qué cuenta |
|---|---|
| `u:<sha256(usuario + IP)>` | fallos de un usuario concreto desde una IP |
| `i:<sha256(IP)>` | fallos agregados de esa IP (ataque que rota usuarios) |

El alta es un **`INSERT ... ON DUPLICATE KEY UPDATE`** con
`IF(ULTIMO_FALLO < DATE_SUB(NOW(3), INTERVAL ? SECOND), 1, FALLOS + 1)`,
que a la vez reinicia la ventana vencida y suma el fallo **de forma
atómica**: dos peticiones simultáneas no pisan el contador. No hay
FK a `USUARIO` porque hay que contar también a los usuarios inexistentes,
ni `BLOQUEADO_HASTA` se usa hoy (la decisión la toman `FALLOS` +
`ULTIMO_FALLO` en PHP).

### Por qué en BD y no en ficheros (era el plan original)

La primera versión guardaba el conteo en `var/intentos.json` y
`var/intentos_ip.json`, y eso **no sirve en hosting compartido**:

1. **El conteo sería por proceso**: con varios workers/FPM el atacante
   reparte peticiones y “reinicia” el contador.
2. **La escritura en `var/` no está garantizada**: si el árbol del
   proyecto no es escribible, `file_put_contents()` falla en silencio y
   el límite **no actúa**.
3. Los ficheros serían legibles por cualquier proceso del mismo usuario
   del hosting.

Con `INTENTO_LOGIN` todos los workers leen y escriben la misma tabla, sin
dependencia de disco ni de cron. La tabla es obligatoria: si falta o la BD
no responde, la excepción se propaga y el login se detiene (fail-closed);
no se permite autenticar sin el límite activo.

---

## 8. Consultas: PDO con consultas preparadas

`app/lib/ConexionDB.php` → `obtener()`:

- DSN `mysql:host=…;port=…;dbname=…;charset=utf8mb4` (pdo_mysql).
- `PDO::ATTR_ERRMODE => ERRMODE_EXCEPTION`.
- `PDO::ATTR_DEFAULT_FETCH_MODE => FETCH_ASSOC`.
- **`PDO::ATTR_EMULATE_PREPARES => false`**: los parámetros viajan como
  tipos reales al servidor (sin re-interpretación de cadenas).
- Zona horaria SQL alineada con la de la app (`SET time_zone`).
- Conexión perezosa: una sola instancia por petición; `insertarId()` lee
  `lastInsertId()` en la misma conexión.

Todos los DAO y los controladores usan `prepare()` + `execute([$params])`
o `bindValue()` con tipos (`PARAM_INT`/`PARAM_STR`/`PARAM_NULL`); las
búsquedas (`q`) se envían como `LIKE ?` con `%…%` construido en PHP.
`InventarioControlador` también prepara sus consultas.

**Salida**: toda la salida a HTML pasa por `e()` (`helpers.php`), incluidos
mensajes flash, parámetros de búsqueda y errores.

---

## 9. Manejo de errores y registros

En `app/bootstrap.php`:

```php
ini_set('display_errors', $produccion ? '0' : '1');
ini_set('log_errors', '1');
ini_set('error_log', APP_RUTA . '/var/log/app.log');
```

más un `set_error_handler()` que convierte los avisos de PHP en
`ErrorException` (para que no se ignoren en silencio).

En `public/index.php`:

- `ExcepcionHttp` → `pintarError($codigo, $mensaje)`: solo el mensaje
  controlado de la excepción (403/404/405), pintado por
  `public/error.php` con `e()`.
- `Throwable` → `error_log('[DetallesTere] mensaje @ archivo:línea')` y al
  usuario `mensajeParaUsuario()`: los `PDOException` se traducen a *“No se
  pudo contactar con la base de datos. Revisa la configuración del .env.”*
  y el resto a mensajes genéricos de `mensajeDe()`.
- Los controladores también registran con `error_log()` y devuelven
  mensajes amigables (p. ej. `InventarioControlador`, `UsuarioControlador`,
  `PedidoControlador::crear()`).

**Qué NO se filtra al usuario**: trazas de stack, ruta de archivo y
línea, mensajes crudos de PDO/MySQL (nombres de tabla, sintaxis), valores
de `.env` o de la consulta. En pantalla solo aparecen mensajes de negocio
en español o genéricos.

---

## 10. Gestión de secretos

| Mecanismo | Detalle | Evidencia |
|---|---|---|
| `.env` fuera de git | entrada `.env` en `.gitignore` | `DetallesTerePHP/.gitignore` |
| `.env` fuera del docroot | vive en la raíz del proyecto; `DocumentRoot` apunta a `public/` | `public/.htaccess` (comentario), `Dockerfile` |
| Bloqueo en Apache | `<FilesMatch "^\.env"> Require all denied` | `public/.htaccess:26-28` |
| Plantilla sin secretos | `.env.example` con valores de ejemplo y marcadores | `DetallesTerePHP/.env.example` |
| Lector propio | `Entorno::cargar()` solo lee `APP_RUTA/.env`; prioridad: variable del sistema > `.env` > defecto | `app/lib/Entorno.php` → `obtener()` |
| Sin secretos en código | `config.php` solo compone la configuración a partir de `Entorno::*` | `app/config.php` |
| Usuario MySQL dedicado | `db/mysql/05_usuarios_y_permisos.sql` crea un usuario restringido en instalaciones que permiten `CREATE USER`/`GRANT`; InfinityFree usa el usuario limitado que genera su panel | `DetallesTerePHP/db/mysql/05_usuarios_y_permisos.sql`, `DESPLIEGUE.md` §3 |

El `.env.example` contiene marcadores para las credenciales del panel, no
credenciales funcionales. En InfinityFree se configura el usuario que crea
el panel, limitado a la base asignada; el script `05` es solo para servidores
MySQL donde el operador sí puede crear usuarios.

---

## 11. Checklist de endurecimiento para producción

| # | Verificación | Cómo comprobarlo | Estado actual |
|---|---|---|---|
| 1 | `.env` no está versionado | `git ls-files DetallesTerePHP/.env` → vacío | ✅ PASS |
| 2 | `.env` fuera de `public/` y bloqueado por Apache | existe `public/.htaccess` con `<FilesMatch "^\.env">` | ✅ PASS |
| 3 | Usuario de BD **no** `root`/`sa` | `.env` con el usuario MySQL que creó el panel de InfinityFree, limitado a esa BD | ⚠️ PENDIENTE de verificar en el panel de producción |
| 4 | HTTPS activo y `COOKIE_SECURE=true` | `curl -I https://…/login` con `Set-Cookie: …; secure; HttpOnly; SameSite=Lax` | ⚠️ PENDIENTE (depende del hosting; verificado en XAMPP solo si hay TLS) |
| 5 | POST sin `csrfToken` → 403 | `curl -X POST -d 'accion=x' https://…/panel` | ✅ PASS |
| 6 | Rutas de admin → 403 para empleado | login como empleado y abrir `/usuarios`, `/reportes`, `/ingresos`, `/terminos` | ✅ PASS |
| 7 | El empleado no recibe precios de compra | inspeccionar la respuesta de `/inventario` y `/venta` con sesión de empleado | ✅ PASS |
| 8 | Pedidos ajenos bloqueados | con empleado A, abrir `/pedidos?id=<de B>` y enviar `accion=abono` | ✅ PASS |
| 9 | Límite de login persistente entre workers | 6 logins fallidos consecutivos desde distintas conexiones/procesos | ✅ PASS (estado en la tabla `INTENTO_LOGIN`, §7) |
| 10 | Sin errores en pantalla | provocar un fallo con `APP_PRODUCTION=true` y comprobar que no aparece traza ni SQL | ✅ PASS por configuración; falta confirmar tras desplegar |
| 11 | Los errores se registran | existe `var/log/app.log` y crece tras un fallo | ⚠️ PARCIAL (depende de permisos de escritura en el hosting) |
| 12 | Consultas preparadas sin emulación | `ATTR_EMULATE_PREPARES => false` en `ConexionDB` | ✅ PASS |
| 13 | Contraseñas BCrypt cost 10 | `grep -R "PASSWORD_BCRYPT" DetallesTerePHP/app` | ✅ PASS |
| 14 | CSP sin scripts inline | `curl -I …/panel` → `script-src 'self'` | ✅ PASS |
| 15 | HSTS presente sobre HTTPS | `curl -I https://...` → `Strict-Transport-Security` | ⚠️ PENDIENTE de confirmar cuando InfinityFree active SSL |
| 16 | `var/` completo fuera de git | `.gitignore` ignora `var/` entero (logs, pruebas sueltas) | ✅ PASS |
| 17 | Scripts SQL del motor destino disponibles | existe `DetallesTerePHP/db/mysql/` (esquema, seed, vistas, permisos) | ✅ PASS |
| 18 | Copias de seguridad de la BD | plan de backup del hosting o exporto periódico | ⚠️ PENDIENTE |

---

## 12. Limitaciones del entorno objetivo `infinityfree.com`

Hosting **PHP compartido** (Linux), que es lo que fija `config.php` y
`.env.example` (“MySQL/MariaDB: es el único motor que ofrecen los hosting
PHP compartidos, InfinityFree incluido”).

| Limitación del entorno | Impacto en el diseño | Cómo se mitiga hoy / recomendación |
|---|---|---|
| **Sin SSH / sin shell** | No se puede desplegar por línea de comandos ni revisar logs desde consola | Despliegue por FTP/git del panel y lectura de logs desde el administrador del hosting; mantener todo el registro en `var/log/app.log` (o en `error_log` del panel) |
| **Sin `icacls` / NTFS** | El hallazgo H6 (ACLs de Windows sobre `setenv.bat` / `.jks`) **no aplica**: aquí no hay ficheros de configuración con claves dentro del árbol web ni permisos NTFS que restringir | Secretos solo en `.env` (fuera de `public/`) o en variables de entorno del panel; `.htaccess` bloquea `.env` |
| **Sin `keytool` / JKS** | No hay almacén de claves Java ni certificado autofirmado que generar | El **certificado TLS lo aporta el propio host**; la app solo necesita detectar HTTPS (`bootstrap.php`) y que el panel tenga `COOKIE_SECURE=true` |
| **Sin escritura garantizada en ficheros del proyecto** | `var/log/app.log` puede no ser escribible; los logs no se guardarían | El rate limit ya vive en la tabla `INTENTO_LOGIN` (§7); para logs, usar el `error_log` del panel o un canal externo |
| **Varios workers por proceso** | Un estado en caché por proceso se perdería entre workers | Resuelto: contadores en BD con `INSERT ... ON DUPLICATE KEY UPDATE` atómico |
| **Solo MySQL/MariaDB** | Toda la capa de datos apunta a `pdo_mysql` | **Hecho**: dialecto portado a MySQL y scripts en `db/mysql/` (esquema + seed + vistas + permisos) |
| **Sin Composer / sin extensiones a medida** | No se pueden añadir librerías PDF, rate limiters, etc. | CSV con BOM en lugar de PDF (`ReporteControlador`); helpers propios en `app/lib/` |
| **Sin cron garantizado para la app** | La limpieza de cotizaciones vencidas (antes un `Timer` en Java) no tiene ejecutor | `LimpiezaCotizaciones` la ejecuta oportunistamente al entrar a `/venta` |

---

## 13. Hallazgos y su estado

### 13.1 Hallazgos de la auditoría Java (rama `JSP`)

| ID | Descripción corta | Estado en PHP | Evidencia |
|---|---|---|---|
| **H1** | La app conectaba como `sa` (superusuario) | **Preparado para resolver al desplegar** — InfinityFree genera un usuario aislado a la BD; aún debe configurarse en el panel y `.env` | `DESPLIEGUE.md` §3–4, `.env.example`, `db/mysql/05_usuarios_y_permisos.sql` |
| **H3** | Sitio solo HTTP, sin HTTPS | **Parcial** — cookie `Secure` y HSTS se activan al detectar HTTPS; la emisión de TLS y la redirección HTTP→HTTPS dependen del hosting | `app/bootstrap.php`, `Seguridad::cabecerasSeguridad()`, `.env.example` |
| **H4** | Empleado operando pedidos ajenos y abonando de más | **Resuelto** — propiedad validada en servidor en lectura y en las cuatro acciones; tope de abono dentro de la transacción; adelanto mínimo 50 % | `PedidoControlador::mostrarDetalle()`, `validarPropiedadPedido()`, `PedidoDAO::abono()`, `PedidoControlador::crear()` |
| **H6** | Credenciales legibles por cualquier usuario del equipo (ACLs NTFS) | **No aplica** — no hay ficheros con secretos en el árbol web; `.env` fuera de `public/`, bloqueado y no versionado | `public/.htaccess:26-28`, `.gitignore`, `app/lib/Entorno.php` |
| **H9** | Fuerza bruta sin límite efectivo en el login | **Resuelto** — límites y backoff completos, con el estado en la tabla `INTENTO_LOGIN` (consistente entre workers) | `LoginControlador` (constantes, `mensajeDeBloqueo()`, `registrarFallo()`), `Dao\IntentoLoginDAO` |

### 13.2 Hallazgos nuevos detectados en la versión PHP

| ID | Descripción corta | Estado | Evidencia |
|---|---|---|---|
| **N1** | ~~Estado del rate limit en ficheros `var/*.json`~~ | **Resuelto** — tabla `INTENTO_LOGIN` con alta atómica (`ON DUPLICATE KEY UPDATE`) | `Dao\IntentoLoginDAO`, `db/mysql/01_schema_DetallesTereDB.sql` (bloque 23) |
| **N2** | ~~El SQL de los DAO conserva sintaxis SQL Server~~ | **Resuelto** — dialecto portado a MySQL (`NOW(3)`, `IFNULL`, `DATE_ADD`, `LIMIT`, `FOR UPDATE`, `LAST_INSERT_ID`, `GROUP_CONCAT`, `UPDATE...JOIN`) y 57 consultas preparadas verificadas contra MariaDB | `app/dao/*.php`, `app/controlador/*.php` |
| **N3** | ~~`config.php` menciona `db/mysql/` sin que exista~~ | **Resuelto** — `db/mysql/` existe con `00`–`05` + `README.md`, todo probado contra MariaDB 10.4 | `DetallesTerePHP/db/mysql/` |
| **N4** | ~~La limpieza de cotizaciones vencidas no está cableada~~ | **Resuelto** — limpieza oportunista en la sesión de venta, con log explícito si falla | `app/lib/LimpiezaCotizaciones.php`, `VentaControlador::index()` |
| **N5** | ~~`APP_PRODUCTION` no se aplicaba~~ | **Resuelto** — errores visibles solo en desarrollo; el valor por defecto es producción segura | `app/config.php`, `app/bootstrap.php` |
| **N6** | Redirección HTTP→HTTPS dependiente del hosting | HSTS se envía solo sobre HTTPS; configura la redirección y confirma SSL en InfinityFree | `Seguridad::cabecerasSeguridad()`, `DESPLIEGUE.md` §6 |
| **N7** | `.gitignore` solo ignoraba `var/log/*.log` | **Resuelto** — ahora ignora `var/` entero (logs, contadores viejos, pruebas sueltas) | `DetallesTerePHP/.gitignore` |
| **N8** | ~~Docker local y README seguían usando SQL Server~~ | **Resuelto** — MariaDB + `pdo_mysql`; SQL Server/PostgreSQL son variantes históricas | `DetallesTerePHP/Dockerfile`, `docker-compose.yml`, `README.md` |
| **N9** | ~~Sesiones conservaban rol/estado obsoletos~~ | **Resuelto** — revalidación por petición e invalidación de cuenta inactiva | `Seguridad::usuarioEnSesion()`, `UsuarioDAO::buscarPorId()` |

---

## 14. Verificación rápida

```bash
# Cabeceras (debe venir CSP + X-Frame-Options + no-store)
curl -sI https://<dominio>/panel | grep -Ei 'content-security-policy|x-frame|cache-control'

# POST sin token => 403
curl -s -o /dev/null -w '%{http_code}\n' -X POST -d 'accion=abrir' https://<dominio>/caja

# Cookie de sesión segura
curl -sI https://<dominio>/login | grep -i set-cookie   # ...; HttpOnly; Secure; SameSite=Lax

# Ruta de administración sin sesión => redirect a /login; con sesión de empleado => 403
curl -s -o /dev/null -w '%{http_code}\n' https://<dominio>/usuarios
```

Comprobación de fuerza bruta: seis POST fallidos a `/login` con el mismo
usuario deben bloquear el intento siguiente (mensaje “Demasiados intentos
fallidos…” o “Espera N segundos…”), incluso si la contraseña es correcta.

---

## Documentos relacionados

- `ARQUITECTURA.md` — capas, flujo de petición y módulos.
- `DetallesTerePHP/README.md` — montaje local (XAMPP/Docker) y sección
  “Seguridad”.
- `HOSTING.md` — despliegue de la variante TypeScript (Vercel/Neon).
