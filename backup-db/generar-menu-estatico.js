// Genera public/data/menu.json (menú estático, sin Supabase) a partir de dump.json
// y copia las fotos a public/img/productos. Uso: node backup-db/generar-menu-estatico.js
const fs = require('fs');
const path = require('path');
const raiz = path.join(__dirname, '..');
const d = JSON.parse(fs.readFileSync(path.join(__dirname, 'dump.json'), 'utf8'));
const porOrden = (a, b) => a.orden - b.orden;

const dirImg = path.join(raiz, 'public', 'img', 'productos');
fs.mkdirSync(dirImg, { recursive: true });

const categorias = [...d.categorias].sort(porOrden).map((c) => ({
  ...c,
  productos: d.productos
    .filter((p) => p.categoria_id === c.id && p.activo)
    .sort(porOrden)
    .map(({ imagen_local, created_at, ...p }) => {
      let imagen_url = null;
      if (imagen_local) {
        const archivo = path.basename(imagen_local);
        fs.copyFileSync(path.join(__dirname, imagen_local), path.join(dirImg, archivo));
        imagen_url = `/img/productos/${archivo}`;
      }
      return { ...p, imagen_url };
    }),
}));

const menu = {
  categorias,
  salsas: d.salsas.filter((s) => s.activo).sort(porOrden),
  config: Object.fromEntries(d.configuracion.map((r) => [r.clave, r.valor])),
};

fs.mkdirSync(path.join(raiz, 'public', 'data'), { recursive: true });
fs.writeFileSync(path.join(raiz, 'public', 'data', 'menu.json'), JSON.stringify(menu, null, 2));
console.log('public/data/menu.json generado');
