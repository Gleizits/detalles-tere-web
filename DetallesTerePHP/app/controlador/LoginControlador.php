<?php

namespace Controlador;

use Seguridad;

/**
 * Controlador de autenticación. Muestra y procesa el login.
 *
 * Protecciones (auditadas en la versión Java, fase 7 / H9):
 *  - Límite de intentos fallidos (5 en 15 minutos por usuario+IP).
 *  - Límite por dirección IP (20 fallos en la ventana) para frenar
 *    ataques que rotan usuarios desde un mismo origen.
 *  - Backoff exponencial a partir del 4.º fallo: 2 s, 4 s, 8 s ... 60 s.
 *  - Rotación del token CSRF tras autenticarse (session fixation).
 *  - Destino validado contra una ruta conocida (anti open-redirect).
 *
 * El estado de los intentos vive en la tabla INTENTO_LOGIN (ver
 * Dao\IntentoLoginDAO): en un hosting compartido los procesos PHP no
 * comparten ficheros, así que un archivo del proyecto no serviría.
 */
final class LoginControlador extends ControladorBase
{
    private const MAX_INTENTOS = 5;
    private const MAX_POR_IP = 20;
    private const VENTANA_SEG = 900;          // 15 minutos
    private const FALLOS_SIN_BACKOFF = 3;
    private const BACKOFF_INICIAL_SEG = 2;
    private const BACKOFF_MAX_SEG = 60;

    private ?\Dao\IntentoLoginDAO $daoIntentos = null;

    /** Rutas internas admitidas como destino tras el login. */
    private const RUTAS_PERMITIDAS = [
        '/panel', '/caja', '/venta', '/pedidos', '/inventario',
        '/reportes', '/usuarios', '/ingresos', '/terminos',
    ];

    /** GET /login */
    public function mostrar(): never
    {
        if (Seguridad::usuarioEnSesion() !== null) {
            $this->ir('/panel');
        }

        $this->verSuelta('login', 'Iniciar sesión', [
            'error'    => null,
            'username' => '',
            'destino'  => valorParam('destino'),
        ]);
    }

    /** POST /login */
    public function procesar(): never
    {
        if (Seguridad::usuarioEnSesion() !== null) {
            $this->ir('/panel');
        }

        $username = valorParam('username');
        $password = $_POST['password'] ?? '';
        $password = is_string($password) ? $password : '';
        if (strlen($password) > 4096) {
            $password = "\0";
        }
        $destino  = valorParam('destino');
        $ip       = $this->ipCliente();

        $aviso = $this->mensajeDeBloqueo($username, $ip);
        if ($aviso !== null) {
            $this->verSuelta('login', 'Iniciar sesión', [
                'error'    => $aviso,
                'username' => $username,
                'destino'  => $destino,
            ]);
        }

        $dao = new \Dao\UsuarioDAO();
        $usuario = $dao->login($username, $password);

        if ($usuario === null) {
            $this->registrarFallo($username, $ip);
            $this->verSuelta('login', 'Iniciar sesión', [
                'error'    => 'Usuario o contraseña incorrectos.',
                'username' => $username,
                'destino'  => $destino,
            ]);
        }

        // Login correcto: se olvida el contador de este usuario.
        $this->daoIntentos()->olvidar(\Dao\IntentoLoginDAO::claveUsuario($username, $ip));

        // Anti session fixation: identificador nuevo tras autenticarse.
        session_regenerate_id(true);
        $_SESSION['usuario'] = $usuario;
        Seguridad::rotarCsrf();

        // Ir a la ruta pedida o al panel (solo destinos internos válidos).
        $this->ir($this->destinoValido($destino) ? $destino : '/panel');
    }

    // ------------------------------------------------------------------
    // Límite de intentos: por usuario+IP, por IP y con backoff
    // ------------------------------------------------------------------

    private function daoIntentos(): \Dao\IntentoLoginDAO
    {
        return $this->daoIntentos ??= new \Dao\IntentoLoginDAO();
    }

    /** null si se puede intentar; si no, el mensaje que ve el usuario. */
    private function mensajeDeBloqueo(string $username, string $ip): ?string
    {
        $dao = $this->daoIntentos();

        // Tope por dirección IP (atacante que rota usuarios).
        $porIp = $dao->leer(\Dao\IntentoLoginDAO::claveIp($ip), self::VENTANA_SEG);
        if ($porIp !== null && $porIp['fallos'] >= self::MAX_POR_IP) {
            return 'Demasiados intentos desde esta dirección. '
                . 'Vuelve a intentarlo en unos minutos.';
        }

        $clave = \Dao\IntentoLoginDAO::claveUsuario($username, $ip);
        $estado = $dao->leer($clave, self::VENTANA_SEG);
        if ($estado === null) {
            return null;
        }
        if ($estado['fallos'] >= self::MAX_INTENTOS) {
            return 'Demasiados intentos fallidos. '
                . 'Vuelve a intentarlo en unos minutos.';
        }

        // Backoff exponencial a partir del 4.º fallo: 2 s, 4 s, 8 s ... 60 s.
        $fallos = $estado['fallos'];
        if ($fallos > self::FALLOS_SIN_BACKOFF) {
            $exponente = min($fallos - self::FALLOS_SIN_BACKOFF - 1, 5);
            $espera = min(self::BACKOFF_INICIAL_SEG * (2 ** $exponente), self::BACKOFF_MAX_SEG);
            $desdeUltimoFallo = time() - $estado['ultimo'];
            if ($desdeUltimoFallo < $espera) {
                $segundos = (int) ceil($espera - $desdeUltimoFallo);
                return 'Espera ' . $segundos . ' segundo' . ($segundos === 1 ? '' : 's')
                    . ' antes de volver a intentar.';
            }
        }
        return null;
    }

    /** Suma un fallo al contador del usuario y al agregado de la IP. */
    private function registrarFallo(string $username, string $ip): void
    {
        $dao = $this->daoIntentos();
        $dao->registrarFallo(
            \Dao\IntentoLoginDAO::claveUsuario($username, $ip),
            $ip,
            mb_substr($username, 0, 50),
            self::VENTANA_SEG
        );
        $dao->registrarFallo(
            \Dao\IntentoLoginDAO::claveIp($ip),
            $ip,
            mb_substr($username, 0, 50),
            self::VENTANA_SEG
        );
        $dao->purgar(self::VENTANA_SEG);
    }

    // ------------------------------------------------------------------
    // Destino: solo rutas internas conocidas del sistema
    // ------------------------------------------------------------------
    private function destinoValido(?string $destino): bool
    {
        if ($destino === null || $destino === '' || !str_starts_with($destino, '/')) {
            return false;
        }
        // Sin "//", ni ":" ni "\" (variantes de open redirect) ni saltos.
        if (str_starts_with($destino, '//')
            || str_contains($destino, ':')
            || str_contains($destino, '\\')
            || str_contains($destino, '..')) {
            return false;
        }

        $ruta = explode('?', $destino, 2)[0];
        foreach (self::RUTAS_PERMITIDAS as $permitida) {
            if ($ruta === $permitida || str_starts_with($ruta, $permitida . '/')) {
                return true;
            }
        }
        return false;
    }

    /** Dirección del cliente, considerando un proxy de confianza. */
    private function ipCliente(): string
    {
        $ip = $_SERVER['REMOTE_ADDR'] ?? '0.0.0.0';
        return is_string($ip) ? $ip : '0.0.0.0';
    }
}
