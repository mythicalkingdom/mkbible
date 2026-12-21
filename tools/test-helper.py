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
check('describe lists both actions', [x['id'] for x in d['actions']] == ['insert-verse', 'insert-strongs'], d)
check('mkbible.cfg is untouched', digest() == before)
print('%d failed' % fails)
sys.exit(1 if fails else 0)
