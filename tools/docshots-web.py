#!/usr/bin/env python3
"""Takes the screenshots of the web guide (docs/images/web-*.png): the demo page and the example reader in headless Chrome, with
the real mkbible-web program behind /cgi-bin/mkbible-web.  Only public domain modules are served (ASV, KJV, WEBU), so nothing private
shows.  Needs Chrome, the built, ImageMagick (convert) program (build/mkbibleweb) and the modules in ~/.sword or /usr/share/sword.
   tools/docshots-web.py"""
import mimetypes, os, shutil, subprocess, sys, tempfile, threading, http.server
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
''' % os.path.expanduser('~/.sword')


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
        f = os.path.normpath(os.path.join(WEB, p.lstrip('/')))
        if not f.startswith(WEB) or not os.path.isfile(f): return self.send(404, 'text/plain', b'not found')
        body = open(f, 'rb').read()
        ct = mimetypes.guess_type(f)[0] or 'application/octet-stream'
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
    srv.shutdown()
    shutil.rmtree(tmp, ignore_errors=True)


main()
