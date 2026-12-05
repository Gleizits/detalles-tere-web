<?php

/**
 * Limpieza oportunista de cotizaciones vencidas (> 24 h).
 *
 * En la versión Java había un `Timer` cada 15 minutos. En hosting
 * compartido no hay cron garantizado para la app, así que la limpieza se
 * dispara al entrar a `/venta` como máximo una vez cada
 * `CLEANUP_MINUTES` (15 por defecto).
 *
 * El marcador vive en la **sesión**: es un recurso compartido entre
 * procesos (fichero de sesión del mismo usuario) y no depende de poder
 * escribir en el árbol del proyecto.
 */
final class LimpiezaCotizaciones
{
    private const MARCA = 'ultima_limpieza';

    /**
     * Ejecuta la limpieza si desde la última vez pasó el intervalo.
     *
     * @return int Líneas borradas (0 si aún no tocaba).
     */
    public static function ejecutarSiCorresponde(): int
    {
        $minutos = self::intervaloMinutos();
        $ultima  = (int) ($_SESSION[self::MARCA] ?? 0);
        $ahora   = time();

        if ($ultima > 0 && $ahora - $ultima < $minutos * 60) {
            return 0;
        }
        // Se marca antes de ejecutar: aunque falle, no se reintenta en
        // cada petición.
        $_SESSION[self::MARCA] = $ahora;

        try {
            return (new \Dao\VentaDAO())->eliminarExpiradas();
        } catch (\Throwable $e) {
            error_log('[DetallesTere] No se pudo limpiar cotizaciones vencidas: ' . $e->getMessage());
            return 0;
        }
    }

    private static function intervaloMinutos(): int
    {
        $cfg = require APP_CONFIG;
        return max(1, (int) ($cfg['limpieza_cotizaciones_minutos'] ?? 15));
    }
}
