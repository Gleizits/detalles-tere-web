import { readFileSync, writeFileSync, existsSync, mkdirSync } from 'fs';
import zlib from 'zlib';

const base = 'D:\\Users\\geiss\\Documentos\\NetBeansProjects\\detalles-tere-web\\Requerimientos';
const outDir = base + '\\render';
if (!existsSync(outDir)) mkdirSync(outDir, { recursive: true });

const files = [
  { src: 'DetallesTere_Secuencia_Venta.drawio', out: 'DetallesTere_Secuencia_Venta.svg', title: 'Diagrama de Secuencia — Venta' },
  { src: 'DetallesTere_Secuencia_IngresoMercaderia.drawio', out: 'DetallesTere_Secuencia_IngresoMercaderia.svg', title: 'Diagrama de Secuencia — Ingreso de Mercadería' },
  { src: 'DetallesTere_Secuencia_Caja.drawio', out: 'DetallesTere_Secuencia_Caja.svg', title: 'Diagrama de Secuencia — Caja (Apertura y Cierre)' },
  { src: 'DetallesTere_Secuencia_Pedidos.drawio', out: 'DetallesTere_Secuencia_Pedidos.svg', title: 'Diagrama de Secuencia — Pedidos' },
  { src: 'DetallesTere_Secuencia_Inventario.drawio', out: 'DetallesTere_Secuencia_Inventario.svg', title: 'Diagrama de Secuencia — Inventario' },
];

function esc(s) {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

function parseStyle(style = '') {
  const attrs = {};
  style.split(';').forEach(part => {
    const eq = part.indexOf('=');
    if (eq > 0) attrs[part.slice(0, eq)] = part.slice(eq + 1);
  });
  return attrs;
}

function getFill(style) {
  const a = parseStyle(style);
  const m = a.fillColor ? a.fillColor.match(/#?([0-9a-fA-F]{6})/) : null;
  return m ? m[1] : 'e3f2fd';
}
function getStroke(style) {
  const a = parseStyle(style);
  const m = a.strokeColor ? a.strokeColor.match(/#?([0-9a-fA-F]{6})/) : null;
  return m ? m[1] : '000000';
}

function escRegex(s) {
  return String(s).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

for (const { src, out, title } of files) {
  const xml = readFileSync(base + '\\' + src, 'utf8');
  const diagramMatch = xml.match(/<diagram[^>]*>([\s\S]*?)<\/diagram>/);
  if (!diagramMatch) {
    console.error(`No se encontró diagrama en ${src}`);
    continue;
  }
  const diagramContent = diagramMatch[1].trim();
  let xmlContent = '';
  if (diagramContent.startsWith('<mxGraphModel') || diagramContent.startsWith('<mxfile')) {
    xmlContent = diagramContent;
  } else {
    try {
      xmlContent = zlib.inflateSync(Buffer.from(diagramContent, 'base64')).toString('utf8');
    } catch (e) {
      console.error(`No se pudo descomprimir ${src}:`, e.message);
      continue;
    }
  }

  const vertices = [];
  const edges = [];
  const cellRegex = /<mxCell ([^>]*?)(\/)?>/g;
  let m;
  while ((m = cellRegex.exec(xmlContent))) {
    const attrsStr = m[1];
    const attrs = {};
    attrsStr.replace(/(\w+)="([^"]*)"/g, (_, k, v) => { attrs[k] = v; });
    if (attrs.vertex === '1') {
      vertices.push(attrs);
    } else if (attrs.edge === '1') {
      edges.push(attrs);
    }
  }

  // Calcular bounds
  let maxX = 0, maxY = 0;
  for (const c of vertices) {
    maxX = Math.max(maxX, (parseInt(c.x || 0) + parseInt(c.width || 140)));
    maxY = Math.max(maxY, (parseInt(c.y || 0) + parseInt(c.height || 50)));
  }
  // Considerar sourcePoint/targetPoint de las geometrías de edges
  for (const e of edges) {
    const geoMatch = xmlContent.match(new RegExp(`id="${escRegex(e.id)}"[\\s\\S]*?<mxGeometry[\\s\\S]*?>([\\s\\S]*?)<\\/mxGeometry>`, 'i'));
    if (geoMatch) {
      const geoInner = geoMatch[1];
      const pts = geoInner.match(/<mxPoint x="([\d.]+)" y="([\d.]+)"/g);
      if (pts) {
        for (const p of pts) {
          const mx = p.match(/x="([\d.]+)" y="([\d.]+)"/);
          maxX = Math.max(maxX, parseFloat(mx[1]));
          maxY = Math.max(maxY, parseFloat(mx[2]));
        }
      }
    }
  }

  const width = Math.max(1640, maxX + 100);
  const height = Math.max(805, maxY + 100);

  let svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" style="background:#ffffff; font-family:Segoe UI, sans-serif;">
    <rect width="100%" height="100%" fill="#ffffff"/>
    <text x="20" y="35" font-size="20" font-weight="bold" fill="#1a237e">${esc(title)}</text>
    <text x="20" y="60" font-size="12" fill="#666">Proyecto DetallesTereWeb · Diagrama de Secuencia UML</text>`;

  // Renderizar vertices
  for (const c of vertices) {
    const x = parseInt(c.x || 0);
    const yy = parseInt(c.y || 0);
    const w = Math.max(80, parseInt(c.width || 140));
    const h = Math.max(30, parseInt(c.height || 50));
    const label = esc(c.value || '');
    const style = c.style || '';
    const a = parseStyle(style);
    const isStart = style.includes('start');
    const isEnd = style.includes('end');
    const isActor = a.shape === 'actor';
    const isDiamond = style.includes('diamond') || a.shape === 'diamond';
    const isCylinder = style.includes('cylinder');
    const isCloud = style.includes('cloud');
    const fill = getFill(style);
    const stroke = getStroke(style);
    const strokeWidth = getStrokeWidth(style);
    const cx = x + w / 2;
    const cy = yy + h / 2;

    if (isStart) {
      svg += `<circle cx="${cx}" cy="${cy}" r="${h/2}" fill="#000" stroke="#000" stroke-width="2"/>
              <circle cx="${cx}" cy="${cy}" r="${h/2 - 6}" fill="#fff" stroke="#000" stroke-width="2"/>`;
    } else if (isEnd) {
      svg += `<circle cx="${cx}" cy="${cy}" r="${h/2}" fill="#000" stroke="#000" stroke-width="2"/>
              <circle cx="${cx}" cy="${cy}" r="${h/2 - 6}" fill="#fff" stroke="#000" stroke-width="2"/>
              <circle cx="${cx}" cy="${cy}" r="${h/2 - 12}" fill="#000"/>`;
    } else if (isActor) {
      svg += `<circle cx="${cx}" cy="${yy + h/3}" r="${h/6}" fill="#fff" stroke="#000" stroke-width="2"/>
              <line x1="${cx}" y1="${yy + h/3 + h/6}" x2="${cx}" y2="${yy + h - h/6}" stroke="#000" stroke-width="2"/>
              <line x1="${x + w/4}" y1="${cy}" x2="${x + 3*w/4}" y2="${cy}" stroke="#000" stroke-width="2"/>
              <line x1="${x + w/4}" y1="${yy + h - h/6}" x2="${x + w/4}" y2="${yy + h}" stroke="#000" stroke-width="2"/>
              <line x1="${x + 3*w/4}" y1="${yy + h - h/6}" x2="${x + 3*w/4}" y2="${yy + h}" stroke="#000" stroke-width="2"/>
              <text x="${cx}" y="${yy + h + 16}" font-size="11" fill="#222" text-anchor="middle">${label}</text>`;
    } else if (isDiamond) {
      svg += `<polygon points="${cx},${yy} ${x + w},${cy} ${cx},${yy + h} ${x},${cy}" fill="#${fill}" stroke="#${stroke}" stroke-width="${strokeWidth}"/>`;
      svg += `<text x="${cx}" y="${cy + 4}" font-size="10" fill="#222" text-anchor="middle" dominant-baseline="middle">${label}</text>`;
    } else if (isCylinder) {
      svg += `<ellipse cx="${cx}" cy="${yy + h/4}" rx="${w/2}" ry="${h/6}" fill="#${fill}" stroke="#${stroke}" stroke-width="${strokeWidth}"/>
              <path d="M ${x},${yy + h/4} Q ${cx},${yy} ${x + w},${yy + h/4} Q ${cx},${yy + h/2} ${x},${yy + h/4} Z" fill="none" stroke="#${stroke}" stroke-width="${strokeWidth}"/>
              <ellipse cx="${cx}" cy="${yy + 3*h/4}" rx="${w/2}" ry="${h/6}" fill="#${fill}" stroke="#${stroke}" stroke-width="${strokeWidth}"/>
              <line x1="${x}" y1="${yy + h/4}" x2="${x}" y2="${yy + 3*h/4}" stroke="#${stroke}" stroke-width="${strokeWidth}"/>
              <line x1="${x + w}" y1="${yy + h/4}" x2="${x + w}" y2="${yy + 3*h/4}" stroke="#${stroke}" stroke-width="${strokeWidth}"/>`;
      svg += `<text x="${cx}" y="${yy + h/2 + 4}" font-size="10" fill="#222" text-anchor="middle" dominant-baseline="middle">${label}</text>`;
    } else if (isCloud) {
      svg += `<path d="M ${x + w/4},${yy + h/2} Q ${x},${yy + h/2} ${x},${yy + 3*h/4} Q ${x},${yy + h} ${x + w/4},${yy + h} Q ${x + w/2},${yy + h} ${x + 3*w/4},${yy + 3*h/4} Q ${x + w},${yy + 3*h/4} ${x + w},${yy + h/2} Q ${x + w},${yy + h/4} ${x + 3*w/4},${yy + h/4} Q ${x + w/2},${yy + h/4} ${x + w/4},${yy + h/2} Z" fill="#${fill}" stroke="#${stroke}" stroke-width="${strokeWidth}"/>`;
      svg += `<text x="${cx}" y="${cy + 4}" font-size="10" fill="#222" text-anchor="middle" dominant-baseline="middle">${label}</text>`;
    } else {
      svg += `<rect x="${x}" y="${yy}" width="${w}" height="${h}" rx="8" ry="8" fill="#${fill}" stroke="#${stroke}" stroke-width="${strokeWidth}"/>`;
      const fontSize = a.fontSize ? parseInt(a.fontSize) : 12;
      svg += `<text x="${cx}" y="${cy + fontSize/3}" font-size="${fontSize}" fill="#222" text-anchor="middle" dominant-baseline="middle">${label}</text>`;
    }
  }

  // Renderizar edges (líneas con flechas)
  for (const e of edges) {
    const style = e.style || '';
    const stroke = getStroke(style);
    const strokeWidth = getStrokeWidth(style);
    const dashed = style.includes('dashed=1') ? '4,4' : 'none';
    const endArrow = style.includes('endArrow=classic');
    const endArrowOpen = style.includes('endArrow=open');
    const label = esc(e.value || '');

    const geoMatch = xmlContent.match(new RegExp(`id="${escRegex(e.id)}"[\\s\\S]*?<mxGeometry[\\s\\S]*?>([\\s\\S]*?)<\\/mxGeometry>`, 'i'));
    let sourcePoint = null, targetPoint = null;
    if (geoMatch) {
      const geoInner = geoMatch[1];
      const sp = geoInner.match(/<mxPoint x="([\d.]+)" y="([\d.]+)" as="sourcePoint"/);
      const tp = geoInner.match(/<mxPoint x="([\d.]+)" y="([\d.]+)" as="targetPoint"/);
      if (sp) sourcePoint = { x: parseFloat(sp[1]), y: parseFloat(sp[2]) };
      if (tp) targetPoint = { x: parseFloat(tp[1]), y: parseFloat(tp[2]) };
    }

    if (!sourcePoint || !targetPoint) continue;

    let pathD = `M ${sourcePoint.x},${sourcePoint.y}`;
    const pts = xmlContent.match(new RegExp(`id="${escRegex(e.id)}"[\\s\\S]*?<mxGeometry[\\s\\S]*?>([\\s\\S]*?)<\\/mxGeometry>`, 'i'));
    if (pts) {
      const geoInner = pts[1];
      const pointMatches = geoInner.match(/<mxPoint x="([\d.]+)" y="([\d.]+)"/g);
      if (pointMatches) {
        for (const p of pointMatches) {
          const mx = p.match(/x="([\d.]+)" y="([\d.]+)"/);
          // Saltar sourcePoint y targetPoint
          const isSP = geoInner.includes(`as="sourcePoint"`);
          const isTP = geoInner.includes(`as="targetPoint"`);
          // Solo agregar puntos intermedios (no los que tienen as=)
          if (!p.includes('as="')) {
            pathD += ` L ${parseFloat(mx[1])},${parseFloat(mx[2])}`;
          }
        }
      }
    }
    pathD += ` L ${targetPoint.x},${targetPoint.y}`;

    const markerId = `arrow-${e.id}`;
    svg += `<defs><marker id="${markerId}" markerWidth="10" markerHeight="10" refX="9" refY="5" orient="auto" markerUnits="strokeWidth">
      ${endArrowOpen ? `<polygon points="0,0 10,5 0,10" fill="none" stroke="#${stroke}" stroke-width="${strokeWidth}"/>` : `<polygon points="0,0 10,5 0,10" fill="#${stroke}"/>`}
    </marker></defs>`;

    svg += `<path d="${pathD}" fill="none" stroke="#${stroke}" stroke-width="${strokeWidth}" stroke-dasharray="${dashed}" marker-end="${endArrow ? `url(#${markerId})` : 'none'}"/>`;

    if (label) {
      const midX = (sourcePoint.x + targetPoint.x) / 2;
      const midY = (sourcePoint.y + targetPoint.y) / 2;
      svg += `<text x="${midX}" y="${midY - 6}" font-size="9" fill="#555" text-anchor="middle">${label}</text>`;
    }
  }

  svg += `</svg>`;
  writeFileSync(outDir + '\\' + out, svg);
  console.log(`Generado: ${out} (${width}x${height}) - vertices: ${vertices.length}, edges: ${edges.length}`);
}
console.log('Listo. Abre los archivos .svg en la carpeta render/ o arrástralos a un navegador.');

function getStrokeWidth(style) {
  const a = parseStyle(style);
  return a.strokeWidth || '2';
}
