<?php

namespace Modelo;

/**
 * Resultado paginado genérico para listados con consulta en servidor.
 *
 * Equivale a modelo.Pagina<T> de la versión Java. Se devuelve desde los
 * DAO que implementan listado paginado (LIMIT/OFFSET en MySQL) y lo
 * consumen los controladores y app/vista/comunes/paginacion.php.
 *
 * @phpstan-type T mixed
 */
final class Pagina
{
    /**
     * @param array<int, mixed> $items Elementos de la página actual.
     */
    public function __construct(
        private array $items,
        private int $pagina,
        private int $tamano,
        private int $total
    ) {
        $this->tamano = max(1, $tamano);
        $this->total = max(0, $total);
        $this->pagina = max(1, min($pagina, $this->totalPaginas()));
    }

    /** @return array<int, mixed> */
    public function items(): array
    {
        return $this->items;
    }

    /** Página actual, ya ajustada al rango válido. */
    public function pagina(): int
    {
        return $this->pagina;
    }

    /** Tamaño de página (mínimo 1). */
    public function tamano(): int
    {
        return $this->tamano;
    }

    /** Total de registros que cumplen el filtro. */
    public function total(): int
    {
        return $this->total;
    }

    /** Total de páginas (siempre >= 1). */
    public function totalPaginas(): int
    {
        return max(1, (int) ceil($this->total / $this->tamano));
    }

    /** Índice 1-based del primer registro mostrado, o 0 si no hay resultados. */
    public function inicio(): int
    {
        if ($this->total === 0 || $this->items === []) {
            return 0;
        }
        return ($this->pagina - 1) * $this->tamano + 1;
    }

    /** Índice 1-based del último registro mostrado, o 0 si no hay resultados. */
    public function fin(): int
    {
        if ($this->total === 0 || $this->items === []) {
            return 0;
        }
        return $this->inicio() + count($this->items) - 1;
    }

    public function hayAnterior(): bool
    {
        return $this->pagina > 1;
    }

    public function haySiguiente(): bool
    {
        return $this->pagina < $this->totalPaginas();
    }

    public function anterior(): int
    {
        return max(1, $this->pagina - 1);
    }

    public function siguiente(): int
    {
        return min($this->totalPaginas(), $this->pagina + 1);
    }

    /**
     * Lista compacta de números de página alrededor de la actual.
     *
     * El valor -1 representa puntos suspensivos ("…"), igual que en Java.
     *
     * @return array<int, int>
     */
    public function paginas(): array
    {
        $totalPaginas = $this->totalPaginas();
        if ($totalPaginas <= 7) {
            return range(1, $totalPaginas);
        }

        $lista = [1];
        $desde = max(2, $this->pagina - 1);
        $hasta = min($totalPaginas - 1, $this->pagina + 1);

        if ($this->pagina <= 3) {
            $desde = 2;
            $hasta = 4;
        } elseif ($this->pagina >= $totalPaginas - 2) {
            $desde = $totalPaginas - 3;
            $hasta = $totalPaginas - 1;
        }

        if ($desde > 2) {
            $lista[] = -1;
        }
        for ($i = $desde; $i <= $hasta; $i++) {
            $lista[] = $i;
        }
        if ($hasta < $totalPaginas - 1) {
            $lista[] = -1;
        }
        $lista[] = $totalPaginas;

        return $lista;
    }
}
