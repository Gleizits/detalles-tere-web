<?php

namespace Dao;

use Modelo\InventarioItem;
use Modelo\Pagina;
use Modelo\Termino;
use ConexionDB;
use Paginacion;

/** Acceso a términos de búsqueda y sus asociaciones con inventario. */
class TerminoDAO
{
    private const SQL_LISTAR =
        "SELECT t.ID_TERMINO, t.PALABRA, "
        . "COALESCE(GROUP_CONCAT(CAST(COALESCE(pr.NOMBRE, m.NOMBRE, a.NOMBRE) AS CHAR) "
        . "SEPARATOR ', '), 'Sin artículos') AS ASOCIACIONES, "
        . "COUNT(dt.ID_INVENTARIO) AS NUM_PRODUCTOS "
        . "FROM TERMINOS t "
        . "LEFT JOIN DETALLE_TERMINO dt ON dt.ID_TERMINO = t.ID_TERMINO "
        . "LEFT JOIN INVENTARIO inv ON inv.ID_INVENTARIO = dt.ID_INVENTARIO "
        . "LEFT JOIN PRODUCTO pr ON pr.ID_PRODUCTO = inv.ID_PRODUCTO "
        . "LEFT JOIN MATERIAL m ON m.ID_MATERIAL = inv.ID_MATERIAL "
        . "LEFT JOIN ARREGLO a ON a.ID_DETALLE = inv.ID_DETALLE "
        . "GROUP BY t.ID_TERMINO, t.PALABRA ORDER BY t.PALABRA";

    /** @return Termino[] */
    public function listar(): array
    {
        $cn = ConexionDB::obtener();
        $ps = $cn->prepare(self::SQL_LISTAR);
        $ps->execute();

        $lista = [];
        while ($fila = $ps->fetch()) {
            $lista[] = $this->mapear($fila);
        }
        return $lista;
    }

    /** Total de términos registrados (una fila por término tras el GROUP BY). */
    public function contar(): int
    {
        $cn = ConexionDB::obtener();
        $ps = $cn->prepare("SELECT COUNT(*) FROM TERMINOS");
        $ps->execute();
        return (int) $ps->fetchColumn();
    }

    /**
     * Una página de términos (LIMIT/OFFSET) con el total sin paginar.
     * El LIMIT va después del GROUP BY ... ORDER BY de la consulta base.
     */
    public function listarPaginado(int $pagina, int $tamano): Pagina
    {
        $total = $this->contar();
        $tamano = max(1, $tamano);
        $pagActual = min(max(1, $pagina), max(1, (int) ceil($total / $tamano)));
        // $tamano y $offset son enteros calculados aquí: seguros para LIMIT.
        $offset = Paginacion::offset($pagActual, $tamano);

        $cn = ConexionDB::obtener();
        $ps = $cn->prepare(self::SQL_LISTAR . " LIMIT {$tamano} OFFSET {$offset}");
        $ps->execute();

        $lista = [];
        while ($fila = $ps->fetch()) {
            $lista[] = $this->mapear($fila);
        }
        return new Pagina($lista, $pagActual, $tamano, $total);
    }

    private function mapear(array $fila): Termino
    {
        $termino = new Termino();
        $termino->idTermino = (int) $fila['ID_TERMINO'];
        $termino->palabra = (string) $fila['PALABRA'];
        $termino->asociaciones = (string) ($fila['ASOCIACIONES'] ?? '');
        $termino->numProductos = (int) ($fila['NUM_PRODUCTOS'] ?? 0);
        return $termino;
    }

    /** Artículos activos disponibles para asociar. @return InventarioItem[] */
    public function listarInventarioActivo(): array
    {
        return (new InventarioDAO())->listarActivos();
    }

    public function crear(string $palabra, int $idUsuario): void
    {
        $cn = ConexionDB::obtener();
        try {
            $cn->prepare("INSERT INTO TERMINOS (ID_USUARIO, PALABRA) VALUES (?, ?)")
                ->execute([$idUsuario, $palabra]);
        } catch (\PDOException $e) {
            throw new \RuntimeException(
                'No se pudo crear el término. Puede que ya exista.',
                0,
                $e
            );
        }
    }

    public function asociar(int $idTermino, int $idInventario): void
    {
        $cn = ConexionDB::obtener();
        try {
            $cn->prepare(
                "INSERT INTO DETALLE_TERMINO (ID_TERMINO, ID_INVENTARIO) VALUES (?, ?)"
            )->execute([$idTermino, $idInventario]);
        } catch (\PDOException $e) {
            throw new \RuntimeException(
                'No se pudo asociar el término. Puede que la asociación ya exista.',
                0,
                $e
            );
        }
    }

    public function desasociar(int $idTermino, int $idInventario): void
    {
        $cn = ConexionDB::obtener();
        try {
            $cn->prepare(
                "DELETE FROM DETALLE_TERMINO WHERE ID_TERMINO = ? AND ID_INVENTARIO = ?"
            )->execute([$idTermino, $idInventario]);
        } catch (\PDOException $e) {
            throw new \RuntimeException('No se pudo quitar la asociación', 0, $e);
        }
    }
}
