# DetallesTereDB — scripts MySQL / MariaDB

Estos scripts son los que hay que usar en **cualquier hosting PHP
compartido** (InfinityFree, Hostinger, cPanel…) y también en local con
XAMPP/WAMP.

> Los archivos de `db/` (raíz) son para **SQL Server** y los de `db/pg/`
> para **PostgreSQL**. **No los importes en MySQL**: fallarán.

## Orden de ejecución

| # | Archivo | ¿Obligatorio? | Qué hace |
|---|---------|---------------|----------|
| 0 | `00_create_database.sql` | Solo local | Crea la base `DetallesTereDB` con `utf8mb4_spanish_ci`. En InfinityFree la base ya la crea el panel: **omite este paso**. |
| 1 | `01_schema_DetallesTereDB.sql` | **Sí** | 22 tablas de negocio + `INTENTO_LOGIN`, índices, restricciones `CHECK` y llaves foráneas. Idempotente. |
| 2 | `02_seed_DetallesTereDB.sql` | **Sí** | Usuario `admin` / `Admin123!` y la categoría por defecto. Idempotente. |
| 3 | `03_seed_500_registros.sql` | No | Datos de demostración (≈500 filas por tabla) para pruebas y para la entrega del curso. Idempotente y transaccional. |
| 4 | `04_consultas_powerbi.sql` | No | Las 6 vistas `vw_PBI_*` para Power BI. |
| 5 | `05_usuarios_y_permisos.sql` | No | Usuario MySQL con mínimos privilegios. **No sirve en InfinityFree**: el panel no permite `CREATE USER` ni `GRANT`. |

Ejecutar **siempre en orden** y **ya conectado a la base correcta**.

## En XAMPP / local

```powershell
# PowerShell no admite "<": se usa cmd /c
cmd /c "C:\xampp\mysql\bin\mysql.exe -u root < db\mysql\00_create_database.sql"
cmd /c "C:\xampp\mysql\bin\mysql.exe -u root DetallesTereDB < db\mysql\01_schema_DetallesTereDB.sql"
cmd /c "C:\xampp\mysql\bin\mysql.exe -u root DetallesTereDB < db\mysql\02_seed_DetallesTereDB.sql"
```

O desde phpMyAdmin: seleccionar la base → pestaña **Importar** → elegir
el archivo → **Continuar**, repitiendo por cada archivo en orden.

## En InfinityFree

1. Panel → **MySQL Databases** → crear base y usuario (anota host,
   nombre de base, usuario y contraseña).
2. phpMyAdmin → seleccionar la base → **Importar** → `01` y `02`
   (y `03`/`04` si quieres datos de demostración y vistas).
3. Verificar: `SHOW TABLES;` debe listar 23 tablas.

El detalle paso a paso está en `DESPLIEGUE.md`, en la raíz del repo.

## Decisiones de port (SQL Server / PostgreSQL → MySQL)

| En SQL Server / PostgreSQL | Aquí |
|---|---|
| `IDENTITY(1,1)` / `GENERATED … AS IDENTITY` | `AUTO_INCREMENT` |
| `DATETIME2` | `DATETIME(3)` (las consultas usan `NOW(3)`) |
| `BIT` | `TINYINT(1)` — el código PHP hace `(bool)` |
| `SYSUTCDATETIME()` | `NOW(3)`: hora **local** de la app (`America/Lima`) |
| `ISNULL()` | `IFNULL()` |
| `STRING_AGG(x, ', ')` | `GROUP_CONCAT(x SEPARATOR ', ')` |
| `DATEADD(DAY, 1, x)` | `DATE_ADD(x, INTERVAL 1 DAY)` |
| `TOP n` | `LIMIT n` (al final de la consulta) |
| `SCOPE_IDENTITY()` | `LAST_INSERT_ID()` |
| `OUTPUT INSERTED.…` | `INSERT` + `$pdo->lastInsertId()` |
| `UPDATE t SET … FROM … JOIN …` | `UPDATE t JOIN … SET …` |
| `WITH (UPDLOCK, ROWLOCK)` | `FOR UPDATE` (al final de la consulta) |
| índice filtrado `WHERE FECHA_CIERRE IS NULL` | columna generada `ABIERTA` + `UNIQUE` |
| collation `Modern_Spanish_CI_AI` | `utf8mb4_spanish_ci` |
| esquema `dbo.` | sin prefijo: las tablas viven en la base seleccionada |

## Verificación rápida

```sql
SHOW TABLES;                       -- 23 tablas
SELECT COUNT(*) FROM USUARIO;      -- 1 con el seed básico
SELECT USERNAME, ROL FROM USUARIO; -- admin / admin
```
