<?php

/**
 * Configuración de DetallesTere (versión PHP).
 *
 * Los valores se leen del archivo .env de la raíz del proyecto (ver
 * app/lib/Entorno.php y .env.example). Así las credenciales NUNCA quedan
 * versionadas y cada entorno (XAMPP local, InfinityFree) usa las suyas.
 *
 * La base de datos es MySQL/MariaDB: es el único motor que ofrecen los
 * hosting PHP compartidos (InfinityFree incluido). Los scripts equivalentes
 * viven en db/mysql/.
 */

return [

    'db' => [
        'servidor' => Entorno::obtener('DB_HOST', '127.0.0.1'),
        'puerto'   => Entorno::entero('DB_PORT', 3306),
        'base'     => Entorno::obtener('DB_NAME', 'DetallesTereDB'),
        'usuario'  => Entorno::obtener('DB_USER', 'root'),
        'clave'    => Entorno::obtener('DB_PASSWORD', ''),
        'charset'  => Entorno::obtener('DB_CHARSET', 'utf8mb4'),
    ],

    // Sesión: expira a los 30 minutos de inactividad (como en web.xml).
    'sesion_minutos' => Entorno::entero('SESSION_MINUTES', 30),

    // Limpieza automática de cotizaciones vencidas (> 24 h).
    // En Java era un Timer cada 15 min; en PHP se ejecuta de forma
    // oportunista (ver app/lib/LimpiezaCotizaciones.php).
    'limpieza_cotizaciones_minutos' => Entorno::entero('CLEANUP_MINUTES', 15),

    // Zona horaria para los saludos y "hoy" del panel/formularios.
    'zona_horaria' => Entorno::obtener('APP_TIMEZONE', 'America/Lima'),

    // true en producción con HTTPS (InfinityFree): marca la cookie como Secure.
    'cookie_segura' => Entorno::booleano('COOKIE_SECURE', false),

    // true en producción: no mostrar trazas en pantalla.
    'produccion' => Entorno::booleano('APP_PRODUCTION', true),
];
