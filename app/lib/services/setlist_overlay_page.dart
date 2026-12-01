// The OBS setlist page (see setlist_overlay.dart): one self-contained HTML
// file, no network beyond this computer. Transparent around a panel, so it
// sits on the stream as it is. Query options: max (last N songs), order
// (old | new), scores (1 | 0), theme (glass | dark | light), scale (text
// size, e.g. 1.2).
const kSetlistOverlayPage = r'''<!doctype html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Karaoke Battle setlist</title>
<style>
:root{--scale:1;--panel:rgba(18,14,32,.72);--line:rgba(255,255,255,.08);--text:#f4f1ff;--sub:#b9b2d6;--accent:#b388ff;--pink:#ff4f8b;--row:rgba(255,255,255,.05)}
.theme-dark{--panel:#141022}
.theme-light{--panel:rgba(255,255,255,.92);--line:rgba(0,0,0,.08);--text:#1b1630;--sub:#5d5675;--row:rgba(0,0,0,.04)}
*{box-sizing:border-box}
html,body{margin:0;background:transparent;overflow:hidden;font-family:"Noto Sans TC","PingFang TC","Microsoft JhengHei",system-ui,sans-serif;color:var(--text);font-size:calc(16px*var(--scale))}
#panel{position:absolute;top:10px;left:10px;right:10px;max-height:calc(100% - 20px);display:flex;flex-direction:column;border-radius:22px;background:var(--panel);backdrop-filter:blur(14px);-webkit-backdrop-filter:blur(14px);border:1px solid var(--line);box-shadow:0 18px 50px rgba(0,0,0,.35);overflow:hidden;animation:panelIn .7s cubic-bezier(.2,.8,.2,1) both}
@keyframes panelIn{from{opacity:0;transform:translateY(-14px) scale(.98)}to{opacity:1;transform:none}}
header{position:relative;padding:16px 20px 12px;display:flex;align-items:center;gap:12px;border-bottom:1px solid var(--line)}
header::after{content:"";position:absolute;left:0;right:0;bottom:-1px;height:2px;background:linear-gradient(90deg,transparent,var(--accent),var(--pink),transparent);background-size:200% 100%;animation:sweep 6s linear infinite}
@keyframes sweep{from{background-position:200% 0}to{background-position:-200% 0}}
.mic{width:2.2em;height:2.2em;border-radius:50%;display:grid;place-items:center;background:linear-gradient(135deg,#b388ff,#ff4f8b);box-shadow:0 0 18px rgba(255,79,139,.45);font-size:1.05em;animation:bob 3.2s ease-in-out infinite}
@keyframes bob{50%{transform:translateY(-3px) rotate(-6deg)}}
.htxt{flex:1;min-width:0}
h1{margin:0;font-size:1.25em;font-weight:900;letter-spacing:.04em;background:linear-gradient(90deg,#fff,#ffd6e5,#d9c6ff,#fff);background-size:300% 100%;-webkit-background-clip:text;background-clip:text;color:transparent;animation:sweep 8s linear infinite}
.theme-light h1{background-image:linear-gradient(90deg,#4a2d8f,#c2185b,#4a2d8f)}
.range{color:var(--sub);font-size:.78em;margin-top:2px}
.count{font-weight:900;font-size:1.05em;padding:4px 12px;border-radius:999px;background:rgba(179,136,255,.18);border:1px solid rgba(179,136,255,.45);white-space:nowrap}
.count.bump{animation:bump .6s cubic-bezier(.2,1.6,.4,1)}
@keyframes bump{40%{transform:scale(1.25)}}
#list{flex:1 1 auto;min-height:0;overflow:hidden;padding:8px 12px 14px;position:relative;scroll-behavior:smooth}
.row{display:flex;align-items:center;gap:12px;padding:10px 12px;margin:6px 0;border-radius:14px;background:var(--row);border:1px solid transparent;position:relative;overflow:hidden;animation:rowIn .65s cubic-bezier(.2,.8,.2,1) both}
@keyframes rowIn{from{opacity:0;transform:translateX(-26px);filter:blur(6px)}to{opacity:1;transform:none;filter:none}}
.row.new{border-color:rgba(179,136,255,.55);box-shadow:0 0 0 1px rgba(179,136,255,.25),0 0 24px rgba(179,136,255,.25)}
.row.new::before{content:"";position:absolute;inset:0;background:linear-gradient(100deg,transparent 30%,rgba(255,255,255,.22) 50%,transparent 70%);transform:translateX(-100%);animation:shine 1.6s .3s ease-out}
@keyframes shine{to{transform:translateX(100%)}}
.row.cheer{animation:cheerFlash 1.8s ease-out}
@keyframes cheerFlash{0%{box-shadow:0 0 0 0 rgba(255,79,139,.0)}20%{box-shadow:0 0 0 2px rgba(255,79,139,.8),0 0 30px rgba(255,79,139,.6);background:rgba(255,79,139,.16)}100%{box-shadow:none}}
.n{width:1.9em;height:1.9em;flex:none;border-radius:50%;display:grid;place-items:center;font-weight:900;font-size:.85em;background:rgba(255,255,255,.08);color:var(--sub)}
.row.latest .n{background:linear-gradient(135deg,#b388ff,#ff4f8b);color:#fff}
.main{flex:1;min-width:0}
.title{font-weight:800;font-size:1.02em;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.meta{color:var(--sub);font-size:.74em;margin-top:2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.cheerb{flex:none;font-size:.72em;font-weight:900;color:#fff;padding:3px 9px;border-radius:999px;background:linear-gradient(135deg,#ff7aa8,#ff4f8b);box-shadow:0 0 12px rgba(255,79,139,.5)}
.cheerb.pop{animation:pop .7s cubic-bezier(.2,1.8,.4,1)}
@keyframes pop{0%{transform:scale(.2);opacity:0}60%{transform:scale(1.25)}100%{transform:scale(1);opacity:1}}
.score{flex:none;display:flex;align-items:center;gap:8px}
.num{font-weight:900;font-size:1.3em;font-variant-numeric:tabular-nums;min-width:3.2em;text-align:right;text-shadow:0 0 14px currentColor}
.rank{font-weight:900;font-size:.78em;padding:3px 8px;border-radius:7px;color:#141022;min-width:2.6em;text-align:center;position:relative;overflow:hidden}
.rank.SSS{background:linear-gradient(135deg,#fff3a6,#ffd60a,#ffb300)}
.rank.SSS::after{content:"";position:absolute;inset:0;background:linear-gradient(100deg,transparent 35%,rgba(255,255,255,.85) 50%,transparent 65%);animation:shine2 2.4s ease-in-out infinite}
@keyframes shine2{0%{transform:translateX(-120%)}60%,100%{transform:translateX(120%)}}
.rank.flip{animation:flip .5s ease-out}
@keyframes flip{0%{transform:rotateX(90deg)}100%{transform:none}}
.empty{color:var(--sub);text-align:center;padding:30px 0;font-size:.95em}
.dot{position:absolute;right:16px;top:12px;width:8px;height:8px;border-radius:50%;background:#30d158;box-shadow:0 0 8px #30d158;opacity:.8}
.dot.off{background:#ff9f0a;box-shadow:0 0 8px #ff9f0a}
</style></head>
<body><div id="panel"><header><div class="mic">🎤</div><div class="htxt"><h1 id="title"></h1><div class="range" id="range"></div></div><div class="count" id="count"></div><div class="dot" id="dot"></div></header><div id="list"></div></div>
<script>
const q=new URLSearchParams(location.search);
const MAX=parseInt(q.get('max')||'0',10),NEWEST=q.get('order')==='new',SC=q.get('scores');
document.body.className='theme-'+(q.get('theme')||'glass');
if(q.get('scale'))document.documentElement.style.setProperty('--scale',q.get('scale'));
const RC={SSS:'#FFD60A',SS:'#BF5AF2',S:'#FF375F',A:'#FF9F0A',B:'#30D158',C:'#64D2FF'};
const rc=r=>RC[r]||'#9A9FA8';
const rankOf=t=>t>=98?'SSS':t>=95?'SS':t>=91?'S':t>=86?'A':t>=78?'B':t>=67?'C':'D';
const list=document.getElementById('list'),rows=new Map();let first=true,lastCount=-1,showScores=true;
function el(tag,cls,text){const e=document.createElement(tag);if(cls)e.className=cls;if(text!=null)e.textContent=text;return e}
function pts(p){return(Math.round(p*100)/100).toString()}
function setRank(rk,num,r,flip){rk.dataset.r=r||'';rk.className='rank '+(r||'')+(flip?' flip':'');rk.textContent=r||'';rk.style.background=r==='SSS'?'':rc(r);num.style.color=rc(r)}
function countTo(numEl,from,to,rankEl,finalRank){const t0=performance.now(),d=1600;function f(now){const k=Math.min(1,(now-t0)/d),e=1-Math.pow(1-k,3),v=from+(to-from)*e;numEl.textContent=v.toFixed(1);const r=k>=1?finalRank:rankOf(v);if(rankEl.dataset.r!==r)setRank(rankEl,numEl,r,true);if(k<1)requestAnimationFrame(f)}requestAnimationFrame(f)}
function build(s){const r=el('div','row');const n=el('div','n',s.n);const m=el('div','main');m.append(el('div','title',s.title),el('div','meta',s.time+(s.artist?' · '+s.artist:'')));r.append(n,m);
 const cb=el('span','cheerb');cb.style.display='none';r.append(cb);
 const sc=el('div','score');const num=el('span','num');const rk=el('span','rank');sc.append(num,rk);r.append(sc);r._s={num,rk,cb,sc,score:null,cheer:0,n};return r}
function update(r,s,animate){const x=r._s;x.n.textContent=s.n;x.sc.style.display=showScores&&s.score!=null?'':'none';
 if(s.score!=null){if(x.score==null||!animate){x.num.textContent=s.score.toFixed(1);setRank(x.rk,x.num,s.rank,false)}else if(Math.abs(s.score-x.score)>0.001){countTo(x.num,x.score,s.score,x.rk,s.rank)}x.score=s.score}
 if(s.cheer>0){x.cb.style.display='';x.cb.textContent=LB.cheer.replace('{n}',pts(s.cheer));if(animate&&s.cheer>x.cheer){x.cb.classList.remove('pop');void x.cb.offsetWidth;x.cb.classList.add('pop');r.classList.remove('cheer');void r.offsetWidth;r.classList.add('cheer')}}else x.cb.style.display='none';x.cheer=s.cheer}
let LB={cheer:'應援 +{n}',songs:'{n} 首',empty:''};
function render(d){LB=Object.assign(LB,d.labels||{});showScores=SC==null?d.scores:SC!=='0';
 document.getElementById('title').textContent=d.title;document.getElementById('range').textContent=d.range;
 let songs=d.songs||[];if(MAX>0)songs=songs.slice(-MAX);if(NEWEST)songs=[...songs].reverse();
 const c=document.getElementById('count');c.textContent=LB.songs.replace('{n}',(d.songs||[]).length);if(lastCount>=0&&(d.songs||[]).length>lastCount){c.classList.remove('bump');void c.offsetWidth;c.classList.add('bump')}lastCount=(d.songs||[]).length;
 const keep=new Set(songs.map(s=>s.key));for(const[k,r]of rows)if(!keep.has(k)){r.remove();rows.delete(k)}
 const newest=(d.songs||[]).length?(d.songs)[(d.songs).length-1].key:null;
 songs.forEach((s,i)=>{let r=rows.get(s.key);const isNew=!r;if(isNew){r=build(s);rows.set(s.key,r);if(first)r.style.animationDelay=(i*70)+'ms';else r.classList.add('new');setTimeout(()=>r.classList.remove('new'),4000)}update(r,s,!first);r.classList.toggle('latest',s.key===newest);if(list.children[i]!==r)list.insertBefore(r,list.children[i]||null)});
 let em=list.querySelector('.empty');if(!songs.length){if(!em){em=el('div','empty',LB.empty);list.append(em)}}else if(em)em.remove();
 first=false;requestAnimationFrame(()=>{const target=NEWEST?0:list.scrollHeight;list.scrollTo({top:target,behavior:'smooth'})})}
const dot=document.getElementById('dot');
function poll(){fetch('/setlist.json',{cache:'no-store'}).then(r=>r.json()).then(render).catch(()=>{})}
function connect(){let ws;try{ws=new WebSocket('ws://'+location.host+'/ws')}catch(e){setTimeout(connect,2000);return}
 ws.onopen=()=>dot.classList.remove('off');ws.onmessage=e=>render(JSON.parse(e.data));ws.onclose=()=>{dot.classList.add('off');setTimeout(()=>{poll();connect()},2000)}}
// ?demo=1: sample songs, then a new song and a viewer cheer every few seconds
// (to try the look in OBS without singing).
if(q.get('demo')){const titles=['夜に駆ける','晴天','小幸運','アイドル','告白氣球','Lemon','怪物','若把你','孤勇者','青花瓷'];const songs=[];let t=20*60;
 const add=()=>{const n=songs.length+1,sc=Math.round((70+Math.random()*30)*10)/10;t+=4+Math.floor(Math.random()*4);songs.push({n,key:'d'+n,time:String(Math.floor(t/60)%24).padStart(2,'0')+':'+String(t%60).padStart(2,'0'),title:titles[(n-1)%titles.length],artist:'Demo',score:sc,rank:rankOf(sc),cheer:0})};
 for(let i=0;i<4;i++)add();const data=()=>({title:'今日歌單',range:'DEMO',scores:true,labels:{songs:'{n} 首',empty:'',cheer:'應援 +{n}'},songs:JSON.parse(JSON.stringify(songs))});render(data());dot.classList.add('off');
 let k=0;setInterval(()=>{k++;if(k%2){add()}else{const s=songs[songs.length-1];const p=1+Math.floor(Math.random()*3);s.cheer+=p;s.score=Math.min(100,Math.round((s.score+p)*100)/100);s.rank=rankOf(s.score)}render(data())},4000)}
else{poll();connect()}
</script></body></html>''';
