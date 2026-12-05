# EXPORTAR — trasladar la aplicación PHP

Guía para llevar `DetallesTerePHP/` a otra computadora en un archivo ZIP.
La aplicación usa PHP y MySQL/MariaDB; no requiere Tomcat, Java ni SQL
Server. Para publicarla en InfinityFree, sigue [`DESPLIEGUE.md`](DESPLIEGUE.md).

## 1. Preparar el paquete

Incluye:

```text
DetallesTerePHP/app/
DetallesTerePHP/public/
DetallesTerePHP/db/mysql/
DetallesTerePHP/.env.example
DetallesTerePHP/README.md
```

No incluyas:

```text
DetallesTerePHP/.env          # credenciales locales
DetallesTerePHP/var/          # logs y datos generados
DetallesTerePHP/.git/
DetallesTerePHP/db/*.sql      # scripts históricos de SQL Server
DetallesTerePHP/db/pg/        # scripts históricos de PostgreSQL
DetallesTerePHP/Dockerfile    # salvo que se vaya a usar Docker
DetallesTerePHP/docker-compose.yml
```

No compartas contraseñas ni bases con datos reales dentro del ZIP. Las
credenciales se configuran localmente en un archivo `.env` que no se
versiona.

## 2. Requisitos en la computadora destino

- PHP 8.2 o superior con `pdo_mysql`, `mbstring` y `openssl`.
- Apache con `mod_rewrite` y permisos para usar `.htaccess`, o el servidor
  PHP integrado para pruebas locales.
- MySQL 8 o MariaDB 10.4 o superior.
- Para importar por interfaz gráfica: phpMyAdmin.

## 3. Crear la base de datos

En una instalación local, ejecuta desde PowerShell:

```powershell
cmd /c "C:\xampp\mysql\bin\mysql.exe -u root < DetallesTerePHP\db\mysql\00_create_database.sql"
cmd /c "C:\xampp\mysql\bin\mysql.exe -u root DetallesTereDB < DetallesTerePHP\db\mysql\01_schema_DetallesTereDB.sql"
cmd /c "C:\xampp\mysql\bin\mysql.exe -u root DetallesTereDB < DetallesTerePHP\db\mysql\02_seed_DetallesTereDB.sql"
```

`00_create_database.sql` es solo para local: en un hosting, el panel crea
la base y debes omitirlo. Importa siempre los scripts MySQL desde
`DetallesTerePHP/db/mysql/`, en este orden:

1. `01_schema_DetallesTereDB.sql` — esquema y tabla de intentos de login.
2. `02_seed_DetallesTereDB.sql` — administrador inicial y categoría por
   defecto.
3. `03_seed_500_registros.sql` — opcional, datos de demostración.
4. `04_consultas_powerbi.sql` — opcional, vistas para reportes.
5. `05_usuarios_y_permisos.sql` — opcional, para servidores donde se
   permita crear usuarios MySQL; no se usa en InfinityFree.

No importes los scripts de `db/` ni `db/pg/`: pertenecen a motores
distintos.

## 4. Configurar el entorno

1. Copia `DetallesTerePHP/.env.example` a `DetallesTerePHP/.env`.
2. Define `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER` y `DB_PASSWORD` con
   los datos de la computadora destino. En XAMPP suelen ser `localhost`,
   `3306`, `DetallesTereDB` y el usuario configurado en MySQL.
3. Para desarrollo local por HTTP, configura `COOKIE_SECURE=false` y
   `APP_PRODUCTION=false`.
4. En producción, usa `COOKIE_SECURE=true` solo con HTTPS activo y
   `APP_PRODUCTION=true`.

El `.env` debe permanecer en la raíz de `DetallesTerePHP/`, fuera de
`public/`; nunca lo agregues al ZIP ni al repositorio.

## 5. Ejecutar y verificar

Configura Apache con `DetallesTerePHP/public/` como `DocumentRoot` y abre
el sitio por `http://localhost/`. También puedes iniciar el servidor
integrado de PHP desde `DetallesTerePHP/`:

```powershell
& "C:\xampp\php\php.exe" -S 127.0.0.1:8080 -t public
```

Verifica el inicio de sesión, la conexión MySQL, la paginación y el acceso
por rol. El usuario inicial del seed es `admin` con contraseña
`Admin123!`; cámbiala inmediatamente y no reutilices esa contraseña en
producción.

Para validar sintaxis PHP:

```powershell
Get-ChildItem DetallesTerePHP -Filter *.php -Recurse |
    ForEach-Object { & "C:\xampp\php\php.exe" -l $_.FullName }
```

Si una ruta devuelve 404, confirma que `mod_rewrite` está activo y que el
`DocumentRoot` apunta a `public/`. Si falla la conexión, revisa los valores
del `.env`, que `pdo_mysql` esté habilitado y que los scripts se importaran
en la base correcta.
