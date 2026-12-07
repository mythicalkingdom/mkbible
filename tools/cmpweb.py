# Compares mkbible-web's get_chapter answer with Sword's own rendering (diatheke) for every chapter of a module.
#   tools/cmpweb.py MODULE [CONF]     MODULE as in the web configuration; CONF defaults to web/mkbible-web.conf
# Sword quirks are not counted as differences: a psalm title that Sword appends to the verse (here it is a heading),
# the * marks Sword puts around italics, words it glues together, and cross references it adds in brackets.
# Empty verses (text left out of a translation) are not answered by mkbible-web and are listed as "ours: None".
import subprocess, json, re, sys, os
BIN=os.environ.get('MKBIBLE_WEB','build/mkbibleweb')
CONF=sys.argv[2] if len(sys.argv)>2 else 'web/mkbible-web.conf'
mod=sys.argv[1]; dmod={'asv':'ASV','web':'WEB'}.get(mod,mod)
env=dict(os.environ, SWORD_PATH=os.path.expanduser('~/.sword'), LD_LIBRARY_PATH='/usr/local/lib')
books=json.loads(subprocess.run([BIN,'--conf',CONF,'--endpoint','books','--query','v='+mod],capture_output=True,text=True).stdout.split('\n\n',1)[1])['books']
def norm(s): return re.sub(r'\s+',' ',s.replace(' ',' ')).strip()
def same(a,b):
  a=re.sub(r'\s','',a); b=re.sub(r'\s','',b)
  return a==b or (len(b)>len(a) and b.startswith(a))
bad=0; tot=0; ver=0; shown=0
for b in books:
  for ch in range(1,b['chapters']+1):
    tot+=1
    out=subprocess.run([BIN,'--conf',CONF,'--endpoint','get_chapter','--query',f"version={mod}&book={b['id']}&chapter={ch}"],capture_output=True,text=True).stdout.split('\n\n',1)[1]
    ours={d['verseNr']:norm(d['content'].replace('&amp;','&').replace('&lt;','<').replace('&gt;','>')) for d in json.loads(out)}
    d=subprocess.run(['diatheke','-b',dmod,'-f','plain','-k',f"{b['id']} {ch}"],capture_output=True,text=True,env=env).stdout
    ref={}; cur=None
    for line in d.split('\n'):
      m=re.match(r'^.+? (\d+):(\d+): (.*)$',line)
      if m and int(m.group(1))==ch: cur=int(m.group(2)); ref[cur]=m.group(3)
      elif cur and line.strip() and not line.startswith('('+mod+')'): ref[cur]+=' '+line
    ref={k:norm(re.sub(r'\s*\[[^\]]*\]','',v)) for k,v in ref.items()}
    ref={k:re.sub(r'\s*\(%s\)$'%dmod,'',v) for k,v in ref.items()}
    ver+=len(ours)
    if set(ours)!=set(ref) or any(not same(ours[k],ref[k]) for k in ours if k in ref):
      bad+=1
      if shown<40:
        shown+=1
        ks=sorted(set(ours)^set(ref)) or [k for k in ours if not same(ours[k],ref.get(k) or '')]
        k=ks[0]; print(mod,b['id'],ch,'v',k,'\n  ours:',ours.get(k),'\n  sword:',ref.get(k))
print(mod,'chapters',tot,'verses',ver,'differing chapters',bad)
