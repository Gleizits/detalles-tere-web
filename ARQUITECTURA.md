# ARQUITECTURA — sistema DetallesTereWeb (MVC)

Descripción de la arquitectura del sistema **DetallesTereWeb** para el curso
de **Ingeniería de Software** (UPSJB). El sistema sigue el patrón
**Modelo–Vista–Controlador** (MVC) en Java con JSP, y se ejecuta sobre
Apache Tomcat con la base de datos **SQL Server 2019 Developer Edition**
local (`DetallesTereDB`, 22 tablas).

## Dónde vive cada parte de MVC

| Capítulo MVC | Carpeta / paquete | Contenido |
|---|---|---|
| **Modelo** (dominio) | `DetallesTereWeb/src/java/modelo/` | 15 clases con los datos del negocio: `Usuario`, `Caja`, `Venta`, `Pedido`, `InventarioItem`, etc. Sin dependencias de servlets ni de SQL. |
| **Modelo** (persistencia) | `DetallesTereWeb/src/java/dao/` | 11 DAO (`UsuarioDAO`, `VentaDAO`, `PedidoDAO`…) que abren la conexión con `util.ConexionDB` y ejecutan el SQL. Únicos lugares donde hay SQL. |
| **Vista** | `DetallesTereWeb/web/WEB-INF/vistas/*.jsp` | 13 JSPs que **no contienen scriptlets**: solo HTML, JSTL (`c:`, `fmt:`) y EL (`${...}`). Reciben los datos como atributos de la petición. |
| **Controlador** | `DetallesTereWeb/src/java/controlador/` | 11 servlets, uno por módulo, con el patrón `@WebServlet`: leen parámetros, llaman al DAO, cargan atributos y hacen `forward` a la vista. |
| **Seguridad** (transversal) | `DetallesTereWeb/src/java/filtro/` | 4 filtros declarados en `web.xml` + 1 listener. Se ejecutan antes que cualquier servlet. |
| **Utilerías** | `DetallesTereWeb/src/java/util/` | `ConexionDB` (pool de la BD), `ReportePdf` (reportes) y `Sesion` (acceso al usuario en sesión). |

Los JSP viven en `WEB-INF/` a propósito: no se pueden abrir directamente
con la URL, siempre entran por un controlador.

## Flujo de una petición

```
Navegador (http://localhost:8080 o https://localhost:8443)
   │
   ▼
Filtros, en este orden (web.xml):
   1. CabecerasSeguridadFilter   → cabeceras anti-clickjacking/sniffing
   2. CsrfFilter                → token válido en cada POST
   3. AutenticacionFilter        → sin sesión → /login
   4. RequiereAdministradorFilter→ 403 a empleados en /ingresos, /terminos,
                                   /reportes, /usuarios
   │
   ▼
Servlet del módulo (controlador)          ej. VentaServlet  /venta
   │  1. valida parámetros (y el rol, defensa en profundidad con Sesion)
   │  2. llama al DAO correspondiente
   ▼
DAO (dao)  ──►  SQL Server 2019  (DetallesTereDB)
   │
   ▼
req.setAttribute(...)  +  forward a  /WEB-INF/vistas/<modulo>.jsp
   │
   ▼
Vista JSP: renderiza con JSTL/EL, sin lógica de negocio ni SQL
```

## Módulos y endpoints

| URL | Controlador | Vista principal | Rol |
|---|---|---|---|
| `/login`, `/logout` | `LoginServlet`, `LogoutServlet` | `login.jsp` | público |
| `/panel` | `PanelServlet` | `panel.jsp` | ambos |
| `/caja` | `CajaServlet` | `caja.jsp` | ambos |
| `/venta` | `VentaServlet` | `venta.jsp` | ambos |
| `/pedidos` | `PedidoServlet` | `pedidos.jsp`, `pedido_form.jsp`, `pedido_detalle.jsp` | ambos (cada quien lo suyo) |
| `/inventario` | `InventarioServlet` | `inventario.jsp`, `inventario_form.jsp` | ambos (costo: solo admin) |
| `/ingresos` | `IngresoServlet` | `ingresos.jsp` | solo admin |
| `/terminos` | `TerminoServlet` | `terminos.jsp` | solo admin |
| `/reportes` | `ReporteServlet` | `reportes.jsp` | solo admin |
| `/usuarios` | `UsuarioServlet` | `usuarios.jsp` | solo admin |

## Convenciones del código

1. **La vista nunca toca la BD ni la sesión a mano**: todo lo que necesita
   llega por `req.setAttribute`; el usuario en sesión se lee con
   `util.Sesion` desde el controlador o el filtro.
2. **El SQL vive solo en `dao/`**; los servlets no arman consultas.
3. **El rol se valida en dos capas**: el filtro `RequiereAdministrador`
   (obligatorio) y `Sesion.esAdministrador(req)` dentro del controlador
   (defensa en profundidad).
4. **Errores de validación** se lanzan como `IllegalArgumentException` con
   un mensaje en español y se devuelven a la vista con `error` en la
   petición, conservando lo que la persona había escrito.
5. Para **agregar un módulo**: crear la(s) vista(s) en
   `web/WEB-INF/vistas/`, el DAO en `dao/`, el servlet en `controlador/`
   con `@WebServlet("/ruta")`, y si es de administración, agregar la ruta
   al filtro `RequiereAdministradorFilter` en `web.xml`.

## Cambios recientes: refactor moderado

Se extrajo a **`util/Sesion.java`** la lógica que estaba duplicada en 12
archivos:

- antes: `(Usuario) req.getSession().getAttribute("usuario")` repetido en
  15 lugares de 10 controladores, y el mismo método
  `private boolean esAdministrador(...)` copiado en 4 servlets;
- ahora: `Sesion.usuario(req)`, `Sesion.usuario(sesion)` y
  `Sesion.esAdministrador(req)`, con una sola implementación que además no
  crea sesiones vacías (`getSession(false)`).

Se verificó con build (`ant compile`/`dist`) y prueba de humo: login y los
9 módulos responden 200 con sesión de administrador.

**No entró en este alcance** (refactor profundo, requiere estudio aparte):
mover la lógica de reglas de negocio de los servlets más grandes
(`PedidoServlet` ~470 líneas, `InventarioServlet` ~460) a una capa de
servicio, y partir los DAO grandes (`PedidoDAO` ~500 líneas).

## Documentos relacionados

- `SEGURIDAD.md` — hallazgos de auditoría y configuración de seguridad.
- `EXPORTAR.md` — copia del proyecto a otra PC, build con Ant y puertos.
- `Requerimientos/DB.tex` — monografía: diseño de la BD y diagramas UML.
