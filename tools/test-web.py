#!/usr/bin/env python3
"""Tests of the example pages in web/ (reader.html, demo.html) in a real (headless) browser.

  tools/test-web.py             run every test
  tools/test-web.py --list

Serves web/ on a local port with the real mkbible-web program behind /cgi-bin/mkbible-web, loads each page in headless
Chrome with a small script added to it that clicks, waits and checks, and reads the result back.  The program is given
the Bible modules in ~/.sword: the plain "ASV" and "engwebu2025eb" (the World English Bible Updated) must be installed
(mkbible-modules install ASV ... or any Sword folder).  Needs Chrome or Chromium, the built program (build/mkbibleweb,
./build.sh) and Python 3.  Exit status 0 = everything passed."""
import html, http.server, json, mimetypes, os, re, shutil, subprocess, sys, tempfile, threading
from urllib.parse import unquote, urlsplit

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
WEB = os.path.join(REPO, 'web')


def opt(name, default=None):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv and sys.argv.index(name) + 1 < len(sys.argv) else default


BIN = opt('--bin', os.path.join(REPO, 'build', 'mkbibleweb'))
CHROME = opt('--chrome') or next((c for c in ('google-chrome', 'chromium', 'chromium-browser', 'chrome') if shutil.which(c)), None)
SWORD = opt('--sword', os.path.expanduser('~/.sword'))
CONF = '''path = %s
module = ASV
module = engwebu2025eb WEBU
default = ASV
max_results = 50
search_secs = 30
cache = 0
''' % SWORD

HELPERS = r'''
window.T = (function () {
  var res = [], errs = [];
  window.addEventListener('error', function (e) { errs.push(String(e.message)); });
  window.addEventListener('unhandledrejection', function (e) { errs.push(String(e.reason)); });
  function check(name, cond, detail) { res.push({ name: name, ok: !!cond, detail: cond ? '' : String(detail === undefined ? '' : detail) }); }
  function sleep(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
  async function until(f, what, ms) {
    var n = (ms || 30000) / 100;
    for (var i = 0; i < n; i++) { var v = f(); if (v) return v; await sleep(100); }
    check('waited for: ' + what, false, 'did not happen');
    throw new Error('timeout: ' + what);
  }
  function done() {
    check('no script errors', errs.length === 0, errs.join(' ; '));
    var e = document.createElement('pre'); e.id = 'mkbtestresult'; e.textContent = JSON.stringify(res); e.hidden = true;
    document.body.appendChild(e);
  }
  return { check: check, sleep: sleep, until: until, done: done };
})();
window.Q = function (s) { return document.querySelector(s); };
window.QA = function (s) { return document.querySelectorAll(s); };
window.sel = function () { return [].map.call(QA('#text sup.mkb-sel'), function (e) { return e.textContent.trim(); }).join(','); };
window.heading = function () { var h = Q('#text h2'); return h ? h.textContent : ''; };
window.shiftClick = function (el) { el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, shiftKey: true })); };
window.vn = function (n) { return [].filter.call(QA('#text .mkb-vn'), function (e) { return e.textContent.trim() === String(n); })[0]; };
window.ready = function (h) { return T.until(function () { return Q('#text .mkb-vn') && heading() === h; }, 'the chapter ' + h); };
'''

TESTS = []


def test(name, url, js): TESTS.append((name, url, js))


test('reader: a chapter from the address', '/reader.html#John/3/ASV', r'''
await ready('John 3');
T.check('title', /^John 3 \(ASV\)/.test(document.title), document.title);
T.check('version menu', Q('#ver').value === 'ASV', Q('#ver').value);
T.check('book menu', Q('#book').selectedOptions[0].textContent === 'John', Q('#book').selectedOptions[0].textContent);
T.check('chapter menu has 21 chapters', Q('#chap').options.length === 21 && Q('#chap').value === '3', Q('#chap').options.length + ' / ' + Q('#chap').value);
T.check('nothing marked', sel() === '', sel());
T.check('previous link', Q('#navTop a').getAttribute('href') === '#John/2/ASV' && Q('#navTop a').textContent === '« John 2', Q('#navTop a').outerHTML);
T.check('next link', QA('#navTop a')[1].getAttribute('href') === '#John/4/ASV', QA('#navTop a')[1].outerHTML);
T.check('links at the bottom too', QA('#navBottom a').length === 2);
''')

test('reader: verses from the address', '/reader.html#John/3/16-18,20/ASV', r'''
await ready('John 3');
T.check('16 to 18 and 20 marked', sel() === '16,17,18,20', sel());
var txt = [].map.call(QA('#text span.mkb-sel'), function (e) { return e.textContent; }).join(' ');
T.check('verse 16 text marked', txt.indexOf('God so loved') >= 0, txt.slice(0, 60));
T.check('verse 19 not marked', txt.indexOf('light is come') < 0);
T.check('title names the verses', document.title.indexOf('John 3:16-18,20') === 0, document.title);
''')

test('reader: picking verses', '/reader.html#John/3/ASV', r'''
await ready('John 3');
var pushed = history.length;
vn(5).click();
T.check('one verse', sel() === '5', sel());
T.check('address', location.hash === '#John/3/5/ASV', location.hash);
shiftClick(vn(7));
T.check('shift-click makes a range', sel() === '5,6,7', sel());
T.check('range in the address', location.hash === '#John/3/5-7/ASV', location.hash);
vn(7).click();
T.check('click again: just that one', sel() === '7', sel());
vn(7).click();
T.check('and again: cleared', sel() === '', sel());
T.check('chapter address', location.hash === '#John/3/ASV', location.hash);
T.check('clicks added no history entries', history.length === pushed, history.length + ' vs ' + pushed);
''')

test('reader: menus and the back button', '/reader.html#John/3/ASV', r'''
await ready('John 3');
Q('#book').value = String([].findIndex.call(Q('#book').options, function (o) { return o.textContent === 'James'; }));
Q('#book').dispatchEvent(new Event('change'));
await ready('James 1');
T.check('book James, chapter 1', location.hash === '#Jas/1/ASV', location.hash);
Q('#chap').value = '3';
Q('#chap').dispatchEvent(new Event('change'));
await ready('James 3');
T.check('chapter 3 in the address', location.hash === '#Jas/3/ASV', location.hash);
Q('#ver').value = 'engwebu2025eb';
Q('#ver').dispatchEvent(new Event('change'));
await T.until(function () { return /\(engwebu2025eb\)/.test(document.title) && heading() === 'James 3'; }, 'the WEBU');
T.check('version in the address', location.hash === '#Jas/3/engwebu2025eb', location.hash);
history.back();
await T.until(function () { return /\(ASV\)/.test(document.title) && heading() === 'James 3'; }, 'back to the ASV');
T.check('back button restores the version', Q('#ver').value === 'ASV' && location.hash === '#Jas/3/ASV', Q('#ver').value + ' ' + location.hash);
history.back();
await ready('James 1');
T.check('back again: James 1', location.hash === '#Jas/1/ASV', location.hash);
''')

test('reader: previous and next, and the ends of the Bible', '/reader.html#John/3/ASV', r'''
await ready('John 3');
QA('#navBottom a')[1].click();
await ready('John 4');
T.check('next opens John 4', location.hash === '#John/4/ASV', location.hash);
location.hash = '#Mal/4/ASV';
await ready('Malachi 4');
T.check('Malachi 4 is followed by Matthew 1', QA('#navTop a')[1].textContent === 'Matthew 1 »', QA('#navTop a')[1].textContent);
location.hash = '#Rev/22/ASV';
await ready('Revelation of John 22');
T.check('nothing after Revelation 22', QA('#navTop a').length === 1 && QA('#navTop a')[0].textContent.indexOf('«') === 0, QA('#navTop a').length);
location.hash = '#Gen/1/ASV';
await ready('Genesis 1');
T.check('nothing before Genesis 1', QA('#navTop a').length === 1 && QA('#navTop a')[0].textContent.indexOf('»') > 0, QA('#navTop a').length);
''')

test('reader: odd addresses', '/reader.html#xyz/9/ASV', r'''
await ready('John 3');
T.check('an unknown book falls back to John 3', /^John 3 /.test(document.title), document.title);
location.hash = '#John/99/ASV';
await ready('John 21');
T.check('a chapter past the end is the last chapter', heading() === 'John 21', heading());
location.hash = '#John/3/NoSuchVersion';
await T.until(function () { return heading() === 'John 3' && /\(ASV\)/.test(document.title); }, 'the default version');
T.check('an unknown version is the default', Q('#ver').value === 'ASV', Q('#ver').value);
''')

test('reader: quick clicks end on the last one', '/reader.html#John/3/ASV', r'''
await ready('John 3');
location.hash = '#John/4/ASV';
location.hash = '#John/5/ASV';
await ready('John 5');
await T.sleep(1500);
T.check('the last request wins', heading() === 'John 5' && /^John 5 /.test(document.title), heading() + ' / ' + document.title);
''')

test('reader: search', '/reader.html#John/3/ASV', r'''
await ready('John 3');
Q('#q').value = '"love one another"';
Q('#scope').value = 'nt';
Q('#searchform').requestSubmit();
await T.until(function () { return !Q('#results').hidden && QA('#results .hit').length; }, 'the hits');
T.check('hits found', QA('#results .hit').length >= 3, QA('#results .hit').length);
T.check('the place is written into the search text', Q('#q').value === '"love one another" in:nt', Q('#q').value);
T.check('a hit links to its verse', Q('#results .hit a').getAttribute('href') === '#John/13/34/ASV', Q('#results .hit a').getAttribute('href'));
T.check('words are marked', QA('#results mark.mkb-mark').length >= 3);
Q('#results .hit a').click();
await T.until(function () { return heading() === 'John 13' && sel() === '34'; }, 'John 13:34');
T.check('the hit opens the verse', document.title.indexOf('John 13:34') === 0, document.title);
Q('#q').value = 'zzzzqq';
Q('#searchform').requestSubmit();
await T.until(function () { return /No verse found/.test(Q('#results').textContent); }, 'the empty answer');
Q('#closeResults').click();
T.check('Close hides the list', Q('#results').hidden);
Q('#q').value = 'love';
Q('#scope').value = 'nt';
Q('#searchform').requestSubmit();
await T.until(function () { return QA('#results .hit').length === 25; }, 'a full page');
T.check('Next on the first page only', !Q('#nextHits').hidden && Q('#prevHits').hidden);
Q('#nextHits').click();
await T.until(function () { return /showing 26 to 50/.test(Q('#results').textContent); }, 'page 2');
T.check('Previous on page 2', !Q('#prevHits').hidden);
''')

test('reader: each version loads', '/reader.html#John/3/ASV', r'''
await ready('John 3');
var codes = [].map.call(Q('#ver').options, function (o) { return o.value; });
T.check('both versions are offered', codes.indexOf('ASV') >= 0 && codes.indexOf('engwebu2025eb') >= 0, codes.join());
location.hash = '#Ps/23/engwebu2025eb';
await T.until(function () { return heading() === 'Psalms 23' && /engwebu2025eb\)/.test(document.title); }, 'Psalms 23 in the WEBU');
T.check('verse numbers shown', QA('#text .mkb-vn').length === 6, QA('#text .mkb-vn').length);
''')

test('demo page', '/demo.html', r'''
await T.until(function () { return Q('#status.ok'); }, 'the green status box');
T.check('the status box lists the modules', /ASV/.test(Q('#status').textContent) && /engwebu2025eb/.test(Q('#status').textContent), Q('#status').textContent);
T.check('references were found', QA('a.mkb-link').length >= 2, QA('a.mkb-link').length);
Q('#tryform').requestSubmit();
await T.until(function () { return /Charity|love/.test(Q('#out').textContent); }, 'the passage');
Q('#searchform').requestSubmit();
await T.until(function () { return Q('#results .mkb-hit'); }, 'search hits');
T.check('search finds verses', QA('#results .mkb-hit').length > 0);
''')


class Site(http.server.BaseHTTPRequestHandler):
    probe = ''
    conf = ''

    def log_message(self, *a): pass

    def send(self, status, ctype, body, headers=()):
        self.send_response(status)
        self.send_header('Content-Type', ctype)
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'no-store')
        for k, v in headers: self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def cgi(self, u):
        env = dict(os.environ, REQUEST_METHOD='GET', QUERY_STRING=u.query, PATH_INFO=u.path[len('/cgi-bin/mkbible-web'):], MKBIBLE_WEB_CONF=Site.conf)
        out = subprocess.run([BIN], env=env, capture_output=True).stdout
        head, _, body = out.partition(b'\r\n\r\n')
        status, hs = 200, {}
        for l in head.split(b'\r\n'):
            k, _, v = l.partition(b': ')
            if k == b'Status': status = int(v.split()[0])
            elif k: hs[k.decode()] = v.decode()
        self.send(status, hs.get('Content-Type', 'text/plain'), body)

    def do_GET(self):
        u = urlsplit(self.path)
        p = unquote(u.path)
        if p.startswith('/cgi-bin/mkbible-web'): return self.cgi(u)
        f = os.path.normpath(os.path.join(WEB, p.lstrip('/')))
        if not f.startswith(WEB) or not os.path.isfile(f): return self.send(404, 'text/plain', b'not found')
        body = open(f, 'rb').read()
        ctype = mimetypes.guess_type(f)[0] or 'application/octet-stream'
        if f.endswith('.html') and Site.probe:
            code = '<script>' + HELPERS + '\n(async function () { try {\n' + Site.probe + '\n} catch (e) { T.check("the test ran to its end", false, e && e.message); }\nT.done(); })();</script></body>'
            body = body.decode('utf-8').replace('</body>', code, 1).encode('utf-8')
        if ctype.startswith('text/'): ctype += '; charset=utf-8'
        self.send(200, ctype, body)


def run_test(port, url, js):
    Site.probe = js
    args = [CHROME, '--headless=new', '--no-sandbox', '--disable-gpu', '--virtual-time-budget=90000', '--dump-dom', 'http://127.0.0.1:%d%s' % (port, url)]
    try:
        r = subprocess.run(args, capture_output=True, text=True, timeout=240)
    except subprocess.TimeoutExpired:
        return [{'name': 'the browser finished', 'ok': False, 'detail': 'timed out'}]
    m = re.search(r'<pre id="mkbtestresult"[^>]*>(.*?)</pre>', r.stdout, re.S)
    if not m: return [{'name': 'the test finished', 'ok': False, 'detail': 'no result'}]
    return json.loads(html.unescape(m.group(1)))


def main():
    if '--list' in sys.argv:
        for n, _, _ in TESTS: print(n)
        return 0
    if not CHROME: sys.exit('no Chrome or Chromium found (use --chrome PATH)')
    if not os.path.isfile(BIN): sys.exit('the program %s is not built (./build.sh), or give --bin PATH' % BIN)
    tmp = tempfile.mkdtemp(prefix='mkbweb')
    Site.conf = os.path.join(tmp, 'mkbible-web.conf')
    open(Site.conf, 'w').write(CONF)
    chk = subprocess.run([BIN, '--conf', Site.conf, '--check'], capture_output=True, text=True).stdout
    if 'problem' in chk: sys.exit('the Bible modules are not all here (%s):\n%s' % (SWORD, chk))
    srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Site)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    port = srv.server_address[1]
    only = opt('--only')
    failed = ran = 0
    for name, url, js in TESTS:
        if only and only.lower() not in name.lower(): continue
        ran += 1
        res = run_test(port, url, js)
        bad = [c for c in res if not c['ok']]
        failed += 1 if bad else 0
        print('%s  %s  (%d checks)' % ('FAIL' if bad else 'ok  ', name, len(res)))
        for c in bad: print('       - %s%s' % (c['name'], ': ' + c['detail'] if c['detail'] else ''))
    srv.shutdown()
    shutil.rmtree(tmp, ignore_errors=True)
    print('\n%d test(s), %d failed' % (ran, failed))
    return 1 if failed else 0


sys.exit(main())
