'use strict';

// Gym Tracker: service worker propio para usar la app sin conexión.
//
// El de Flutter está obsoleto (solo se desregistra). Este se apoya en
// `precache_manifest.json`, que `flutter build web --web-content-hash`
// escribe con cada fichero y su hash:
//
// · Lo que lleva hash en el nombre (main.dart.<hash>.js, assets/*.<hash>.*)
//   no cambia nunca: caché primero.
// · Lo demás (index.html, flutter_bootstrap.js, CanvasKit, SQLite…): se
//   pregunta al servidor si cambió respecto a la copia guardada; sin red, o
//   si tarda más de 3 s, se usa la copia.
// · Las fuentes de Google (Inter) tienen URL inmutable: caché primero.
//
// Cada versión (la `v` con la que se registra, el hash de main.dart.js)
// tiene su caché, completa y coherente, que se rellena al instalarse; lo
// que no cambia se copia de la versión anterior en vez de descargarlo.

const VERSION = new URL(self.location.href).searchParams.get('v') || 'dev';
const PREFIX = 'gym-';
const APP_CACHE = PREFIX + 'app-' + VERSION;
const FONT_CACHE = PREFIX + 'fonts';
const SCOPE = self.registration.scope;
const MANIFEST_KEY = new URL('__gym_precache__', SCOPE).href;
const NETWORK_TIMEOUT_MS = 3000;
const SLOW_NETWORK_MS = 60 * 1000;
const FONT_HOSTS = ['fonts.gstatic.com', 'fonts.googleapis.com'];
const HASHED = /\.[0-9a-f]{8}(\.[^./]+)?$/;

// CanvasKit tiene variantes y Flutter usa la de Chromium en navegadores
// Chromium; se guarda solo la que toca (la otra, si se usa, al pedirla).
const CANVASKIT = typeof Intl.v8BreakIterator !== 'undefined'
  ? ['canvaskit/chromium/canvaskit.js', 'canvaskit/chromium/canvaskit.wasm']
  : ['canvaskit/canvaskit.js', 'canvaskit/canvaskit.wasm'];

// Tras un fallo de red, unos segundos sin esperar a la red.
let slowUntil = 0;

/** Ruta relativa al ámbito, sin query; null si es de otro sitio. */
function pathOf(url) {
  if (!url.startsWith(SCOPE)) return null;
  return url.slice(SCOPE.length).split(/[?#]/)[0];
}

/** Ficheros que van siempre directos a la red. */
function bypass(path) {
  return path === 'sw.js' ||
    path === 'precache_manifest.json' ||
    path === 'version.json' ||
    path === 'flutter_service_worker.js' ||
    /\.(map|symbols|deps|dart)$/.test(path);
}

/** Lo que se descarga al instalar para poder arrancar sin conexión. */
function precached(path) {
  if (bypass(path)) return false;
  if (path.startsWith('canvaskit/')) return CANVASKIT.includes(path);
  if (path.startsWith('assets/NOTICES')) return false; // licencias, 1,4 MB
  return true;
}

function withTimeout(promise, ms) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('timeout')), ms);
    promise.then(
      (value) => { clearTimeout(timer); resolve(value); },
      (error) => { clearTimeout(timer); reject(error); },
    );
  });
}

// ─── Instalación ──────────────────────────────────────────────────────────

self.addEventListener('install', (event) => {
  event.waitUntil(precache().then(() => self.skipWaiting()));
});

async function precache() {
  const res = await fetch(new URL('precache_manifest.json', SCOPE), { cache: 'no-cache' });
  if (!res.ok) throw new Error('precache_manifest.json: HTTP ' + res.status);
  const entries = (await res.json()).entries.filter((e) => precached(e.url));
  const cache = await caches.open(APP_CACHE);
  const previous = await previousEntries();
  await Promise.all(entries.map(async (e) => {
    const url = new URL(e.url, SCOPE).href;
    const old = previous.get(e.url);
    if (old && old.hash === e.hash) {
      const hit = await caches.match(url, { cacheName: old.cache });
      if (hit) return cache.put(url, hit);
    }
    const response = await fetch(url, { cache: 'no-cache' });
    if (!response.ok) throw new Error(e.url + ': HTTP ' + response.status);
    return cache.put(url, response);
  }));
  // La raíz del ámbito (donde arranca la app instalada) es index.html.
  const index = await cache.match(new URL('index.html', SCOPE).href);
  if (index) await cache.put(SCOPE, index);
  await cache.put(MANIFEST_KEY, new Response(JSON.stringify(entries), {
    headers: { 'content-type': 'application/json' },
  }));
}

/** url → {hash, cache} de las versiones ya guardadas. */
async function previousEntries() {
  const out = new Map();
  for (const name of await caches.keys()) {
    if (!name.startsWith(PREFIX + 'app-') || name === APP_CACHE) continue;
    const saved = await caches.match(MANIFEST_KEY, { cacheName: name });
    if (!saved) continue;
    try {
      for (const e of await saved.json()) out.set(e.url, { hash: e.hash, cache: name });
    } catch (_) {
      // Manifiesto ilegible: esa versión no se reutiliza.
    }
  }
  return out;
}

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const name of await caches.keys()) {
      const stale = name.startsWith(PREFIX + 'app-') && name !== APP_CACHE;
      // Cachés del service worker antiguo de Flutter (flutter-app-cache…).
      const legacy = name.startsWith('flutter-');
      if (stale || legacy) await caches.delete(name);
    }
    await self.clients.claim();
  })());
});

// ─── Peticiones ───────────────────────────────────────────────────────────

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  if (FONT_HOSTS.includes(url.hostname)) {
    event.respondWith(cacheFirst(request, FONT_CACHE));
    return;
  }
  const path = pathOf(request.url);
  if (path === null || bypass(path)) return;
  if (request.mode === 'navigate') {
    event.respondWith(navigation(request));
  } else if (HASHED.test(path)) {
    event.respondWith(cacheFirst(request, APP_CACHE));
  } else {
    event.respondWith(revalidated(request));
  }
});

/** Caché primero; lo que llega de la red se guarda para la próxima vez. */
async function cacheFirst(request, cacheName) {
  const hit = await caches.match(request);
  if (hit) return hit;
  const response = await fetch(request);
  if (response.ok && (response.type === 'basic' || response.type === 'cors')) {
    const copy = response.clone();
    caches.open(cacheName).then((cache) => cache.put(request, copy));
  }
  return response;
}

/** La página: red (con margen) y, si no, la copia guardada. */
async function navigation(request) {
  const cache = await caches.open(APP_CACHE);
  const cached = (await cache.match(request, { ignoreSearch: true })) ||
    (await cache.match(SCOPE));
  if (!cached) return fetch(request);
  if (Date.now() < slowUntil) return cached;
  try {
    const response = await withTimeout(fetch(request), NETWORK_TIMEOUT_MS);
    return response.ok ? response : cached;
  } catch (_) {
    slowUntil = Date.now() + SLOW_NETWORK_MS;
    return cached;
  }
}

/**
 * Ficheros sin hash: se pregunta al servidor si cambiaron respecto a la
 * copia guardada (304 → la copia). Lo nuevo no se guarda en esta versión:
 * pertenece a la siguiente, que lo descargará al instalarse.
 */
async function revalidated(request) {
  const cache = await caches.open(APP_CACHE);
  const cached = await cache.match(request, { ignoreSearch: true });
  if (!cached) {
    const response = await fetch(request);
    if (response.ok && response.type === 'basic') {
      const copy = response.clone();
      cache.put(request, copy);
    }
    return response;
  }
  if (Date.now() < slowUntil) return cached;
  const headers = new Headers();
  const etag = cached.headers.get('etag');
  const modified = cached.headers.get('last-modified');
  if (etag) headers.set('if-none-match', etag);
  if (modified) headers.set('if-modified-since', modified);
  try {
    const response = await withTimeout(
      fetch(request.url, { headers, cache: 'no-store', credentials: 'same-origin' }),
      NETWORK_TIMEOUT_MS,
    );
    if (response.status === 304 || !response.ok) return cached;
    return response;
  } catch (_) {
    slowUntil = Date.now() + SLOW_NETWORK_MS;
    return cached;
  }
}

// ─── Mensajes de la página ────────────────────────────────────────────────

// La primera vez la página carga antes de que exista el service worker; al
// activarse, la página le pasa lo que cargó (fuentes, variante de
// CanvasKit…) para guardar lo que falte.
self.addEventListener('message', (event) => {
  const data = event.data || {};
  if (data.type === 'cache-urls' && Array.isArray(data.urls)) {
    event.waitUntil(cacheUrls(data.urls));
  }
});

async function cacheUrls(urls) {
  for (const raw of urls) {
    let url;
    try {
      url = new URL(raw);
    } catch (_) {
      continue;
    }
    const font = FONT_HOSTS.includes(url.hostname);
    const path = pathOf(url.href);
    if (!font && (path === null || bypass(path))) continue;
    if (await caches.match(url.href, { ignoreSearch: !font })) continue;
    try {
      const response = await fetch(url.href, font ? { mode: 'cors' } : { cache: 'no-cache' });
      if (response.ok) await (await caches.open(font ? FONT_CACHE : APP_CACHE)).put(url.href, response);
    } catch (_) {
      // Sin red: ya se guardará la próxima vez.
    }
  }
}
