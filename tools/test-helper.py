#!/usr/bin/env python3
# Tests of mkbiblehelper (protocol 1 of mkwrite): describe, run insert-verse with a reference, and the failures.
#   tools/test-helper.py [MODULE]      MODULE is an installed Bible (default: the first of ASV, KJV that is found)
# The helper reads mkbible.cfg and never writes it: the test checks that too.
import subprocess, json, sys, os, hashlib
BIN = os.environ.get('MKBIBLEHELPER', 'build/mkbiblehelper')
CFG = os.path.expanduser('~/.config/mkbible/mkbible.cfg')
fails = 0
def check(name, ok, info=''):
    global fails
    print(('ok    ' if ok else 'FAIL  ') + name + ('' if ok else '   ' + str(info)))
    if not ok: fails += 1
def run(args, req=None):
    p = subprocess.run([BIN] + args, input=(json.dumps(req) if req is not None else '').encode(), capture_output=True)
    try: out = json.loads(p.stdout)
    except Exception: out = None
    return p.returncode, out, p.stdout.decode(), p.stderr.decode()
def digest():
    return hashlib.md5(open(CFG, 'rb').read()).hexdigest() if os.path.exists(CFG) else ''
def text(ans): return ''.join(r['text'] for p in ans['paragraphs'] for r in p['runs'])

before = digest()
code, d, raw, err = run(['describe'])
check('describe: protocol 1, a name, the insert action', code == 0 and d and d['protocol'] == 1 and d['name'] and d['actions'][0]['id'] == 'insert-verse' and d['actions'][0]['edit'] is True, raw)

mods = [l.split('\t')[0] for l in subprocess.run([BIN, '--modules'], capture_output=True, text=True).stdout.splitlines()]
mod = sys.argv[1] if len(sys.argv) > 1 else next((m for m in mods if m.lower() in ('asv', 'kjv')), mods[0] if mods else None)
if not mod: print('no Bible modules installed'); sys.exit(1)
print('module:', mod)

code, a, raw, err = run(['run', 'insert-verse', '--no-window', '--module', mod, '--ref', 'John 3:16'], {'mode': 'new'})
check('one verse: ok, exit 0', code == 0 and a and a['ok'], raw[:200])
if a and a.get('ok'):
    p = a['paragraphs']
    check('one verse: one paragraph in Bible Quote', len(p) == 1 and p[0]['style'] == 'Bible Quote', p)
    last = p[-1]['runs'][-1]
    check('one verse: the last run is the reference, style Bible Reference', last.get('style') == 'Bible Reference' and last['text'].startswith('John 3:16 '), last)
    check('one verse: no verse number for a single verse', '[16]' not in text(a))
    check('one verse: the words are there', 'loved the world' in text(a), text(a)[:100])
    check('notice is short and names the module', 0 < len(a['notice']) < 600 and mod.upper()[:3] in a['notice'].upper(), a['notice'])
    dt = a['data']
    check('data: version 1, module, ranges as an array with numeric book', dt['v'] == 1 and dt['module'] and dt['ranges'] == [{'book': 43, 'chapter': 3, 'verse': 16, 'endChapter': 3, 'endVerse': 16}], dt)
    # edit mode: the stored data alone rebuilds the same text
    code, b, raw, err = run(['run', 'insert-verse', '--no-window'], {'mode': 'edit', 'data': dt})
    check('edit mode: the stored data gives the same text', code == 0 and b and b['ok'] and text(b) == text(a), raw[:200])

code, a, raw, err = run(['run', 'insert-verse', '--no-window', '--module', mod, '--ref', '3 John 1:4; Rev 22:20-21; Psalm 23:1-2'], {'mode': 'new'})
check('three ranges: ok', code == 0 and a and a['ok'], raw[:200])
if a and a.get('ok'):
    refs = [r['text'] for p in a['paragraphs'] for r in p['runs'] if r.get('style') == 'Bible Reference']
    check('book names from the display table', [r.rsplit(' ', 1)[0] for r in refs] == ['3 John 1:4', 'Revelation 22:20-21', 'Psalm 23:1-2'], refs)
    nums = [r for pp in a['paragraphs'] for r in pp['runs'] if r.get('style') == 'Verse Number']
    check('verse numbers are runs of their own with the style Verse Number', [r['text'] for r in nums] == ['20', '21', '1', '2'], nums)
    check('verse numbers: no brackets, a blank before the text', '[' not in text(a) and '20 ' in text(a), text(a)[:120])
    check('verse numbers: no styled run is anything but a number or the reference', all(r['text'].isdigit() for r in nums))
    check('three ranges stored', len(a['data']['ranges']) == 3, a['data'])

code, a, raw, err = run(['run', 'insert-verse', '--no-window', '--module', mod, '--ref', 'Matt 5:3-5', '--layout', 'verse', '--numbers', 'no', '--refpos', 'before'], {'mode': 'new'})
if a and a.get('ok'):
    check('layout verse: a paragraph for every verse', len(a['paragraphs']) == 3, len(a['paragraphs']))
    check('refpos before, numbers no', a['paragraphs'][0]['runs'][0].get('style') == 'Bible Reference' and '[' not in text(a))
else: check('layout options', False, raw[:200])

code, a, raw, err = run(['run', 'insert-verse', '--no-window', '--module', mod], {'mode': 'new', 'selection': 'Romans 8:28'})
check('the selection is the reference', code == 0 and a and a['ok'] and 'all things' in text(a), raw[:200])

# a module whose text has paragraph marks (NKJV, CSB ...): they must not split the quote or leave a verse number alone
nk = next((m for m in mods if m.lower() in ('nkjv', 'csb', 'esv')), None)
if nk:
    for lay, n in (('one', 1), ('verse', 2)):
        code, a, raw, err = run(['run', 'insert-verse', '--no-window', '--module', nk, '--ref', 'Matthew 12:36-37', '--layout', lay], {'mode': 'new'})
        paras = [''.join(r['text'] for r in p['runs']) for p in a['paragraphs']] if a and a.get('ok') else []
        check('paragraph marks of %s, layout %s: %d paragraph(s)' % (nk, lay, n), len(paras) == n, paras)
        check('layout %s: no paragraph is only a verse number' % lay, all(len(t.strip()) > 8 for t in paras), paras)
        check('layout %s: every verse number is followed by its text' % lay, all(not t.rstrip().endswith(']') and not t.rstrip()[-1:].isdigit() for t in paras), paras)
else: print('skipped: no module with paragraph marks (NKJV, CSB, ESV)')

for name, args, req, bits in [
    ('no reference: an error that says so', ['--module', mod], {'mode': 'new'}, 'reference'),
    ('nonsense reference', ['--module', mod, '--ref', 'Hezekiah 4:1'], {'mode': 'new'}, ''),
    ('unknown module', ['--module', 'NoSuchModule99', '--ref', 'John 1:1'], {'mode': 'new'}, 'NoSuchModule99'),
    ('too much text', ['--module', mod, '--ref', 'Gen 1-50'], {'mode': 'new'}, 'too much'),
]:
    code, a, raw, err = run(['run', 'insert-verse', '--no-window'] + args, req)
    check(name, code == 0 and a and a['ok'] is False and 'error' in a and bits.lower() in a['error'].lower(), raw[:200])

code, a, raw, err = run(['run', 'insert-verse', '--no-window', '--module', mod, '--ref', 'John 1:1'], None)
check('empty stdin does not crash', code == 0 and a is not None, raw[:200])
check('stdout is one JSON object', raw.strip().startswith('{') and raw.strip().endswith('}'))

# ---- Strong's definitions (needs the Sword StrongsGreek / StrongsHebrew modules; skipped when they are not installed)
code, a, raw, err = run(['run', 'insert-strongs', '--no-window', '--number', 'G26'], {'mode': 'new'})
if a and a.get('ok'):
    p = a['paragraphs'][0]
    styles = [r.get('style') for r in p['runs']]
    t = ''.join(r['text'] for r in p['runs'])
    check('strongs: paragraph style Dictionary Entry', p['style'] == 'Dictionary Entry', p['style'])
    check('strongs: headword, number and pronunciation runs', styles[0] == 'Headword' and "Strong's Number" in styles and 'Pronunciation' in styles, styles)
    check('strongs: the number run says G26 and the text has the meaning', any(r.get('style') == "Strong's Number" and r['text'] == 'G26' for r in p['runs']) and 'love' in t, t)
    check('strongs: no markup in the text', '<' not in t and '>' not in t, t)
    check('strongs: data has kind, number and options', a['data']['kind'] == 'strongs' and a['data']['number'] == 'G26' and a['data']['v'] == 1, a['data'])
    code, b, raw, err = run(['run', 'insert-strongs', '--no-window'], {'mode': 'edit', 'data': a['data']})
    check('strongs edit: the stored data gives the same text', b and b['ok'] and b['paragraphs'] == a['paragraphs'], raw[:200])
    code, c, raw, err = run(['run', 'insert-strongs', '--no-window', '--number', 'g0026', '--parts', 'none'], {'mode': 'new'})
    styles = [r.get('style') for r in c['paragraphs'][0]['runs']]
    check('strongs: --parts none leaves out pronunciation, origin and usage', 'Pronunciation' not in styles and 'from G25' not in ''.join(r['text'] for r in c['paragraphs'][0]['runs']) and 'dear' not in ''.join(r['text'] for r in c['paragraphs'][0]['runs']), c)
    code, h, raw, err = run(['run', 'insert-strongs', '--no-window', '--number', 'H1254'], {'mode': 'new'})
    check('strongs: a Hebrew number', h and h['ok'] and 'create' in ''.join(r['text'] for r in h['paragraphs'][0]['runs']), raw[:200])
    code, n, raw, err = run(['run', 'insert-strongs', '--no-window', '--number', 'G99999'], {'mode': 'new'})
    check('strongs: no such entry is an error', n and n['ok'] is False and 'G99999' in n['error'], raw[:200])
    code, n, raw, err = run(['run', 'insert-strongs', '--no-window'], {'mode': 'new', 'selection': 'hello'})
    check('strongs: a selection that is no number is an error', n and n['ok'] is False, raw[:200])
else:
    print('skipped: no Strong\'s dictionaries (' + raw[:100] + ')')

# ---- finding verses by their words: the search command (any program) and the search-verse action
import re
def search(*args):
    code, a, raw, err = run(['search'] + list(args))
    return a
kj = next((m for m in mods if m.lower() == 'kjv'), None)
if kj:
    a = search('heart', '--module', kj, '--max', '5')
    check('search: ok, five hits, truncated', a and a['ok'] and a['count'] == 5 and a['truncated'] is True, a)
    h0 = a['hits'][0] if a else {}
    check('search: a hit has ref, book, chapter, verse and text', set(h0) == {'ref', 'book', 'chapter', 'verse', 'text', 'popular', 'topic', 'bibles'} and 'heart' in h0['text'].lower(), h0)
    anywhere = search('own', '--module', kj, '--max', '300')
    starts = search('own', '--module', kj, '--max', '300', '--starts')
    whole = search('own', '--module', kj, '--max', '300', '--words')
    check('search: anywhere finds down / known inside words', any(re.search('own', x['text'], re.I) and not re.search(r'\bown', x['text'], re.I) for x in anywhere['hits']), anywhere['count'])
    check('search: --starts only word starts (own, owner)', starts['count'] > 0 and all(re.search(r'\bown', x['text'], re.I) for x in starts['hits']) and any(re.search(r'\bown[a-z]', x['text'], re.I) for x in starts['hits']), starts['count'])
    check('search: --words only whole words, fewer than --starts', whole['count'] > 0 and all(re.search(r'\bown\b', x['text'], re.I) for x in whole['hits']) and whole['count'] <= starts['count'])
    case = search('LORD', '--module', kj, '--max', '20', '--case')
    check('search: --case', case['count'] > 0 and all('LORD' in x['text'] for x in case['hits']))
    ot = search('Jesus', '--module', kj, '--scope', 'ot', '--words')
    nt = search('Jesus', '--module', kj, '--scope', 'nt', '--max', '5', '--words')
    check('search: scope ot has no Jesus (but Jehoshua), nt has', nt['count'] == 5 and all(x['book'] >= 40 for x in nt['hits']) and all(x['book'] <= 39 for x in ot['hits']), (ot['count'], nt['count']))
    a = search('Pharisee Zebulun', '--module', kj, '--max', '5')
    check('search: no verse has both words: the verses with one, anyWord', a['ok'] and a['anyWord'] is True and a['count'] > 0, a)
    a = search('Nebuchadnezer', '--module', kj)
    check('search: a misspelled name gives suggestions', a['ok'] and a['count'] == 0 and 'Nebuchadnezzar' in a['suggestions'], a)
    a = search('Pharisee Moeses', '--module', kj, '--max', '3')
    check('search: a misspelled word of two', 'Pharisee Moses' in a['suggestions'], a)
    a = search('"in the beginning" God', '--module', kj, '--max', '3')
    check('search: a quoted phrase', a['ok'] and a['count'] > 0 and all('in the beginning' in x['text'].lower() for x in a['hits']), a)
nk = next((m for m in mods if m.lower() in ('nkjv', 'esv', 'nasb1995', 'csb')), None)
if nk and kj:
    a = search('charity', '--module', nk, '--max', '3')
    check('search: %s has no charity, the fallback KJV does, shown with %s text' % (nk, nk), a['ok'] and a['fallback'] == kj.upper() and a['topic'] == 'Love' and all('charity' not in x['text'].lower() for x in a['hits']), a)
a = search('', '--module', mod)
code, a2, raw, err = run(['search', 'xyzzyqk', '--module', 'NoSuchModule99'])
check('search: an unknown module is an error', a2 and a2['ok'] is False and 'NoSuchModule99' in a2['error'], raw[:200])

if kj:
    s1 = search('Zebulun', '--module', kj, '--max', '50')
    code, a, raw, err = run(['run', 'search-verse', '--no-window', '--module', kj, '--query', 'Zebulun', '--pick', '1,2,3'], {'mode': 'new'})
    check('search-verse: ok', code == 0 and a and a['ok'], raw[:200])
    if a and a.get('ok'):
        picked = s1['hits'][:3]
        check('search-verse: the answer is the quote of the chosen verses (their references are there)', all(h['text'][:20] in text(a) for h in picked), text(a)[:200])
        check('search-verse: the data keeps the search', a['data']['search'] == {'query': 'Zebulun', 'scope': 0, 'starts': False, 'popular': True, 'all': False, 'words': False, 'case': False}, a['data'])
        code, b, raw, err = run(['run', 'search-verse', '--no-window'], {'mode': 'edit', 'data': a['data']})
        check('search-verse edit: the stored data gives the same text', b and b['ok'] and b['paragraphs'] == a['paragraphs'] and b['data']['search'] == a['data']['search'], raw[:200])
        code, c, raw, err = run(['run', 'insert-verse', '--no-window'], {'mode': 'edit', 'data': a['data']})
        check('search-verse data also opens in insert-verse', c and c['ok'] and c['paragraphs'] == a['paragraphs'], raw[:200])
    code, a, raw, err = run(['run', 'search-verse', '--no-window', '--module', kj, '--query', 'Zebulun', '--pick', '1,2', '--numbers', 'yes'], {'mode': 'new'})
    check('search-verse: two verses, verse numbers are styled runs', a and a['ok'] and any(r.get('style') == 'Verse Number' for p in a['paragraphs'] for r in p['runs']), raw[:200])
    code, a, raw, err = run(['run', 'search-verse', '--no-window', '--module', kj, '--query', 'Zebulun', '--pick', '999'], {'mode': 'new'})
    check('search-verse: a hit number that is not there is an error', a and a['ok'] is False and '999' in a['error'], raw[:200])
    code, a, raw, err = run(['run', 'search-verse', '--no-window', '--module', kj, '--query', 'xyzzyqkw'], {'mode': 'new'})
    check('search-verse: no verse is an error', a and a['ok'] is False, raw[:200])
    code, a, raw, err = run(['run', 'search-verse', '--no-window', '--module', kj], {'mode': 'new', 'selection': 'Zebulun'})
    check('search-verse: the selection is the words', a and a['ok'] and a['data']['search']['query'] == 'Zebulun', raw[:200])
    code, a, raw, err = run(['run', 'search-verse', '--no-window', '--module', kj], {'mode': 'new'})
    check('search-verse: no words is an error that says so', a and a['ok'] is False and 'words' in a['error'].lower(), raw[:200])
else: print('skipped: no KJV for the search tests')

# ---- Strong's numbers and places in the search
if kj:
    a = search('G26', '--module', kj, '--max', '300')
    check("search: a Strong's number (G26) finds the verses with it", a['ok'] and a['count'] > 100 and any('John 5:42' == x['ref'] for x in a['hits']) and a['fallback'] is None, a['count'])
    a = search('h1254', '--module', kj, '--max', '3')
    check("search: h1254 (any case) is bara, created: Genesis 1:1", a['ok'] and a['hits'][0]['ref'] == 'Genesis 1:1', a)
    a = search('strong:G0026', '--module', kj, '--max', '2', '--bible-order')
    check("search: strong:G0026 is G26", a['ok'] and a['count'] == 2 and a['hits'][0]['ref'] == 'Matthew 24:12', a)
    a = search('G26', '--module', kj, '--scope', 'ot', '--max', '5')
    check("search: G26 in the Old Testament finds nothing (Greek)", a['ok'] and a['count'] == 0, a)
    a = search('John 3:16-17', '--module', kj)
    check('search: a place lists its verses', a['ok'] and [x['ref'] for x in a['hits']] == ['John 3:16', 'John 3:17'], a)
    a = search('Mark', '--module', kj, '--max', '2', '--bible-order')
    check('search: a word that is also a book name is a search (no number)', a['ok'] and a['hits'][0]['ref'] == 'Genesis 4:15', a)
    a = search('jn 3', '--module', kj, '--max', '2')
    check('search: jn 3 is the chapter', a['ok'] and a['hits'][0]['ref'] == 'John 3:1', a)
if nk and kj:
    a = search('G26', '--module', nk, '--max', '3')
    check("search: %s has no Strong's numbers, the fallback KJV does" % nk, a['ok'] and a['fallback'] == kj.upper() and a['count'] == 3, a)

# ---- scopes
if kj:
    allv = search('love', '--module', kj, '--max', '300')
    for name, lo, hi in (('law', 1, 5), ('history', 6, 17), ('wisdom', 18, 22), ('prophets', 23, 39), ('gospels', 40, 43), ('letters', 45, 65)):
        a = search('love', '--module', kj, '--scope', name, '--max', '300')
        check('search: scope %s has only books %d-%d' % (name, lo, hi), a['ok'] and a['count'] > 0 and all(lo <= x['book'] <= hi for x in a['hits']), a['count'])
    check('search: a scope is part of the whole Bible', search('love', '--module', kj, '--scope', 'gospels', '--max', '300')['count'] < allv['count'])
    a = search('Jesus', '--module', kj, '--scope', 'law', '--words')
    check('search: no Jesus in the Law', a['ok'] and a['count'] == 0, a['count'])

# ---- well known verses first
if kj:
    a = search('heart', '--module', kj, '--max', '5')
    check('search: well known verses first (Proverbs 3:5 leads "heart")', a['ok'] and a['hits'][0]['ref'] == 'Proverbs 3:5' and all(x['popular'] for x in a['hits']), [x['ref'] for x in a['hits']])
    b = search('heart', '--module', kj, '--max', '3', '--bible-order')
    check('search: --bible-order is Bible order', b['hits'][0]['ref'] == 'Genesis 6:5' and not b['hits'][0]['popular'], [x['ref'] for x in b['hits']])
    c = search('heart', '--module', kj, '--max', '300')
    ranks = [x['popular'] for x in c['hits']]
    check('search: all the well known verses come before the others', ranks == sorted(ranks, reverse=True), ranks[:40])
    z1 = search('Zebulun', '--module', kj, '--max', '300')
    z2 = search('Zebulun', '--module', kj, '--max', '300', '--bible-order')
    check('search: ranking changes the order, not the verses', sorted(x['ref'] for x in z1['hits']) == sorted(x['ref'] for x in z2['hits']) and z1['count'] == z2['count'])
    l5 = search('heart', '--module', kj, '--max', '5')
    check('search: a short list is the top of the long one', [x['ref'] for x in l5['hits']] == [x['ref'] for x in c['hits'][:5]])

# ---- other forms of a word
if kj:
    w1 = search('forgave', '--module', kj, '--max', '300', '--bible-order')
    w2 = search('forgave', '--module', kj, '--max', '300', '--bible-order', '--words')
    check('search: forgave also finds forgive / forgiven', w1['count'] > w2['count'] and any('forgive' in x['text'].lower() for x in w1['hits']), (w1['count'], w2['count']))
    check('search: --words is exactly the word', all('forgave' in x['text'].lower() for x in w2['hits']), w2['count'])
    r1 = search('wives', '--module', kj, '--max', '300', '--bible-order')
    check('search: wives finds wife', any('wife' in x['text'].lower() and 'wives' not in x['text'].lower() for x in r1['hits']))
    r2 = search('has', '--module', kj, '--max', '300', '--bible-order')
    check('search: has finds the old hath', any('hath' in x['text'].lower() for x in r2['hits']))

# ---- topics
if kj:
    a = search('anxiety', '--module', kj, '--max', '10')
    check('search: anxiety is a topic, its verses first', a['ok'] and a['topic'] == 'Anxiety' and a['hits'][0]['topic'] and a['hits'][0]['ref'] == 'Philippians 4:6', a.get('topic'))
    a = search('when I am afraid', '--module', kj, '--max', '10')
    check('search: when I am afraid is Fear', a['topic'] == 'Fear' and a['hits'][0]['ref'] == 'Isaiah 41:10' and not a['anyWord'], a['topic'])
    a = search('faith works', '--module', kj, '--max', '10')
    check('search: two words with verses are words, not a topic', a['topic'] is None and a['count'] > 0, a['topic'])
    a = search('anxiety', '--module', kj, '--scope', 'ot', '--max', '40')
    check('search: a topic follows the scope', a['topic'] == 'Anxiety' and all(x['book'] <= 39 for x in a['hits']), [x['ref'] for x in a['hits'] if x['book'] > 39])
    a = search('forgive my husband', '--module', kj, '--max', '5')
    check('search: loose topic when the words are not together', a['topic'] == 'Forgiveness', a['topic'])
    a = search('Zebulun', '--module', kj, '--max', '5')
    check('search: no topic for a name', a['topic'] is None)

# ---- all Bibles
if kj and nk:
    a = search('mercy', '--module', nk, '--all', '--max', '5')
    check('search --all: verses with the Bibles that have them, most first', a['ok'] and len(a['hits'][0]['bibles']) >= 2 and nk.upper() in a['hits'][0]['bibles']
          and [len(x['bibles']) for x in a['hits']] == sorted([len(x['bibles']) for x in a['hits']], reverse=True), [(x['ref'], x['bibles']) for x in a['hits']])
    b = search('mercy', '--module', nk, '--max', '5')
    check('search: without --all no Bibles are listed', all(x['bibles'] == [] for x in b['hits']))
    a = search('charity', '--module', nk, '--all', '--max', '300')
    check('search --all: a verse is listed once', len({x['ref'] for x in a['hits']}) == len(a['hits']), a['count'])

# ---- the plain-text cache gives the same answers as reading the module (MKBIBLE_NOCACHE=1)
if kj:
    import os
    for q in ('mercy', 'love one another', 'loving', 'Pharisees Moses'):
        a = search(q, '--module', kj, '--max', '2000', '--bible-order')
        env = dict(os.environ, MKBIBLE_NOCACHE='1')
        r = subprocess.run([BIN, 'search', q, '--module', kj, '--max', '2000', '--bible-order'], capture_output=True, text=True, env=env)
        b = json.loads(r.stdout)
        check('cache: same verses with and without it (%s)' % q, [x['ref'] for x in a['hits']] == [x['ref'] for x in b['hits']] and a['anyWord'] == b['anyWord'], (a['count'], b['count']))

# ---- phrases in quotes, matched loosely when no verse has them as typed
if kj:
    a = search('"created heavens and earth"', '--module', kj, '--max', '10')
    check('search: a quoted phrase no verse has is matched loosely', a['ok'] and a['fuzzy'] and 'Genesis 1:1' in [x['ref'] for x in a['hits']], (a['fuzzy'], [x['ref'] for x in a['hits']]))
    a = search('"the Lord is my shepherd"', '--module', kj, '--max', '10')
    check('search: a phrase some verse has is not loose', a['ok'] and not a['fuzzy'] and a['hits'][0]['ref'] == 'Psalms 23:1', a['fuzzy'])
    a = search('created heavens and earth', '--module', kj, '--max', '10')
    check('search: words without quotes are not a phrase', a['ok'] and not a['fuzzy'])

# ---- NEAR
if kj:
    a = search('faith NEAR/3 works', '--module', kj, '--max', '50')
    check('search: NEAR finds words close together', a['ok'] and a['count'] > 0 and all('faith' in x['text'].lower() and 'work' in x['text'].lower() for x in a['hits']), a['count'])
    b = search('"the Lord" NEAR shepherd', '--module', kj, '--max', '50')
    check('search: NEAR with a phrase', 'Psalms 23:1' in [x['ref'] for x in b['hits']] and b['topic'] is None, [x['ref'] for x in b['hits']][:5])
    c = search('God NEAR/2 love NEAR/6 world', '--module', kj, '--max', '50')
    check('search: NEAR chain', [x['ref'] for x in c['hits']] == ['John 3:16'], [x['ref'] for x in c['hits']])
    d2 = search('near', '--module', kj, '--max', '5')
    check('search: lower case near is an ordinary word', d2['count'] == 5)

# ---- quotes mean exactly this, like Google
if kj:
    q = search('"love"', '--module', kj, '--max', '3000', '--bible-order')
    w = search('love', '--module', kj, '--max', '3000', '--words', '--bible-order')
    u = search('love', '--module', kj, '--max', '3000', '--bible-order')
    check('search: a word in quotes is exactly the word', [x['ref'] for x in q['hits']] == [x['ref'] for x in w['hits']] and u['count'] > q['count'], (q['count'], w['count'], u['count']))
    p2 = search('"is love"', '--module', kj, '--max', '100')
    check('search: a phrase in quotes is whole words', p2['count'] > 0 and all(' is love' in (' ' + x['text'].lower()) for x in p2['hits']), p2['count'])

# ---- exclusions and wildcards
if kj:
    a = search('love -brotherly', '--module', kj, '--max', '300', '--bible-order')
    check('search: -word leaves verses out', a['count'] > 0 and all('brotherly' not in x['text'].lower() for x in a['hits']) and any('Hebrews 13:1' != x['ref'] for x in a['hits']), a['count'])
    b = search('love', '--module', kj, '--max', '300', '--bible-order')
    check('search: without -word the verse is there', 'Hebrews 13:1' in [x['ref'] for x in search('brotherly love', '--module', kj, '--max', '300')['hits']] and a['count'] <= b['count'])
    w = search('lov*', '--module', kj, '--max', '300')
    import re
    check('search: lov* is words that begin with lov', w['count'] > 0 and all(re.search(r"\blov\w*", x['text'], re.I) for x in w['hits']), w['count'])
    p3 = search('"the * of God"', '--module', kj, '--max', '300')
    check('search: * in a phrase is any word', p3['count'] > 0 and all(re.search(r"the \w+ of God", x['text'], re.I) for x in p3['hits']), p3['count'])
    o = search('-love', '--module', kj, '--max', '5')
    check('search: only exclusions is not one', o['ok'])
check('describe lists the three actions', [x['id'] for x in d['actions']] == ['insert-verse', 'search-verse', 'insert-strongs'], d)
check('mkbible.cfg is untouched', digest() == before)
print('%d failed' % fails)
sys.exit(1 if fails else 0)
