import { chromium } from '@playwright/test';
import fs from 'fs';
import path from 'path';

const base = 'D:\\Users\\geiss\\Documentos\\NetBeansProjects\\detalles-tere-web\\Requerimientos\\render';
const outDir = 'D:\\Users\\geiss\\Documentos\\NetBeansProjects\\detalles-tere-web\\Requerimientos\\render';

const files = [
  'DetallesTere_Secuencia_Venta.svg',
  'DetallesTere_Secuencia_IngresoMercaderia.svg',
  'DetallesTere_Secuencia_Caja.svg',
  'DetallesTere_Secuencia_Pedidos.svg',
  'DetallesTere_Secuencia_Inventario.svg',
];

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();

  for (const file of files) {
    const svgPath = path.join(base, file);
    const pngPath = path.join(outDir, file.replace('.svg', '.png'));
    const svgContent = fs.readFileSync(svgPath, 'utf8');

    // Extraer dimensiones del SVG
    const widthMatch = svgContent.match(/width="(\d+)"/);
    const heightMatch = svgContent.match(/height="(\d+)"/);
    const width = widthMatch ? parseInt(widthMatch[1]) : 1640;
    const height = heightMatch ? parseInt(heightMatch[1]) : 900;

    await page.setViewportSize({ width, height });
    await page.setContent(svgContent);
    await page.screenshot({ path: pngPath, fullPage: true });
    console.log(`Generado: ${pngPath} (${width}x${height})`);
  }

  await browser.close();
  console.log('Todos los PNG generados exitosamente.');
})();
