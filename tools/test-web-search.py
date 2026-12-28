#!/usr/bin/env python3
"""Tests of /search of the web program (build/mkbibleweb, ./build.sh) with the new search syntax: quotes, -word, *, NEAR, fuzzy.
Needs the module ASV in ~/.sword.   tools/test-web-search.py   (exit status 0 = everything passed)"""
import json, os, re, subprocess, sys, tempfile
REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
BIN = os.path.join(REPO, 'build', 'mkbibleweb')
conf = tempfile.NamedTemporaryFile('w', suffix='.conf', delete=False)
conf.write('path = %s\nmodule = ASV\ndefault = ASV\nmax_results = 50\nsearch = 1\nsearch_regex = 1\n' % os.path.expanduser('~/.sword'))
conf.close()
fails = 0


def search(qs):
    env = dict(os.environ, REQUEST_METHOD='GET', PATH_INFO='/search', QUERY_STRING=qs)
    t = subprocess.run([BIN, '--conf', conf.name], env=env, capture_output=True, text=True).stdout
    return json.loads(t[t.index('{'):])


def check(name, ok, info=''):
    global fails
    print(('ok    ' if ok else 'FAIL  ') + name + ('' if ok else '  ' + str(info)))
    if not ok:
        fails += 1


plain = search('q=love')['total']
quoted = search('q=%22love%22')['total']
check('quotes are exact: fewer than the plain word, same as words=1', quoted < plain and quoted == search('q=love&words=1')['total'], (plain, quoted))
ant, ant_in = search('q=ant&limit=50'), search('q=ant&inside=1&limit=50')
check('default: ant is the word (and ants), not plant or servant; inside=1 finds them', ant['total'] < 40 and ant_in['total'] > 1000, (ant['total'], ant_in['total']))
check('default: every hit of ant has the word ant', all(re.search(r'\bants?\b', r['text'], re.I) for r in ant['results']), ant['total'])
check('default: love finds loved and loveth too, but fewer than inside words', plain > quoted and plain < search('q=love&inside=1')['total'], (quoted, plain))
best, bib = search('q=God+is+love&limit=50'), search('q=God+is+love&order=bible&limit=50')
check('best match first (the default): the phrase God is love before the verses that only have the words', best['results'][0]['ref'] in ('I John 4:8', 'I John 4:16', '1 John 4:8', '1 John 4:16') and best['total'] == bib['total'], best['results'][0]['ref'])
check('order=bible: the verses in Bible order, not the best match first', bib['results'][0]['ref'] != best['results'][0]['ref'], bib['results'][0]['ref'])
excl = search('q=love+-brotherly&limit=50')
check('-word leaves verses out', excl['total'] < plain and all('brotherly' not in r['text'].lower() for r in excl['results']), excl['total'])
w = search('q=lov*&limit=50')
check('lov* is words that begin with lov', w['total'] > 0 and all('lov' in r['text'].lower() for r in w['results']), w['total'])
p = search('q=%22the+*+of+God%22&limit=50')
check('* in a phrase is any word', p['total'] > 0 and all(' of God' in r['text'] for r in p['results']), p['total'])
n = search('q=faith+NEAR%2F3+works&limit=50')
check('NEAR', 0 < n['total'] < search('q=faith+works')['total'], n['total'])
o = search('q=Nicodemus+OR+Pharisees')
check('OR: the hits of both words', o['total'] > search('q=Nicodemus')['total'] and o['total'] > search('q=Pharisees')['total'], o['total'])
g = search('q=%28Nicodemus+OR+Pharisees%29+Jesus')
check('brackets: every hit has Jesus and one of the words', g['total'] > 0 and all('Jesus' in r['text'] and ('Nicodemus' in r['text'] or 'Pharisees' in r['text']) for r in g['results']), g['total'])
check('OR: the words are marked', all('mkb-mark' in r.get('html', '') or '<mark' in r.get('html', '') for r in o['results']), o['results'][:1])
i = search('q=love+in%3Ant')
check('in:nt keeps the New Testament', i['total'] > 0 and all(r['bookNr'] > 39 for r in i['results']), i['total'])
j2 = search('q=love+in%3A%22john+3%22')
check('in:"john 3" is one chapter', j2['total'] > 0 and all(r['bookNr'] == 43 and r['chapter'] == 3 for r in j2['results']), j2['total'])
r2 = search('q=love+in%3Anowhere')
check('in: with an unknown place is refused with a reason', 'error' in r2 and 'nowhere' in r2['error'], r2)
f = search('q=%22created+heavens+and+earth%22')
check('fuzzy phrase', f['fuzzy'] and f['total'] > 0 and f['results'][0]['ref'] == 'Genesis 1:1', f['total'])
check('regex still works', search('q=%5Elove&mode=regex')['total'] > 0)
check('any', search('q=love+mercy&mode=any')['total'] > plain)
check('topic', search('q=anxiety&topic=1&limit=1')['topic'] == 'Anxiety')
ch = search('q=love&book=john&chapter=3&limit=50')
check('one chapter (book=john&chapter=3)', 0 < ch['total'] < search('q=love&book=john&limit=50')['total'] and all(r['ref'].startswith('John 3:') for r in ch['results']), ch['total'])

def call(endpoint, qs):
    env = dict(os.environ, REQUEST_METHOD='GET', PATH_INFO='/' + endpoint, QUERY_STRING=qs)
    t = subprocess.run([BIN, '--conf', conf.name], env=env, capture_output=True, text=True).stdout
    return t[t.index('\n\n') + 2:] if '\n\n' in t else t


vd = json.loads(call('votd', 'date=2026-12-24'))
check('verse of the day of 2026-12-24 is Psalm 5:3 (as in the apps)', vd['ref'].startswith('Psalms 5:3') and vd['text'], vd.get('ref'))
check('verse of the day: another day, another verse', json.loads(call('votd', 'date=2026-12-25'))['ref'] != vd['ref'])
check('verse of the day: a bad date is refused', 'date is' in call('votd', 'date=nonsense'))
pl = json.loads(call('plans', ''))['plans']
check('plans: listed, the even plan is not offered', any(p['id'] == 'gospels30' for p in pl) and not any('even' in p['id'] for p in pl), [p['id'] for p in pl])
d = json.loads(call('plan', 'id=gospels30&day=1'))
check('plan day 1 of the Gospels is Matthew 1-2', d['label'] == 'Matthew 1-2' and d['readings'][0]['book'] == 'Matthew', d.get('label'))
check('plan: day out of range refused', 'day is 1 to 30' in call('plan', 'id=gospels30&day=31'))
cmpd = json.loads(call('compare', 'ref=John+3:16'))
check('compare: John 3:16', cmpd['ref'] == 'John 3:16' and len(cmpd['versions']) >= 1 and 'loved' in cmpd['versions'][0]['verses'][0]['text'], cmpd.get('ref'))
os.unlink(conf.name)
print('\n%d failed' % fails)
sys.exit(1 if fails else 0)
