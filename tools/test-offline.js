#!/usr/bin/env node
/* Tests of reading without a connection (web/mobile.html with web/offline) in a real browser, from making the files on.
     PW=<folder with node_modules/playwright-core> tools/test-offline.js chromium|webkit [FOLDER FOR SCREENSHOTS]
   Needs build/mkbibleweb, build/mkbwasm.wasm (tools/build-wasm.sh), the modules ASV and engwebu2025eb in ~/.sword, the Strong's dictionaries in
   /usr/share/sword and TSK. chromium is the installed google-chrome; webkit (Safari's engine): npx playwright-core install webkit. */
const http=require('http'),fs=require('fs'),path=require('path'),os=require('os'),{spawnSync}=require('child_process');
const pw=require(path.resolve(process.env.PW||'.')+'/node_modules/playwright-core'),which=process.argv[2]||'chromium',SHOT=process.argv[3];
const REPO=path.resolve(__dirname,'..'),T=fs.mkdtempSync(path.join(os.tmpdir(),'mkboff')),DIR=T+'/bible',H=os.homedir(),B='/bible/',BIN=REPO+'/build/mkbibleweb';
let bad=0,cgi=0,asked=[],cut=false,socks=new Set(),srv,port;
const ok=(n,c,d)=>{if(!c)bad++;console.log((c?'ok   ':'FAIL ')+which+': '+n+(c?'':'   '+String(d).slice(0,600)));};
const conf=(off,more='')=>fs.writeFileSync(T+'/w.conf',`path = ${H}/.sword\npath = /usr/share/sword\npath = ${H}/.cache/mkbible-docs/tsk\nmodule = ASV\nmodule = engwebu2025eb WEBU engwebu2024eb\ndefault = engwebu2025eb\nstrongs_greek = StrongsGreek\nstrongs_hebrew = StrongsHebrew\nxrefs = TSK\noffline = ${off}\n${more}`);
const make=()=>{const r=spawnSync(BIN,['--conf',T+'/w.conf','--build-offline',DIR],{encoding:'utf8'});return r.stdout+r.stderr+'exit '+r.status;};
function page(set){fs.writeFileSync(DIR+'/index.html',fs.readFileSync(REPO+'/web/mobile.html','utf8').replace(/<!-- settings:begin -->[^]*?<!-- settings:end -->/,()=>'<script>window.MKBIBLE_MOBILE='+JSON.stringify(set)+';</script>'));}
const SET={server:'/cgi-bin/mkbible-web',versions:[{code:'WEBU',name:'World English Bible Updated'},{code:'ASV',name:'American Standard Version'}],planVersion:'ASV',offline:true};
const type={html:'text/html; charset=utf-8',js:'text/javascript',json:'application/json',txt:'text/plain',png:'image/png',wasm:'application/wasm'};
function handler(q,r){const u=new URL(q.url,'http://x');
 if(u.pathname.startsWith('/cgi-bin/mkbible-web')){cgi++;const o=spawnSync(BIN,[],{encoding:'utf8',maxBuffer:1e8,env:{...process.env,REQUEST_METHOD:'GET',QUERY_STRING:u.search.slice(1),PATH_INFO:u.pathname.slice(20),MKBIBLE_WEB_CONF:T+'/w.conf'}}).stdout;
  const i=o.indexOf('\r\n\r\n'),s=/Status: (\d+)/.exec(o.slice(0,i));r.writeHead(s?+s[1]:200,{'content-type':'text/plain; charset=utf-8','cache-control':'no-store'});return r.end(o.slice(i+4));}
 const p=u.pathname.startsWith(B)?decodeURIComponent(u.pathname.slice(B.length))||'index.html':'',f=path.join(DIR,p);asked.push(p);
 if(!p||!f.startsWith(DIR)||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.writeHead(404);return r.end();}
 let b=fs.readFileSync(f);if(cut&&p.endsWith('webu.txt')){b=Buffer.from(b);b[1000]^=1;}r.writeHead(200,{'content-type':type[p.split('.').pop()]||'application/octet-stream','cache-control':'max-age=3600'});r.end(b);}
async function on(){srv=http.createServer(handler);srv.on('connection',s=>{socks.add(s);s.on('close',()=>socks.delete(s));});await new Promise(r=>srv.listen(port||0,'localhost',r));port=srv.address().port;}
async function off(){for(const s of socks)s.destroy();await new Promise(r=>srv.close(r));}
(async()=>{let ctx;try{
 // ---- making the files
 fs.mkdirSync(DIR);conf('WEBU ASV');let m=make();ok('says what is missing',/MISSING .*index\.html/.test(m)&&/exit 1/.test(m),m);
 page(SET);fs.cpSync(REPO+'/web/offline',DIR+'/offline',{recursive:true});fs.copyFileSync(REPO+'/build/mkbwasm.wasm',DIR+'/offline/mkbwasm.wasm');
 conf('');m=make();ok('nothing without the setting',/nothing to offer/.test(m)&&!fs.existsSync(DIR+'/sw.js'),m);
 conf('KJV');m=make();ok('only what is served',/FAILED .*KJV/.test(m)&&/exit 1/.test(m),m);
 conf('WEBU ASV');m=make();ok('made',/made +WEBU\nmade +ASV\nmade +Strong/.test(m)&&/exit 0/.test(m),m);
 const packs=()=>JSON.parse(fs.readFileSync(DIR+'/offline/packs.json','utf8')),v1=packs().version,sw=fs.readFileSync(DIR+'/sw.js','utf8');ok('the version is in sw.js',sw.includes("V = '"+v1+"'"),sw.slice(0,300));
 m=make();ok('not made again, the same version',/up to date\)\nok +ASV \(up/.test(m)&&packs().version===v1,m);
 fs.appendFileSync(DIR+'/offline/bibles/asv.bin','x');m=make();ok('a damaged file is made again',/ok +WEBU/.test(m)&&/made +ASV/.test(m)&&packs().version===v1,m);
 conf('WEBU');m=make();ok('a Bible no longer offered goes',/removed +asv\.bin/.test(m)&&!fs.existsSync(DIR+'/offline/bibles/asv.txt')&&packs().version!==v1,m);conf('WEBU ASV');m=make();ok('and comes back the same',packs().version===v1,m);
 // ---- the browser
 await on();const opt={headless:true,viewport:{width:768,height:1024},...(which==='chromium'?{executablePath:process.env.CHROME||'/usr/bin/google-chrome'}:{})},home='http://localhost:'+port+B;
 const errs=[];let pg;const open=async()=>{pg=await ctx.newPage();pg.on('pageerror',e=>errs.push(String(e)));pg.on('dialog',d=>d.accept());};
 const txt=s=>pg.textContent(s,{timeout:3000}).catch(()=>'(none)'),has=(s,re,ms=30000)=>pg.waitForFunction(([s,r])=>{const e=document.querySelector(s);return e&&new RegExp(r).test(e.textContent)},[s,re],{timeout:ms}).then(()=>true,()=>false);
 const wait=ms=>pg.waitForTimeout(ms),go=async(p,t,re)=>{await pg.evaluate(h=>{location.hash=h},'#'+p);return await has('#bRef','^'+t+'$',10000)&&await has('#text',re,15000);};
 const close=async()=>{await pg.click('#pClose');await wait(500);},screen=async()=>{await pg.click('#bSet');await pg.click('#bOff');await has('#offList','.',15000);};
 const keys=()=>pg.evaluate(async()=>(await caches.keys()).length+' '+(await navigator.serviceWorker.getRegistrations()).length),idle=()=>pg.waitForFunction(()=>document.querySelector('#offList')&&!/Waiting|Downloading|ready/.test(document.querySelector('#offList').textContent+document.querySelector('#offFrom').textContent),null,{timeout:60000});
 // a browser that cannot, a page without the setting
 for(const [n,init,set] of [['an old browser',()=>{Object.defineProperty(Navigator.prototype,'serviceWorker',{get:()=>undefined,configurable:true});},SET],['no promises',()=>{delete window.Promise;},SET],['without the setting',()=>{},{...SET,offline:undefined}]]){
  ctx=await pw[which].launchPersistentContext(T+'/p'+n.length,opt);await open();if(n!=='no promises')await pg.addInitScript(init);else await pg.addInitScript(()=>{Object.defineProperty(window,'caches',{get:()=>undefined,configurable:true});});
  page(set);asked=[];await pg.goto(home);const r=await has('#text','In the beginning',15000);await pg.click('#bSet');ok(n+': the reader as always, nothing of this',r&&!(await pg.$('#bOff'))&&!asked.some(x=>/offline|sw\.js/.test(x))&&!(await pg.$('link[rel=manifest]')),asked+await txt('#text'));await ctx.close();}
 page(SET);make();
 ctx=await pw[which].launchPersistentContext(T+'/prof',opt);await open();asked=[];await pg.goto(home+'#Romans/8/1/WEBU');
 ok('the reader',await has('#text','no condemnation',15000),await txt('#text'));ok('a visitor gets none of it',!asked.some(x=>/packs|\.js$|wasm|bibles/.test(x))&&await keys()==='0 0',asked+' '+await keys());
 await screen();ok('the screen',await has('#offList','World English Bible Updated \\(WEBU\\)[^]*American Standard Version[^]*Strong')&&/the server/.test(await txt('#offFrom')),await txt('#pBody'));ok('still nothing kept',await keys()==='0 0',await keys());
 if(SHOT)await pg.screenshot({path:SHOT+'/'+which+'1.png'});
 cut=true;await pg.click('#off-WEBU');ok('a damaged download is refused',await has('#offSay','damaged'),await txt('#offSay'));cut=false;
 await pg.click('#off-WEBU');ok('download',await has('#offFrom','this device: WEBU\\.'),await txt('#offFrom')+await txt('#offSay'));await idle();ok('what goes with every Bible came along',/Strong.s[^(]*on this device/.test(await txt('#offList')),await txt('#offList'));
 ok('the page is kept',await pg.waitForFunction(()=>navigator.serviceWorker.controller,null,{timeout:15000}).then(()=>true,()=>false),await keys());
 await pg.click('#offTest');ok('check that everything works',await has('#offSay','Everything works|failed')&&/all 6 passed/.test(await pg.inputValue('#offText')),await pg.inputValue('#offText').catch(()=>''));if(SHOT)await pg.screenshot({path:SHOT+'/'+which+'2.png'});
 await close();ok('closing leaves the reader where it was',await txt('#bRef')==='Romans 8',await txt('#bRef'));
 // ---- without a server
 let n=cgi;await off();await pg.close();await open();await pg.goto(home,{waitUntil:'load'}).catch(e=>ok('opens',false,e));
 ok('no server: opens at the same place',await has('#text','no condemnation',15000)&&await txt('#bRef')==='Romans 8',await txt('body'));
 ok('no server: another chapter',await go('Mark/2/1/WEBU','Mark 2','Capernaum'),await txt('#text'));await wait(500);
 await pg.click('#bFind');await pg.fill('#sq','faith hope');await pg.press('#sq','Enter');ok('no server: search',await has('#pBody','(1|I) Corinthians 13:13'),await txt('#pBody'));await close();
 await go('John/3/16/WEBU','John 3','Nicodemus');await wait(700);await pg.evaluate(()=>{[...document.querySelectorAll('#text .mkb-vn')].filter(x=>x.textContent.trim()==='16')[0].click()});ok('no server: cross references',await has('#vmXref','17 places',8000),await txt('#pBody'));await close();
 await pg.click('#bSet');await pg.evaluate(()=>{[...document.querySelectorAll('#pBody .row')].filter(x=>/^Strong/.test(x.textContent))[0].click()});ok('the row says it is on',/On: WEBU/.test(await txt('#bOff')),await txt('#bOff'));await close();
 await go('Genesis/1/1/WEBU','Genesis 1','In the beginning');await pg.waitForFunction(()=>document.querySelector('#text .mkb-strong'),null,{timeout:8000}).catch(()=>{});await wait(500);
 await pg.evaluate(()=>{[...document.querySelectorAll('#text .mkb-strong')].filter(x=>/H7549/.test(x.dataset.strong))[0].click();});ok('no server: a tap on a word opens its Strong\u2019s entry',await has('#tip','H7549[^]*(expanse|firmament)',8000),await txt('#tip'));await pg.evaluate(()=>{document.querySelector('#tip').style.display='none'});
 await pg.evaluate(()=>{location.hash='#Genesis/1/1/ASV'});ok('no server: a Bible that is not here says so',await has('#text','The ASV is not on this device, and there is no connection',8000),await txt('#text'));
 await pg.click('#bVer');ok('the versions say which are here',await has('#pBody','Bible Updated \\(on this device\\)')&&!/Standard Version \(on/.test(await txt('#pBody')),await txt('#pBody'));await close();await go('Genesis/1/2/WEBU','Genesis 1','formless');
 await pg.click('#bRef');await pg.click('#bPlan');await pg.evaluate(()=>{[...document.querySelectorAll('#pBody .row')].filter(x=>/^The Gospels|Gospels in 30/.test(x.textContent))[0].click()});ok('no server: a plan made from a Bible that is not here',await has('#plList','Matthew 1',8000),await txt('#pBody'));await close();
 await screen();await pg.click('#offNew');ok('no server: no new version',await has('#offSay','No connection',20000),await txt('#offSay'));ok('nothing was asked of the server',cgi===n,cgi-n);
 // ---- a new version
 await on();page({...SET,versionNote:'new one'});make();const v2=packs().version;ok('another page, another version',v2!==v1,v2);
 const isV=v=>pg.waitForFunction(v=>{const s=document.querySelector('script[src*="offline.js"]');return s&&s.src.includes(v)},v,{timeout:20000}).then(()=>true,()=>false);
 await pg.click('#offNew');ok('the new version is fetched and opened',await isV(v2),await txt('#offSay'));ok('with the Bible',await has('#text','formless',15000),await txt('#text'));
 await screen();ok('which is still on the device',await has('#offFrom','this device: WEBU'),await txt('#offFrom'));
 page({...SET,versionNote:'newer'});make();const v3=packs().version;await pg.evaluate(()=>navigator.serviceWorker.getRegistration().then(r=>r.update()));ok('fetched by the browser itself: the button says so',await has('#offNew','is ready',10000),await txt('#offNew'));
 await pg.click('#offNew');ok('and opens it',await isV(v3),'');await has('#text','formless',15000);
 // ---- all, removing, switching off
 await screen();await idle();await pg.click('#off-ASV');await wait(100);await close();ok('reading goes on during a download',await go('Luke/2/1/WEBU','Luke 2','manger|feeding trough'),await txt('#text'));await screen();await idle();ok('both',/WEBU, ASV|ASV, WEBU/.test(await txt('#offFrom')),await txt('#offFrom'));
 await pg.click('#offTest');ok('both checked',await has('#offSay','Everything works|failed')&&/all 10 passed/.test(await pg.inputValue('#offText')),await pg.inputValue('#offText').catch(()=>''));
 await idle();await pg.click('#off-WEBU');ok('remove one',await has('#offFrom','this device: ASV\\.'),await txt('#offFrom'));await idle();n=cgi;await close();ok('it comes from the server again',await go('Mark/1/1/WEBU','Mark 1','Good News')&&cgi>n,cgi-n);
 await screen();await idle();await pg.click('#off-ASV');ok('remove the last',await has('#offFrom','the server'),await txt('#offFrom'));await wait(1000);ok('nothing is kept any more',await keys()==='0 0',await keys());ok('bookmarks and place are',await pg.evaluate(()=>!!localStorage.getItem('mkbm')),'');
 asked=[];await pg.reload();await has('#text','Good News',15000);ok('and the page is as for any visitor',!asked.some(x=>/packs|\.js$|wasm|bibles/.test(x)),asked);
 await screen();await idle();await pg.click('#off-ASV');await has('#offFrom','this device: ASV');await idle();await pg.waitForFunction(()=>navigator.serviceWorker.controller,null,{timeout:15000}).catch(()=>{});
 fs.copyFileSync(DIR+'/offline/sw-off.js',DIR+'/sw.js');await pg.evaluate(()=>navigator.serviceWorker.getRegistration().then(r=>r.update()));await wait(1500);ok('switched off with sw-off.js',(await keys())[0]==='0',await keys());
 ok('no script errors',!errs.length,errs.join(' | '));
 }catch(e){ok('the test ran to its end',false,e.stack||e);}
 if(ctx)await ctx.close();await off().catch(()=>{});fs.rmSync(T,{recursive:true,force:true});console.log(bad+' failed');process.exit(bad?1:0);})();
