-- ============================================================
-- DetallesTereDB - paso previo LOCAL (MySQL / MariaDB / XAMPP)
-- En InfinityFree la base ya la crea el panel: NO ejecutes este
-- archivo allí, ve directo a 01_schema_DetallesTereDB.sql.
-- ============================================================
CREATE DATABASE IF NOT EXISTS DetallesTereDB
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_spanish_ci;

-- utf8mb4_spanish_ci: ñ y tildes como letras propias, insensible a
-- mayúsculas (equivalente a Modern_Spanish_CI_AI de SQL Server).
