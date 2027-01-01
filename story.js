const $=id=>document.getElementById(id),can=[...document.querySelectorAll('canvas')];
let playing=true,speed=1,zoom=false,last=0;
let audition=null;
function advancePreview(dt){
 if(audition===null){advance(dt);return}
 const part=Math.min(dt,audition);advance(part);audition-=part;
 if(audition<=1e-8){audition=null;s.antic='home';s.anticTime=0;advance(dt-part)}
}
function phase(){if(s.startle)return '被抓现行 · 小黑吓了一跳';if(s.active.length&&s.end===null&&s.t-s.caughtAt<.83)return '复工 · 偷偷瞄你一眼';if(s.active.length&&s.end===null&&s.breakScene)return '嘘……点一下小黑试试';if(s.end!==null)return s.endLaptop?'收尾 · 合起电脑':s.rig.ink>.02?'收尾 · 盖好爪印，交稿':s.rig.seal>.05?'收尾 · 抬爪盖章':s.rig.penHold>.8?'收尾 · 收住笔尖':'收尾 · 放下铅笔';if(audition!==null)return anticNames[s.antic];if(s.rest!==null||s.woke===null)return s.rest!==null&&s.t-s.rest<2.9?'收势 · 伏回爪子上':'待机 · 小黑睡着了';const a=s.t-s.woke;return a<.5?'醒来 · 耳尖先听到':a<1.05?'醒来 · 目光先到':a<2.2?'起身 · 爪子撑住地面':s.active.length?(s.rig.laptop>.5?(s.rig.typing>.5?'工作 · 双爪敲键盘':'工作 · 开合电脑'):(s.rig.penHold>.8?'工作 · 提笔写字':'工作 · 拿放铅笔')):('清醒 · '+(anticNames[s.antic]||'眨眨眼'))}

const providers = {desktop:'Codex 桌面版', cloud:'Codex 云端', codex:'Codex 命令与 Hook', agy:'Antigravity', claude:'Claude Code',
 gemini:'Gemini CLI', trae:'TRAE', custom:'自定义', legacy:'其他事件'};
const taskID=id=>id<1000000?id:id.toString(16).slice(-5).toUpperCase();
let live = false, connected = false, generation = 0, pollTimer, previous, since;
function readPref(key, fallback) {
 try { return localStorage.getItem('dutycat.' + key) ?? fallback } catch { return fallback }
}
function savePref(key, value) {
 try { localStorage.setItem('dutycat.' + key, value) } catch {}
}
function setChoice(select, value) {
 if ([...select.options].some(option=>option.value===value)) select.value=value;
}
function setIcon(id, icon, title) {
 const el=$(id);
 if(el.title===title)return;
 el.title=title;
 el.setAttribute('aria-label',title);
 el.querySelector('use').setAttribute('href','#'+icon);
}
function textIfChanged(el,value) {
 if(el.textContent!==value)el.textContent=value;
}
function draw(){
 for(const c of can)drawPet(c);
 textIfChanged($('phase'),phase());
 const mode=live?(connected?'本机联动':'等待连接'):s.auto?'自动示范':'手动模拟';
 textIfChanged($('mode').lastElementChild,mode);
 textIfChanged($('modeText'),mode+' ');
 textIfChanged($('clockTime'),s.t.toFixed(2)+' s');
 const ids=s.active.map(id=>'#'+taskID(id)).join('、');
 textIfChanged($('queueIDs'),ids?' '+ids+' ':'');
 const queueTitle=ids?'进行中 '+ids:'没有进行中的任务';
 if($('queue').title!==queueTitle)$('queue').title=queueTitle;
 textIfChanged($('busyCount'),String(s.active.length));
 textIfChanged($('doneCount'),String(s.done));
 const disabled=s.active.length===0;
 if($('finish').disabled!==disabled)$('finish').disabled=disabled;
 setIcon('play',playing?'pause':'go',playing?'暂停':'播放');
}
function loop(now){
 if(playing&&last)advancePreview(Math.min((now-last)/1000,.08)*speed);
 last=now;draw();requestAnimationFrame(loop);
}
function resetScene(){
 audition=null;reset();s.shift=1;s.auto=!live;playing=true;last=0;
}
$('play').onclick=()=>{playing=!playing;draw()};
$('step').onclick=()=>{playing=false;advancePreview(1/60);draw()};
$('speed').onchange=e=>speed=+e.target.value;
$('zoom').onclick=()=>{
 zoom=!zoom;
 document.body.classList.toggle('large',zoom);
 setIcon('zoom',zoom?'x':'expand',zoom?'回到原尺寸':'放大');
 for(const section of document.querySelectorAll('header,aside,.moves'))section.inert=zoom;
 draw();
};
document.addEventListener('keydown',e=>{if(zoom&&e.key==='Escape')$('zoom').click()});
$('replay').onclick=()=>{resetScene();draw()};
$('start').onclick=()=>{audition=null;s.auto=false;startTask();draw()};
$('finish').onclick=()=>{audition=null;s.auto=false;finishTask();draw()};
for (const c of can) {
 c.onclick=()=>{audition=null;s.auto=false;tapCat(null);draw()};
 c.onkeydown=e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();c.click()}};
}
function tryCatch(){resetScene();s.auto=false;poke();s.woke=-4;startTask();advance(4.5);s.breakWait=1.2;draw()}
$('catch').onclick=tryCatch;
function tryMove(name){
 const {rig,tailPose,t}=s;
 resetScene();Object.assign(s,{rig,tailPose,t,woke:t-4,blinkAt:t+2.45,auto:false});keepAwake();
 s.antic=name;s.anticTime=0;
 audition=cycles[name]||tricks[name]||null;
 draw();
}
function tab(a,b,first){
 $(a).setAttribute('aria-pressed',String(first));
 $(b).setAttribute('aria-pressed',String(!first));
}
function selectMoves(gifs){
 tab('gifs','extras',gifs);
 $('tryGifs').hidden=!gifs;$('tryMoves').hidden=gifs;
}
$('gifs').onclick=()=>selectMoves(true);
$('extras').onclick=()=>selectMoves(false);
for(const name of [...antics,'nap']){
 const button=document.createElement('button'), clip=cycles[name];
 button.textContent=anticNames[name];button.onclick=()=>tryMove(name);
 if(clip){
  const poster=document.createElement('span'),image=new Image(),sample=document.createElement('canvas');
  poster.className='poster';image.alt='';
  sample.width=348;sample.height=283;
  reset();s.auto=false;s.woke=-4;keepAwake();s.antic=name;
  advance(({back:1.15,roll:2.09,flop:2.43,nap:1.51})[name]??clip*.35);paint(sample,s);
  image.src=sample.toDataURL();
  poster.append(image);button.prepend(poster);
 }
 $(clip?'tryGifs':'tryMoves').append(button);
}

// Opt-in, same-origin, read-only local task feed. Never send a prompt to the page.
for(const [key,name] of Object.entries(providers))$('filter').add(new Option(name,key));
setChoice($('filter'),readPref('source',''));
$('provider').innerHTML=$('filter').innerHTML;
$('provider').value=$('filter').value;
const nativeDesk=window.webkit?.messageHandlers?.desk;
async function loadTasks(){
  if(nativeDesk)return nativeDesk.postMessage('tasks');
  if(location.protocol!=='http:'||!['localhost','127.0.0.1'].includes(location.hostname))throw Error();
  const response=await fetch('/api/tasks?auto',{headers:{'X-DutyCat':'preview'},cache:'no-store',signal:AbortSignal.timeout(4000)});
  if(!response.ok)throw Error();
  return response.json();
}
async function pollTasks(token){
 try{
  const {rows,connections}=await loadTasks();
  if(token!==generation)return;
  connected=true;
  $('sources').textContent=Object.entries(connections)
   .filter(([key])=>!$('filter').value||$('filter').value===key)
   .map(([key,state])=>providers[key]+' · '+state).join(' ｜ ');
  const selected=rows.filter(row=>!$('filter').value||row.source===$('filter').value);
  const running=selected.filter(j=>j.status==='busy');
  // endedAt also catches short commands that start and end between polls.
  let finished=0;
  for(const j of selected){
   if(j.endedAt>Math.max(since,previous.get(j.number)||0)&&j.endStatus==='done')finished++;
   if(j.endedAt)previous.set(j.number,j.endedAt);
  }
  syncTasks(running.map(j=>j.number),finished);
  const stopped=selected.filter(j=>j.status==='stopped').sort((a,b)=>b.endedAt-a.endedAt)[0];
  const jobs=$('jobs');
  if(nativeDesk&&running.length){
   const key=running.map(j=>j.number).join(',');
   if(jobs.dataset.running!==key){
    jobs.dataset.running=key;jobs.replaceChildren();
    for(const job of running){
     const button=document.createElement('button');
     button.textContent=providers[job.source]+' #'+taskID(job.number)+' ↗';
     button.onclick=()=>nativeDesk.postMessage('job:'+job.number).catch(err=>button.textContent=err.message);
     jobs.append(button);
    }
   }
  }else{
   delete jobs.dataset.running;
   const waiting=selected.find(j=>j.status==='waiting');
   jobs.textContent=running.map(j=>providers[j.source]+' #'+taskID(j.number)).join(' · ')||
     (waiting?'等你确认 · '+providers[waiting.source]+' #'+taskID(waiting.number):'')||
     (stopped&&stopped.endedAt>Date.now()/1000-60?'已停止 · '+providers[stopped.source]+' #'+taskID(stopped.number):'已连接，等待本机任务');
  }
 }catch{
  if(token!==generation)return;
  connected=false;delete $('jobs').dataset.running;
  $('sources').textContent='';
  $('jobs').textContent=nativeDesk?'工作台无法读取任务状态':location.protocol==='file:'?'请双击「启动值班室.command」开启联动':'未连接，请检查本机服务';
 }
 if(token===generation)pollTimer=setTimeout(()=>pollTasks(token),1000);
}
function selectMode(useLive){
 live=useLive;connected=false;generation++;clearTimeout(pollTimer);previous=new Map();since=Date.now()/1000;$('sources').textContent='';
 tab('demo','live',!live);
 $('simulate').hidden=live;$('connection').hidden=!live;$('jobs').replaceChildren();delete $('jobs').dataset.running;
 for(const button of document.querySelectorAll('.posters button,#catch,#replay'))button.disabled=live;
 resetScene();draw();
 if(live)pollTasks(generation);
}
$('live').onclick=()=>{if(!live)selectMode(true)};
$('demo').onclick=()=>{if(live)selectMode(false)};
$('filter').onchange=$('provider').onchange=e=>{
 $('filter').value=$('provider').value=e.target.value;savePref('source',e.target.value);
 if(live)selectMode(true);
};

const systemDark=matchMedia('(prefers-color-scheme: dark)');
setChoice($('appearance'),readPref('appearance','day'));
function renderTheme(){
 const mode=$('appearance').value;
 const night=mode==='night'||(mode==='auto'&&systemDark.matches);
 document.documentElement.classList.toggle('night',night);
 setIcon('theme',night?'sun':'moon',night?'切换到日间模式':'切换到夜间模式');
}
$('theme').onclick=()=>{
 $('appearance').value=document.documentElement.classList.contains('night')?'day':'night';
 $('appearance').onchange();
};
$('appearance').onchange=()=>{savePref('appearance',$('appearance').value);renderTheme()};
systemDark.addEventListener('change',renderTheme);renderTheme();
$('settingsButton').onclick=()=>$('prefs').showModal();
$('guide').onclick=()=>{$('instructions').open=true;$('prefs').showModal()};
$('close').onclick=()=>$('prefs').close();
function updateClock(){
 const now=new Date();
 $('clock').textContent=now.toLocaleDateString('zh-CN',{weekday:'short'})+' · '+now.toLocaleTimeString('zh-CN',{hour:'2-digit',minute:'2-digit',hour12:false});
}
updateClock();setInterval(updateClock,10000);

// A small fallback keeps file:// previews usable when JSON fetches are blocked.
let tracks=[{id:438803052,name:'Hot Milk',artist:"Snail's House"},
 {id:28830411,name:'Sunburst',artist:'Tobu/Itro'},{id:1938199,name:'September',artist:'Earth, Wind & Fire'}];
let index=0;
const likes=new Set(readPref('likes','').split(',').filter(Boolean));
setChoice($('music'),readPref('music','apple'));
$('player').innerHTML=$('music').innerHTML;$('player').value=$('music').value;
function renderTrack(){
 const track=tracks[index],platform=$('music').value;
 const q=encodeURIComponent(track.name+' '+track.artist);
 const urls={apple:'https://music.apple.com/search?term='+q,
  bili:'https://search.bilibili.com/all?keyword='+q,netease:'https://music.163.com/song?id='+track.id};
 $('song').textContent=$('song').title=track.name;
 $('artist').textContent=$('artist').title=track.artist;
 $('openSong').href=urls[platform];
 $('songStatus').textContent='';
 $('openSong').firstElementChild.textContent=platform==='netease'?(nativeDesk?'在网易云播放':'去听歌'):'去搜索';
 $('like').setAttribute('aria-pressed',String(likes.has(String(track.id))));
 $('like').title=likes.has(String(track.id))?'取消喜欢':'喜欢这首';
 document.querySelector('.album div').style.filter='hue-rotate('+index*42+'deg)';
}
$('music').onchange=$('player').onchange=e=>{
 $('music').value=$('player').value=e.target.value;
 savePref('music',e.target.value);renderTrack();
};
$('nextSong').onclick=()=>{index=(index+1)%tracks.length;renderTrack()};
$('like').onclick=()=>{
 const id=String(tracks[index].id);
 if(likes.has(id))likes.delete(id);else likes.add(id);
 savePref('likes',[...likes].join(','));renderTrack();
};
renderTrack();
resetScene();
const hash=location.hash.slice(1);
if(nativeDesk||hash==='live')selectMode(true);
else if(hash==='catch')tryCatch();
else if(hash==='gif')tryMove('back');
else if(Object.hasOwn(cycles,hash))tryMove(hash);
requestAnimationFrame(loop);
