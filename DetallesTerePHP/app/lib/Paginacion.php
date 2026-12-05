<?php

use Modelo\Pagina;

/**
 * Utilidades de paginación: lectura del parámetro de página, cálculo del
 * desplazamiento SQL y preparación de las variables que consume
 * app/vista/comunes/paginacion.php.
 *
 * Equivale a util.Paginacion de la versión Java.
 */
final class Paginacion
{
    /** Filas por página en listados normales. */
    public const TAMANO_LISTA = 20;

    /** Filas por página en catálogos de venta/reserva (más angostos). */
    public const TAMANO_CATALOGO = 10;

    /** Nombre del parámetro de página en la URL (?page=2). */
    public const PARAMETRO = 'page';

    private function __construct()
    {
    }

    /**
     * Lee el parámetro de página (mínimo 1 si falta o no es un número).
     * Un valor no numérico no debe romper el listado: se asume página 1.
     */
    public static function parsearPagina(?string $valor): int
    {
        if ($valor === null || trim($valor) === '') {
            return 1;
        }
        $valor = trim($valor);
        return ctype_digit($valor) ? max(1, (int) $valor) : 1;
    }

    /** Desplazamiento SQL (0-based) para LIMIT/OFFSET. */
    public static function offset(int $pagina, int $tamano): int
    {
        return (max(1, $pagina) - 1) * max(1, $tamano);
    }

    /**
     * Variables de vista para pintar la barra de paginación.
     *
     * @param array<string, string> $params Parámetros a conservar en los
     *                                       enlaces (p. ej. ['q' => $q]).
     * @return array{pagina: Pagina, pagRuta: string, pagParams: array<string,string>}
     */
    public static function preparar(Pagina $pagina, string $ruta, array $params = []): array
    {
        $limpios = [];
        foreach ($params as $clave => $valor) {
            if (is_string($clave) && $clave !== '' && is_string($valor) && $valor !== '') {
                $limpios[$clave] = $valor;
            }
        }

        return [
            'pagina'   => $pagina,
            'pagRuta'  => $ruta,
            'pagParams' => $limpios,
        ];
    }
}
