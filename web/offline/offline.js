/* Reading without a connection, for mobile.html. The page loads this file only when somebody opens "Read without a connection" in its
   settings, or has downloaded a Bible before; old e-readers never do. It answers the requests of the page from the device for the Bibles that
   are there; the rest, and everything when something is wrong, goes to the server as always.
   Plain old JavaScript: it must run on iOS 12.
     MKBOffline({data: packs.json, path: the folder of the page, server, names: {KJV: 'King James Version'}, key, el, esc, panel, changed}) gives
       ask(q, done)     done({status, text}), or done(null): ask the server
       fallback(q)      what to say when the server cannot be reached: {status, text} or null
       screen(b)        fills the panel
       mark(code)       ' (on this device)' or ''
       label()          for the row in the settings */
window.MKBOffline = function (P) {
  var DATA = P.data, V = DATA.version, STORE = 'mkbible-data ' + P.path, PAGE = 'mkbible-page ' + P.path + ' ', ORDER = [], PACK = {}, CODE = {};
  var mode = 'server', worker = null, waiting = [], asked = {}, have = {}, nextId = 1, why = '', startMs = 0, reg = null, queue = [], installEvent = window.MKBInstall || null, used = 0, said = '';
  var newer = false, had = !!navigator.serviceWorker.controller, el = P.el, esc = P.esc;
  function $(i) { return document.getElementById(i); }
  function put(v) { try { if (v) localStorage.setItem(P.key, v); else localStorage.removeItem(P.key); } catch (e) { } }
  DATA.packs.forEach(function (p) {
    ORDER.push(p.code); PACK[p.code] = p; p.version = p.src + p.files.map(function (f) { return f.crc; }).join('');
    p.names.concat(p.code).forEach(function (n) { CODE[n.toUpperCase()] = p.code; });
    if (P.names[p.code]) p.name = P.names[p.code];
  });

  /* ---- answers ---- */
  function question(q) {                               /* what comes after the address of the server -> endpoint?query. ?do=strongs&n=G26 is /strongs?n=G26, as in mkbibleweb.pas */
    q = q.replace(/^\//, '').replace(/^\?do=(\w+)&?/, '$1?').replace(/^\?/, 'passage?');
    /* a plan by chapters is the same in every Bible: one that is here will do (the even-days plan is cut by the verses of its own) */
    if (/^plan\?/.test(q) && !/id=bible365even/.test(q) && missing(q) && bibles().length) q = q.replace(/([?&]v=)[^&]*/, '$1' + bibles()[0]);
    return q;
  }
  function needs(q) {                                  /* the packs a request needs */
    var ep = q.replace(/\?.*/, ''), m = /[?&]v=([^&]*)/.exec(q), n = [];
    if (ep !== 'strongs') n.push(m && CODE[decodeURIComponent(m[1]).toUpperCase()] || 'none');
    if (ep === 'strongs' || ep === 'xrefs') n.push('EXTRA');
    return n;
  }
  function missing(q) { return needs(q).filter(function (k) { return !have[k]; })[0] || ''; }
  function local(q, done) {
    if (mode === 'starting') { waiting.push(function () { local(q, done); }); return; }
    if (mode !== 'device' || missing(q)) { done(null); return; }
    var id = nextId++; asked[id] = { q: q, done: done }; worker.postMessage({ id: id, need: needs(q), q: q });
  }
  function ask(q, done) { local(question(q), function (r) { if (r) used++; done(r); }); }
  function fallback(q) {
    var k, b = bibles();
    q = question(q); if (mode !== 'device') return null;
    if (/^modules/.test(q) && b.length) return { status: 200, text: JSON.stringify({ 'default': b[0], modules: b.map(function (c) { return { name: c, aliases: PACK[c] ? PACK[c].names : [], description: have[c].name }; }) }) };
    k = missing(q); if (!k) return null;
    return { status: 503, text: JSON.stringify({ error: (k === 'EXTRA' ? 'Strong\u2019s entries and cross references are not on this device' : k === 'none' ? 'This is not on this device' : 'The ' + k + ' is not on this device') + ', and there is no connection.' }) };
  }
  function setMode(m, reason) {
    var w = waiting, a = asked; mode = m; why = reason || ''; waiting = [];
    if (m === 'server') { asked = {}; stop(); Object.keys(a).forEach(function (k) { a[k].done(null); }); }
    while (w.length) w.shift()();
    status(); P.changed();
  }
  function stop() { if (worker) { worker.terminate(); worker = null; } }
  function start() {
    setMode('starting');
    caches.open(STORE).then(function (c) {
      return c.keys().then(function (k) {
        return Promise.all(k.filter(function (r) { return /\/pack-\w+$/.test(r.url); }).map(function (r) { return c.match(r).then(function (x) { return x.json(); }); }));
      });
    }).then(function (list) {
      have = {}; list.forEach(function (p) { have[p.code] = p; if (P.names[p.code]) p.name = P.names[p.code]; });
      put(list.length ? Object.keys(have).join(',') : '');
      if (!list.length) { setMode('server'); leave(); return; }
      join();
      worker = new Worker('offline/worker.js?v=' + V);
      worker.onmessage = function (e) {
        var d = e.data, f;
        if (d.ready) { startMs = d.ready; setMode('device'); return; }
        if (d.failed) { setMode('server', d.failed); return; }
        f = asked[d.id]; delete asked[d.id];
        if (d.broken) { if (f) f.done(null); setMode('server', d.broken); return; }
        if (f) f.done(d);
      };
      worker.onerror = function (e) { if (e.preventDefault) e.preventDefault(); setMode('server', e.message || 'the program could not be started'); };
      worker.postMessage({ start: { store: STORE, packs: have, conf: DATA.conf, wasm: 'mkbwasm.wasm?v=' + V } });
    })['catch'](function (e) { setMode('server', e.message); });
  }
  function restart() {                                 /* what the old worker was still asked goes to the new one */
    var a = asked; asked = {}; stop();
    start(); Object.keys(a).forEach(function (k) { local(a[k].q, a[k].done); });
  }

  /* ---- the page itself is kept only while there is a Bible on the device ---- */
  function join() { if (!reg) navigator.serviceWorker.register('sw.js').then(function (r) { reg = r; })['catch'](function (e) { why = 'the page cannot be kept: ' + e.message; status(); }); }
  function leave() {
    reg = null; newer = had = false;
    navigator.serviceWorker.getRegistration(P.path).then(function (r) { if (r && new URL(r.scope).pathname === P.path) r.unregister(); })['catch'](function () { });
    caches.keys().then(function (k) { k.forEach(function (n) { if (n.indexOf(PAGE) === 0 || n === STORE) caches['delete'](n); }); })['catch'](function () { });
  }
  /* the browser also looks for a new version by itself and then keeps it at once, while this page is still the old one */
  function isNewer() { newer = true; status(); P.changed(); }
  navigator.serviceWorker.addEventListener('controllerchange', function () { if (had) isNewer(); had = true; });      /* the first one is this page's own */
  function renew() {
    if (!reg || newer) { location.reload(); return; }
    say('Looking\u2026');
    reg.update().then(function () {
      var n = reg.installing || reg.waiting;
      if (!n) {
        caches.keys().then(function (k) {
          k = k.filter(function (x) { return x.indexOf(PAGE) === 0; });
          if (k.length && k.indexOf(PAGE + V) < 0) location.reload(); else say('This is the newest version (' + V + ').');
        });
        return;
      }
      say('Getting the new version\u2026');
      n.onstatechange = function () { if (n.state === 'activated') location.reload(); if (n.state === 'redundant') say('The new version could not be fetched. Try again.'); };
    })['catch'](function () { say('No connection to the server.'); });
  }

  /* ---- download and remove ---- */
  var TABLE = null;
  function crc(b) {
    var a = new Uint8Array(b), c = -1, i, k, n;
    if (!TABLE) { TABLE = new Int32Array(256); for (n = 0; n < 256; n++) { c = n; for (k = 0; k < 8; k++) c = c & 1 ? -306674912 ^ (c >>> 1) : c >>> 1; TABLE[n] = c; } c = -1; }
    for (i = 0; i < a.length; i++) c = TABLE[(c ^ a[i]) & 255] ^ (c >>> 8);
    return ('0000000' + ((c ^ -1) >>> 0).toString(16)).slice(-8);
  }
  function fetchFile(f, progress, again) {
    return new Promise(function (ok, bad) {
      var x = new XMLHttpRequest(); x.open('GET', 'offline/' + f.url + (again ? '&again=' + Date.now() : ''), true); x.responseType = 'arraybuffer';
      x.onprogress = function (e) { progress(Math.min(e.loaded, f.size)); };
      x.onload = function () { if (x.status === 200) ok(x.response); else bad(new Error('the server answered ' + x.status)); };
      x.onerror = function () { bad(new Error('the connection was lost')); };
      x.send();
    }).then(function (b) {
      if (!b || b.byteLength !== f.size || crc(b) !== f.crc) throw new Error('the download is damaged');
      return b;
    })['catch'](function (e) {                         /* once more, past the browser's own cache: it may hold the damaged copy */
      if (again || !/damaged/.test(e.message)) throw e;
      return fetchFile(f, progress, true);
    });
  }
  function at(f) { return 'offline/' + f.url; }        /* where a file is kept: its address, as worker.js sees it too */
  function load(p) { var n = 0; p.files.forEach(function (f) { n += f.load; }); return n; }
  function mb(n) { return Math.max(1, Math.round(n / 1e6)) + ' MB'; }
  function add(code) {
    if (queue.indexOf(code) >= 0) return;
    queue.push(code);
    if (code !== 'EXTRA' && PACK.EXTRA && !have.EXTRA && queue.indexOf('EXTRA') < 0) queue.push('EXTRA');      /* Strong's and cross references come with the first Bible */
    if (navigator.storage && navigator.storage.persist) navigator.storage.persist()['catch'](function () { });
    said = ''; status(); if (queue[0] === code) next();
  }
  function next() {
    var code = queue[0], p = PACK[code], total = 0, before = 0, chain, store;
    if (!code) { status(); return; }
    p.files.forEach(function (f) { total += f.size; });
    chain = caches.open(STORE).then(function (c) { store = c; });
    p.files.forEach(function (f) {
      chain = chain.then(function () { return fetchFile(f, function (n) { var b = $('off-' + code); if (b) b.textContent = 'Downloading: ' + Math.round(100 * (before + n) / total) + '%'; }); })
        .then(function (x) { before += f.size; return store.put(at(f), new Response(x)); });
    });
    chain.then(function () { return store.put('pack-' + code, new Response(JSON.stringify(p))); }).then(function () {
      var old = have[code]; if (!old) return null;       /* the files of an older edition */
      return Promise.all(old.files.filter(function (f) { return !p.files.some(function (g) { return g.url === f.url; }); }).map(function (f) { return store['delete'](at(f)); }));
    }).then(function () { queue.shift(); say(p.name + (code === 'EXTRA' ? ' are' : ' is') + ' on this device.'); restart(); next(); })
      ['catch'](function (e) { queue = []; say(p.name + ': not downloaded, ' + (e && e.message || e) + '. Try again.'); });
  }
  function remove(code) {
    var p = have[code];
    if (!p || queue.length || !confirm('Remove ' + p.name + ' from this device?')) return;
    caches.open(STORE).then(function (c) {
      var gone = code === 'EXTRA' || bibles().length > 1 || !have.EXTRA ? [p] : [p, have.EXTRA];      /* with the last Bible everything goes */
      return Promise.all(gone.map(function (g) { return c['delete']('pack-' + g.code).then(function () { return Promise.all(g.files.map(function (f) { return c['delete'](at(f)); })); }); }));
    }).then(function () { say(p.name + (code === 'EXTRA' ? ' are' : ' is') + ' removed.'); restart(); });
  }

  /* ---- the screen ---- */
  function bibles() { return Object.keys(have).filter(function (k) { return k !== 'EXTRA'; }); }
  function lacks(k) { return !have[k] || have[k].version !== PACK[k].version; }
  function say(m) { said = m; if ($('offSay')) $('offSay').textContent = m; status(); }
  function standalone() { return !!(navigator.standalone || (window.matchMedia && matchMedia('(display-mode: standalone)').matches)); }
  function apple() { return /iPad|iPhone|iPod/.test(navigator.userAgent) || (/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1); }
  function row(id, text, fn) { var b = el('button', 'row', text); b.id = id; b.style.textAlign = 'center'; b.onclick = fn; return b; }
  function screen(b) {
    b.appendChild(el('div', 'sum', '<span id="offFrom"></span>'));
    b.appendChild(el('p', '', '<span id="offHome"></span>'));
    b.appendChild(row('offInst', 'Install as an app', function () { if (installEvent) { installEvent.prompt(); installEvent = null; status(); } }));
    b.appendChild(el('p', '', '<b id="offSay">' + esc(said) + '</b>'));
    b.appendChild(el('div', '', '')); b.lastChild.id = 'offList';
    b.appendChild(row('offAll', '', function () { ORDER.forEach(function (k) { if (lacks(k)) add(k); }); }));
    b.appendChild(row('offNew', '', renew));
    b.appendChild(row('offTest', 'Check that everything works', test));
    b.appendChild(el('div', '', '')); b.lastChild.id = 'offOut';
    b.appendChild(el('p', '', 'A Bible on this device can be read and searched without a connection, with its reading plans. Nothing is kept here before you download one, and everything kept for this goes away with the last one you remove (bookmarks and settings stay).'));
    status();
  }
  function status() {
    if (!$('offList')) return;
    var b = bibles(), L = $('offList'), left = 0, n = 0;
    $('offFrom').innerHTML = mode === 'device' ? 'On <b>this device</b>: ' + esc(b.join(', ') || 'no Bible yet') + '. The others come from the server.' : mode === 'starting' ? 'Getting ready\u2026' :
      'Everything comes from <b>the server</b> now.' + (why ? ' (' + esc(why) + ')' : ' Download a Bible to read it without a connection.');
    $('offHome').innerHTML = standalone() ? '' : apple() ? '<b>First</b> add this page to the Home Screen: tap the Share button (the square with the arrow), then \u201cAdd to Home Screen\u201d. Open MKBible from there and download the Bibles <b>there</b>: an app on the Home Screen keeps its own Bibles, bookmarks and settings, apart from Safari. To take your bookmarks along, copy them in Bookmarks here and add them there.' :
      installEvent ? '' : 'To have it as an app: the menu of the browser, \u201cInstall app\u201d or \u201cAdd to Home screen\u201d.';
    $('offInst').style.display = installEvent ? '' : 'none';
    L.innerHTML = '';
    ORDER.concat(Object.keys(have).filter(function (k) { return !PACK[k]; })).forEach(function (k) {
      var p = PACK[k] || have[k], q = queue.indexOf(k), x;
      L.appendChild(el('p', '', '<b>' + esc(p.name) + '</b>' + (k === 'EXTRA' ? '' : ' (' + esc(k) + ')') + (have[k] ? ' \u2013 on this device' : '') + (p.licence ? '<br>' + esc(p.licence) : '')));
      x = row('off-' + k, 'Remove', function () { remove(k); });
      if (q >= 0) { x.disabled = true; x.textContent = q ? 'Waiting' : 'Downloading\u2026'; }
      else if (PACK[k] && lacks(k)) { left++; n += load(p); x.textContent = (have[k] ? 'Get the newer edition' : 'Download') + ' (about ' + mb(load(p)) + ')'; x.onclick = function () { add(k); }; }
      else x.disabled = queue.length > 0;
      L.appendChild(x);
    });
    $('offAll').style.display = left > 1 && !queue.length ? '' : 'none'; $('offAll').textContent = 'Download all (about ' + mb(n) + ')';
    $('offNew').style.display = reg || newer ? '' : 'none'; $('offNew').textContent = newer ? 'A new version is ready: tap to open it' : 'Look for a new version';
    $('offTest').style.display = mode === 'device' && b.length ? '' : 'none';
  }
  function test() {
    var list = [], out, i = 0, bad = 0, b = bibles(), m = b[0];
    b.forEach(function (k) {
      list.push([k + ', a chapter', '?book=john&chapter=3&format=html&v=' + k, /Nicodemus/]);
      list.push([k + ', the longest chapter', '?book=ps&chapter=119&format=html&strongs=1&notes=1&v=' + k, /mkb-vn/]);
      list.push([k + ', a search', '/search?q=love+one+another&v=' + k, /"total":[1-9]/]);
      list.push([k + ', a plan', '/plan?id=bible365even&day=3&v=' + k, /readings/]);
    });
    if (have.EXTRA) {
      if (/strongs_/.test(DATA.conf)) list.push(['Strong\u2019s entries', '?do=strongs&format=html&n=H7549', /expanse|firmament/]);
      if (/xrefs/.test(DATA.conf)) list.push(['Cross references', '/xrefs?ref=John+3:16&group=2&v=' + m, /22:12/]);
    }
    out = ['MKBible ' + DATA.program + ', version ' + V + ', on the device: ' + Object.keys(have).join(' '), navigator.userAgent, 'screen ' + window.screen.width + ' x ' + window.screen.height + ', app: ' + (standalone() ? 'yes' : 'no') + ', online: ' + navigator.onLine,
      'page kept: ' + (navigator.serviceWorker.controller ? 'yes' : 'no') + ', answers from the device so far: ' + used, 'getting ready: ' + startMs + ' ms'];
    $('offTest').disabled = true; $('offOut').innerHTML = '';
    function step() {
      var t = list[i++], at = Date.now();
      if (!$('offOut')) return;
      if (!t) { out.push(bad ? bad + ' FAILED' : 'all ' + list.length + ' passed'); finish(); return; }
      $('offSay').textContent = 'Checking: ' + t[0] + '\u2026';
      local(question(t[1]), function (r) {
        var ok = r && t[2].test(r.text); if (!ok) bad++;
        out.push((ok ? 'ok    ' : 'FAIL  ') + t[0] + ': ' + (r ? (Date.now() - at) + ' ms' : 'no answer')); setTimeout(step, 30);
      });
    }
    function finish() {
      var a = document.createElement('textarea'); a.readOnly = true; a.id = 'offText'; a.rows = 9; a.style.width = '100%';
      $('offOut').appendChild(el('p', '', 'If something is wrong, send this text:')); $('offOut').appendChild(a);
      a.value = out.join('\n'); $('offTest').disabled = false; say(bad ? bad + ' of the checks failed.' : 'Everything works.');
    }
    step();
  }
  window.addEventListener('beforeinstallprompt', function (e) { e.preventDefault(); installEvent = e; status(); });
  start();
  return { ask: ask, fallback: fallback, screen: screen, mode: function () { return mode; },
    mark: function (k) { k = CODE[k.toUpperCase()]; return mode === 'device' && k && have[k] ? ' (on this device)' : ''; },
    label: function () { return newer ? 'A new version is ready' : mode === 'device' ? 'On: ' + bibles().join(', ') : mode === 'starting' ? 'Getting ready' : 'Off'; } };
};
