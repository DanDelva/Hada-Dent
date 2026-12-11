// HaDa Dent — service worker propio para que la versión web abra sin conexión.
// - Archivos de la app (index, main.dart.js, bootstrap): red primero, caché de respaldo.
// - Recursos pesados y estables (wasm, fuentes, íconos, assets): caché primero y
//   actualización en segundo plano.
// Solo cachea peticiones GET del mismo origen; nunca llamadas a APIs externas.
const CACHE = 'hada-dent-v2';
const SHELL = ['./', 'index.html', 'flutter_bootstrap.js', 'main.dart.js', 'manifest.json', 'favicon.png'];

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(CACHE).then((c) => c.addAll(SHELL)).catch(() => {}).then(() => self.skipWaiting()));
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const k of await caches.keys()) if (k !== CACHE) await caches.delete(k);
    await self.clients.claim();
  })());
});

function isStatic(path) {
  return /\/(canvaskit|assets|icons)\//.test(path) || /\.(wasm|otf|ttf|png|json)$/.test(path) || path.endsWith('drift_worker.js');
}

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  const key = req.mode === 'navigate' ? 'index.html' : req;

  if (req.mode !== 'navigate' && isStatic(url.pathname) && !url.pathname.endsWith('version.json')) {
    event.respondWith((async () => {
      const cache = await caches.open(CACHE);
      const hit = await cache.match(req);
      const net = fetch(req).then((r) => { if (r.ok) cache.put(req, r.clone()); return r; }).catch(() => hit);
      return hit || net;
    })());
    return;
  }

  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    try {
      const r = await fetch(req);
      if (r.ok) cache.put(key, r.clone());
      return r;
    } catch (e) {
      const hit = await cache.match(key);
      if (hit) return hit;
      throw e;
    }
  })());
});
