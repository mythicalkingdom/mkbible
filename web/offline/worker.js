/* Runs the MKBible Web program (mkbwasm.wasm) on this device, away from the page so that a long search does not freeze it.
   {start: {store, packs: {KJV: {files: [{url, list: [[path, offset, length], ...]}], confs: [[path, base64], ...]}}, conf, wasm}}  (packs.json) -> {ready: ms} or {failed: why}
   {id, need: ['KJV'], q: 'search?q=...'} -> {id, status, text, ms} or {id, broken: why}
   The files of a Bible are read into memory when it is first used; of the Bibles used longest ago only KEEP stay there. */
var V = (self.location.search.match(/v=(\w+)/) || [])[1] || '';
importScripts('wasi.js?v=' + V);
var ask = null, wasi = null, S = null, loaded = [], KEEP = 3, line = Promise.resolve();
function buffer(r, what) { if (!r || !r.ok) throw new Error(what + ' is missing'); return r.arrayBuffer(); }
function bytes(b64) { var s = atob(b64), b = new Uint8Array(s.length), i; for (i = 0; i < s.length; i++) b[i] = s.charCodeAt(i); return b; }
function begin(s) {
  var t = Date.now(), files = { '/m/w.conf': new TextEncoder().encode(s.conf), '/m/cache/none': new Uint8Array(0) }, k;
  S = s;
  for (k in s.packs) s.packs[k].confs.forEach(function (x) { files[x[0]] = bytes(x[1]); });
  return fetch(s.wasm).then(function (r) { return buffer(r, 'the program'); }).then(function (b) {
    wasi = MkbWasi(files);
    return WebAssembly.instantiate(b, wasi.imports).then(function (r) { ask = wasi.start(r.instance); postMessage({ ready: Math.max(1, Date.now() - t) }); });
  });
}
function each(code, f) { S.packs[code].files.forEach(function (x) { x.list.forEach(function (y) { f(x, y); }); }); }
function load(code) {
  var i = loaded.indexOf(code), old;
  if (i >= 0) { loaded.splice(i, 1); loaded.push(code); return Promise.resolve(); }
  return caches.open(S.store).then(function (c) {
    return Promise.all(S.packs[code].files.map(function (f) {
      return c.match(f.url).then(function (r) { return buffer(r, f.url); }).then(function (b) {
        f.list.forEach(function (x) { if (x[1] + x[2] > b.byteLength) throw new Error(f.url + ' is too short'); wasi.put(x[0], new Uint8Array(b, x[1], x[2])); });
      });
    }));
  }).then(function () {
    loaded.push(code);
    while (loaded.length > KEEP + 1) { old = loaded.shift(); each(old, function (f, x) { wasi.drop(x[0]); }); }
  });
}
function answer(d) {
  var t = Date.now(), chain = Promise.resolve();
  d.need.forEach(function (k) { chain = chain.then(function () { return load(k); }); });
  return chain.then(function () { var r = ask(d.q); postMessage({ id: d.id, status: r.status, text: r.text, ms: Date.now() - t }); })
    ['catch'](function (x) { postMessage({ id: d.id, broken: String(x && x.message || x) }); });
}
onmessage = function (e) {
  var d = e.data;
  if (d.start) { line = begin(d.start)['catch'](function (x) { postMessage({ failed: String(x && x.message || x) }); }); return; }
  line = line.then(function () { return answer(d); });                 /* one after the other */
};
