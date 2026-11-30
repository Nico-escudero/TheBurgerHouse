// Genera menu.html (vista visual del backup) a partir de dump.json. Uso: node generar-menu.js
const fs = require('fs');
const path = require('path');
const d = JSON.parse(fs.readFileSync(path.join(__dirname, 'dump.json'), 'utf8'));
const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
const money = (n) => '$' + n.toLocaleString('es-AR');

let h = `<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">
<title>Backup menú</title>
<style>
body{font-family:system-ui;font-size:15px;background:#111;color:#eee;margin:0 auto;max-width:1100px;padding:16px}
h1{font-size:2.2rem}h2{font-size:1.5rem;border-bottom:1px solid #444;padding-bottom:6px}
.g{display:grid;grid-template-columns:repeat(auto-fill,minmax(230px,1fr));gap:14px}
.c{background:#1c1c1c;border-radius:10px;overflow:hidden}
.c img{width:100%;aspect-ratio:1;object-fit:cover;display:block;background:#222}
.c div{padding:10px}.p{color:#f5b041;font-weight:700}.m{font-size:13px;color:#bbb}.x img{filter:grayscale(1) brightness(.6)}
table{border-collapse:collapse}td{padding:4px 10px;border-bottom:1px solid #333}
</style>
<h1>The Burger House: backup DB (2026-11-29)</h1>`;

for (const c of [...d.categorias].sort((a, b) => a.orden - b.orden)) {
  h += `<h2>${esc(c.nombre)} <span class=m>(${c.slug}, modo ${c.modo})</span></h2><div class=g>`;
  for (const p of d.productos.filter((p) => p.categoria_id === c.id).sort((a, b) => a.orden - b.orden)) {
    h += `<div class="c${p.stock ? '' : ' x'}">`;
    if (p.imagen_local) h += `<img loading=lazy src="${p.imagen_local}">`;
    h += `<div><b>${esc(p.nombre)}</b><div class=m>${esc(p.descripcion)}</div>`;
    h += `<div class=p>${money(p.precio)}${p.precio_con_papas ? ' · con papas ' + money(p.precio_con_papas) : ''}</div>`;
    h += `<div class=m>orden ${p.orden}${p.stock ? '' : ' · SIN STOCK'}${p.activo ? '' : ' · INACTIVO'}</div></div></div>`;
  }
  h += '</div>';
}
h += '<h2>Salsas</h2><table>' + d.salsas.map((s) => `<tr><td><b>${esc(s.nombre)}</b></td><td>${esc(s.descripcion)}</td></tr>`).join('') + '</table>';
h += '<h2>Configuración</h2><table>' + d.configuracion.map((s) => `<tr><td>${esc(s.clave)}</td><td>${esc(s.valor)}</td></tr>`).join('') + '</table>';

fs.writeFileSync(path.join(__dirname, 'menu.html'), h);
console.log('menu.html generado');
