/* The service worker of the reader: keeps the page so that it opens without a connection. mkbible-web --build-offline makes sw.js from this
   file. It is used only on devices where somebody has downloaded a Bible (offline.js registers it then, and takes it away with the last one),
   and only for the folder of the reader. All files of a version are fetched together before it is used, so old and new are never mixed.
   To switch it off on every device: put offline/sw-off.js in the place of sw.js. */
var V = '@VERSION@', BASE = new URL('./', self.location).pathname, NAME = 'mkbible-page ' + BASE + ' ', FILES = ['./', 'offline/packs.json', 'offline/offline.js', 'offline/worker.js',
  'offline/wasi.js', 'offline/mkbwasm.wasm', 'offline/manifest.json', 'offline/icon-180.png', 'offline/icon-192.png', 'offline/icon-512.png'];
self.addEventListener('install', function (e) {
  e.waitUntil(caches.open(NAME + V).then(function (c) {
    return Promise.all(FILES.map(function (u) {
      return fetch(new Request(u, { cache: 'reload' })).then(function (r) { if (!r.ok || r.redirected) throw new Error(u + ': ' + r.status); return c.put(u, r); });
    }));
  }).then(function () { return self.skipWaiting(); }));
});
self.addEventListener('activate', function (e) {
  e.waitUntil(caches.keys().then(function (k) {
    return Promise.all(k.map(function (n) { return n.indexOf(NAME) === 0 && n !== NAME + V ? caches['delete'](n) : null; }));
  }).then(function () { return self.clients.claim(); }));
});
self.addEventListener('fetch', function (e) {
  var u = new URL(e.request.url), p = u.pathname.indexOf(BASE) === 0 ? u.pathname.substring(BASE.length) : null;
  if (p === 'index.html') p = '';
  if (e.request.method !== 'GET' || u.origin !== self.location.origin || p === null || FILES.indexOf(p || './') < 0) return;      /* not ours: to the server as always */
  e.respondWith(caches.open(NAME + V).then(function (c) { return c.match(p || './'); }).then(function (hit) { return hit || fetch(e.request); }));
});
