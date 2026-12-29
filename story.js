const $=id=>document.getElementById(id),can=[...document.querySelectorAll('canvas')];
let playing=true,speed=1,zoom=false,last=0;
const previewFrame=createPosePlayer();
let audition=null;
function advancePreview(dt){
 if(audition===null){advance(dt);return}
 const part=Math.min(dt,audition);advance(part);audition-=part;
 if(audition<=1e-8){s.antic='home';s.anticTime=0;advance(dt-part)}
}
function phase(){if(s.startle)return '被抓现行 · 小黑吓了一跳';if(s.active.length&&s.end===null&&s.t-s.caughtAt<.83)return '复工 · 偷偷瞄你一眼';if(s.active.length&&s.end===null&&s.breakScene)return '嘘……点一下小黑试试';if(s.end!==null)return s.endLaptop?'收尾 · 合起电脑':s.rig.ink>.02?'收尾 · 盖好爪印，交稿':s.rig.seal>.05?'收尾 · 抬爪盖章':s.rig.penHold>.8?'收尾 · 收住笔尖':'收尾 · 放下铅笔';if(s.rest!==null||s.woke===null)return s.rest!==null&&s.t-s.rest<2.9?'收势 · 伏回爪子上':'待机 · 小黑睡着了';const a=s.t-s.woke;return a<.5?'醒来 · 耳尖先听到':a<1.05?'醒来 · 目光先到':a<2.2?'起身 · 爪子撑住地面':s.active.length?(s.rig.laptop>.5?(s.rig.typing>.5?'工作 · 双爪敲键盘':'工作 · 开合电脑'):(s.rig.penHold>.8?'工作 · 提笔写字':'工作 · 拿放铅笔')):('清醒 · '+(anticNames[s.antic]||'眨眨眼'))}
function draw(){can.forEach((c,i)=>{const w=Math.round(c.clientWidth*(devicePixelRatio||1));if(c.width!==w){c.width=w;c.height=Math.round(w*236/290)}previewFrame(c,s)});$('phase').textContent=phase();$('readout').textContent=(s.auto?'自动示范':'手动模拟')+'　'+s.t.toFixed(2)+' s';$('queue').textContent=(s.active.length?'进行中 '+s.active.map(n=>'#'+n).join('、'):'没有进行中的任务')+'　·　已完成 '+s.done;$('finish').disabled=!s.active.length;$('play').textContent=playing?'暂停':'播放'}
function loop(now){if(playing&&last)advancePreview(Math.min((now-last)/1000,.08)*speed);last=now;draw();requestAnimationFrame(loop)}
$('play').onclick=()=>{playing=!playing;draw()};$('step').onclick=()=>{playing=false;advancePreview(1/30);draw()};$('speed').onchange=e=>speed=+e.target.value;
$('zoom').onclick=()=>{zoom=!zoom;document.body.classList.toggle('large',zoom);$('zoom').textContent=zoom?'回到原尺寸':'放大 2×';draw()};
$('replay').onclick=()=>{audition=null;reset();s.shift=1;playing=true;last=0;draw()};$('start').onclick=()=>{audition=null;s.auto=false;startTask();draw()};$('finish').onclick=()=>{audition=null;s.auto=false;finishTask();draw()};can.forEach(c=>c.onclick=()=>{audition=null;s.auto=false;tapCat(null,previewFrame.canStartle());draw()});
function tryCatch(){audition=null;reset();s.auto=false;s.shift=1;poke();s.woke=-4;startTask();advance(4.5);s.breakWait=1.2;playing=true;last=0;draw()}
$('catch').onclick=tryCatch;
function tryMove(name){reset();s.auto=false;poke();s.woke=-4;s.antic='cap';advance(1);s.antic=name;s.anticTime=0;const clip=stickerClips[name];audition=clip?gifEntry+clip.ends[clip.ends.length-1]/1000:null;playing=true;last=0;draw()}
for(const name of [...antics,'nap']){const button=document.createElement('button');button.textContent=anticNames[name];button.onclick=()=>tryMove(name);$(stickerClips[name]?'tryGifs':'tryMoves').append(button)}
reset();s.shift=1;if(location.hash==='#catch')tryCatch();else if(location.hash==='#gif')tryMove('back');else if(location.hash!=='#startle'&&stickerClips[location.hash.slice(1)])tryMove(location.hash.slice(1));requestAnimationFrame(loop);
