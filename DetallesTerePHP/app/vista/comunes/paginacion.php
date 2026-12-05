<?php
/**
 * Barra de paginación reutilizable.
 *
 * Uso desde una vista:
 *   $pagina    = ...; // Pagina devuelta por el DAO
 *   $pagRuta   = '/inventario';
 *   $pagParams = ['q' => $q];          // parámetros a conservar
 *   require APP_RUTA . '/app/vista/comunes/paginacion.php';
 *
 * Los enlaces conservan los parámetros dados y añaden ?page=N.
 * Todo valor de URL se escapa con urlencode().
 *
 * Variables esperadas: $pagina (Pagina), $pagRuta (string),
 *                      $pagParams (array<string,string>, opcional).
 */
$paginaBarra = $pagina ?? null;
$rutaBarra = $pagRuta ?? '';
$paramsBarra = $pagParams ?? [];

if (!$paginaBarra instanceof \Modelo\Pagina || $paginaBarra->total() <= 0) {
    return;
}

/** Enlace a la página dada conservando los parámetros actuales. */
$enlacePagina = static function (int $num) use ($rutaBarra, $paramsBarra): string {
    $consulta = $paramsBarra;
    $consulta[Paginacion::PARAMETRO] = $num;
    return url($rutaBarra . '?' . http_build_query($consulta, '', '&', PHP_QUERY_RFC3986));
};
?>
<div class="paginacion-barra">
    <span class="paginacion-resumen">
        Mostrando <strong><?= (int) $paginaBarra->inicio() ?></strong>–<strong><?= (int) $paginaBarra->fin() ?></strong>
        de <strong><?= (int) $paginaBarra->total() ?></strong>
    </span>

    <?php if ($paginaBarra->totalPaginas() > 1): ?>
        <nav aria-label="Paginación">
            <ul class="pagination pagination-sm mb-0 paginacion-lista">
                <?php if ($paginaBarra->hayAnterior()): ?>
                    <li class="page-item">
                        <a class="page-link" href="<?= e($enlacePagina($paginaBarra->anterior())) ?>"
                           aria-label="Página anterior">
                            <i class="bi bi-chevron-left" aria-hidden="true"></i>
                        </a>
                    </li>
                <?php else: ?>
                    <li class="page-item disabled">
                        <span class="page-link" aria-hidden="true">
                            <i class="bi bi-chevron-left"></i>
                        </span>
                    </li>
                <?php endif; ?>

                <?php foreach ($paginaBarra->paginas() as $num): ?>
                    <?php if ($num === -1): ?>
                        <li class="page-item disabled"><span class="page-link">…</span></li>
                    <?php elseif ($num === $paginaBarra->pagina()): ?>
                        <li class="page-item active" aria-current="page">
                            <span class="page-link"><?= (int) $num ?></span>
                        </li>
                    <?php else: ?>
                        <li class="page-item">
                            <a class="page-link" href="<?= e($enlacePagina($num)) ?>"><?= (int) $num ?></a>
                        </li>
                    <?php endif; ?>
                <?php endforeach; ?>

                <?php if ($paginaBarra->haySiguiente()): ?>
                    <li class="page-item">
                        <a class="page-link" href="<?= e($enlacePagina($paginaBarra->siguiente())) ?>"
                           aria-label="Página siguiente">
                            <i class="bi bi-chevron-right" aria-hidden="true"></i>
                        </a>
                    </li>
                <?php else: ?>
                    <li class="page-item disabled">
                        <span class="page-link" aria-hidden="true">
                            <i class="bi bi-chevron-right"></i>
                        </span>
                    </li>
                <?php endif; ?>
            </ul>
        </nav>
    <?php endif; ?>
</div>
