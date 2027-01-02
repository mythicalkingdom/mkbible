#!/usr/bin/env python3
"""Takes the screenshots of the web guide (docs/images/web-*.png): the demo page, the example reader and mobile.html in headless Chrome, with
the real mkbible-web program behind /cgi-bin/mkbible-web.  Only public domain modules are served (ASV, KJV, WEBU), so nothing private
shows.  Needs Chrome, the built, ImageMagick (convert) program (build/mkbibleweb) and the modules in ~/.sword or /usr/share/sword.
   tools/docshots-web.py"""
import json, mimetypes, os, shutil, subprocess, sys, tempfile, threading, http.server
from urllib.parse import unquote, urlsplit

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
WEB = os.path.join(REPO, 'web')
OUT = os.path.join(REPO, 'docs', 'images')
BIN = os.path.join(REPO, 'build', 'mkbibleweb')
CHROME = next(c for c in ('google-chrome', 'chromium', 'chromium-browser') if shutil.which(c))
CONF = '''path = %s
path = /usr/share/sword
module = ASV
module = KJV
module = engwebu2025eb WEBU
default = KJV
max_results = 50
search_secs = 30
cache = 0
strongs_greek = StrongsGreek
strongs_hebrew = StrongsHebrew
path = %s
xrefs = TSK
offline = ASV WEBU
''' % (os.path.expanduser('~/.sword'), os.path.expanduser('~/.cache/mkbible-docs/tsk'))

# mobile.html as on a device: the page in frames of the size of its screen, side by side; %s: [width, height, place, what is done there] for each
FRAMES = '''<!doctype html><meta charset="utf-8"><style>body{margin:0;padding:16px;background:#e9ebee;display:flex;gap:18px}iframe{border:1px solid #9aa1aa;border-radius:10px;background:#fff;flex:none}</style><script>
var F = %s;
function wait(f) { return new Promise(function (ok) { var t = setInterval(function () { var v = null; try { v = f(); } catch (e) { } if (v) { clearInterval(t); ok(v); } }, 50); }); }
window.onload = async function () {
  for (const x of F) {
    const e = document.createElement('iframe'); e.width = x[0]; e.height = x[1]; e.src = '/mobile.html#' + x[2]; document.body.appendChild(e);
    await wait(function () { return e.contentDocument.querySelector('#text .mkb-vn'); });
    const w = e.contentWindow, d = e.contentDocument, $ = function (i) { return d.getElementById(i); }, pause = function (n) { return new Promise(function (r) { setTimeout(r, n); }); };
    const row = function (t) { return Array.prototype.filter.call(d.querySelectorAll('#pBody button'), function (b) { return b.textContent.indexOf(t) === 0; })[0]; }, vn = function (n) { return Array.prototype.filter.call(d.querySelectorAll('#text .mkb-vn'), function (v) { return v.textContent.trim() === String(n); })[0]; };
    await pause(500); await (new (async function () { }).constructor('w', 'd', '$', 'row', 'vn', 'pause', 'wait', x[3]))(w, d, $, row, vn, pause, wait); await pause(500);
  }
};
</script>'''


class Site(http.server.BaseHTTPRequestHandler):
    probe = ''
    conf = ''

    def log_message(self, *a): pass

    def send(self, status, ctype, body):
        self.send_response(status); self.send_header('Content-Type', ctype); self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'no-store'); self.end_headers(); self.wfile.write(body)

    def do_GET(self):
        u = urlsplit(self.path); p = unquote(u.path)
        if p.startswith('/cgi-bin/mkbible-web'):
            env = dict(os.environ, REQUEST_METHOD='GET', QUERY_STRING=u.query, PATH_INFO=p[len('/cgi-bin/mkbible-web'):], MKBIBLE_WEB_CONF=Site.conf)
            out = subprocess.run([BIN], env=env, capture_output=True).stdout
            head, _, body = out.partition(b'\r\n\r\n')
            status, ct = 200, 'text/plain'
            for l in head.split(b'\r\n'):
                k, _, v = l.partition(b': ')
                if k == b'Status': status = int(v.split()[0])
                elif k == b'Content-Type': ct = v.decode()
            return self.send(status, ct, body)
        if p == '/frames': return self.send(200, 'text/html; charset=utf-8', Site.frames.encode('utf-8'))
        if p == '/offline/packs.json': return self.send(200, 'application/json', open(os.path.join(Site.made, 'offline', 'packs.json'), 'rb').read())
        f = os.path.normpath(os.path.join(WEB, p.lstrip('/')))
        if not f.startswith(WEB) or not os.path.isfile(f): return self.send(404, 'text/plain', b'not found')
        body = open(f, 'rb').read()
        ct = mimetypes.guess_type(f)[0] or 'application/octet-stream'
        if p == '/mobile.html': body = body.replace(b"  server: '/cgi-bin/mkbible-web' ", b"  offline: true, versions: [ { code: 'KJV', name: 'King James Version' }, { code: 'ASV', name: 'American Standard Version' }, { code: 'WEBU', name: 'World English Bible Updated' } ], server: '/cgi-bin/mkbible-web' ")
        if f.endswith('.html') and Site.probe:
            body = body.decode('utf-8').replace('</body>', '<script>' + Site.probe + '</script></body>', 1).encode('utf-8')
        if ct.startswith('text/'): ct += '; charset=utf-8'
        self.send(200, ct, body)


def shot(port, name, url, js, w=1100, h=760):
    Site.probe = js
    out = os.path.join(OUT, name + '.png')
    subprocess.run([CHROME, '--headless=new', '--no-sandbox', '--disable-gpu', '--hide-scrollbars', '--virtual-time-budget=20000',
                    '--window-size=%d,%d' % (w, h), '--screenshot=' + out, 'http://127.0.0.1:%d%s' % (port, url)], capture_output=True, timeout=120)
    print(name)


def frames(port, name, list_):
    Site.frames = FRAMES % json.dumps(list_)
    shot(port, name, '/frames', '', sum(x[0] + 2 for x in list_) + 18 * (len(list_) - 1) + 32, max(x[1] for x in list_) + 34)


def main():
    tmp = tempfile.mkdtemp(prefix='mkbweb')
    Site.conf = os.path.join(tmp, 'mkbible-web.conf')
    open(Site.conf, 'w').write(CONF)
    srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Site)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    port = srv.server_address[1]
    os.makedirs(OUT, exist_ok=True)
    shot(port, 'web-reader', '/reader.html#Ps/23/4-5/ASV', '', 1000, 1500)      # tall: the reader scrolls to the marked verses
    subprocess.run(['convert', os.path.join(OUT, 'web-reader.png'), '-crop', '1000x720+0+0', '+repage', os.path.join(OUT, 'web-reader.png')])
    shot(port, 'web-reader-search', '/reader.html#John/3/ASV',
         "window.addEventListener('load',function(){setTimeout(function(){document.getElementById('q').value='faith NEAR/3 works';document.getElementById('searchform').requestSubmit();},1500);});", 1000, 760)
    shot(port, 'web-demo', '/demo.html',
         "window.addEventListener('load',function(){setTimeout(function(){document.getElementById('tryform').requestSubmit();document.getElementById('searchform').requestSubmit();},1500);});", 1000, 1100)
    shot(port, 'web-popup', '/demo.html',
         "window.addEventListener('load',function(){setTimeout(function(){var a=document.querySelector('a.mkb-link');a.dispatchEvent(new MouseEvent('mouseover',{bubbles:true}));a.dispatchEvent(new MouseEvent('mouseenter'));},1500);});", 1000, 700)
    # what mkbible-web --build-offline says there is to download (the sizes)
    Site.made = os.path.join(tmp, 'bible')
    shutil.copytree(os.path.join(WEB, 'offline'), os.path.join(Site.made, 'offline'))
    shutil.copy(os.path.join(WEB, 'mobile.html'), os.path.join(Site.made, 'index.html'))
    shutil.copy(os.path.join(REPO, 'build', 'mkbwasm.wasm'), os.path.join(Site.made, 'offline'))
    subprocess.run([BIN, '--conf', Site.conf, '--build-offline', Site.made], check=True, capture_output=True)
    search = "$('bFind').click(); $('sq').value = 'love one another'; $('sGo').click(); await wait(function () { return d.querySelector('#pBody .hit'); });"
    xref = "vn(16).click(); (await wait(function () { return $('vmXref'); })).click(); (await wait(function () { return d.querySelectorAll('#pBody .xg')[1]; })).click(); await wait(function () { return d.querySelector('#pBody .hit'); });"
    frames(port, 'web-mobile', [[360, 660, 'John/3/14/KJV', ''], [360, 660, 'John/3/1/KJV', search], [360, 660, 'John/3/16/KJV', "$('bSet').click(); row('Dark background').click(); $('pClose').click(); await pause(400);" + xref]])
    eink = "$('bSet').click(); row('Style').click(); await pause(100); $('pClose').click(); await pause(500);"      # Automatic -> E-ink
    frames(port, 'web-mobile-eink', [[520, 690, 'Psalms/23/1/KJV', eink], [520, 690, 'Psalms/23/1/KJV', "$('bFind').click();"]])
    frames(port, 'web-mobile-offline', [[440, 690, 'John/3/1/KJV', "var none = { match: async function () { }, keys: async function () { return []; }, 'delete': async function () { } }; Object.defineProperty(w, 'caches', { value: { open: async function () { return none; }, keys: none.keys, 'delete': none['delete'] } }); $('bSet').click(); $('bOff').click(); await wait(function () { return $('offList') && $('offList').children.length > 3 && /server/.test($('offFrom').textContent); });"]])
    srv.shutdown()
    shutil.rmtree(tmp, ignore_errors=True)


main()
