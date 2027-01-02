#!/usr/bin/env python3
"""Tests of the example pages in web/ (reader.html, mobile.html, demo.html) in a real (headless) browser.

  tools/test-web.py             run every test
  tools/test-web.py --list
  tools/test-web.py --only mobile     the tests whose name contains this (several of these can run at the same time)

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
# the Treasury of Scripture Knowledge (module TSK) for the cross references; without it those tests are skipped
TSK = next((d for d in (SWORD, '/usr/share/sword', os.path.expanduser('~/.cache/mkbible-docs/tsk')) if os.path.isfile(os.path.join(d, 'mods.d', 'tsk.conf'))), None)
XCONF = CONF + ('path = %s\nxrefs = TSK\n' % TSK if TSK else '')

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


def test(name, url, js, args=()): TESTS.append((name, url, js, args))      # args: more options for Chrome (window size, another browser's name)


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
Q('#ver').value = 'WEBU';
Q('#ver').dispatchEvent(new Event('change'));
await T.until(function () { return /\(WEBU\)/.test(document.title) && heading() === 'James 3'; }, 'the WEBU');
T.check('version in the address', location.hash === '#Jas/3/WEBU', location.hash);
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
T.check('both versions are offered', codes.join() === 'ASV,WEBU', codes.join());
var names = [].map.call(Q('#ver').options, function (o) { return o.textContent; }).join('|');
T.check('abbreviation and name', names === 'ASV - American Standard Version (1901)|WEBU - World English Bible Updated', names);
location.hash = '#Ps/23/engwebu2025eb';      /* the long name works in an address */
await T.until(function () { return heading() === 'Psalms 23' && /\(WEBU\)/.test(document.title); }, 'Psalms 23 in the WEBU');
T.check('chosen in the menu', Q('#ver').value === 'WEBU', Q('#ver').value);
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


# --- the mobile and e-reader reader ------------------------------------------------------------------------------------
KINDLE = ('--user-agent=Mozilla/5.0 (X11; Linux armv7l) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/75.0 Safari/537.36 Kindle/3.0', '--window-size=636,848')
PHONE = ('--window-size=500,844',)
MOB = r"""
var $ = function (i) { return document.getElementById(i); };
var M = {
  ready: async function () { await T.until(function () { return document.querySelector('#text .mkb-vn'); }, 'the chapter'); await T.sleep(500); },
  pg: function () { return $('pg').textContent; },
  pages: function () { return parseInt(M.pg().split(' of ')[1], 10); },
  row: function (re) { return Array.prototype.filter.call(document.querySelectorAll('#pBody .row'), function (x) { return re.test(x.textContent); })[0]; },
  vn: function (n) { return Array.prototype.filter.call(document.querySelectorAll('#text .mkb-vn'), function (x) { return parseInt(x.textContent, 10) === n; })[0]; },
  seen: function (e) { var a = e.getBoundingClientRect(), b = $('view').getBoundingClientRect(); return a.top >= b.top - 6 && a.bottom <= b.bottom + 6; },
  saved: function () { return JSON.parse(localStorage.getItem('mkbm')); },
  panel: async function (id) { $(id).click(); await T.sleep(60); $('pClose').click(); await T.sleep(250); },
  /* answers /plan requests itself: f(url) gives [status, text] */
  plan: function (f) {
    var Real = window.XMLHttpRequest;
    window.XMLHttpRequest = function () {
      var x = new Real(), me = this, url = '';
      me.open = function (m, u, a) { url = u; x.open(m, u, a); };
      me.send = function () {
        if (url.indexOf('/plan?') >= 0) { var r = f(url); setTimeout(function () { me.readyState = 4; me.status = r[0]; me.responseText = r[1]; me.onreadystatechange(); }, 10); return; }
        x.onreadystatechange = function () { me.readyState = x.readyState; if (x.readyState === 4) { me.status = x.status; me.responseText = x.responseText; } me.onreadystatechange(); };
        x.send(null);
      };
    };
  },
  even: async function () { $('bRef').click(); $('bPlan').click(); M.row(/even days/).click(); await T.sleep(400); },
  day: async function (n) { $('plDay').value = String(n); $('plGo').click(); await T.sleep(400); },
  list: function () { return Array.prototype.map.call($('plList').children, function (x) { return x.textContent; }).join(' | '); }
};
await M.ready();
"""

KEEP = r"""
var n = M.pages(), bad = [], i, a;
T.check('several pages', n > 3, M.pg());
for (i = 1; i < n; i++) {
  $('bNext').click(); a = M.pg();
  if (a.indexOf('Page ' + (i + 1) + ' ') !== 0) bad.push('expected page ' + (i + 1) + ', got ' + a);
  await M.panel(i % 2 ? 'bRef' : 'bSet');
  if (M.pg() !== a) { bad.push(a + ' became ' + M.pg()); break; }
}
T.check('every page stays after a panel', bad.length === 0, bad.join('; '));
"""
test('mobile, e-ink: closing a panel keeps the page (long chapter)', '/mobile.html#Psalms/119/1/WEBU', MOB + KEEP, KINDLE)
test('mobile, e-ink: closing a panel keeps the page (long verses)', '/mobile.html#Romans/9/1/WEBU', MOB + KEEP, KINDLE)
test('mobile, e-ink: closing a panel keeps the page (large text)', '/mobile.html#Esther/8/1/WEBU', MOB + r"""
$('bSet').click(); for (var k = 0; k < 4; k++) Array.prototype.filter.call(document.querySelectorAll('#pBody .ch'), function (x) { return x.textContent === 'A+'; })[0].click();
$('pClose').click(); await T.sleep(300);
""" + KEEP, KINDLE)

test('mobile, e-ink: a new visit opens the same page', '/mobile.html#Romans/9/1/WEBU', MOB + r"""
/* this script runs again after the reload: the second time it compares */
var was = sessionStorage.getItem('was');
if (!was) {
  $('bNext').click(); $('bNext').click(); $('bNext').click(); $('bNext').click();
  sessionStorage.setItem('was', M.pg()); location.reload(); await new Promise(function () { });
}
T.check('not the first page', !/^Page 1 /.test(was), was);
T.check('the same page', M.pg() === was, was + ' became ' + M.pg());
""", KINDLE)

test('mobile, e-ink: the address of a verse shows it and keeps it', '/mobile.html#Romans/9/20/WEBU', MOB + r"""
T.check('verse 20 is on the page', M.seen(M.vn(20)));
T.check('the address still says 20', location.hash === '#Romans/9/20/WEBU', location.hash);
await M.panel('bRef');
T.check('also after a panel', M.seen(M.vn(20)) && location.hash === '#Romans/9/20/WEBU', location.hash);
""", KINDLE)

test('mobile, phone: closing a panel keeps the place', '/mobile.html#Romans/9/1/WEBU', MOB + r"""
var bad = [], y, a;
for (y = 100; y < 1000; y += 130) {
  $('view').scrollTop = y; $('view').dispatchEvent(new Event('scroll')); await T.sleep(600);
  a = $('view').scrollTop; await M.panel('bRef'); await T.sleep(500);
  if (Math.abs($('view').scrollTop - a) > 2) bad.push(a + ' became ' + $('view').scrollTop);
}
T.check('the text does not move', bad.length === 0, bad.join('; '));
$('view').scrollTop = 500; $('view').dispatchEvent(new Event('scroll'));      /* and when the panel is opened at once and stays open a while */
$('bRef').click(); $('view').dispatchEvent(new Event('scroll')); await T.sleep(900); $('pClose').click(); await T.sleep(600);
T.check('scrolled just before the panel opened', Math.abs($('view').scrollTop - 500) <= 2, $('view').scrollTop);
location.hash = '#John/13/34/WEBU'; await T.until(function () { return $('bRef').textContent === 'John 13'; }, 'John 13'); await M.ready();
$('view').dispatchEvent(new Event('scroll')); await T.sleep(600);
T.check('a verse near the end of a chapter stays the place', location.hash === '#John/13/34/WEBU' && M.seen(M.vn(34)), location.hash);
""", PHONE)

PART = r"""
M.plan(function () { return [200, JSON.stringify({ readings: [{ book: 'Psalms', chapter: 68, verse_from: 11, verse_to: 20 }, { book: 'Psalms', chapter: 69 }] })]; });
await M.even();
M.row(/Psalms 68/).click(); await T.until(function () { return /Psalms 68/.test($('bRef').textContent) && M.vn(11); }, 'Psalm 68'); await T.sleep(400);
var m = $('rdEnd');
T.check('the end is marked', m && /verse 20/.test(m.textContent), m && m.textContent);
T.check('after verse 20', m && (M.vn(20).compareDocumentPosition(m) & 4));
T.check('before verse 21', m && (m.compareDocumentPosition(M.vn(21)) & 4));
T.check('opens at verse 11', M.seen(M.vn(11)));
M.vn(20).click(); $('vmH2').click(); $('pClose').click(); await T.sleep(300);
T.check('one mark after highlighting verse 20, not highlighted itself', document.querySelectorAll('#rdEnd').length === 1 && !$('rdEnd').querySelector('.hl'));
T.check('verse 20 is highlighted', document.querySelectorAll('#text .hl2').length > 0);
"""
test('mobile, e-ink: the end of a plan reading inside a chapter', '/mobile.html#John/3/1/WEBU', MOB + PART + r"""
var lh = parseFloat(getComputedStyle($('text')).lineHeight);
T.check('the mark is one line high', Math.abs($('rdEnd').offsetHeight - lh) < 0.5, $('rdEnd').offsetHeight + ' ' + lh);
$('bRef').click(); $('bPlan').click(); await T.sleep(300); $('plTick').click(); $('pClose').click(); await T.sleep(300);
T.check('gone when the day is ticked', !$('rdEnd'));
""", KINDLE)
test('mobile, phone: the end of a plan reading, then a whole chapter', '/mobile.html#John/3/1/WEBU', MOB + PART + r"""
$('bRef').click(); $('bPlan').click(); await T.sleep(300); M.row(/Psalms 69/).click();
await T.until(function () { return /Psalms 69/.test($('bRef').textContent) && M.vn(2); }, 'Psalm 69');
T.check('no mark in a whole chapter', !$('rdEnd'));
""", PHONE)

test('mobile: even-days plan, a server without it', '/mobile.html#John/3/1/WEBU', MOB + r"""
var asked = 0;
M.plan(function () { asked++; return [404, '{"error":"unknown plan (see /plans)"}']; });
await M.even();
T.check('worked out here', /^Genesis 1 \| Genesis 2/.test(M.list()), M.list());
T.check('remembered', M.saved().st.psrc === 'local', M.saved().st.psrc);
var n = asked; M.plan(function () { asked++; return [200, JSON.stringify({ readings: [{ book: 'Jude', chapter: 1 }] })]; });
await M.day(2);
T.check('the days do not change when the server gets the plan later', asked === n && /^Genesis/.test(M.list()), M.list());
""", PHONE)
test('mobile: even-days plan, a server error is not a reason to cut it differently', '/mobile.html#John/3/1/WEBU', MOB + r"""
var mode = 'ok';
M.plan(function () { return mode === 'ok' ? [200, JSON.stringify({ readings: [{ book: 'Jude', chapter: 1 }] })] : mode === 'down' ? [0, ''] : mode === 'busy' ? [503, '{"error":"plan cache not ready"}'] : [404, '{"error":"unknown plan (see /plans)"}']; });
await M.even();
T.check('the days of the server', M.list() === 'Jude 1', M.list());
T.check('remembered', M.saved().st.psrc === 'server', M.saved().st.psrc);
mode = 'down'; await M.day(2); T.check('no connection: says so', /No connection.*Try again/.test(M.list()), M.list());
mode = 'busy'; await M.day(3); T.check('not ready: says so', /not ready.*Try again/.test(M.list()), M.list());
mode = 'gone'; await M.day(4); T.check('no longer offered: says so', /unknown plan/.test(M.list()), M.list());
mode = 'ok'; M.row(/Try again/).click(); await T.sleep(300); T.check('Try again works', M.list() === 'Jude 1', M.list());
""", PHONE)

test('mobile: what is kept and sent is said as it is', '/mobile.html#John/3/1/WEBU', MOB + r"""
$('bSet').click();
T.check('no claim that nothing is sent', !/nothing is sent/.test($('pBody').textContent));
T.check('cookies are mentioned', /cookies/.test($('pBody').textContent));
""", PHONE)

test('mobile: the versions of the server', '/mobile.html#John/3/16/engwebu2025eb', MOB + r"""
T.check('a full module name in the address, the short one shown', $('bVer').textContent === 'WEBU' && /\/WEBU$/.test(location.hash), $('bVer').textContent + ' ' + location.hash);
$('bVer').click();
var v = [].map.call(document.querySelectorAll('#pBody .row'), function (x) { return x.getAttribute('data-code'); }).join();
T.check('both offered', v === 'ASV,WEBU', v);
M.row(/American/).click(); await T.until(function () { return $('bVer').textContent === 'ASV'; }, 'ASV'); await M.ready();
T.check('the place stays', location.hash === '#John/3/16/ASV', location.hash);
""", PHONE)
test('mobile: first visit', '/mobile.html', MOB + r"""
T.check('the default of the server, Genesis 1', $('bVer').textContent === 'ASV' && $('bRef').textContent === 'Genesis 1', $('bVer').textContent + ' ' + $('bRef').textContent);
""", PHONE)
test('mobile: a plan keeps the version it was started in', '/mobile.html#John/3/1/WEBU', MOB + r"""
var urls = [];
M.plan(function (u) { urls.push(u); return [200, JSON.stringify({ readings: [{ book: 'Jude', chapter: 1 }] })]; });
await M.even(); $('pClose').click(); await T.sleep(300);
$('bVer').click(); M.row(/American/).click(); await T.until(function () { return $('bVer').textContent === 'ASV'; }, 'ASV'); await M.ready();
$('bRef').click(); $('bPlan').click(); await T.sleep(300); await M.day(2);
T.check('always the WEBU', urls.length > 1 && urls.every(function (u) { return /v=WEBU&/.test(u); }), urls.join(' '));
""", PHONE)
test('mobile, phone: a long name of a book is abbreviated where it does not fit', '/mobile.html#1 Thessalonians/5/1/WEBU', MOB + r"""
var b = $('bRef'), n = ['1 Thessalonians', 'Song of Solomon', '2 Chronicles', 'Psalms', 'John'], c = [5, 8, 36, 119, 3], a = ['1 Thess 5', 'Song 8', '2 Chr 36', 'Ps 119', 'John 3'], i;
T.check('wide enough: the whole name', b.textContent === '1 Thessalonians 5', b.textContent);
$('app').style.width = '390px'; $('app').style.right = 'auto';
for (i = 0; i < n.length; i++) {
  location.hash = '#' + n[i] + '/' + c[i] + '/1/WEBU'; await T.until(function () { return b.textContent === a[i] && document.querySelector('#text .mkb-vn'); }, a[i]); await T.sleep(300);
  T.check(n[i], b.scrollWidth <= b.clientWidth && b.getAttribute('aria-label') === n[i] + ' ' + c[i], b.scrollWidth + ' ' + b.clientWidth + ' ' + getComputedStyle(b).fontSize);
}
""", PHONE)
test('mobile, e-ink: the bars in a browser without flexbox (Paperwhite)', '/mobile.html?noflex#Genesis/1/1/WEBU', MOB + r"""
function gap(a, b) { var r = document.createRange(); r.selectNodeContents($(a)); return Math.round($(b).getBoundingClientRect().left - r.getBoundingClientRect().right); }
function right(i) { return Math.round($('app').getBoundingClientRect().right - $(i).getBoundingClientRect().right); }
T.check('no flexbox here', getComputedStyle($('top')).display === 'block', getComputedStyle($('top')).display);
T.check('the page number and Next', gap('pg', 'bNext') >= 6 && right('bNext') <= 12, gap('pg', 'bNext') + ' ' + right('bNext')); T.check('the top bar goes to the right edge', right('bSet') <= 12, right('bSet'));
$('bFind').click(); await T.sleep(100); T.check('the title and Close', gap('pTitle', 'pClose') > 100, gap('pTitle', 'pClose')); T.check('Up and Down fill the bar', $('pUp').offsetWidth > 200 && $('pDown').offsetTop === $('pUp').offsetTop, $('pUp').offsetWidth); $('pClose').click(); await T.sleep(300);
T.check('one line', $('bNext').offsetTop === $('bPrev').offsetTop && $('bSet').offsetTop === $('bRef').offsetTop && $('bRef').textContent === 'Genesis 1');
""", KINDLE)
test('mobile, phone: nothing in the bars is cut off', '/mobile.html#John/3/1/WEBU', MOB + r"""
var w = [480, 412, 390, 360, 320], i, f, d, e;
for (i = 0; i < w.length; i++) {
  f = document.createElement('iframe'); f.style.cssText = 'position:fixed;left:0;top:0;border:0;width:' + w[i] + 'px;height:700px'; f.src = '/mobile.html?' + w[i] + '#Psalms/119/1/WEBU'; document.body.appendChild(f);
  await T.until(function () { return f.contentDocument && f.contentDocument.querySelector('#text .mkb-vn'); }, w[i] + ' wide'); await T.sleep(300); d = f.contentDocument;
  T.check(w[i] + ': the chapter', d.getElementById('pg').textContent === 'Chapter 119 of 150' && d.getElementById('pg').offsetHeight < 60);
  e = ['bRef', 'bVer', 'bFind', 'bSet', 'bPrev', 'pg', 'bNext'].filter(function (n) { var x = d.getElementById(n); return x.scrollWidth > x.clientWidth; });
  T.check(w[i] + ': all of it', e.length === 0, e.map(function (n) { var x = d.getElementById(n); return n + ' ' + x.scrollWidth + '>' + x.clientWidth; }).join(', '));
  document.body.removeChild(f);
}
""", PHONE)
test('mobile: the same place on another page', '/mobile.html?other#1 Samuel/3/10/WEBU', MOB + r"""
$('bSet').click(); var r = $('bOther');
T.check('the row', r && /^Open on the Bible page1 Samuel 3$/.test(r.textContent), r && r.textContent);
r.click(); await T.sleep(200); T.check('book, chapter, verse, version', location.hash === '#other-1sam-3-10-WEBU', location.hash);
""", PHONE)
test('mobile: no other page without the setting', '/mobile.html#John/3/1/WEBU', MOB + r"""
$('bSet').click(); T.check('no row', !$('bOther') && $('pBody').textContent.length > 100);
""", PHONE)
test('mobile: search', '/mobile.html#John/3/1/ASV', MOB + r"""
$('bFind').click(); $('sq').value = '"love one another"'; $('sGo').click();
await T.until(function () { return document.querySelector('#pBody .hit'); }, 'hits');
var h = document.querySelector('#pBody .hit b').textContent; document.querySelector('#pBody .hit').click();
await T.until(function () { return h.indexOf($('bRef').textContent + ':') === 0; }, 'the hit opens'); await M.ready();
T.check('the verse in the address', location.hash.split('/')[2] === h.split(':')[1], h + ' ' + location.hash);
""", PHONE)

XR = r"""
var X = {
  menu: async function (n) { M.vn(n).click(); await T.until(function () { return $('vmCompare'); }, 'the menu of the verse'); return await T.until(function () { return $('vmXref'); }, 'the row of the cross references'); },
  groups: async function (n) { (await X.menu(n)).click(); await T.until(function () { return document.querySelector('#pBody .xg'); }, 'the groups'); },
  open: async function (i) { document.querySelectorAll('#pBody .xg')[i].click(); await T.until(function () { return $('xAll'); }, 'the places'); },
  go: async function (i, ref) { document.querySelectorAll('#pBody .hit')[i].click(); await T.until(function () { return $('bRef').textContent === ref && document.querySelector('#text .mkb-vn'); }, ref); await T.sleep(500); },
  bar: function () { return $('bk').offsetHeight > 0 ? $('bkGo').textContent : ''; },
  fits: function () { var k = $('bk').getBoundingClientRect(), v = $('view').getBoundingClientRect(), a = $('bPrev').getBoundingClientRect(); return v.top >= k.bottom - 1 && v.bottom <= a.top + 1; }
};
"""
WAY = r"""
var start = $('view').scrollTop, startPg = M.pg(), startHash = location.hash;
await X.groups(16);
T.check('the groups', Array.prototype.map.call(document.querySelectorAll('.xg'), function (x) { return x.textContent; }).join('|') === 'God7 places|gave6 places|that whosoever4 places', $('pBody').textContent);
await X.open(1);
T.check('the places with their text', document.querySelectorAll('.hit').length === 6 && /^Genesis 22:12.*your only son/.test(document.querySelectorAll('.hit')[2].textContent), $('pBody').textContent);
await X.go(2, 'Genesis 22');
T.check('opens at the verse', M.seen(M.vn(12)) && location.hash === '#Genesis/22/12/WEBU', location.hash);
T.check('the way back is shown', /John 3:16/.test(X.bar()), X.bar()); T.check('the text is between the bars', X.fits());
$('bkList').click(); await T.until(function () { return $('xAll'); }, 'the list again');
$('pClose').click(); await T.sleep(300); T.check('closing the list stays', $('bRef').textContent === 'Genesis 22' && M.seen(M.vn(12)));
$('bkList').click(); await T.until(function () { return $('xAll'); }, 'the list again'); await X.go(0, 'John 1');
T.check('another place, the same way back', /John 3:16/.test(X.bar()) && M.seen(M.vn(14)));
await X.groups(14); await X.open(0); var h = document.querySelector('.hit b').textContent; await X.go(0, h.replace(/:.*/, ''));
T.check('a place of a place', /John 1:14/.test(X.bar()), X.bar());
$('bkGo').click(); await T.until(function () { return $('bRef').textContent === 'John 1' && M.vn(14); }, 'John 1'); await T.sleep(500);
T.check('one step back', /John 3:16/.test(X.bar()), X.bar());
$('bkGo').click(); await T.until(function () { return $('bRef').textContent === 'John 3' && M.vn(16); }, 'John 3'); await T.sleep(700);
T.check('back where the reader was', M.pg() === startPg && Math.abs($('view').scrollTop - start) <= 6 && location.hash === startHash, [startPg, M.pg(), start, $('view').scrollTop, startHash, location.hash].join(' '));
T.check('the bar is gone', X.bar() === '');
"""
test('mobile, e-ink: cross references and the way back', '/mobile.html#John/3/16/WEBU', MOB + XR + WAY, KINDLE)
test('mobile, phone: cross references and the way back', '/mobile.html#John/3/16/WEBU', MOB + XR + WAY, PHONE)
test('mobile: cross references, a long list', '/mobile.html#Romans/8/28/WEBU', MOB + XR + r"""
await X.groups(28);
var g = document.querySelectorAll('.xg'), big = 0, n = 0, i, seen = {}, more;
for (i = 0; i < g.length; i++) if (parseInt(g[i].querySelector('b').textContent, 10) > n) { big = i; n = parseInt(g[i].querySelector('b').textContent, 10); }
T.check('a group of more than ten', n > 10, n);
await X.open(big);
for (i = 0; i < 9; i++) {
  document.querySelectorAll('.hit b').forEach(function (b) { seen[b.textContent + i] = 1; });
  more = $('xMore'); if (!more) break; more.click(); await T.sleep(400);
}
T.check('all of them, ten at a time', Object.keys(seen).length === n && i === Math.ceil(n / 10) - 1, Object.keys(seen).length + ' of ' + n + ', ' + i);
$('xPrev').click(); await T.sleep(300); T.check('earlier ones', !!$('xMore'));
var w = $('xFind').querySelector('b').textContent; $('xFind').click();
await T.until(function () { return $('pTitle').textContent === 'Results' && !/Searching/.test($('pBody').textContent); }, 'a search'); T.check('searches for the words', w.length > 1 && !/Error/.test($('pBody').textContent), $('pBody').textContent.substring(0, 200));
$('pClose').click(); await T.sleep(300); T.check('closing leaves the reader there', location.hash === '#Romans/8/28/WEBU', location.hash);
""", PHONE)
test('mobile: cross references, leaving the trail', '/mobile.html#John/3/16/WEBU', MOB + XR + r"""
await X.groups(16); await X.open(1); await X.go(2, 'Genesis 22');
$('bkX').click(); await T.sleep(300); T.check('x stays in the place', X.bar() === '' && $('bRef').textContent === 'Genesis 22' && M.seen(M.vn(12)));
await X.groups(12); await X.open(0); var h = document.querySelector('.hit b').textContent; await X.go(0, h.replace(/:.*/, '')); T.check('a new trail', /Genesis 22:12/.test(X.bar()), X.bar());
location.hash = '#Mark/1/1/WEBU'; await T.until(function () { return $('bRef').textContent === 'Mark 1' && M.vn(1); }, 'Mark 1'); await T.sleep(300);
T.check('another address ends the trail', X.bar() === '');
""", PHONE)
test('mobile: a verse with no cross references', '/mobile.html#Revelation/22/21/WEBU', MOB + XR + r"""
M.vn(21).click(); await T.sleep(1200); T.check('the menu without the row', $('vmCompare') && !$('vmXref'));
""", KINDLE)
test('mobile: a server without cross references', '/mobile.html#John/3/16/WEBU', MOB + XR + r"""
M.vn(16).click(); await T.sleep(1200); T.check('the menu without the row', $('vmCompare') && !$('vmXref'), $('pBody').textContent);
""", PHONE)
test('server: /xrefs, cross references as JSON', '/mobile.html#John/3/16/WEBU', r"""
async function q(s) { var r = await fetch('/cgi-bin/mkbible-web/xrefs?' + s); return [r.status, await r.json()]; }
var a = await q('ref=John+3:16&v=WEBU');
T.check('groups', a[0] === 200 && a[1].total === 17 && a[1].groups.length === 3 && a[1].groups[0].refs.length === 7 && !('text' in a[1].groups[0].refs[0]), JSON.stringify(a).substring(0, 300));
a = await q('ref=John+3:16&v=WEBU&group=1&offset=2&limit=2'); var x = a[1].groups[0];
T.check('a part of a group, with text', x.count === 7 && x.refs.length === 2 && x.refs[0].ref === '2 Corinthians 5:19-21' && x.refs[0].text.length > 50, JSON.stringify(x));
T.check('at most 25', (await q('ref=Rom+8:28&group=1&limit=9999'))[1].groups[0].refs.length <= 25);
T.check('none', (await q('ref=Rev+22:21'))[1].total === 0);
for (const [s, st] of [['ref=John+3', 400], ['ref=John+3:16-17', 400], ['', 400], ['ref=John+3:16&group=0', 400], ['ref=John+3:16&group=x', 400], ['ref=John+3:16&group=99', 404], ['ref=John+3:16&v=TSK', 404], ['ref=Nobook+1:1', 400]])
  T.check(s, (a = await q(s))[0] === st, a[0]);
""")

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
        if u.query == 'other': body = body.replace(b"  server: '/cgi-bin/mkbible-web' ", b"  otherPage: { name: 'Bible page', address: function (b, c, v, r) { return '#other-' + [b, c, v, r].join('-'); } }, server: '/cgi-bin/mkbible-web' ")
        if u.query == 'noflex': body = re.sub(rb'display:-webkit-flex;|display:flex;|-webkit-flex:1;|(?<![-\w])flex:1;', b'', body)
        if f.endswith('.html') and Site.probe:
            code = '<script>' + HELPERS + '\n(async function () { try {\n' + Site.probe + '\n} catch (e) { T.check("the test ran to its end", false, e && e.message); }\nT.done(); })();</script></body>'
            body = body.decode('utf-8').replace('</body>', code, 1).encode('utf-8')
        if ctype.startswith('text/'): ctype += '; charset=utf-8'
        self.send(200, ctype, body)


def run_test(port, url, js, more=()):
    Site.probe = js
    args = [CHROME, '--headless=new', *more, '--no-sandbox', '--disable-gpu', '--virtual-time-budget=90000', '--dump-dom', 'http://127.0.0.1:%d%s' % (port, url)]
    try:
        r = subprocess.run(args, capture_output=True, text=True, timeout=240)
    except subprocess.TimeoutExpired:
        return [{'name': 'the browser finished', 'ok': False, 'detail': 'timed out'}]
    m = re.search(r'<pre id="mkbtestresult"[^>]*>(.*?)</pre>', r.stdout, re.S)
    if not m: return [{'name': 'the test finished', 'ok': False, 'detail': 'no result'}]
    return json.loads(html.unescape(m.group(1)))


def main():
    if '--list' in sys.argv:
        for n, *_ in TESTS: print(n)
        return 0
    if not CHROME: sys.exit('no Chrome or Chromium found (use --chrome PATH)')
    if not os.path.isfile(BIN): sys.exit('the program %s is not built (./build.sh), or give --bin PATH' % BIN)
    tmp = tempfile.mkdtemp(prefix='mkbweb')
    Site.conf = os.path.join(tmp, 'mkbible-web.conf')
    open(Site.conf, 'w').write(XCONF)
    chk = subprocess.run([BIN, '--conf', Site.conf, '--check'], capture_output=True, text=True).stdout
    if 'problem' in chk: sys.exit('the Bible modules are not all here (%s):\n%s' % (SWORD, chk))
    srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Site)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    port = srv.server_address[1]
    only = opt('--only')
    failed = ran = 0
    for name, url, js, more in TESTS:
        if only and only.lower() not in name.lower(): continue
        if 'cross references' in name and not TSK: print('skip  %s (no module TSK)' % name); continue
        open(Site.conf, 'w').write(CONF if 'without cross references' in name else XCONF)
        ran += 1
        res = run_test(port, url, js, more)
        bad = [c for c in res if not c['ok']]
        failed += 1 if bad else 0
        print('%s  %s  (%d checks)' % ('FAIL' if bad else 'ok  ', name, len(res)))
        for c in bad: print('       - %s%s' % (c['name'], ': ' + c['detail'] if c['detail'] else ''))
    srv.shutdown()
    shutil.rmtree(tmp, ignore_errors=True)
    print('\n%d test(s), %d failed' % (ran, failed))
    return 1 if failed else 0


sys.exit(main())
