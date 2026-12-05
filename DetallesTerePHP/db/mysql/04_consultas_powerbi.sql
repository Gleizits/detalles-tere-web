-- ============================================================
-- DetallesTereDB - 6 consultas/vistas para Power BI (PC4, item 6)
-- Puerto de db/04_consultas_powerbi.sql (T-SQL) a MySQL / MariaDB.
-- Cada vista involucra al menos 5 tablas de DetallesTereDB.
-- No requiere iniciar Power BI: solo crear estas vistas y conectarse
-- desde Power BI Desktop a MySQL / MariaDB (conector "MySQL database"
-- o mediante un gateway de datos).
-- Ejecutar YA CONNECTADO a DetallesTereDB, despues de
-- 01_schema -> 02_seed -> 03_seed_500_registros.sql.
--
-- Cambios respecto a la version T-SQL, explicados:
--   * CREATE OR ALTER VIEW dbo.X -> DROP VIEW IF EXISTS X;
--     CREATE VIEW X AS ...  (MySQL no tiene CREATE OR ALTER)
--   * sin USE DetallesTereDB ni lineas GO; sin esquema dbo.
--   * a + b            -> CONCAT(a, ' ', b)
--   * STRING_AGG(x, ' | ') [WITHIN GROUP] -> GROUP_CONCAT(x ORDER BY ...)
--     SEPARATOR ' | ')   (requiere GROUP BY en la consulta)
--   * CONVERT(varchar(n), x) -> CAST(x AS CHAR(n))
--   * DATEDIFF(DAY, SYSDATETIME(), f) -> DATEDIFF(f, NOW(3))
--   * DATEDIFF(HOUR, SYSDATETIME(), f) -> TIMESTAMPDIFF(HOUR, NOW(3), f)
-- ============================================================

SET NAMES utf8mb4;

-- ------------------------------------------------------------
-- 1) Ventas por dia, vendedor, caja, cliente, categoria y articulo
--    Tablas (10): VENTA, DETALLE_VENTA, CAJA, USUARIO, CLIENTE,
--    INVENTARIO, PRODUCTO, MATERIAL, ARREGLO, CATEGORIA.
--    KPIs: unidades, ingresos, costo vigente, margen estimado.
-- ------------------------------------------------------------
DROP VIEW IF EXISTS vw_PBI_Ventas_Detalle;
CREATE VIEW vw_PBI_Ventas_Detalle AS
SELECT
    v.ID_VENTA,
    dv.ID_DETALLE_VENTA,
    v.FECHA_VENTA,
    v.ESTADO AS ESTADO_VENTA,
    v.TIPO_PAGO,
    c.ID_CAJA,
    CONCAT(u.NOMBRE, ' ', u.APELLIDO) AS VENDEDOR,
    COALESCE(cl.NOMBRE, 'Publico general') AS CLIENTE,
    COALESCE(pr.NOMBRE, ma.NOMBRE, ar.NOMBRE) AS ARTICULO,
    cat.NOMBRE AS CATEGORIA,
    inv.TIPO_ALMACEN,
    inv.UNIDAD_MEDIDA,
    dv.CANTIDAD,
    dv.COSTO_UNITARIO AS PRECIO_VENTA,
    dv.SUBTOTAL,
    COALESCE(pr.PRECIO_COMPRA, ma.PRECIO_COMPRA, ar.PRECIO_COMPRA, 0) * dv.CANTIDAD AS COSTO_VIGENTE,
    dv.SUBTOTAL - COALESCE(pr.PRECIO_COMPRA, ma.PRECIO_COMPRA, ar.PRECIO_COMPRA, 0) * dv.CANTIDAD AS MARGEN_ESTIMADO,
    dv.FECHA_CREACION,
    dv.FECHA_VENCIMIENTO,
    dv.ESTADO AS ESTADO_LINEA
FROM VENTA v
JOIN DETALLE_VENTA dv ON dv.ID_VENTA = v.ID_VENTA
JOIN INVENTARIO inv ON inv.ID_INVENTARIO = dv.ID_INVENTARIO
LEFT JOIN CAJA c ON c.ID_CAJA = v.ID_CAJA
LEFT JOIN USUARIO u ON u.ID_USUARIO = c.ID_USUARIO
LEFT JOIN CLIENTE cl ON cl.ID_CLIENTE = dv.ID_CLIENTE
LEFT JOIN PRODUCTO pr ON pr.ID_PRODUCTO = inv.ID_PRODUCTO
LEFT JOIN MATERIAL ma ON ma.ID_MATERIAL = inv.ID_MATERIAL
LEFT JOIN ARREGLO ar ON ar.ID_DETALLE = inv.ID_DETALLE
LEFT JOIN CATEGORIA cat
       ON cat.ID_CATEGORIA = COALESCE(pr.ID_CATEGORIA, ma.ID_CATEGORIA, ar.ID_CATEGORIA);

-- ------------------------------------------------------------
-- 2) Ingresos por proveedor, usuario, categoria y articulo
--    Tablas (9): INGRESO, PROVEEDOR, USUARIO, DETALLE_INGRESO,
--    INVENTARIO, PRODUCTO, MATERIAL, ARREGLO, CATEGORIA.
--    KPIs: unidades, total de compra, precio unitario, margen potencial.
-- ------------------------------------------------------------
DROP VIEW IF EXISTS vw_PBI_Ingresos_Detalle;
CREATE VIEW vw_PBI_Ingresos_Detalle AS
SELECT
    ig.ID_INGRESO,
    ig.FECHA_INGRESO,
    pv.NOMBRE AS PROVEEDOR,
    CONCAT(u.NOMBRE, ' ', u.APELLIDO) AS USUARIO,
    COALESCE(pr.NOMBRE, ma.NOMBRE, ar.NOMBRE) AS ARTICULO,
    cat.NOMBRE AS CATEGORIA,
    inv.TIPO_ALMACEN,
    inv.UNIDAD_MEDIDA,
    di.ID_DETALLE_INGRESO,
    di.CANTIDAD,
    di.PRECIO_COMPRA_UNITARIO,
    di.SUBTOTAL,
    di.OBSERVACIONES,
    COALESCE(pr.PRECIO_VENTA, ma.PRECIO_VENTA, ar.PRECIO_VENTA, 0) AS PRECIO_VENTA_VIGENTE,
    (COALESCE(pr.PRECIO_VENTA, ma.PRECIO_VENTA, ar.PRECIO_VENTA, 0) - di.PRECIO_COMPRA_UNITARIO) * di.CANTIDAD AS MARGEN_POTENCIAL
FROM INGRESO ig
JOIN PROVEEDOR pv ON pv.ID_PROVEEDOR = ig.ID_PROVEEDOR
JOIN USUARIO u ON u.ID_USUARIO = ig.ID_USUARIO
JOIN DETALLE_INGRESO di ON di.ID_INGRESO = ig.ID_INGRESO
JOIN INVENTARIO inv ON inv.ID_INVENTARIO = di.ID_INVENTARIO
LEFT JOIN PRODUCTO pr ON pr.ID_PRODUCTO = inv.ID_PRODUCTO
LEFT JOIN MATERIAL ma ON ma.ID_MATERIAL = inv.ID_MATERIAL
LEFT JOIN ARREGLO ar ON ar.ID_DETALLE = inv.ID_DETALLE
LEFT JOIN CATEGORIA cat
       ON cat.ID_CATEGORIA = COALESCE(pr.ID_CATEGORIA, ma.ID_CATEGORIA, ar.ID_CATEGORIA);

-- ------------------------------------------------------------
-- 3) Pedidos reservados con saldo y plazos
--    Tablas (10): PEDIDOS, CLIENTE, USUARIO, DETALLE_PEDIDO,
--    INVENTARIO, PRODUCTO, MATERIAL, ARREGLO, CATEGORIA, VENTA.
--    KPIs: total, adelanto, pagado, saldo, dias para cada plazo.
--    GROUP_CONCAT sustituye a STRING_AGG y exige el GROUP BY del CTE.
-- ------------------------------------------------------------
DROP VIEW IF EXISTS vw_PBI_Pedidos_Saldo;
CREATE VIEW vw_PBI_Pedidos_Saldo AS
WITH ARTICULOS AS (
    SELECT
        dp.ID_PEDIDO,
        SUM(dp.CANTIDAD) AS UNIDADES,
        SUM(dp.SUBTOTAL) AS TOTAL_DETALLES,
        GROUP_CONCAT(CAST(COALESCE(pr.NOMBRE, ma.NOMBRE, ar.NOMBRE) AS CHAR(200))
                     ORDER BY dp.ID_DETALLE_PEDIDO SEPARATOR ' | ') AS ARTICULOS,
        GROUP_CONCAT(CAST(cat.NOMBRE AS CHAR(200))
                     ORDER BY dp.ID_DETALLE_PEDIDO SEPARATOR ' | ') AS CATEGORIAS
    FROM DETALLE_PEDIDO dp
    JOIN INVENTARIO inv ON inv.ID_INVENTARIO = dp.ID_INVENTARIO
    LEFT JOIN PRODUCTO pr ON pr.ID_PRODUCTO = inv.ID_PRODUCTO
    LEFT JOIN MATERIAL ma ON ma.ID_MATERIAL = inv.ID_MATERIAL
    LEFT JOIN ARREGLO ar ON ar.ID_DETALLE = inv.ID_DETALLE
    LEFT JOIN CATEGORIA cat
           ON cat.ID_CATEGORIA = COALESCE(pr.ID_CATEGORIA, ma.ID_CATEGORIA, ar.ID_CATEGORIA)
    GROUP BY dp.ID_PEDIDO
),
PAGOS AS (
    SELECT
        ID_PEDIDO,
        SUM(TOTAL) AS PAGADO,
        COUNT(*) AS NUMERO_PAGOS,
        MAX(FECHA_VENTA) AS ULTIMO_PAGO
    FROM VENTA
    WHERE ID_PEDIDO IS NOT NULL
    GROUP BY ID_PEDIDO
)
SELECT
    p.ID_PEDIDO,
    p.FECHA_CREACION,
    COALESCE(cl.NOMBRE, p.NOMBRE_PAGA) AS CLIENTE,
    p.NOMBRE_PAGA,
    p.NOMBRE_RECOGE,
    p.CELULAR,
    p.FECHA_RECOJO,
    p.HORA_RECOJO,
    CONCAT(u.NOMBRE, ' ', u.APELLIDO) AS REGISTRADO_POR,
    p.ESTADO,
    p.ESTADO_PRODUCCION,
    a.ARTICULOS,
    a.CATEGORIAS,
    a.UNIDADES,
    a.TOTAL_DETALLES,
    p.TOTAL,
    p.ADELANTO,
    COALESCE(pg.PAGADO, 0) AS PAGADO,
    p.TOTAL - p.ADELANTO - COALESCE(pg.PAGADO, 0) AS SALDO,
    COALESCE(pg.NUMERO_PAGOS, 0) AS NUMERO_PAGOS,
    pg.ULTIMO_PAGO,
    p.FECHA_LIMITE_PAGO,
    p.FECHA_LIMITE_RECOJO,
    p.FECHA_LIMITE_CANJE,
    p.FECHA_PAGO_TOTAL,
    DATEDIFF(p.FECHA_LIMITE_PAGO, NOW(3)) AS DIAS_PARA_PAGO,
    DATEDIFF(p.FECHA_LIMITE_RECOJO, NOW(3)) AS DIAS_PARA_RECOJO,
    DATEDIFF(p.FECHA_LIMITE_CANJE, NOW(3)) AS DIAS_PARA_CANJE
FROM PEDIDOS p
LEFT JOIN CLIENTE cl ON cl.ID_CLIENTE = p.ID_CLIENTE
JOIN USUARIO u ON u.ID_USUARIO = p.ID_USUARIO
LEFT JOIN ARTICULOS a ON a.ID_PEDIDO = p.ID_PEDIDO
LEFT JOIN PAGOS pg ON pg.ID_PEDIDO = p.ID_PEDIDO;

-- ------------------------------------------------------------
-- 4) Cotizaciones de 24 horas: vigente / vencida / convertida
--    Tablas (10): VENTA, DETALLE_VENTA, CLIENTE, CAJA, USUARIO,
--    INVENTARIO, PRODUCTO, MATERIAL, ARREGLO, CATEGORIA.
--    KPIs: horas restantes, subtotal, estado de la cotizacion.
--    DATEDIFF(HOUR, ...) de SQL Server -> TIMESTAMPDIFF(HOUR, ...).
-- ------------------------------------------------------------
DROP VIEW IF EXISTS vw_PBI_Cotizaciones_24h;
CREATE VIEW vw_PBI_Cotizaciones_24h AS
SELECT
    v.ID_VENTA,
    dv.ID_DETALLE_VENTA,
    dv.FECHA_CREACION,
    dv.FECHA_VENCIMIENTO,
    v.FECHA_VENTA,
    COALESCE(cl.NOMBRE, 'Publico general') AS CLIENTE,
    CONCAT(u.NOMBRE, ' ', u.APELLIDO) AS REGISTRADO_POR,
    COALESCE(pr.NOMBRE, ma.NOMBRE, ar.NOMBRE) AS ARTICULO,
    cat.NOMBRE AS CATEGORIA,
    dv.CANTIDAD,
    dv.COSTO_UNITARIO,
    dv.SUBTOTAL,
    TIMESTAMPDIFF(HOUR, NOW(3), dv.FECHA_VENCIMIENTO) AS HORAS_RESTANTES,
    CASE
        WHEN v.ESTADO = 'VENDIDO' OR dv.ESTADO = 'VENDIDO' THEN 'CONVERTIDA'
        WHEN dv.FECHA_VENCIMIENTO IS NULL THEN 'SIN_VENCIMIENTO'
        WHEN dv.FECHA_VENCIMIENTO < NOW(3) THEN 'VENCIDA'
        ELSE 'VIGENTE'
    END AS SITUACION
FROM VENTA v
JOIN DETALLE_VENTA dv ON dv.ID_VENTA = v.ID_VENTA
JOIN INVENTARIO inv ON inv.ID_INVENTARIO = dv.ID_INVENTARIO
LEFT JOIN CLIENTE cl ON cl.ID_CLIENTE = dv.ID_CLIENTE
LEFT JOIN CAJA c ON c.ID_CAJA = v.ID_CAJA
LEFT JOIN USUARIO u ON u.ID_USUARIO = c.ID_USUARIO
LEFT JOIN PRODUCTO pr ON pr.ID_PRODUCTO = inv.ID_PRODUCTO
LEFT JOIN MATERIAL ma ON ma.ID_MATERIAL = inv.ID_MATERIAL
LEFT JOIN ARREGLO ar ON ar.ID_DETALLE = inv.ID_DETALLE
LEFT JOIN CATEGORIA cat
       ON cat.ID_CATEGORIA = COALESCE(pr.ID_CATEGORIA, ma.ID_CATEGORIA, ar.ID_CATEGORIA)
WHERE v.ESTADO IN ('COTIZACION', 'VENDIDO')
  AND dv.ESTADO IN ('COTIZACION', 'VENDIDO');

-- ------------------------------------------------------------
-- 5) Movimientos de inventario por usuario, tipo, articulo y categoria
--    Tablas (7): MOVIMIENTO_INVENTARIO, USUARIO, INVENTARIO,
--    PRODUCTO, MATERIAL, ARREGLO, CATEGORIA.
--    KPIs: entradas, salidas, ajustes, stock actual y minimo.
-- ------------------------------------------------------------
DROP VIEW IF EXISTS vw_PBI_Movimientos_Inventario;
CREATE VIEW vw_PBI_Movimientos_Inventario AS
SELECT
    mi.ID_MOVIMIENTO,
    mi.FECHA_MOVIMIENTO,
    mi.TIPO_MOVIMIENTO,
    CONCAT(u.NOMBRE, ' ', u.APELLIDO) AS USUARIO,
    COALESCE(pr.NOMBRE, ma.NOMBRE, ar.NOMBRE) AS ARTICULO,
    cat.NOMBRE AS CATEGORIA,
    inv.TIPO_ALMACEN,
    inv.UNIDAD_MEDIDA,
    inv.STOCK_ACT,
    inv.STOCK_MIN,
    mi.CANTIDAD,
    CASE WHEN mi.TIPO_MOVIMIENTO = 'SALIDA' THEN -mi.CANTIDAD ELSE mi.CANTIDAD END AS CANTIDAD_SIGNADA,
    CASE WHEN inv.STOCK_ACT <= inv.STOCK_MIN THEN 1 ELSE 0 END AS REQUIERE_REPOSICION
FROM MOVIMIENTO_INVENTARIO mi
JOIN USUARIO u ON u.ID_USUARIO = mi.ID_USUARIO
JOIN INVENTARIO inv ON inv.ID_INVENTARIO = mi.ID_INVENTARIO
LEFT JOIN PRODUCTO pr ON pr.ID_PRODUCTO = inv.ID_PRODUCTO
LEFT JOIN MATERIAL ma ON ma.ID_MATERIAL = inv.ID_MATERIAL
LEFT JOIN ARREGLO ar ON ar.ID_DETALLE = inv.ID_DETALLE
LEFT JOIN CATEGORIA cat
       ON cat.ID_CATEGORIA = COALESCE(pr.ID_CATEGORIA, ma.ID_CATEGORIA, ar.ID_CATEGORIA);

-- ------------------------------------------------------------
-- 6) Sinonimos mas vendidos
--    Tablas (10): TERMINOS, USUARIO, DETALLE_TERMINO, INVENTARIO,
--    PRODUCTO, MATERIAL, ARREGLO, CATEGORIA, DETALLE_VENTA, VENTA.
--    KPIs: lineas vendidas (DISTINCT), unidades y total.
--    El CTE evita duplicar una misma linea de venta por cada sinonimo.
-- ------------------------------------------------------------
DROP VIEW IF EXISTS vw_PBI_Sinonimos_Ventas;
CREATE VIEW vw_PBI_Sinonimos_Ventas AS
WITH VENTAS_ARTICULO AS (
    SELECT
        dv.ID_INVENTARIO,
        COUNT(DISTINCT dv.ID_DETALLE_VENTA) AS LINEAS_VENDIDAS,
        SUM(dv.CANTIDAD) AS UNIDADES,
        SUM(dv.SUBTOTAL) AS TOTAL_VENDIDO
    FROM DETALLE_VENTA dv
    JOIN VENTA v ON v.ID_VENTA = dv.ID_VENTA
    WHERE v.ESTADO = 'VENDIDO'
    GROUP BY dv.ID_INVENTARIO
)
SELECT
    t.ID_TERMINO,
    t.PALABRA,
    CONCAT(u.NOMBRE, ' ', u.APELLIDO) AS REGISTRADO_POR,
    COALESCE(pr.NOMBRE, ma.NOMBRE, ar.NOMBRE) AS ARTICULO,
    cat.NOMBRE AS CATEGORIA,
    inv.TIPO_ALMACEN,
    inv.UNIDAD_MEDIDA,
    COALESCE(va.LINEAS_VENDIDAS, 0) AS LINEAS_VENDIDAS,
    COALESCE(va.UNIDADES, 0) AS UNIDADES,
    COALESCE(va.TOTAL_VENDIDO, 0) AS TOTAL_VENDIDO
FROM TERMINOS t
JOIN USUARIO u ON u.ID_USUARIO = t.ID_USUARIO
JOIN DETALLE_TERMINO dt ON dt.ID_TERMINO = t.ID_TERMINO
JOIN INVENTARIO inv ON inv.ID_INVENTARIO = dt.ID_INVENTARIO
LEFT JOIN PRODUCTO pr ON pr.ID_PRODUCTO = inv.ID_PRODUCTO
LEFT JOIN MATERIAL ma ON ma.ID_MATERIAL = inv.ID_MATERIAL
LEFT JOIN ARREGLO ar ON ar.ID_DETALLE = inv.ID_DETALLE
LEFT JOIN CATEGORIA cat
       ON cat.ID_CATEGORIA = COALESCE(pr.ID_CATEGORIA, ma.ID_CATEGORIA, ar.ID_CATEGORIA)
LEFT JOIN VENTAS_ARTICULO va ON va.ID_INVENTARIO = inv.ID_INVENTARIO;

-- Validacion rapida: las 6 vistas deben existir y devolver filas.
SELECT 'vw_PBI_Ventas_Detalle' AS nombre, COUNT(*) AS filas FROM vw_PBI_Ventas_Detalle
UNION ALL SELECT 'vw_PBI_Ingresos_Detalle', COUNT(*) FROM vw_PBI_Ingresos_Detalle
UNION ALL SELECT 'vw_PBI_Pedidos_Saldo', COUNT(*) FROM vw_PBI_Pedidos_Saldo
UNION ALL SELECT 'vw_PBI_Cotizaciones_24h', COUNT(*) FROM vw_PBI_Cotizaciones_24h
UNION ALL SELECT 'vw_PBI_Movimientos_Inventario', COUNT(*) FROM vw_PBI_Movimientos_Inventario
UNION ALL SELECT 'vw_PBI_Sinonimos_Ventas', COUNT(*) FROM vw_PBI_Sinonimos_Ventas
ORDER BY nombre;
