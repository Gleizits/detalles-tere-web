<?php

namespace Dao;

use ConexionDB;

/**
 * Límite de intentos de login (hallazgo H9) guardado en la base de datos.
 *
 * Antes el contador vivía en un fichero JSON del proyecto, lo que no
 * funciona en un hosting compartido: los procesos PHP no comparten
 * estado y la carpeta del proyecto puede no ser escribible. Aquí todas
 * las peticiones leen y escriben la misma tabla INTENTO_LOGIN.
 *
 * La tabla forma parte del esquema obligatorio. Si falta o la BD no está
 * disponible, la excepción se propaga y el login no continúa sin protección.
 */
class IntentoLoginDAO
{
    /** Clave de fila por usuario + IP. */
    public static function claveUsuario(string $usuario, string $ip): string
    {
        return 'u:' . hash('sha256', mb_strtolower($usuario) . "\0" . $ip);
    }

    /** Clave de fila agregada por IP. */
    public static function claveIp(string $ip): string
    {
        return 'i:' . hash('sha256', $ip);
    }

    /**
     * Fallos registrados para una clave dentro de la ventana.
     *
     * @return array{fallos:int, ultimo:int}|null  null si no hay fila o ya venció.
     */
    public function leer(string $clave, int $ventanaSeg): ?array
    {
        $cn = ConexionDB::obtener();
        $ps = $cn->prepare(
            'SELECT FALLOS, UNIX_TIMESTAMP(ULTIMO_FALLO) AS ULTIMO '
            . 'FROM INTENTO_LOGIN WHERE CLAVE = ? AND ULTIMO_FALLO >= DATE_SUB(NOW(3), INTERVAL ? SECOND)'
        );
        $ps->execute([$clave, $ventanaSeg]);
        $fila = $ps->fetch();

        if ($fila === false) {
            return null;
        }
        return [
            'fallos' => (int) $fila['FALLOS'],
            'ultimo' => (int) $fila['ULTIMO'],
        ];
    }

    /**
     * Registra un fallo (o la ventana nueva si la anterior ya venció).
     *
     * El UPSERT es atómico en la clave única, así que dos peticiones
     * simultáneas no se pisgan el contador. Las expresiones leen
     * ULTIMO_FALLO antes de reasignarla, porque las asignaciones de
     * MySQL se evalúan de izquierda a derecha.
     *
     * @return int Fallos totales tras el registro.
     */
    public function registrarFallo(string $clave, string $ip, ?string $usuario, int $ventanaSeg): int
    {
        $cn = ConexionDB::obtener();
        $ps = $cn->prepare(
            'INSERT INTO INTENTO_LOGIN '
            . '(CLAVE, IP, USUARIO, FALLOS, PRIMER_FALLO, ULTIMO_FALLO) '
            . 'VALUES (?, ?, ?, 1, NOW(3), NOW(3)) '
            . 'ON DUPLICATE KEY UPDATE '
            . '  FALLOS = IF(ULTIMO_FALLO < DATE_SUB(NOW(3), INTERVAL ? SECOND), 1, FALLOS + 1), '
            . '  PRIMER_FALLO = IF(ULTIMO_FALLO < DATE_SUB(NOW(3), INTERVAL ? SECOND), NOW(3), PRIMER_FALLO), '
            . '  ULTIMO_FALLO = NOW(3), '
            . '  BLOQUEADO_HASTA = NULL'
        );
        $ps->execute([$clave, $ip, $usuario, $ventanaSeg, $ventanaSeg]);

        // El UPSERT no devuelve el contador: se lee para calcular el backoff.
        $leer = $cn->prepare('SELECT FALLOS FROM INTENTO_LOGIN WHERE CLAVE = ?');
        $leer->execute([$clave]);
        $fallos = $leer->fetchColumn();
        if ($fallos === false) {
            throw new \RuntimeException('No se pudo leer el contador de intentos de acceso.');
        }
        return (int) $fallos;
    }

    /** Borra los contadores de una clave (login correcto). */
    public function olvidar(string $clave): void
    {
        ConexionDB::obtener()
            ->prepare('DELETE FROM INTENTO_LOGIN WHERE CLAVE = ?')
            ->execute([$clave]);
    }

    /**
     * Purga de filas vencidas (limpieza oportunista, como las cotizaciones).
     * Devuelve el número de filas borradas.
     */
    public function purgar(int $ventanaSeg): int
    {
        $ps = ConexionDB::obtener()->prepare(
            'DELETE FROM INTENTO_LOGIN WHERE ULTIMO_FALLO < DATE_SUB(NOW(3), INTERVAL ? SECOND)'
        );
        $ps->execute([$ventanaSeg * 4]);
        return $ps->rowCount();
    }
}
