-- ============================================================
-- DetallesTereDB - Datos iniciales (seed) para MySQL / MariaDB
-- Contraseña del admin inicial: Admin123!
-- Hash BCrypt (cost 10). Cambiar tras el primer login.
--
-- Idempotente: se puede ejecutar tantas veces como se quiera.
-- Ejecutar YA CONECTADO a DetallesTereDB, despues de 01_schema.
-- ============================================================

-- Usuario administrador inicial (unico).
-- INSERT ... SELECT ... FROM DUAL WHERE NOT EXISTS es la forma
-- portable de "si no existe" en MySQL (no hay MERGE ni IF NOT EXISTS
-- para INSERT).
INSERT INTO USUARIO (USERNAME, NOMBRE, APELLIDO, CORREO, CONTRASENA, ROL, ESTADO)
SELECT 'admin', 'Admin', 'DetallesTere', 'admin@detallestere.local',
       '$2b$10$oKYeKvECiPs0qWM1Ap1A9eboNLPeDxlFQcvxRE.J.VJp/J/vUAdy2',
       'admin', 1
FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM USUARIO WHERE USERNAME = 'admin');

-- Categoria por defecto (NOMBRE no es UNIQUE: se protege a mano).
INSERT INTO CATEGORIA (NOMBRE, DESCRIPCION)
SELECT 'Sin categoría', 'Categoría por defecto'
FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM CATEGORIA WHERE NOMBRE = 'Sin categoría');
