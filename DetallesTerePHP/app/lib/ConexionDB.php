<?php

/**
 * Acceso a la base de datos mediante PDO + pdo_mysql.
 *
 * Sustituye al pool de conexiones JNDI (java:comp/env/jdbc/DetallesTere)
 * del proyecto Java y a la versión anterior con pdo_sqlsrv: InfinityFree
 * (y cualquier hosting PHP compartido) solo ofrece MySQL/MariaDB.
 *
 * La conexión es perezosa: solo se abre al primer uso y se reutiliza
 * dentro de la petición.
 */
final class ConexionDB
{
    private static ?PDO $pdo = null;

    private function __construct()
    {
    }

    /** Devuelve la conexión PDO (se crea una sola vez por petición). */
    public static function obtener(): PDO
    {
        if (self::$pdo instanceof PDO) {
            return self::$pdo;
        }

        $cfg = require APP_CONFIG;
        $db = $cfg['db'];

        $dsn = sprintf(
            'mysql:host=%s;port=%d;dbname=%s;charset=%s',
            $db['servidor'],
            (int) $db['puerto'],
            $db['base'],
            $db['charset'] ?? 'utf8mb4'
        );

        self::$pdo = new PDO($dsn, $db['usuario'], $db['clave'], [
            PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            // Sin emulación: los parámetros se envían como tipos reales,
            // lo que evita sorpresas con fechas y decimales.
            PDO::ATTR_EMULATE_PREPARES   => false,
        ]);

        // Zona horaria de la sesión SQL: la alineamos con la de la app
        // para que NOW() coincida con date_default_timezone_set().
        $zona = $cfg['zona_horaria'] ?? 'America/Lima';
        self::$pdo->exec("SET time_zone = '" . self::zonaMysql($zona) . "'");

        // GROUP_CONCAT limita el resultado a 1024 bytes por defecto: los
        // resúmenes de cotizaciones y términos podrían salir truncados.
        self::$pdo->exec('SET SESSION group_concat_max_len = 65535');

        return self::$pdo;
    }

    /**
     * Devuelve la conexión ya abierta, o null si nunca se usó.
     * Útil para los scripts de mantenimiento y para cerrar al final.
     */
    public static function conectar(): ?PDO
    {
        return self::$pdo;
    }

    /** Cierra la conexión (si la hay) y olvida el PDO. */
    public static function cerrar(): void
    {
        self::$pdo = null;
    }

    /**
     * Ejecuta un INSERT y devuelve el ID generado (AUTO_INCREMENT).
     *
     * lastInsertId() debe leerse en la MISMA conexión y justo después del
     * INSERT: en una consulta aparte el valor podría ser de otra petición.
     * Se envía sin emulación, así que el ID llega del servidor.
     */
    public static function insertarId(string $sql, array $parametros): int
    {
        $cn = self::obtener();
        $ps = $cn->prepare($sql);
        $ps->execute($parametros);

        $id = $cn->lastInsertId();
        if ($id === false || $id === '0' || $id === null) {
            throw new PDOException('No se pudo obtener el ID generado');
        }
        return (int) $id;
    }

    /** Traduce la zona IANA de la app a un offset con que MySQL acepta. */
    private static function zonaMysql(string $zona): string
    {
        try {
            $offset = (new DateTimeImmutable('now', new DateTimeZone($zona)))->format('P');
            return $offset === '-00:00' ? '+00:00' : $offset;
        } catch (Exception $e) {
            return '-05:00'; // America/Lima (sin horario de verano)
        }
    }
}
