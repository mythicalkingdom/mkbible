#!/usr/bin/env python3
"""Makes the WebAssembly program of Free Pascal one that older browsers understand, iOS 12 among them (WebAssembly 1.0): without memory.copy and
memory.fill, sign extension instructions, references, and with the 64 bit parameters of the imports as two of 32 (low, high; see web/offline/wasi.js).
   tools/wasm-lower.py IN.wasm OUT.wasm WASM-OPT       (WASM-OPT: the program of binaryen; used by tools/build-wasm.sh)"""
import re,subprocess,sys
src,out,opt=sys.argv[1:4]
run=lambda *a: subprocess.run([opt,*a],check=True)
tmp=out+'.wat'
run('--all-features','-S',src,'-o',tmp)
t=open(tmp).read()
t,n=re.subn(r'\n \(export "_initialize_promising" [^\n]*','',t); assert n==1
t,a=re.subn(r'\(memory\.copy\b','(call $mk_copy',t); t,b=re.subn(r'\(memory\.fill\b','(call $mk_fill',t); assert a==1 and b==1,(a,b)
f='''
 (func $mk_copy (param $d i32) (param $s i32) (param $n i32)
  (if (i32.or (i32.le_u (local.get $d) (local.get $s)) (i32.ge_u (local.get $d) (i32.add (local.get $s) (local.get $n))))
   (then
    (block $e (loop $l (br_if $e (i32.lt_u (local.get $n) (i32.const 8)))
      (i64.store align=1 (local.get $d) (i64.load align=1 (local.get $s)))
      (local.set $d (i32.add (local.get $d) (i32.const 8))) (local.set $s (i32.add (local.get $s) (i32.const 8))) (local.set $n (i32.sub (local.get $n) (i32.const 8))) (br $l)))
    (block $f (loop $m (br_if $f (i32.eqz (local.get $n)))
      (i32.store8 (local.get $d) (i32.load8_u (local.get $s)))
      (local.set $d (i32.add (local.get $d) (i32.const 1))) (local.set $s (i32.add (local.get $s) (i32.const 1))) (local.set $n (i32.sub (local.get $n) (i32.const 1))) (br $m))))
   (else
    (block $g (loop $o (br_if $g (i32.lt_u (local.get $n) (i32.const 8)))
      (local.set $n (i32.sub (local.get $n) (i32.const 8)))
      (i64.store align=1 (i32.add (local.get $d) (local.get $n)) (i64.load align=1 (i32.add (local.get $s) (local.get $n)))) (br $o)))
    (block $h (loop $p (br_if $h (i32.eqz (local.get $n)))
      (local.set $n (i32.sub (local.get $n) (i32.const 1)))
      (i32.store8 (i32.add (local.get $d) (local.get $n)) (i32.load8_u (i32.add (local.get $s) (local.get $n)))) (br $p))))))
 (func $mk_fill (param $d i32) (param $v i32) (param $n i32)
  (block $e (loop $l (br_if $e (i32.eqz (local.get $n)))
    (i32.store8 (local.get $d) (local.get $v))
    (local.set $d (i32.add (local.get $d) (i32.const 1))) (local.set $n (i32.sub (local.get $n) (i32.const 1))) (br $l))))
'''
i=t.rstrip().rindex(')'); t=t[:i]+f+')\n'; open(tmp,'w').write(t)
run('--all-features',tmp,'--remove-unused-module-elements','--signext-lowering','--llvm-nontrapping-fptoint-lowering','--legalize-js-interface','--strip-debug','--strip-producers','--strip-target-features','-S','-o',tmp)
run('--mvp-features','-O3','--remove-unused-module-elements',tmp,'-o',out)
r=subprocess.run([opt,'--mvp-features',out,'-o','/dev/null'],capture_output=True,text=True); 
if r.returncode: sys.exit('not WebAssembly 1.0:\n'+r.stderr[:2000])
import os; os.remove(tmp)
