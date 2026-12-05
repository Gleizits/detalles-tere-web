<?php

namespace Controlador;

use Dao\InventarioDAO;
use InvalidArgumentException;
use Modelo\Categoria;
use Modelo\InventarioItem;
use Paginacion;
use Throwable;

/**
 * Inventario: alta, edición, baja lógica y ajuste manual de stock.
 *
 * Reglas trasladadas de InventarioServlet:
 *  - Empleado y admin dan de alta artículos; el costo solo lo captura el admin.
 *  - La clase del artículo nunca cambia después del alta.
 *  - La baja es lógica (ESTADO), jamás se borra el artículo.
 *  - El delta del ajuste se calcula en el servidor (funciona sin JavaScript).
 *  - Al empleado nunca se le entrega el precio de compra.
 *
 */
final class InventarioControlador extends ControladorBase
{
    private const CLASES = ['PRODUCTO', 'MATERIAL', 'ARREGLO'];
    private const MAX_PRECIO = 1000000.0;

    /** GET /inventario: lista, formulario nuevo o formulario de edición. */
    public function index(): never
    {
        if (isset($_GET['nuevo'])) {
            $this->mostrarFormulario(null, 'Nuevo artículo');
        }

        if (isset($_GET['editar'])) {
            $item = $this->buscarSeguro(valorParam('editar'));
            if ($item === null) {
                $this->fallar('No encontramos ese artículo.');
            }
            $extras = $this->extras($item);
            $this->mostrarFormulario($item, 'Editar artículo', null, $extras);
        }

        $q = valorParam('q');
        $lista = $this->cargarLista($q, Paginacion::parsearPagina(valorParam(Paginacion::PARAMETRO)));
        $pagina = $lista['pagina'];
        $items = $pagina->items();
        $esAdmin = $this->esAdmin();

        // Defensa en profundidad: el empleado no recibe el precio de costo.
        if (!$esAdmin) {
            foreach ($items as $item) {
                $item->precioCompra = null;
            }
        }

        $this->ver('inventario', 'Inventario', '/inventario', [
            'items'   => $items,
            'estados' => $lista['estados'],
            'q'       => $q,
            'pagina'  => $pagina,
            'total'   => $pagina->total(),
            'esAdmin' => $esAdmin,
        ]);
    }

    /** POST /inventario: crear | editar | ajustar. */
    public function procesar(): never
    {
        switch (valorParam('accion')) {
            case 'crear':
                $this->crear();
                break;
            case 'editar':
                $this->editar();
                break;
            case 'ajustar':
                $this->ajustar();
                break;
            default:
                $this->ir('/inventario');
        }
    }

    private function crear(): never
    {
        $clase = valorParam('clase');
        if (!in_array($clase, self::CLASES, true)) {
            $this->mostrarFormulario(
                null,
                'Nuevo artículo',
                'Elige qué tipo de artículo es: producto, material o arreglo.'
            );
        }

        $item = new InventarioItem();
        $item->clase = $clase;
        $extras = $this->extrasPorFormulario(false);
        try {
            $this->leerCampos($item, $extras, true);
            $this->guardarCrear($item);
        } catch (InvalidArgumentException $e) {
            // Volvemos al formulario con lo capturado para no perderlo.
            $this->mostrarFormulario($item, 'Nuevo artículo', $e->getMessage(), $extras);
        } catch (Throwable $e) {
            error_log('Error al crear artículo: ' . $e->getMessage());
            $this->mostrarFormulario($item, 'Nuevo artículo',
                'No pudimos guardar el artículo. Intenta de nuevo.', $extras);
        }

        flash('aviso', 'Artículo "' . $item->nombre . '" guardado en el inventario.');
        $this->ir('/inventario');
    }

    private function editar(): never
    {
        $item = $this->buscarSeguro(valorParam('idInventario'));
        if ($item === null) {
            $this->fallar('No encontramos ese artículo.');
        }

        $extras = $this->extras($item);

        try {
            // La clase no cambia jamás: se toma de la BD, no del formulario.
            $this->leerCampos($item, $extras, false);
            $this->guardarActualizar($item, $this->esAdmin());
        } catch (InvalidArgumentException $e) {
            $this->mostrarFormulario($item, 'Editar artículo', $e->getMessage(), $extras);
        } catch (Throwable $e) {
            error_log('Error al editar artículo: ' . $e->getMessage());
            $this->mostrarFormulario($item, 'Editar artículo',
                'No pudimos guardar los cambios. Intenta de nuevo.', $extras);
        }

        flash('aviso', 'Cambios guardados en "' . $item->nombre . '".');
        $this->ir('/inventario');
    }

    private function ajustar(): never
    {
        $id = enteroParam('idInventario');
        if ($id <= 0) {
            $this->fallar('No pudimos identificar el artículo.');
        }

        // Si llegan signo + cantidad, el delta se calcula aquí (sin depender del JS).
        if (isset($_POST['signo'], $_POST['cantidad'])) {
            $signo = valorParam('signo') === '-1' ? -1 : 1;
            $cantidad = enteroParam('cantidad');
            if ($cantidad <= 0) {
                $this->fallar('Indica la cantidad a sumar o restar.');
            }
            $delta = $signo * $cantidad;
        } else {
            $delta = enteroParam('delta');
        }

        if ($delta === 0) {
            $this->fallar('La cantidad no puede ser 0.');
        }

        $motivo = mb_substr(valorParam('motivo'), 0, 100);

        try {
            $this->guardarAjuste($id, $delta, $motivo, $this->usuario()->id);
        } catch (Throwable $e) {
            $mensaje = stripos($e->getMessage(), 'stock') !== false
                ? $e->getMessage()
                : 'No pudimos actualizar el stock. Intenta de nuevo.';
            $this->fallar($mensaje);
        }

        $que = $delta > 0 ? 'sumaron' : 'restaron';
        flash('aviso', 'Stock actualizado: se ' . $que . ' ' . abs($delta) . ' unidad(es).');
        $this->ir('/inventario');
    }

    /**
     * Lee y valida todo el formulario. Se asigna cada campo antes de validar
     * para que, si hay error, el formulario conserve lo que se capturó.
     */
    private function leerCampos(InventarioItem $item, array &$extras, bool $alta): void
    {
        $error = null;

        // Nombre
        $nombre = valorParam('nombre');
        $tope = $item->clase === 'ARREGLO' ? 100 : 50;
        if ($nombre === '') {
            $error = 'El nombre del artículo es obligatorio.';
        } elseif (mb_strlen($nombre) > $tope) {
            $error = 'El nombre puede tener máximo ' . $tope . ' caracteres.';
        }
        $item->nombre = $nombre;

        // Tipo (los arreglos no lo llevan)
        if ($item->clase !== 'ARREGLO') {
            $tipo = mb_substr(valorParam('tipo'), 0, 50);
            $item->tipo = $tipo;
        }

        // Categoría: selector o nombre nuevo
        $categoriaNueva = mb_substr(valorParam('categoriaNueva'), 0, 100);
        if ($categoriaNueva !== '') {
            try {
                $extras['idCategoria'] = $this->obOCrearCategoria($categoriaNueva);
            } catch (Throwable $e) {
                $error ??= 'No pudimos guardar la categoría nueva. Intenta de nuevo.';
            }
        } else {
            $idCategoria = $this->enteroOpcional(valorParam('idCategoria'));
            if ($idCategoria === null) {
                $error ??= 'Elige una categoría o escribe una nueva.';
            }
            $extras['idCategoria'] = $idCategoria ?? 0;
        }
        if ($extras['idCategoria'] > 0) {
            $item->idCategoria = $extras['idCategoria'];
        }

        // Unidad de medida
        $unidad = valorParam('unidadMedida');
        if ($unidad === '') {
            $error ??= 'Indica la unidad de medida o empaque (ej.: paquete de 12).';
        } elseif (mb_strlen($unidad) > 50) {
            $error ??= 'La unidad de medida puede tener máximo 50 caracteres.';
        }
        $item->unidadMedida = $unidad;

        // Tipo de almacén
        $almacen = valorParam('tipoAlmacen');
        if ($almacen === '') {
            $error ??= 'Indica cómo se guarda (ej.: paquete, unidad, costal).';
        } elseif (mb_strlen($almacen) > 35) {
            $error ??= 'El tipo de almacén puede tener máximo 35 caracteres.';
        }
        $item->tipoAlmacen = $almacen;

        // Stock mínimo
        $stockMin = $this->enteroOpcional(valorParam('stockMin'));
        if ($stockMin === null) {
            $error ??= 'El stock mínimo debe ser un número entero.';
        } elseif ($stockMin < 0) {
            $error ??= 'El stock mínimo no puede ser negativo.';
        } else {
            $item->stockMin = $stockMin;
        }

        // Stock inicial (solo alta) y estado
        if ($alta) {
            $stock = $this->enteroOpcional(valorParam('stockAct'));
            if ($stock === null) {
                $error ??= 'El stock inicial debe ser un número entero.';
            } elseif ($stock < 0) {
                $error ??= 'El stock inicial no puede ser negativo.';
            } else {
                $item->stockAct = $stock;
            }
            $extras['estado'] = true;
        } elseif ($this->esAdmin()) {
            $extras['estado'] = valorParam('estado') === 'on';
        }
        $item->estado = $extras['estado'];

        // Precio de venta: obligatorio al crear; vacío en edición = conservar.
        $pvTxt = valorParam('precioVenta');
        if ($pvTxt !== '') {
            $precioVenta = $this->decimalOpcional($pvTxt);
            if ($precioVenta === null) {
                $error ??= 'Captura un precio de venta válido (ej.: 12.50).';
            } else {
                $item->precioVenta = $precioVenta;
            }
        } elseif ($alta) {
            $error ??= 'Captura un precio de venta válido (ej.: 12.50).';
        }

        // Precio de compra: solo admin; al empleado se le ignora.
        if ($this->esAdmin()) {
            $pcTxt = valorParam('precioCompra');
            if ($pcTxt !== '') {
                $precioCompra = $this->decimalOpcional($pcTxt);
                if ($precioCompra === null) {
                    $error ??= 'Captura un precio de compra válido.';
                } else {
                    $item->precioCompra = $precioCompra;
                }
            } else {
                $item->precioCompra = null;
            }
        } else {
            $item->precioCompra = null;
        }

        // Material enlazado (solo productos)
        if ($item->clase === 'PRODUCTO') {
            $extras['idMaterialVinc'] = $this->enteroOpcional(valorParam('idMaterialVinc')) ?? 0;
            $item->idMaterialVinc = $extras['idMaterialVinc'];
        }

        if ($error !== null) {
            throw new InvalidArgumentException($error);
        }
    }

    private function mostrarFormulario(
        ?InventarioItem $item,
        string $titulo,
        ?string $error = null,
        ?array $extras = null
    ): never {
        if ($extras === null) {
            $extras = $item !== null
                ? $this->extras($item)
                : $this->extrasPorFormulario(false);
        }

        if ($item !== null && !$this->esAdmin()) {
            $item->precioCompra = null;
        }

        $this->ver('inventario_form', $titulo, '/inventario', [
            'item'       => $item,
            'extras'     => $extras,
            'categorias' => $this->listarCategorias(),
            'materiales' => $this->listarMaterialesActivos(),
            'esAdmin'    => $this->esAdmin(),
            'error'      => $error,
        ]);
    }

    /** @return array{pagina: \Modelo\Pagina, estados: array<int,bool>} */
    private function cargarLista(string $q, int $numPagina): array
    {
        $pagina = (new InventarioDAO())->listarPaginado($q, $numPagina, Paginacion::TAMANO_LISTA);
        $estados = [];
        foreach ($pagina->items() as $item) {
            $estados[$item->idInventario] = $item->estado;
        }
        return ['pagina' => $pagina, 'estados' => $estados];
    }

    /** @return InventarioItem[] */
    private function listarActivos(): array
    {
        return (new InventarioDAO())->listarActivos();
    }

    private function buscarSeguro(string $txt): ?InventarioItem
    {
        $id = $this->enteroOpcional($txt);
        return $id !== null && $id > 0 ? (new InventarioDAO())->buscarPorId($id) : null;
    }

    /** Valores de formulario adicionales a los campos editables. */
    private function extras(InventarioItem $item): array
    {
        return [
            'idProducto'     => $item->idProducto,
            'idMaterial'     => $item->idMaterial,
            'idArreglo'      => $item->idArreglo,
            'idCategoria'    => $item->idCategoria,
            'estado'         => $item->estado,
            'idMaterialVinc' => $item->idMaterialVinc,
        ];
    }

    /** Valores por defecto / recuperados del POST para el formulario. */
    private function extrasPorFormulario(bool $edicion): array
    {
        return [
            'idProducto'     => $edicion ? enteroParam('idProducto') : 0,
            'idMaterial'     => $edicion ? enteroParam('idMaterial') : 0,
            'idArreglo'      => $edicion ? enteroParam('idArreglo') : 0,
            'idCategoria'    => enteroParam('idCategoria'),
            'estado'         => !$edicion || valorParam('estado') === 'on',
            'idMaterialVinc' => enteroParam('idMaterialVinc'),
        ];
    }

    /** @return Categoria[] */
    private function listarCategorias(): array
    {
        return (new InventarioDAO())->listarCategorias();
    }

    /**
     * El JSP esperaba Categoria(id, nombre) con el ID del MATERIAL.
     * Se mantiene ese contrato aunque el DAO todavía no tenga el método.
     *
     * @return Categoria[]
     */
    private function listarMaterialesActivos(): array
    {
        return (new InventarioDAO())->listarMaterialesActivos();
    }

    private function obOCrearCategoria(string $nombre): int
    {
        return (new InventarioDAO())->obOCrearCategoria($nombre);
    }

    private function guardarCrear(InventarioItem $item): void
    {
        (new InventarioDAO())->crear($item);
    }

    private function guardarActualizar(InventarioItem $item, bool $admin): void
    {
        (new InventarioDAO())->actualizar($item, $admin);
    }

    private function guardarAjuste(int $id, int $delta, string $motivo, int $idUsuario): void
    {
        (new InventarioDAO())->ajustarStock($id, $delta, $motivo, $idUsuario);
    }

    private function fallar(string $mensaje): never
    {
        flash('error', $mensaje, true);
        $this->ir('/inventario');
    }

    private function enteroOpcional(string $txt): ?int
    {
        $v = trim($txt);
        return preg_match('/^-?\d+$/', $v) === 1 ? (int) $v : null;
    }

    private function decimalOpcional(string $txt): ?float
    {
        $v = str_replace(',', '.', trim($txt));
        if ($v === '' || preg_match('/^\d+(?:\.\d+)?$/', $v) !== 1) {
            return null;
        }
        $numero = (float) $v;
        return $numero <= self::MAX_PRECIO ? $numero : null;
    }

}
