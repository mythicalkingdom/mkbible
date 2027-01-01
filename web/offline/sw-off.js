/* Switches reading without a connection off: put this in the place of sw.js. Each device removes what it keeps of this reader (the page and the
   Bibles, not the bookmarks) when it next visits. Take  offline: true  out of the settings of the page as well. */
self.addEventListener('install', function () { self.skipWaiting(); });
self.addEventListener('activate', function (e) {
  var base = new URL('./', self.location).pathname;
  e.waitUntil(caches.keys().then(function (k) {
    return Promise.all(k.map(function (n) { return n.indexOf('mkbible-page ' + base + ' ') === 0 || n === 'mkbible-data ' + base ? caches['delete'](n) : null; }));
  }).then(function () { return self.registration.unregister(); }));
});
