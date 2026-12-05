<?php

namespace Controlador;

use Dao\UsuarioDAO;
use InvalidArgumentException;
use Modelo\Pagina;
use Modelo\Usuario;
use Paginacion;
use Throwable;

/**
 * Alta, edición y baja lógica de usuarios (solo admin).
 * Acciones: crear y editar. Al editar al propio usuario se impide la baja.
 *
 */
final class UsuarioControlador extends ControladorBase
{
    /** GET /usuarios (?nuevo=1 | ?editar=id) */
    public function index(): never
    {
        $numPagina = Paginacion::parsearPagina(valorParam(Paginacion::PARAMETRO));
        $datos = $this->listarUsuarios($numPagina);
        $usuarios = $datos['usuarios'];
        $campos = $datos['campos'];

        $editar = null;
        $camposEditar = $this->camposPorFormulario(false);
        $error = null;

        if (isset($_GET['editar'])) {
            $id = $this->enteroOpcional(valorParam('editar'));
            if ($id === null || $id <= 0) {
                $error = 'El usuario solicitado no es válido.';
            } else {
                // Se busca por ID: el usuario puede estar en otra página.
                $editar = (new UsuarioDAO())->buscarPorId($id);
                if ($editar !== null) {
                    $camposEditar = [
                        'correo' => $editar->correo,
                        'estado' => $editar->estado,
                    ];
                }
            }
        }

        $this->ver('usuarios', 'Usuarios', '/usuarios', [
            'usuarios'      => $usuarios,
            'campos'        => $campos,
            'usuarioEditar' => $editar,
            'camposEditar'  => $camposEditar,
            'pagina'        => $datos['pagina'],
            'nuevo'         => isset($_GET['nuevo']),
            'error'         => $error,
        ]);
    }

    /** POST /usuarios */
    public function procesar(): never
    {
        $accion = valorParam('accion');

        try {
            if ($accion === 'crear') {
                $campos = $this->camposPorFormulario(false);
                $usuario = $this->leerUsuario(false, $campos);
                $this->crearUsuario($usuario, $this->password(true));
            } elseif ($accion === 'editar') {
                $campos = $this->camposPorFormulario(true);
                $usuario = $this->leerUsuario(true, $campos);
                $this->protegerSesionPropia($usuario, $campos);
                $this->actualizarUsuario($usuario, $this->password(false));
                $this->actualizarSesionSiCorresponde($usuario);
            } else {
                throw new InvalidArgumentException('Acción no válida.');
            }
        } catch (InvalidArgumentException $e) {
            $this->mostrarConError($e->getMessage());
        } catch (Throwable $e) {
            error_log('Error en el módulo de usuarios: ' . $e->getMessage());
            $this->mostrarConError('No pudimos guardar el usuario. Intenta de nuevo.');
        }

        flash('aviso', 'Usuario guardado.');
        $pagina = Paginacion::parsearPagina(valorParam(Paginacion::PARAMETRO));
        $this->ir('/usuarios?' . Paginacion::PARAMETRO . '=' . $pagina);
    }

    private function leerUsuario(bool $edicion, array &$campos): Usuario
    {
        $id = $edicion ? $this->positivo(valorParam('id'), 'Selecciona un usuario válido.') : 0;
        $username = $this->obligatorio(valorParam('username'), 50, 'Indica el usuario.');
        $nombre = $this->obligatorio(valorParam('nombre'), 50, 'Indica el nombre.');
        $apellido = $this->obligatorio(valorParam('apellido'), 50, 'Indica el apellido.');
        $correo = mb_substr(valorParam('correo'), 0, 75);
        $rol = $this->obligatorio(valorParam('rol'), 12, 'Selecciona un rol.');
        if (!in_array($rol, ['admin', 'empleado'], true)) {
            throw new InvalidArgumentException('El rol seleccionado no es válido.');
        }

        $campos['correo'] = $correo === '' ? null : $correo;
        $campos['estado'] = !$edicion || valorParam('estado') === 'on';

        $usuario = new Usuario($id, $username, $nombre, $apellido, $rol);
        $usuario->correo = $campos['correo'];
        $usuario->estado = $campos['estado'];
        return $usuario;
    }

    private function camposPorFormulario(bool $edicion): array
    {
        $correo = trim(valorParam('correo'));
        return [
            'correo' => $correo === '' ? null : mb_substr($correo, 0, 75),
            'estado' => !$edicion || valorParam('estado') === 'on',
        ];
    }

    private function password(bool $obligatorio): ?string
    {
        $password = $_POST['password'] ?? '';
        $password = is_string($password) ? $password : '';

        if ($password === '') {
            if ($obligatorio) {
                throw new InvalidArgumentException('Indica una contraseña.');
            }
            return null;
        }

        $longitud = mb_strlen($password);
        if ($longitud < 6 || $longitud > 100) {
            throw new InvalidArgumentException(
                'La contraseña debe tener entre 6 y 100 caracteres.'
            );
        }
        return $password;
    }

    private function protegerSesionPropia(Usuario $usuario, array $campos): void
    {
        $actual = $this->usuario();
        if ($actual->id === $usuario->id && !($campos['estado'] ?? true)) {
            throw new InvalidArgumentException('No puedes desactivar tu propio usuario.');
        }
    }

    private function actualizarSesionSiCorresponde(Usuario $actualizado): void
    {
        $actual = $this->usuario();
        if ($actual->id === $actualizado->id) {
            $_SESSION['usuario'] = $actualizado;
        }
    }

    /** Repinta la vista con los datos capturados cuando hay error. */
    private function mostrarConError(string $error): never
    {
        $id = enteroParam('id');
        $editando = $id > 0 || valorParam('accion') === 'editar';
        $capturado = new Usuario(
            $id,
            valorParam('username'),
            valorParam('nombre'),
            valorParam('apellido'),
            valorParam('rol')
        );
        $campos = $this->camposPorFormulario($editando);
        $capturado->correo = $campos['correo'];
        $capturado->estado = $campos['estado'];

        $lista = $this->listarUsuarios(Paginacion::parsearPagina(valorParam(Paginacion::PARAMETRO)));
        $this->ver('usuarios', 'Usuarios', '/usuarios', [
            'usuarios'      => $lista['usuarios'],
            'campos'        => $lista['campos'],
            'usuarioEditar' => $capturado,
            'camposEditar'  => $campos,
            'pagina'        => $lista['pagina'],
            'nuevo'         => !$editando,
            'error'         => $error,
        ]);
    }

    /**
     * @return array{usuarios:Usuario[], campos:array<int,array{correo:?string,estado:bool}>, pagina:Pagina}
     */
    private function listarUsuarios(int $numPagina): array
    {
        $pagina = (new UsuarioDAO())->listarPaginado($numPagina, Paginacion::TAMANO_LISTA);

        $usuarios = $pagina->items();
        $campos = [];
        foreach ($usuarios as $usuario) {
            $campos[$usuario->id] = [
                'correo' => $usuario->correo ?? null,
                'estado' => (bool) $usuario->estado,
            ];
        }
        return ['usuarios' => $usuarios, 'campos' => $campos, 'pagina' => $pagina];
    }

    private function crearUsuario(Usuario $usuario, string $password): void
    {
        (new UsuarioDAO())->crear($usuario, $password);
    }

    private function actualizarUsuario(
        Usuario $usuario,
        ?string $password
    ): void {
        (new UsuarioDAO())->actualizar($usuario, $password);
    }

    private function obligatorio(string $valor, int $maximo, string $mensaje): string
    {
        $resultado = mb_substr(trim($valor), 0, $maximo);
        if ($resultado === '') {
            throw new InvalidArgumentException($mensaje);
        }
        return $resultado;
    }

    private function positivo(string $valor, string $mensaje): int
    {
        if (preg_match('/^\d+$/', $valor) !== 1 || (int) $valor <= 0) {
            throw new InvalidArgumentException($mensaje);
        }
        return (int) $valor;
    }

    private function enteroOpcional(string $valor): ?int
    {
        return preg_match('/^-?\d+$/', trim($valor)) === 1 ? (int) $valor : null;
    }

}
