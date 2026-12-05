-- ============================================================
-- DetallesTereDB - usuario de MySQL con MINIMOS privilegios
-- Sustituye a db/05_usuarios_cloud_master.sql y
--          db/06_usuarios_cloud_detallestere.sql (Azure SQL).
--
-- EN INFINITYFREE NO EJECUTES ESTE ARCHIVO: el panel ya crea el
-- usuario y la base de datos, y no permite CREATE USER ni GRANT.
-- Usa tal cual el usuario que te da el panel.
--
-- Sirve para un MySQL donde SÍ tengas permisos (local, VPS, otro
-- hosting). Reemplaza <PASSWORD> por una contraseña larga y aleatoria
-- y NO la subas al repositorio.
-- ============================================================

CREATE USER IF NOT EXISTS 'detallestere'@'%' IDENTIFIED BY '<PASSWORD>';

-- La aplicacion solo lee, inserta, actualiza y borra.
-- NADA de DDL (CREATE/ALTER/DROP), NADA de administracion (GRANT,
-- SHUTDOWN, FILE, PROCESS, SUPER) y NADA de COPY INTO OUTFILE.
GRANT SELECT, INSERT, UPDATE, DELETE
    ON DetallesTereDB.*
    TO 'detallestere'@'%';

FLUSH PRIVILEGES;
