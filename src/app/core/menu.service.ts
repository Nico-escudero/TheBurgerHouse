import { Injectable, signal } from '@angular/core';
import menuEstatico from '../../../public/data/menu.json';
import { Categoria, MenuCache, Salsa } from './models';

// Menú estático: ya no hay base de datos. Los datos salen de public/data/menu.json
// (generado con `node backup-db/generar-menu-estatico.js`) y las fotos de public/img/productos.
// Se importa en el bundle: carga igual en cualquier navegador y en el prerender, sin requests.
const MENU = menuEstatico as MenuCache;

@Injectable({ providedIn: 'root' })
export class MenuService {
    readonly categorias = signal<Categoria[]>(MENU.categorias);
    readonly salsas = signal<Salsa[]>(MENU.salsas);
    readonly config = signal<Record<string, string>>(MENU.config);
    readonly cargando = signal(false);
    readonly error = signal(false);

    // Se mantiene por compatibilidad con quienes la llaman: los datos ya están cargados
    async cargar(): Promise<void> {}
}
