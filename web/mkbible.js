/*  mkbible.js - verses on hover for any web page, served by mkbible-web.

    <script src="/mkbible.js" data-server="/cgi-bin/mkbible-web" data-version="KJV" data-detect="1" defer></script>

    data-server    URL of the mkbible-web CGI program (required)
    data-version   the module used when a reference names none (default: the server's default)
    data-detect    "1": find references such as "John 3:16" or "Rom 8:28-30 (ASV)" in the page text and make them hoverable
    data-root      CSS selector of the part of the page to scan (default: body)
    data-book      the book the page is about, e.g. "1 Timothy": then 1:3-7 and 3:16 (without a book name) are found too
    data-chapter   with data-book: the chapter the page is about, so that v3, vv. 9,10 and verses 4-6 are found as well
    data-skip      CSS selector of parts to leave alone (default: a, code, pre, script, style, textarea, input, select)
    data-skip-headings  "1": also leave the headings (h1 to h6) alone; by default references in headings are found
    data-notes     "1": show footnote marks in the popup (default off)
    data-xrefs     "1": a cross-reference mark (class mkb-xref, as mkbible-web writes it) opens a small popup on hover, tap, click or
                   focus; every reference in it is a real link, so it can be opened in another tab
    data-link      where such a link, and a reference found by data-detect, leads: a template with %r (the reference, URL-encoded) and
                   %v (the version).  A page may instead define  window.mkbLink = function (p, ref, version) { return url; }  where
                   p = { book: 1..66, chapter: 3, verses: "16-18" }  (verses may be empty).  Without either there are no links.
    data-strongs   "1": hovering over (or tapping) a word marked with a Strong's number (class mkb-strong, as mkbible-web
                   writes it when strongs is on) shows the dictionary entry; the server needs strongs_greek / strongs_hebrew

    A reference of your own: <span data-ref="John 3:16" data-version="ASV">...</span> (any element, or a link).
    Hover (or tap, or focus) shows the passage; Escape or a click elsewhere closes it.  Plain JavaScript, no libraries. */
(function () {
  'use strict';
  var script = document.currentScript || (function () { var s = document.getElementsByTagName('script'); return s[s.length - 1]; })();
  var server = script.getAttribute('data-server');
  if (!server) { console.warn('mkbible.js: data-server is missing'); return; }
  var defVersion = script.getAttribute('data-version') || '';
  var showNotes = script.getAttribute('data-notes') === '1';
  var cache = {};
  var tip = null, tipFor = null, tipSticky = false, showTimer = null, hideTimer = null;

  var BOOKS = [
    'Genesis|Gen|Ge|Gn', 'Exodus|Exod|Exo|Ex', 'Leviticus|Lev|Le|Lv', 'Numbers|Num|Nu|Nm', 'Deuteronomy|Deut|Dt|De',
    'Joshua|Josh|Jos', 'Judges|Judg|Jdg', 'Ruth|Ru', '1 Samuel|1 Sam|1 Sa|1Sam|I Samuel|First Samuel', '2 Samuel|2 Sam|2 Sa|2Sam|II Samuel|Second Samuel',
    '1 Kings|1 Kgs|1 Ki|1Kgs|I Kings|First Kings', '2 Kings|2 Kgs|2 Ki|2Kgs|II Kings|Second Kings',
    '1 Chronicles|1 Chron|1 Chr|1Chr|I Chronicles|First Chronicles', '2 Chronicles|2 Chron|2 Chr|2Chr|II Chronicles|Second Chronicles',
    'Ezra', 'Nehemiah|Neh', 'Esther|Esth|Est', 'Job', 'Psalms|Psalm|Psa|Ps|Pss', 'Proverbs|Prov|Pro|Pr', 'Ecclesiastes|Eccl|Ecc|Eccles',
    'Song of Solomon|Song of Songs|Song|SOS|Canticles', 'Isaiah|Isa', 'Jeremiah|Jer', 'Lamentations|Lam', 'Ezekiel|Ezek|Eze',
    'Daniel|Dan', 'Hosea|Hos', 'Joel', 'Amos', 'Obadiah|Obad|Ob', 'Jonah|Jon', 'Micah|Mic', 'Nahum|Nah', 'Habakkuk|Hab', 'Zephaniah|Zeph|Zep',
    'Haggai|Hag', 'Zechariah|Zech|Zec', 'Malachi|Mal', 'Matthew|Matt|Mt', 'Mark|Mk', 'Luke|Lk', 'John|Jn', 'Acts|Ac', 'Romans|Rom|Ro',
    '1 Corinthians|1 Cor|1 Co|1Cor|I Corinthians|First Corinthians', '2 Corinthians|2 Cor|2 Co|2Cor|II Corinthians|Second Corinthians',
    'Galatians|Gal', 'Ephesians|Eph', 'Philippians|Phil|Php', 'Colossians|Col', '1 Thessalonians|1 Thess|1 Th|1Thess|I Thessalonians|First Thessalonians',
    '2 Thessalonians|2 Thess|2 Th|2Thess|II Thessalonians|Second Thessalonians', '1 Timothy|1 Tim|1 Ti|1Tim|I Timothy|First Timothy',
    '2 Timothy|2 Tim|2 Ti|2Tim|II Timothy|Second Timothy', 'Titus|Tit', 'Philemon|Phlm|Phm', 'Hebrews|Heb', 'James|Jas|Jm',
    '1 Peter|1 Pet|1 Pe|1Pet|I Peter|First Peter', '2 Peter|2 Pet|2 Pe|2Pet|II Peter|Second Peter',
    '1 John|1 Jn|1Jn|I John|First John', '2 John|2 Jn|2Jn|II John|Second John', '3 John|3 Jn|3Jn|III John|Third John', 'Jude', 'Revelation|Rev|Re|Revelations'
  ];

  function esc(s) { return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); }
  var names = [];
  BOOKS.forEach(function (b) { b.split('|').forEach(function (n) { names.push(n); }); });
  names.sort(function (a, b) { return b.length - a.length; });
  var bookRe = names.map(function (n) { return esc(n).replace(/ /g, '\\s?'); }).join('|');
  var num = '\\d{1,3}';
  var refRe = new RegExp('\\b(?:' + bookRe + ')\\.?\\s?' + num + '(?::' + num +
    '(?:\\s?[-–]\\s?' + num + '(?::' + num + ')?)?(?:\\s?,\\s?' + num + '(?:\\s?[-–]\\s?' + num + ')?)*)?' +
    '(?:\\s?\\(([A-Za-z][A-Za-z0-9]{1,14})\\))?', 'g');

  // the number of a book (1 Genesis ... 66 Revelation) by any of its names
  var nameKey = names.map(function (n) { return n.toLowerCase().replace(/[\s.]/g, ''); });
  var nameBook = {};
  BOOKS.forEach(function (b, i) { b.split('|').forEach(function (n) { nameBook[n.toLowerCase().replace(/[\s.]/g, '')] = i + 1; }); });

  // "Is. 61:2, 3" -> { book: 23, chapter: 61, verses: "2,3" };  a range into the next chapter ("6:31-7:20") runs to the end of the chapter
  function parseRef(text) {
    var key = text.replace(/\s?\([^)]*\)$/, '').replace(/[\u2013\u2014]/g, '-').toLowerCase().replace(/[\s.]/g, '');
    for (var i = 0; i < nameKey.length; i++) {
      var nk = nameKey[i];
      if (key.indexOf(nk) !== 0 || !/\d/.test(key.charAt(nk.length))) continue;
      var m = /^(\d{1,3})(?::(.*))?$/.exec(key.slice(nk.length));
      if (!m) return null;
      var verses = [];
      (m[2] || '').split(',').forEach(function (seg) {
        seg = seg.replace(/^(\d+)-\d+:\d+$/, '$1-200');
        if (/^\d+(-\d+)?$/.test(seg)) verses.push(seg);
      });
      return { book: nameBook[nk], chapter: parseInt(m[1], 10), verses: verses.join(',') };
    }
    return null;
  }

  function linkFor(ref, ver) {
    var v = ver || defVersion;
    if (typeof window.mkbLink === 'function') {
      var p = parseRef(ref);
      var u = p && window.mkbLink(p, ref, v);
      if (u) return u;
    }
    var tpl = script.getAttribute('data-link');
    return tpl ? tpl.replace('%r', encodeURIComponent(ref)).replace('%v', encodeURIComponent(v)) : '';
  }

  function escHtml(t) { return t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;'); }

  // the text of a cross-reference note with its references as links;  "Is. 57:15; 66:2": the second one is in Isaiah too
  function xrefHtml(text) {
    var items = [], m, i;
    refRe.lastIndex = 0;
    while ((m = refRe.exec(text))) {
      var ver = m[1] || '';
      items.push({ start: m.index, end: m.index + m[0].length, shown: m[0], ref: ver ? m[0].replace(/\s?\([^)]*\)$/, '') : m[0], ver: ver });
    }
    if (items.length) {
      var full = items.slice();
      bareRe.lastIndex = 0;
      while ((m = bareRe.exec(text))) {
        var at = m.index, prev = null;
        for (i = 0; i < full.length; i++) {
          if (at < full[i].end && at + m[0].length > full[i].start) { prev = false; break; }      // inside a full reference
          if (full[i].end <= at) prev = full[i];
        }
        if (!prev) continue;
        items.push({ start: at, end: at + m[0].length, shown: m[0], ref: prev.ref.replace(/\s*\d{1,3}(?::.*)?$/, '') + ' ' + m[0], ver: prev.ver });
      }
    }
    items.sort(function (x, y) { return x.start - y.start; });
    var out = '', last = 0;
    items.forEach(function (it) {
      var href = linkFor(it.ref.replace(/\s+/g, ' '), it.ver);
      out += escHtml(text.slice(last, it.start));
      out += href ? '<a class="mkb-xlink" href="' + escHtml(href) + '">' + escHtml(it.shown) + '</a>' : escHtml(it.shown);
      last = it.end;
    });
    return out + escHtml(text.slice(last));
  }

  function fetchHtml(key, url, cb) {
    if (cache[key]) { cb(cache[key]); return; }
    var x = new XMLHttpRequest();
    x.open('GET', url);
    x.onload = function () {
      var r;
      if (x.status === 200) r = { ok: true, html: x.responseText };
      else {
        var msg = 'not available';
        try { msg = JSON.parse(x.responseText).error || msg; } catch (e) { }
        r = { ok: false, html: '<span class="mkb-tip-err">' + msg.replace(/</g, '&lt;') + '</span>' };
      }
      cache[key] = r;
      cb(r);
    };
    x.onerror = function () { cb({ ok: false, html: '<span class="mkb-tip-err">could not reach the Bible server</span>' }); };
    x.send();
  }

  function request(ref, ver, cb) {
    var url = server + (server.indexOf('?') < 0 ? '?' : '&') + 'ref=' + encodeURIComponent(ref) +
      (ver ? '&v=' + encodeURIComponent(ver) : '') + '&format=html&strongs=0&headings=0' + (showNotes ? '' : '&notes=0');
    fetchHtml(ver + '|' + ref, url, cb);
  }

  function requestStrongs(nums, cb) {
    var url = server + (server.indexOf('?') < 0 ? '?' : '&') + 'do=strongs&format=html&n=' + encodeURIComponent(nums);
    fetchHtml('S|' + nums, url, cb);
  }

  function closeTip() {
    clearTimeout(showTimer); clearTimeout(hideTimer);
    if (tip && tip.parentNode) tip.parentNode.removeChild(tip);
    tip = null; tipFor = null; tipSticky = false;
  }

  function place(el, gap) {
    if (gap === undefined) gap = 4;
    var r = el.getBoundingClientRect();
    var sx = window.pageXOffset, sy = window.pageYOffset;
    var left = r.left + sx, top = r.bottom + sy + gap;
    tip.style.left = '0px'; tip.style.top = '0px';
    var w = tip.offsetWidth, h = tip.offsetHeight;
    if (left + w > sx + document.documentElement.clientWidth - 8) left = Math.max(sx + 8, sx + document.documentElement.clientWidth - w - 8);
    if (r.bottom + h + 8 > window.innerHeight && r.top > h + 8) top = r.top + sy - h - gap;
    tip.style.left = left + 'px'; tip.style.top = top + 'px';
  }

  function open(el) {
    var ref = el.getAttribute('data-ref');
    if (!ref) return;
    var ver = el.getAttribute('data-version') || defVersion;
    if (tipFor === el) return;
    closeTip();
    tipFor = el;
    request(ref, ver, function (r) {
      if (tipFor !== el) return;
      tip = document.createElement('div');
      tip.className = 'mkb-tip';
      tip.setAttribute('role', 'tooltip');
      tip.innerHTML = '<div class="mkb-tip-title">' + ref.replace(/</g, '&lt;') + '</div>' + r.html;
      tip.addEventListener('mouseenter', function () { clearTimeout(hideTimer); });
      tip.addEventListener('mouseleave', scheduleHide);
      document.body.appendChild(tip);
      place(el);
    });
  }

  function openStrong(el) {
    var nums = (el.getAttribute('data-strong') || '').replace(/\s+/g, ',');
    if (!nums || tipFor === el) return;
    closeTip();
    tipFor = el;
    requestStrongs(nums, function (r) {
      if (tipFor !== el) return;
      tip = document.createElement('div');
      tip.className = 'mkb-tip mkb-tip-strongs';
      tip.setAttribute('role', 'tooltip');
      tip.innerHTML = '<div class="mkb-tip-title">Strong\'s ' + nums.replace(/,/g, ', ').replace(/</g, '&lt;') + '</div>' + r.html;
      tip.addEventListener('mouseenter', function () { clearTimeout(hideTimer); });
      tip.addEventListener('mouseleave', scheduleHide);
      document.body.appendChild(tip);
      place(el);
    });
  }

  function openXref(el) {
    if (tipFor === el) return;
    var text = el.getAttribute('data-note');
    if (text === null) { text = el.getAttribute('title') || ''; el.setAttribute('data-note', text); el.removeAttribute('title'); }
    if (!text) return;
    closeTip();
    tipFor = el;
    tip = document.createElement('div');
    tip.className = 'mkb-tip mkb-tip-xrefs';
    tip.setAttribute('role', 'tooltip');
    tip.innerHTML = '<div class="mkb-tip-title">Cross references</div><div class="mkb-xrefs">' + xrefHtml(text) + '</div>';
    tip.addEventListener('mouseenter', function () { clearTimeout(hideTimer); });
    tip.addEventListener('mouseleave', scheduleHide);
    document.body.appendChild(tip);
    place(el, -2);                       // touching the mark: no gap to cross with the pointer
  }

  function scheduleHide() {
    clearTimeout(showTimer);
    if (tipSticky) return;                                                   // opened by a click or tap: stays until Escape or a click elsewhere
    hideTimer = setTimeout(closeTip, tip && tip.className.indexOf('mkb-tip-xrefs') >= 0 ? 700 : 250);
  }

  function hook(el) {
    if (el.__mkb) return;
    el.__mkb = true;
    if (!el.hasAttribute('tabindex') && el.tagName !== 'A') el.setAttribute('tabindex', '0');
    el.addEventListener('mouseenter', function () { clearTimeout(hideTimer); showTimer = setTimeout(function () { open(el); }, 250); });
    el.addEventListener('mouseleave', scheduleHide);
    el.addEventListener('focus', function () { open(el); });
    el.addEventListener('blur', scheduleHide);
    el.addEventListener('touchstart', function (e) {
      if (tipFor === el) return;
      e.preventDefault(); open(el);
    }, { passive: false });
  }

  // References that leave out the book (1:3-7, v3, vv. 9,10) mean the book and chapter of the page, when it says so
  var defBook = script.getAttribute('data-book') || '';
  var defChapter = script.getAttribute('data-chapter') || '';
  var rest = '(?:\\s?[-\u2013]\\s?\\d{1,3})?(?:\\s?,\\s?\\d{1,3}(?:\\s?[-\u2013]\\s?\\d{1,3})?)*';
  var bareRe = new RegExp('\\b(\\d{1,3}):(\\d{1,3})(?:\\s?[-\u2013]\\s?\\d{1,3}(?::\\d{1,3})?)?(?:\\s?,\\s?\\d{1,3}(?:\\s?[-\u2013]\\s?\\d{1,3})?)*(?!\\s?[AaPp]\\.?[Mm]\\b)', 'g');   // not a time of day
  var verseRe = new RegExp('\\b(?:[Vv]{1,2}|[Vv]ss?|[Vv]erses?)\\.?\\s?(\\d{1,3})' + rest, 'g');

  function detect(root, re, build) {
    var skip = script.getAttribute('data-skip') || 'a, code, pre, script, style, textarea, input, select, .mkb-tip, [data-ref]';
    if (script.getAttribute('data-skip-headings') === '1') skip += ', h1, h2, h3, h4, h5, h6';
    var w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
      acceptNode: function (n) {
        if (!n.nodeValue || n.nodeValue.length < 3) return NodeFilter.FILTER_REJECT;
        var p = n.parentNode;
        return (p.closest && p.closest(skip)) ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT;
      }
    });
    var nodes = [], n;
    while ((n = w.nextNode())) nodes.push(n);
    nodes.forEach(function (t) {
      var text = t.nodeValue, m, last = 0, frag = null;
      re.lastIndex = 0;
      while ((m = re.exec(text))) {
        var info = build(m);
        if (!info) continue;
        if (!frag) frag = document.createDocumentFragment();
        if (m.index > last) frag.appendChild(document.createTextNode(text.slice(last, m.index)));
        var a = document.createElement('a');
        a.className = 'mkb-link';
        a.setAttribute('data-ref', info.ref.replace(/\s+/g, ' '));
        if (info.ver) a.setAttribute('data-version', info.ver);
        var href = linkFor(info.ref.replace(/\s+/g, ' '), info.ver);
        if (href) a.setAttribute('href', href);
        a.textContent = m[0];
        frag.appendChild(a);
        last = m.index + m[0].length;
      }
      if (frag) {
        if (last < text.length) frag.appendChild(document.createTextNode(text.slice(last)));
        t.parentNode.replaceChild(frag, t);
      }
    });
  }

  function detectAll(root) {
    // 1. full references: John 3:16, Rom 8:28-30 (ASV)
    detect(root, refRe, function (m) {
      var ver = m[1] || '';
      return { ref: ver ? m[0].replace(/\s?\([^)]*\)$/, '') : m[0], ver: ver };
    });
    // 2. 1:3-7 and 3:16 in a page about one book
    if (defBook) detect(root, bareRe, function (m) { return { ref: defBook + ' ' + m[0] }; });
    // 3. v3, vv. 9,10 in a page about one chapter
    if (defBook && defChapter) detect(root, verseRe, function (m) {
      return { ref: defBook + ' ' + defChapter + ':' + m[0].replace(/^[A-Za-z]+\.?\s?/, '') };
    });
  }

  function hookStrongs(root) {
    var inRoot = function (el) { return !root || root.contains(el); };
    document.addEventListener('mouseover', function (e) {
      var el = e.target.closest && e.target.closest('.mkb-strong');
      if (!el || !inRoot(el)) return;
      clearTimeout(hideTimer);
      clearTimeout(showTimer);
      showTimer = setTimeout(function () { openStrong(el); }, 300);
    });
    document.addEventListener('mouseout', function (e) {
      var el = e.target.closest && e.target.closest('.mkb-strong');
      if (el && inRoot(el)) scheduleHide();
    });
    document.addEventListener('click', function (e) {
      var el = e.target.closest && e.target.closest('.mkb-strong');
      if (!el || !inRoot(el)) return;
      if (el.tagName === 'A' && el.getAttribute('href')) return;     // a real link keeps working
      e.preventDefault();
      openStrong(el);
    });
  }

  function hookXrefs(root) {
    var inRoot = function (el) { return !root || root.contains(el); };
    var find = function (e) { var el = e.target.closest && e.target.closest('.mkb-xref'); return el && inRoot(el) ? el : null; };
    document.addEventListener('mouseover', function (e) {
      var el = find(e);
      if (!el) return;
      clearTimeout(hideTimer); clearTimeout(showTimer);
      showTimer = setTimeout(function () { openXref(el); }, 250);
    });
    document.addEventListener('mouseout', function (e) { if (find(e)) scheduleHide(); });
    document.addEventListener('click', function (e) { var el = find(e); if (el) { e.preventDefault(); openXref(el); tipSticky = true; clearTimeout(hideTimer); } });
    document.addEventListener('focusin', function (e) { var el = find(e); if (el) openXref(el); });
    document.addEventListener('keydown', function (e) { if (e.key === 'Enter') { var el = find(e); if (el) openXref(el); } });
  }

  function init() {
    var root = document.querySelector(script.getAttribute('data-root') || 'body') || document.body;
    if (script.getAttribute('data-detect') === '1') detectAll(root);
    if (script.getAttribute('data-strongs') === '1' && !window.__mkbStrongs) { window.__mkbStrongs = true; hookStrongs(root); }
    if (script.getAttribute('data-xrefs') === '1') {
      document.documentElement.classList.add('mkb-xrefs-on');
      if (!window.__mkbXrefs) { window.__mkbXrefs = true; hookXrefs(root); }
      var xs = root.querySelectorAll('.mkb-xref');
      for (var k = 0; k < xs.length; k++) if (!xs[k].hasAttribute('tabindex')) xs[k].setAttribute('tabindex', '0');
    }
    var els = document.querySelectorAll('[data-ref]');
    for (var i = 0; i < els.length; i++) {
      if (els[i].closest('.mkb-passage, .mkb-results, .mkb-tip')) continue;      // the passage mkbible-web wrote, not a reference to hover
      hook(els[i]);
    }
  }

  document.addEventListener('keydown', function (e) { if (e.key === 'Escape') closeTip(); });
  document.addEventListener('click', function (e) { if (tip && !tip.contains(e.target) && !(e.target.closest && e.target.closest('[data-ref], .mkb-strong, .mkb-xref'))) closeTip(); });
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
  window.mkbible = { rescan: init };
})();
