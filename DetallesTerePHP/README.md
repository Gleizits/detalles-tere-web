# DetallesTere — PHP

Aplicación PHP 8.2+ con patrón MVC y PDO/MySQL. La rama `php` es la
versión preparada para hosting compartido; las instrucciones de producción
para InfinityFree están en [`../DESPLIEGUE.md`](../DESPLIEGUE.md).

## Estructura

```text
app/
  controlador/   Controladores HTTP y validación de entrada
  dao/           Consultas preparadas y transacciones
  modelo/        Entidades y resultados paginados
  vista/         Vistas PHP fuera del document root
  lib/           Seguridad, conexión, enrutador y utilerías
db/mysql/        Esquema, seeds y vistas para MySQL/MariaDB
public/          Único directorio expuesto al navegador
```

Los scripts `db/` y `db/pg/` son variantes históricas de SQL Server y
PostgreSQL. Para esta aplicación usa únicamente `db/mysql/`.

## Desarrollo local con XAMPP

1. Inicia Apache y MySQL; crea `.env` copiando `.env.example` y define
   `COOKIE_SECURE=false` y `APP_PRODUCTION=false` para desarrollo local por
   HTTP.
2. Importa `db/mysql/00_create_database.sql`, `01_schema_DetallesTereDB.sql`
   y `02_seed_DetallesTereDB.sql` en ese orden. El seed crea `admin` /
   `Admin123!`; cambia esa contraseña inmediatamente.
3. Configura `DB_HOST`, `DB_NAME`, `DB_USER` y `DB_PASSWORD` en `.env`.
   En producción nunca uses la cuenta `root`.
4. Configura Apache con `DetallesTerePHP/public/` como `DocumentRoot` y
   abre el sitio por `http://localhost/`.

## Desarrollo local con Docker

1. Copia `.env.example` a `.env` y define `DB_PASSWORD` para el usuario
   local de la aplicación.
2. Ejecuta `docker compose up --build` desde esta carpeta.
3. Abre `http://localhost:8080/`. MariaDB importa automáticamente el
   esquema y el seed al inicializar el volumen por primera vez.

Para reiniciar la base local, detén Compose y elimina solo el volumen
`datos_mysql` con `docker compose down --volumes`; esto borra los datos
locales de Docker.

## Seguridad

- Los formularios POST requieren CSRF; la salida HTML se escapa con `e()`.
- La autenticación rota el identificador de sesión y limita intentos en
  `INTENTO_LOGIN`; si esa tabla falta o la BD no responde, el login falla
  de forma cerrada.
- PDO usa consultas preparadas nativas; las contraseñas se guardan con
  BCrypt.
- `.env` no se versiona. En producción, mantenlo fuera de `public/`,
  activa HTTPS y configura `COOKIE_SECURE=true` y `APP_PRODUCTION=true`.
- Crea en el hosting el esquema MySQL con privilegios mínimos y cambia la
  contraseña inicial del usuario `admin`.
