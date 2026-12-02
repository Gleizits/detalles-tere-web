import { readFileSync, writeFileSync, existsSync, mkdirSync } from 'fs';
import zlib from 'zlib';

const base = 'D:\\Users\\geiss\\Documentos\\NetBeansProjects\\detalles-tere-web\\Diagramas UML';
const outDir = base + '\\render';
if (!existsSync(outDir)) mkdirSync(outDir, { recursive: true });

const files = [
  { src: 'DetallesTere_CasosDeUso.drawio', out: 'DetallesTere_CasosDeUso.svg', title: 'Casos de Uso - DetallesTere' },
  { src: 'DetallesTere_Actividades_Venta.drawio', out: 'DetallesTere_Actividades_Venta.svg', title: 'Diagrama de Actividades - Venta' },
  { src: 'DetallesTere_Secuencia_Venta.drawio', out: 'DetallesTere_Secuencia_Venta.svg', title: 'Diagrama de Secuencia - Venta' },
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

function getStrokeWidth(style) {
  const a = parseStyle(style);
  return a.strokeWidth || '2';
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

  // Parsear celdas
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
  // También considerar sourcePoint/targetPoint de las geometrías de edges
  for (const e of edges) {
    const geoMatch = e['mxGeometry'] ? '' : '';
    // Los puntos están en el XML como <mxPoint ... /> dentro del geometry, no como atributos de mxCell
  }
  const width = Math.max(1422, maxX + 100);
  const height = Math.max(805, maxY + 100);

  let svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" style="background:#ffffff; font-family:Segoe UI, sans-serif;">
    <rect width="100%" height="100%" fill="#ffffff"/>
    <text x="20" y="35" font-size="20" font-weight="bold" fill="#1a237e">${esc(title)}</text>
    <text x="20" y="60" font-size="12" fill="#666">Proyecto DetallesTereWeb · Diagrama UML generado desde draw.io</text>`;

  // Renderizar vertices
  for (const c of vertices) {
    const x = parseInt(c.x || 0) + 40;
    const yy = parseInt(c.y || 0) + 90;
    const w = Math.max(80, parseInt(c.width || 140));
    const h = Math.max(30, parseInt(c.height || 50));
    const label = esc(c.value || '');
    const style = c.style || '';
    const a = parseStyle(style);
    const isSwimlane = style.includes('swimlane');
    const isStart = style.includes('start');
    const isEnd = style.includes('end');
    const isActor = a.shape === 'actor';
    const isDiamond = style.includes('diamond') || a.shape === 'diamond';
    const isCylinder = style.includes('cylinder');
    const fill = getFill(style);
    const stroke = getStroke(style);
    const strokeWidth = getStrokeWidth(style);
    const cx = x + w / 2;
    const cy = yy + h / 2;

    if (isSwimlane) {
      // Zona agrupadora: rectángulo con título en la parte superior
      const titleH = 24;
      svg += `<rect x="${x}" y="${yy}" width="${w}" height="${titleH}" fill="#${fill}" stroke="#${stroke}" stroke-width="1.5"/>`;
      svg += `<rect x="${x}" y="${yy + titleH}" width="${w}" height="${h - titleH}" fill="#ffffff" stroke="#${stroke}" stroke-width="1" stroke-dasharray="4,2"/>`;
      svg += `<text x="${x + 10}" y="${yy + titleH - 6}" font-size="11" font-weight="bold" fill="#${stroke}">${label}</text>`;
      // No renderizar el label dentro del swimlane como nodo separado
    } else if (isStart) {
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
              <text x="${cx}" y="${yy + h + 14}" font-size="11" fill="#222" text-anchor="middle">${label}</text>`;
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
    } else {
      svg += `<rect x="${x}" y="${yy}" width="${w}" height="${h}" rx="8" ry="8" fill="#${fill}" stroke="#${stroke}" stroke-width="${strokeWidth}"/>`;
      const fontSize = a.fontSize ? parseInt(a.fontSize) : 11;
      svg += `<text x="${cx}" y="${cy + fontSize/3}" font-size="${fontSize}" fill="#222" text-anchor="middle" dominant-baseline="middle">${label}</text>`;
    }
  }

  // Renderizar edges (líneas con flechas)
  // Necesitamos extraer los puntos de control desde el XML de cada edge.
  // El edge mxCell tiene un <mxGeometry> con <mxPoint> hijos.
  for (const e of edges) {
    const style = e.style || '';
    const a = parseStyle(style);
    const stroke = getStroke(style);
    const strokeWidth = getStrokeWidth(style);
    const dashed = style.includes('dashed=1') ? '4,4' : 'none';
    const endArrow = style.includes('endArrow=classic');
    const endArrowOpen = style.includes('endArrow=open');
    const label = esc(e.value || '');

    // Extraer sourcePoint y targetPoint del XML del edge
    const sourceMatch = xmlContent.match(new RegExp(`<mxCell id="${escRegex(e.id)}"[^>]*>\\s*<mxGeometry[^>]*>([\\s\\S]*?)<\\/mxGeometry>`, 'i'));
    // Alternativa: buscar el geometry por id del edge
    const geoMatch = xmlContent.match(new RegExp(`id="${escRegex(e.id)}"[\\s\\S]*?<mxGeometry[\\s\\S]*?>([\\s\\S]*?)<\\/mxGeometry>`, 'i'));
    let points = [];
    let sourcePoint = null, targetPoint = null;
    if (geoMatch) {
      const geoInner = geoMatch[1];
      const sp = geoInner.match(/<mxPoint x="([\d.]+)" y="([\d.]+)" as="sourcePoint"/);
      const tp = geoInner.match(/<mxPoint x="([\d.]+)" y="([\d.]+)" as="targetPoint"/);
      if (sp) sourcePoint = { x: parseFloat(sp[1]) + 40, y: parseFloat(sp[2]) + 90 };
      if (tp) targetPoint = { x: parseFloat(tp[1]) + 40, y: parseFloat(tp[2]) + 90 };
      const pts = geoInner.match(/<mxPoint x="([\d.]+)" y="([\d.]+)"/g);
      if (pts) {
        points = pts.map(p => {
          const mx = p.match(/x="([\d.]+)" y="([\d.]+)"/);
          return { x: parseFloat(mx[1]) + 40, y: parseFloat(mx[2]) + 90 };
        });
      }
    }

    if (!sourcePoint || !targetPoint) continue;

    // Construir path: source -> puntos intermedios -> target
    let pathD = `M ${sourcePoint.x},${sourcePoint.y}`;
    for (const p of points) {
      pathD += ` L ${p.x},${p.y}`;
    }
    pathD += ` L ${targetPoint.x},${targetPoint.y}`;

    const markerId = `arrow-${e.id}`;
    svg += `<defs><marker id="${markerId}" markerWidth="10" markerHeight="10" refX="9" refY="5" orient="auto" markerUnits="strokeWidth">
      ${endArrowOpen ? `<polygon points="0,0 10,5 0,10" fill="none" stroke="#${stroke}" stroke-width="${strokeWidth}"/>` : `<polygon points="0,0 10,5 0,10" fill="#${stroke}"/>`}
    </marker></defs>`;

    svg += `<path d="${pathD}" fill="none" stroke="#${stroke}" stroke-width="${strokeWidth}" stroke-dasharray="${dashed}" marker-end="${endArrow ? `url(#${markerId})` : 'none'}"/>`;

    // Label del edge (posición aproximada: medio del path)
    if (label) {
      const midX = (sourcePoint.x + targetPoint.x) / 2;
      const midY = (sourcePoint.y + targetPoint.y) / 2;
      svg += `<text x="${midX}" y="${midY - 6}" font-size="9" fill="#555" text-anchor="middle">${label}</text>`;
    }
  }

  svg += `</svg>`;
  writeFileSync(outDir + '\\' + out, svg);
  console.log(`Generado: ${out}\\\\${out} (${width}x${height}) - vertices: ${vertices.length}, edges: ${edges.length}`);
}
console.log('Listo. Abre los archivos .svg en la carpeta render/ o arrástralos a un navegador.');

// Helper para escapar en regex
function escRegex(s) {
  return String(s).replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}
