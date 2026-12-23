#!/usr/bin/env python3
"""Tests of /search of the web program (build/mkbibleweb, ./build.sh) with the new search syntax: quotes, -word, *, NEAR, fuzzy.
Needs the module ASV in ~/.sword.   tools/test-web-search.py   (exit status 0 = everything passed)"""
import json, os, subprocess, sys, tempfile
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
excl = search('q=love+-brotherly&limit=50')
check('-word leaves verses out', excl['total'] < plain and all('brotherly' not in r['text'].lower() for r in excl['results']), excl['total'])
w = search('q=lov*&limit=50')
check('lov* is words that begin with lov', w['total'] > 0 and all('lov' in r['text'].lower() for r in w['results']), w['total'])
p = search('q=%22the+*+of+God%22&limit=50')
check('* in a phrase is any word', p['total'] > 0 and all(' of God' in r['text'] for r in p['results']), p['total'])
n = search('q=faith+NEAR%2F3+works&limit=50')
check('NEAR', 0 < n['total'] < search('q=faith+works')['total'], n['total'])
f = search('q=%22created+heavens+and+earth%22')
check('fuzzy phrase', f['fuzzy'] and f['total'] > 0 and f['results'][0]['ref'] == 'Genesis 1:1', f['total'])
check('regex still works', search('q=%5Elove&mode=regex')['total'] > 0)
check('any', search('q=love+mercy&mode=any')['total'] > plain)
check('topic', search('q=anxiety&topic=1&limit=1')['topic'] == 'Anxiety')
os.unlink(conf.name)
print('\n%d failed' % fails)
sys.exit(1 if fails else 0)
