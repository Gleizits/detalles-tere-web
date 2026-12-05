-- ============================================================
-- DetallesTereDB - datos de prueba para entrega PC4 (MySQL / MariaDB)
-- Puerto de db/03_seed_500_registros.sql (T-SQL) y
-- db/pg/03_seed_500_registros.sql (PostgreSQL).
-- Objetivo: 500 registros en CADA una de las 22 tablas.
-- Idempotente: si la tabla ya tiene 500 filas no inserta nada.
-- Transaccional: si falla a mitad, ROLLBACK para no dejar datos
-- parciales (manejador de excepciones del procedimiento almacenado).
-- ADVERTENCIA: ejecutar solo sobre una BD de demostracion o una copia
-- de la produccion. Nunca sobre la base de produccion sin backup previo.
--
-- Requisitos: MySQL 8 / MariaDB 10.4+ (CTE recursivas y funciones de
-- ventana). Ejecutar YA CONECTADO a DetallesTereDB, despues de
-- 01_schema_DetallesTereDB.sql (y 02_seed si existe). El archivo usa
-- DELIMITER: lo entienden el cliente mysql y phpMyAdmin.
-- Password demo de los usuarios: Admin123! (hash BCrypt cost 10).
--
-- Diferencias con las versiones T-SQL y PostgreSQL, explicadas:
--   * generate_series / tabla #N  -> CTE recursiva en tabla temporal _n
--   * tablas #U, #P, #INV...      -> tablas temporales _u, _p, _inv...
--   * TOP (@faltan)               -> WHERE n.n <= @faltan
--   * RIGHT('000' + x, 4)         -> LPAD(x, 4, '0')
--   * DATEADD(DAY, -n, @fecha_base) -> DATE_SUB(@fecha_base, INTERVAL n DAY)
--   * CAJA.ABIERTA es columna generada (GENERATED ALWAYS): NUNCA se
--     incluye en el INSERT; todas las cajas se insertan cerradas, como
--     en el original, para no chocar con UX_CAJA_ABIERTA.
--   * el orden FISICO de los INSERT sigue las dependencias de las FK
--     (la numeracion de los comentarios conserva la del original).
--   * INGRESO tomaba el primer usuario admin (CROSS APPLY): en una BD
--     vacia 02_seed todavia no ha creado el admin, asi que se prefiere
--     el rol 'admin' y si no existe se toma el primer usuario.
-- ============================================================

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_seed_500_registros;

DELIMITER $$
CREATE PROCEDURE sp_seed_500_registros()
BEGIN
    -- Si cualquier sentencia falla: ROLLBACK completo y se propaga el
    -- error al cliente (los datos parciales no quedan jamas escritos).
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SET @hash = '$2b$10$oKYeKvECiPs0qWM1Ap1A9eboNLPeDxlFQcvxRE.J.VJp/J/vUAdy2';
    SET @fecha_base = '2026-11-25 09:00:00';

    START TRANSACTION;

    -- Numeros del 1 al 500, reutilizables en todos los INSERT
    -- (generados con UNA sola CTE recursiva).
    DROP TEMPORARY TABLE IF EXISTS _n, _u, _cat, _p, _m, _a, _inv,
        _term, _cli, _prov, _caja, _ped, _ing, _aju, _ven;
    CREATE TEMPORARY TABLE _n (n INT NOT NULL PRIMARY KEY) ENGINE=InnoDB;
    INSERT INTO _n (n)
    WITH RECURSIVE seq AS (
        SELECT 1 AS n
        UNION ALL
        SELECT n + 1 FROM seq WHERE n < 500
    )
    SELECT n FROM seq;

    -- 1. USUARIO (500 empleados demo; el admin lo crea 02_seed)
    SET @base = (SELECT COUNT(*) FROM USUARIO);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO USUARIO (USERNAME, NOMBRE, APELLIDO, CORREO, CONTRASENA, ROL, ESTADO)
    SELECT CONCAT('pc4_user_', LPAD(@base + n.n, 4, '0')),
           'Usuario',
           LPAD(@base + n.n, 4, '0'),
           CONCAT('pc4_correo_', LPAD(@base + n.n, 4, '0'), '@detallestere.local'),
           @hash, 'empleado', 1
    FROM _n n
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _u AS
    SELECT ID_USUARIO, ROW_NUMBER() OVER (ORDER BY ID_USUARIO) AS rn FROM USUARIO;
    SET @nU = (SELECT COUNT(*) FROM _u);

    -- 2. CATEGORIA
    SET @base = (SELECT COUNT(*) FROM CATEGORIA);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO CATEGORIA (NOMBRE, DESCRIPCION)
    SELECT CONCAT('Categoria demo ', LPAD(@base + n.n, 4, '0')),
           'Categoria generada para pruebas PC4'
    FROM _n n
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _cat AS
    SELECT ID_CATEGORIA, ROW_NUMBER() OVER (ORDER BY ID_CATEGORIA) AS rn FROM CATEGORIA;
    SET @nCat = (SELECT COUNT(*) FROM _cat);

    -- 4. MATERIAL (fisicamente antes que PRODUCTO: PRODUCTO lo referencia)
    SET @base = (SELECT COUNT(*) FROM MATERIAL);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO MATERIAL (ID_CATEGORIA, NOMBRE, TIPO, PRECIO_COMPRA, PRECIO_VENTA, ESTADO)
    SELECT c.ID_CATEGORIA,
           CONCAT('Material demo ', LPAD(@base + n.n, 4, '0')),
           CASE n.n % 4 WHEN 1 THEN 'Globo' WHEN 2 THEN 'Vela' WHEN 3 THEN 'Base' ELSE 'Papeleria' END,
           5 + (n.n % 25), 9 + (n.n % 45), 1
    FROM _n n
    JOIN _cat c ON c.rn = ((n.n - 1) % @nCat) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _m AS
    SELECT ID_MATERIAL, ROW_NUMBER() OVER (ORDER BY ID_MATERIAL) AS rn FROM MATERIAL;
    SET @nM = (SELECT COUNT(*) FROM _m);

    -- 3. PRODUCTO
    SET @base = (SELECT COUNT(*) FROM PRODUCTO);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO PRODUCTO (ID_CATEGORIA, NOMBRE, TIPO, PRECIO_COMPRA, PRECIO_VENTA, ESTADO)
    SELECT c.ID_CATEGORIA,
           CONCAT('Producto demo ', LPAD(@base + n.n, 4, '0')),
           CASE n.n % 3 WHEN 1 THEN 'Unidad' WHEN 2 THEN 'Paquete' ELSE 'Cajon' END,
           10 + (n.n % 40), 18 + (n.n % 70), 1
    FROM _n n
    JOIN _cat c ON c.rn = ((n.n - 1) % @nCat) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _p AS
    SELECT ID_PRODUCTO, ROW_NUMBER() OVER (ORDER BY ID_PRODUCTO) AS rn FROM PRODUCTO;
    SET @nP = (SELECT COUNT(*) FROM _p);

    -- 5. ARREGLO (regalo armado)
    SET @base = (SELECT COUNT(*) FROM ARREGLO);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO ARREGLO (ID_CATEGORIA, NOMBRE, PRECIO_COMPRA, PRECIO_VENTA, ESTADO)
    SELECT c.ID_CATEGORIA,
           CONCAT('Arreglo demo ', LPAD(@base + n.n, 4, '0')),
           30 + (n.n % 80), 55 + (n.n % 140), 1
    FROM _n n
    JOIN _cat c ON c.rn = ((n.n - 1) % @nCat) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _a AS
    SELECT ID_DETALLE, ROW_NUMBER() OVER (ORDER BY ID_DETALLE) AS rn FROM ARREGLO;
    SET @nA = (SELECT COUNT(*) FROM _a);

    -- 6. DETALLE_ARREGLO (exactamente producto O material: CHECK CK_DETALLE_ARREGLO_UNO)
    SET @base = (SELECT COUNT(*) FROM DETALLE_ARREGLO);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO DETALLE_ARREGLO (ID_DETALLE, ID_PRODUCTO, ID_MATERIAL, CANT_PRODUCTO, CANT_MATERIAL)
    SELECT a.ID_DETALLE,
           CASE WHEN n.n % 2 = 1 THEN p.ID_PRODUCTO END,
           CASE WHEN n.n % 2 = 0 THEN m.ID_MATERIAL END,
           CASE WHEN n.n % 2 = 1 THEN (n.n % 5) + 1 END,
           CASE WHEN n.n % 2 = 0 THEN (n.n % 8) + 1 END
    FROM _n n
    JOIN _a a ON a.rn = ((n.n - 1) % @nA) + 1
    JOIN _p p ON p.rn = ((n.n - 1) % @nP) + 1
    JOIN _m m ON m.rn = ((n.n - 1) % @nM) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    -- 7. INVENTARIO (exactamente producto, material O arreglo: CHECK CK_INVENTARIO_UNO)
    SET @base = (SELECT COUNT(*) FROM INVENTARIO);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO INVENTARIO
        (ID_PRODUCTO, ID_MATERIAL, ID_DETALLE, STOCK_ACT, STOCK_MIN, TIPO_ALMACEN, UNIDAD_MEDIDA)
    SELECT CASE WHEN n.n % 3 = 1 THEN p.ID_PRODUCTO END,
           CASE WHEN n.n % 3 = 2 THEN m.ID_MATERIAL END,
           CASE WHEN n.n % 3 = 0 THEN a.ID_DETALLE END,
           20 + (n.n % 180), 5 + (n.n % 15),
           CASE n.n % 3 WHEN 1 THEN 'Productos' WHEN 2 THEN 'Materiales' ELSE 'Arreglos' END,
           CASE n.n % 5 WHEN 1 THEN 'Unidad' WHEN 2 THEN 'Paquete' WHEN 3 THEN 'Docena'
                        WHEN 4 THEN 'Cajon' ELSE 'Costal' END
    FROM _n n
    JOIN _p p ON p.rn = ((n.n - 1) % @nP) + 1
    JOIN _m m ON m.rn = ((n.n - 1) % @nM) + 1
    JOIN _a a ON a.rn = ((n.n - 1) % @nA) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _inv AS
    SELECT ID_INVENTARIO, ROW_NUMBER() OVER (ORDER BY ID_INVENTARIO) AS rn FROM INVENTARIO;
    SET @nInv = (SELECT COUNT(*) FROM _inv);

    -- 8. TERMINOS (PALABRA es UNIQUE)
    SET @base = (SELECT COUNT(*) FROM TERMINOS);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO TERMINOS (ID_USUARIO, PALABRA)
    SELECT u.ID_USUARIO,
           CONCAT('pc4_termino_', LPAD(@base + n.n, 4, '0'))
    FROM _n n
    JOIN _u u ON u.rn = ((n.n - 1) % @nU) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _term AS
    SELECT ID_TERMINO, ROW_NUMBER() OVER (ORDER BY ID_TERMINO) AS rn FROM TERMINOS;
    SET @nTerm = (SELECT COUNT(*) FROM _term);

    -- 9. DETALLE_TERMINO (pares unicos: UNIQUE (ID_TERMINO, ID_INVENTARIO))
    SET @base = (SELECT COUNT(*) FROM DETALLE_TERMINO);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO DETALLE_TERMINO (ID_TERMINO, ID_INVENTARIO)
    SELECT t.ID_TERMINO, i.ID_INVENTARIO
    FROM _n n
    JOIN _term t ON t.rn = ((n.n - 1) % @nTerm) + 1
    JOIN _inv  i ON i.rn = ((n.n - 1) % @nInv)  + 1
    WHERE n.n <= @faltan
      AND NOT EXISTS (
        SELECT 1 FROM DETALLE_TERMINO dt
        WHERE dt.ID_TERMINO = t.ID_TERMINO AND dt.ID_INVENTARIO = i.ID_INVENTARIO
    )
    ORDER BY n.n;

    -- 11. CLIENTE (fisicamente antes que PEDIDOS y CREDITO_CLIENTE)
    SET @base = (SELECT COUNT(*) FROM CLIENTE);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO CLIENTE (NOMBRE, NUM_WSP)
    SELECT CONCAT('Cliente demo ', LPAD(@base + n.n, 4, '0')),
           CONCAT('98', LPAD(@base + n.n, 8, '0'))
    FROM _n n
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _cli AS
    SELECT ID_CLIENTE, ROW_NUMBER() OVER (ORDER BY ID_CLIENTE) AS rn FROM CLIENTE;
    SET @nCli = (SELECT COUNT(*) FROM _cli);

    -- 10. PROVEEDOR
    SET @base = (SELECT COUNT(*) FROM PROVEEDOR);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO PROVEEDOR (NOMBRE, NUMERO)
    SELECT CONCAT('Proveedor demo ', LPAD(@base + n.n, 4, '0')),
           CONCAT('99', LPAD(@base + n.n, 8, '0'))
    FROM _n n
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _prov AS
    SELECT ID_PROVEEDOR, ROW_NUMBER() OVER (ORDER BY ID_PROVEEDOR) AS rn FROM PROVEEDOR;
    SET @nProv = (SELECT COUNT(*) FROM _prov);

    -- 12. CAJA (todas cerradas para no chocar con UX_CAJA_ABIERTA;
    --     ABIERTA es columna generada y NO se incluye en el INSERT)
    SET @base = (SELECT COUNT(*) FROM CAJA);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO CAJA
        (ID_USUARIO, MONTO_INICIAL, MONTO_FINAL, MONTO_REAL, DIFERENCIA, FECHA_APERTURA, FECHA_CIERRE)
    SELECT u.ID_USUARIO, 100.00, 300.00 + n.n, 300.00 + n.n + (n.n % 7) - 3,
           (n.n % 7) - 3,
           DATE_SUB(@fecha_base, INTERVAL n.n DAY),
           DATE_ADD(DATE_SUB(@fecha_base, INTERVAL n.n DAY), INTERVAL 8 HOUR)
    FROM _n n
    JOIN _u u ON u.rn = ((n.n - 1) % @nU) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _caja AS
    SELECT ID_CAJA, ROW_NUMBER() OVER (ORDER BY ID_CAJA) AS rn FROM CAJA;
    SET @nCaja = (SELECT COUNT(*) FROM _caja);

    -- 13. PEDIDOS (TOTAL > 0; estados segun CHECK_PED_ESTADO / CK_PED_PRODUCCION)
    SET @base = (SELECT COUNT(*) FROM PEDIDOS);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO PEDIDOS
        (ID_CLIENTE, NOMBRE_PAGA, NOMBRE_RECOGE, CELULAR, FECHA_RECOJO, HORA_RECOJO,
         ADELANTO, TOTAL, ESTADO, ESTADO_PRODUCCION, ID_USUARIO, FECHA_CREACION,
         FECHA_LIMITE_CANJE, FECHA_LIMITE_RECOJO, FECHA_LIMITE_PAGO, FECHA_PAGO_TOTAL)
    SELECT cl.ID_CLIENTE,
           CONCAT('Pagador demo ', n.n),
           CASE WHEN n.n % 2 = 0 THEN CONCAT('Recogedor demo ', n.n) END,
           CONCAT('97', LPAD(n.n, 8, '0')),
           DATE_ADD(@fecha_base, INTERVAL (10 + n.n) DAY), '10:30',
           (100 + n.n * 5) * 0.60, 100 + n.n * 5,
           CASE n.n % 4 WHEN 0 THEN 'PENDIENTE' WHEN 1 THEN 'COMPLETO'
                        WHEN 2 THEN 'RECOGIDO' ELSE 'CANCELADO' END,
           CASE WHEN n.n % 4 = 0 THEN 'PENDIENTE' WHEN n.n % 4 = 3 THEN 'CANCELADO' ELSE 'HECHO' END,
           u.ID_USUARIO,
           DATE_SUB(@fecha_base, INTERVAL n.n DAY),
           DATE_ADD(DATE_SUB(@fecha_base, INTERVAL n.n DAY), INTERVAL 3 MONTH),
           DATE_ADD(DATE_SUB(@fecha_base, INTERVAL n.n DAY), INTERVAL 2 MONTH),
           DATE_ADD(DATE_SUB(@fecha_base, INTERVAL n.n DAY), INTERVAL 1 MONTH),
           CASE WHEN n.n % 4 IN (1, 2)
                THEN DATE_ADD(@fecha_base, INTERVAL (5 - n.n) DAY)
           END
    FROM _n n
    JOIN _cli cl ON cl.rn = ((n.n - 1) % @nCli) + 1
    JOIN _u   u  ON u.rn  = ((n.n - 1) % @nU)   + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _ped AS
    SELECT ID_PEDIDO, ROW_NUMBER() OVER (ORDER BY ID_PEDIDO) AS rn FROM PEDIDOS;
    SET @nPed = (SELECT COUNT(*) FROM _ped);

    -- 14. DETALLE_PEDIDO (CANTIDAD > 0, subtotales dentro del rango)
    SET @base = (SELECT COUNT(*) FROM DETALLE_PEDIDO);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO DETALLE_PEDIDO (ID_PEDIDO, ID_INVENTARIO, CANTIDAD, COSTO_UNITARIO, SUBTOTAL)
    SELECT p.ID_PEDIDO, i.ID_INVENTARIO, (n.n % 6) + 1,
           20 + (n.n % 60), (20 + (n.n % 60)) * ((n.n % 6) + 1)
    FROM _n n
    JOIN _ped p ON p.rn = ((n.n - 1) % @nPed) + 1
    JOIN _inv i ON i.rn = ((n.n - 1) % @nInv) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    -- 15. INGRESO (cabecera de compra a proveedor)
    -- El admin lo crea 02_seed; si la BD esta vacia todavia no existe,
    -- asi que se prefiere el rol 'admin' y si no hay se toma el primer
    -- usuario, para no dejar INGRESO sin filas.
    SET @id_admin = (SELECT ID_USUARIO FROM USUARIO
                     ORDER BY (ROL <> 'admin'), ID_USUARIO LIMIT 1);
    SET @base = (SELECT COUNT(*) FROM INGRESO);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO INGRESO (ID_PROVEEDOR, ID_USUARIO, FECHA_INGRESO)
    SELECT pv.ID_PROVEEDOR, @id_admin, DATE_SUB(@fecha_base, INTERVAL n.n DAY)
    FROM _n n
    JOIN _prov pv ON pv.rn = ((n.n - 1) % @nProv) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _ing AS
    SELECT ID_INGRESO, ROW_NUMBER() OVER (ORDER BY ID_INGRESO) AS rn FROM INGRESO;
    SET @nIng = (SELECT COUNT(*) FROM _ing);

    -- 16. DETALLE_INGRESO (articulos que entraron)
    SET @base = (SELECT COUNT(*) FROM DETALLE_INGRESO);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO DETALLE_INGRESO
        (ID_INGRESO, ID_INVENTARIO, CANTIDAD, PRECIO_COMPRA_UNITARIO, SUBTOTAL, OBSERVACIONES)
    SELECT ig.ID_INGRESO, i.ID_INVENTARIO, (n.n % 9) + 1,
           5 + (n.n % 30), (5 + (n.n % 30)) * ((n.n % 9) + 1),
           CONCAT('Lote demo ', n.n)
    FROM _n n
    JOIN _ing ig ON ig.rn = ((n.n - 1) % @nIng) + 1
    JOIN _inv i  ON i.rn  = ((n.n - 1) % @nInv) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    -- 17. AJUSTE_INVENTARIO (cabecera del ajuste manual)
    SET @base = (SELECT COUNT(*) FROM AJUSTE_INVENTARIO);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO AJUSTE_INVENTARIO (ID_USUARIO, FECHA)
    SELECT u.ID_USUARIO, DATE_SUB(@fecha_base, INTERVAL n.n DAY)
    FROM _n n
    JOIN _u u ON u.rn = ((n.n - 1) % @nU) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _aju AS
    SELECT ID_AJUSTE, ROW_NUMBER() OVER (ORDER BY ID_AJUSTE) AS rn FROM AJUSTE_INVENTARIO;
    SET @nAju = (SELECT COUNT(*) FROM _aju);

    -- 18. DETALLE_AJUSTE (lineas del ajuste)
    SET @base = (SELECT COUNT(*) FROM DETALLE_AJUSTE);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO DETALLE_AJUSTE (ID_AJUSTE, ID_INVENTARIO, CANTIDAD, TIPO_AJUSTE, MOTIVO)
    SELECT a.ID_AJUSTE, i.ID_INVENTARIO, (n.n % 5) + 1,
           CASE n.n % 3 WHEN 0 THEN 'ENTRADA' WHEN 1 THEN 'SALIDA' ELSE 'CORRECCION' END,
           CONCAT('Ajuste demo ', n.n)
    FROM _n n
    JOIN _aju a ON a.rn = ((n.n - 1) % @nAju) + 1
    JOIN _inv i ON i.rn = ((n.n - 1) % @nInv) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    -- 19. VENTA (las cotizaciones no tienen caja ni tipo de pago)
    SET @base = (SELECT COUNT(*) FROM VENTA);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO VENTA (ID_CAJA, ID_DETALLE_VENTA, ID_PEDIDO, TOTAL, TIPO_PAGO, ESTADO, FECHA_VENTA)
    SELECT CASE WHEN n.n % 7 <> 1 THEN c.ID_CAJA END,
           NULL,
           CASE WHEN n.n % 7 <> 1 AND n.n % 2 = 0 THEN p.ID_PEDIDO END,
           (18 + (n.n % 80)) * ((n.n % 5) + 1),
           CASE WHEN n.n % 7 = 1 THEN NULL
                ELSE CASE n.n % 3 WHEN 0 THEN 'CREDITO' WHEN 1 THEN 'EFECTIVO' ELSE 'YAPE' END END,
           CASE n.n % 7 WHEN 0 THEN 'CANCELADO' WHEN 1 THEN 'COTIZACION' ELSE 'VENDIDO' END,
           DATE_ADD(DATE_SUB(@fecha_base, INTERVAL n.n DAY), INTERVAL (n.n % 8) HOUR)
    FROM _n n
    JOIN _caja c ON c.rn = ((n.n - 1) % @nCaja) + 1
    JOIN _ped  p ON p.rn = ((n.n - 1) % @nPed)  + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    CREATE TEMPORARY TABLE _ven AS
    SELECT ID_VENTA, ID_CAJA, ESTADO, FECHA_VENTA,
           ROW_NUMBER() OVER (ORDER BY ID_VENTA) AS rn
    FROM VENTA;
    SET @nVen = (SELECT COUNT(*) FROM _ven);

    -- 20. DETALLE_VENTA (lineas de venta o de cotizacion)
    SET @base = (SELECT COUNT(*) FROM DETALLE_VENTA);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO DETALLE_VENTA
        (ID_INVENTARIO, ID_CLIENTE, CANTIDAD, COSTO_UNITARIO, SUBTOTAL, ID_CAJA, ID_VENTA,
         FECHA_CREACION, FECHA_VENCIMIENTO, ESTADO)
    SELECT i.ID_INVENTARIO, cl.ID_CLIENTE, (n.n % 5) + 1,
           18 + (n.n % 80), (18 + (n.n % 80)) * ((n.n % 5) + 1),
           v.ID_CAJA, v.ID_VENTA, v.FECHA_VENTA,
           CASE WHEN v.ESTADO = 'COTIZACION' THEN DATE_ADD(v.FECHA_VENTA, INTERVAL 24 HOUR) END,
           v.ESTADO
    FROM _n n
    JOIN _ven v  ON v.rn  = ((n.n - 1) % @nVen) + 1
    JOIN _inv i  ON i.rn  = ((n.n - 1) % @nInv) + 1
    JOIN _cli cl ON cl.rn = ((n.n - 1) % @nCli) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    -- La cabecera referencial apunta a la primera linea registrada de cada venta.
    UPDATE VENTA v
    SET v.ID_DETALLE_VENTA = (
        SELECT MIN(d.ID_DETALLE_VENTA)
        FROM DETALLE_VENTA d
        WHERE d.ID_VENTA = v.ID_VENTA
    )
    WHERE v.ID_DETALLE_VENTA IS NULL
      AND EXISTS (SELECT 1 FROM DETALLE_VENTA d WHERE d.ID_VENTA = v.ID_VENTA);

    -- 21. MOVIMIENTO_INVENTARIO (trazabilidad de entradas/salidas/ajustes)
    SET @base = (SELECT COUNT(*) FROM MOVIMIENTO_INVENTARIO);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO MOVIMIENTO_INVENTARIO
        (ID_USUARIO, ID_INVENTARIO, FECHA_MOVIMIENTO, TIPO_MOVIMIENTO, CANTIDAD)
    SELECT u.ID_USUARIO, i.ID_INVENTARIO,
           DATE_SUB(@fecha_base, INTERVAL n.n DAY),
           CASE n.n % 3 WHEN 0 THEN 'ENTRADA' WHEN 1 THEN 'SALIDA' ELSE 'AJUSTE' END,
           (n.n % 12) + 1
    FROM _n n
    JOIN _u   u ON u.rn = ((n.n - 1) % @nU)   + 1
    JOIN _inv i ON i.rn = ((n.n - 1) % @nInv) + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    -- 22. CREDITO_CLIENTE (adelantos/abonos del cliente)
    SET @base = (SELECT COUNT(*) FROM CREDITO_CLIENTE);
    SET @faltan = GREATEST(500 - @base, 0);
    INSERT INTO CREDITO_CLIENTE
        (ID_CLIENTE, ID_INVENTARIO, MONTO, ESTADO, FECHA, FECHA_VENCIMIENTO, ID_USUARIO)
    SELECT cl.ID_CLIENTE,
           CASE WHEN n.n % 2 = 1 THEN i.ID_INVENTARIO END,
           10 + (n.n % 90),
           CASE WHEN n.n % 2 = 0 THEN 'ACTIVO' ELSE 'CANJEADO' END,
           DATE_SUB(@fecha_base, INTERVAL n.n DAY),
           DATE_ADD(DATE_SUB(@fecha_base, INTERVAL n.n DAY), INTERVAL 3 MONTH),
           u.ID_USUARIO
    FROM _n n
    JOIN _cli cl ON cl.rn = ((n.n - 1) % @nCli) + 1
    JOIN _inv i  ON i.rn  = ((n.n - 1) % @nInv) + 1
    JOIN _u   u  ON u.rn  = ((n.n - 1) % @nU)   + 1
    WHERE n.n <= @faltan
    ORDER BY n.n;

    COMMIT;
END$$
DELIMITER ;

CALL sp_seed_500_registros();
DROP PROCEDURE IF EXISTS sp_seed_500_registros;

-- Validacion: las 22 tablas deben mostrar 500.
SELECT 'USUARIO' AS tabla, COUNT(*) AS registros FROM USUARIO
UNION ALL SELECT 'CAJA', COUNT(*) FROM CAJA
UNION ALL SELECT 'CATEGORIA', COUNT(*) FROM CATEGORIA
UNION ALL SELECT 'PRODUCTO', COUNT(*) FROM PRODUCTO
UNION ALL SELECT 'MATERIAL', COUNT(*) FROM MATERIAL
UNION ALL SELECT 'ARREGLO', COUNT(*) FROM ARREGLO
UNION ALL SELECT 'DETALLE_ARREGLO', COUNT(*) FROM DETALLE_ARREGLO
UNION ALL SELECT 'INVENTARIO', COUNT(*) FROM INVENTARIO
UNION ALL SELECT 'TERMINOS', COUNT(*) FROM TERMINOS
UNION ALL SELECT 'DETALLE_TERMINO', COUNT(*) FROM DETALLE_TERMINO
UNION ALL SELECT 'CLIENTE', COUNT(*) FROM CLIENTE
UNION ALL SELECT 'CREDITO_CLIENTE', COUNT(*) FROM CREDITO_CLIENTE
UNION ALL SELECT 'VENTA', COUNT(*) FROM VENTA
UNION ALL SELECT 'DETALLE_VENTA', COUNT(*) FROM DETALLE_VENTA
UNION ALL SELECT 'PEDIDOS', COUNT(*) FROM PEDIDOS
UNION ALL SELECT 'DETALLE_PEDIDO', COUNT(*) FROM DETALLE_PEDIDO
UNION ALL SELECT 'PROVEEDOR', COUNT(*) FROM PROVEEDOR
UNION ALL SELECT 'INGRESO', COUNT(*) FROM INGRESO
UNION ALL SELECT 'DETALLE_INGRESO', COUNT(*) FROM DETALLE_INGRESO
UNION ALL SELECT 'AJUSTE_INVENTARIO', COUNT(*) FROM AJUSTE_INVENTARIO
UNION ALL SELECT 'DETALLE_AJUSTE', COUNT(*) FROM DETALLE_AJUSTE
UNION ALL SELECT 'MOVIMIENTO_INVENTARIO', COUNT(*) FROM MOVIMIENTO_INVENTARIO
ORDER BY tabla;
