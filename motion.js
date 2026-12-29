const neutral={up:0,lids:0,ear:0,brace:0,work:0,tail:0,roll:0,reach:0,gaze:0,gazeY:0,dip:0,push:0,stamp:0,seal:0,ink:0,paper:0,poke:0,smile:0,lean:0,squint:0,hop:0,wave:0,laptop:0,lid:0,grip:0,keyL:0,keyR:0,typing:0,cap:0,capPaw:0,faceAngle:0,faceX:0,phones:0,map:0,hug:0,turn:0,fore:0,kick:0,alarm:0};
const s={};
const entryTime=.38;
const cycles={back:3.2,look:4.6,roll:5.32,flop:4.96,nap:6.55,atlas:3.2};
const tricks={smile:2.2,stretch:3.32,peek:4.18,leaf:4.82};
const startleSpan=.80;
const antics=['leaf','back','flop','peek','cap','roll','look','stretch'];
const anticNames={stretch:'伸个懒腰',leaf:'压低身子扑叶子',back:'戴耳机回头',flop:'翻身窝好',peek:'捂脸偷看',cap:'拨瓶盖',roll:'抱尾打滚',look:'歪头张望',nap:'趴着打盹'};
function anticLength(key){
 if(key==='home')return 5.8;
 if(tricks[key])return tricks[key];
 const loop=cycles[key];if(!loop)return 6.2;
 return loop*Math.max(1,Math.round(4.5/loop));
}
// The desktop clock is monotonic even when WebKit drops frames. The storyboard
// uses its simulation clock instead, so slow motion and stepping still work.
function earNow(){return s.earClock ?? s.t}
function beginHeadphones(scene){
 const duration=180+Math.floor(Math.random()*121),now=earNow();
 if(s.earSuspended||s.earAway)return false;
 if(scene==='idle'&&Math.min((s.awakeUntil-Date.now())/1000,s.earLeaveAt-now)<duration+entryTime)return false;
 s.earSession={id:++s.earSerial,scene,duration,chosen:now,started:s.earClock==null?now:null};return true;
}
function headphonesFinished(){
 const e=s.earSession;if(!e)return true;
 return e.started==null ? earNow()-e.chosen>=5 : earNow()-e.started>=e.duration;
}
function headphonesVisible(){const e=s.earSession;if(e&&e.started==null)e.started=earNow()}
function stopHeadphones(){
 if(s.breakScene?.clip==='back')endBreak(false);
 if(s.antic==='back'){s.antic='home';s.anticTime=0}
 s.earSession=null;
}
Object.assign(neutral,{crouch:0,slide:0,nod:0,tailSide:0,beatHop:0,faceY:0,stretch:0,yawn:0,loaf:0,cover:0,peek:0,leaf:0,leafX:0,leafY:0,penHold:0,penPaw:0,penLift:0});
function pickAntic(){
 if(!s.bag.length){s.bag=antics.slice();for(let i=s.bag.length-1;i>0;i--){const j=Math.floor(Math.random()*(i+1));[s.bag[i],s.bag[j]]=[s.bag[j],s.bag[i]]}if(s.bag[0]===s.antic)s.bag.reverse()}
 s.antic=s.bag.shift();s.anticTime=0;
 if(s.antic==='back'&&!beginHeadphones('idle'))s.antic=s.bag.shift()||'cap';
}
const tailRest=[2.95,3.06,3.23,4.24,5.64,6.13,6.37,6.46];
const tailSit =[2.86,3.08,3.40,3.78,4.18,4.54,4.92,5.25];
function reset(){Object.assign(s,{t:0,auto:true,didStart:false,didEnd:false,active:[],serial:0,done:0,woke:null,awakeUntil:0,earSerial:0,earSession:null,earClock:null,earLeaveAt:Infinity,earAway:false,earSuspended:false,playTime:0,bag:[],trick:null,antic:null,anticTime:0,shift:0,workTime:0,workSpan:0,poseTime:0,wasBusy:false,endLaptop:false,rest:null,end:null,pending:0,poked:-10,gesture:"",gestureAt:-20,hold:false,hover:0,drag:0,pointer:0,blinkAt:3.1,blinks:0,rig:{...neutral},tailPose:{angles:tailRest.slice(),speed:tailRest.map(()=>0),wave:tailRest.map(()=>0)},penTime:0,penBreak:0,nextBreak:0,releaseHold:null,delivered:false,breakScene:null,startle:null,lastBreakClip:null,breakWait:30+Math.random()*45,caughtAt:-10});}
function endBreak(caught){
 const clip=s.breakScene?.clip;
 if(clip==='back')s.earSession=null;
 s.breakScene=null;s.breakWait=(caught?90:50)+Math.random()*70;
 if(caught){s.gesture='';if(clip)s.startle={at:s.t,clip,ids:[...s.active]};else s.caughtAt=s.t}
}
function onBreak(dt){
 const busy=s.active.length>0&&s.end===null;
 if(s.startle){
  const beat=s.startle;
  if(busy&&beat.ids.some(id=>s.active.includes(id))){
   if(s.t+1e-8<beat.at+startleSpan)return true;
   s.caughtAt=beat.at+startleSpan;
  }
  s.startle=null;
 }
 if(s.breakScene){
  if(busy&&(s.breakScene.clip==='back'?!headphonesFinished():s.t<s.breakScene.until))return true;
  endBreak(false);return false;
 }
 if(!busy||!s.wasBusy||s.workTime<2||s.drag||s.t-s.gestureAt<1.75)return false;
 s.breakWait-=dt;
 if(s.breakWait>0||s.rig.work<.95||s.workSpan-s.poseTime<2)return false;
 const regular=['back','roll','look'].filter(k=>k!==s.lastBreakClip);
 const clip=s.lastBreakClip!=='atlas'&&Math.random()<.18?'atlas':regular[Math.floor(Math.random()*regular.length)];
 if(clip==='back'){
  if(!beginHeadphones('break')){s.breakWait=50;return false}
  s.breakScene={clip,at:s.t};s.lastBreakClip=clip;return true;
 }
 const loop=cycles[clip];
 // Stop on a complete motion cycle, between one and two minutes if nobody catches him.
 const minLoops=Math.ceil(60/loop),maxLoops=Math.floor(120/loop);
 const loops=minLoops+Math.floor(Math.random()*(maxLoops-minLoops+1));
 s.breakScene={clip,at:s.t,until:s.t+loop*loops};
 s.lastBreakClip=clip;return true;
}
function playTrick(key){
 stopHeadphones();if(s.breakScene)endBreak(false);
 s.startle=null;s.antic=null;s.gesture='';poke();
 // When already curled up, start with the cheek on the paw.
 const down=(key==='nap'||key==='roll'||key==='flop') && (s.rig.up<.1||s.rig.loaf>.9);
 s.trick={key,at:s.t-(down ? .83 : 0)};
}
function tapCat(gesture){
 s.trick=null;
 if(s.startle)return;
 if(s.breakScene&&s.active.length&&s.end===null){endBreak(true);return}
 if(s.earSession)stopHeadphones();
 if((gesture==='play'||gesture==='smile')&&!s.active.length&&s.end===null){playTrick(gesture==='play'?'roll':'smile');return}
 if(gesture)react(gesture);else poke();
}
function startPiece(){
 s.workTime=0;
 if(!s.endLaptop){s.penTime=0;s.penBreak=0;s.nextBreak=1.3+4+Math.random()*8}
}
function beginWorkPose(laptop){
 s.endLaptop=laptop;s.workSpan=60+Math.random()*120;s.poseTime=0;startPiece();
}
function advanceTail(dt){
 const v=s.rig,{angles,speed,wave}=s.tailPose;
 // A slow sweep, a hold, then an easier return; the rhythm drifts independently of the paws.
 const beat=(s.t+.82*sin(s.t*.46))%7.8;
 const sweep=smooth(.4,1.65,beat)-1.7*smooth(2.45,4.75,beat)+.7*smooth(5.65,7.4,beat);
 let drive=v.up*((.48-.31*v.work)*sweep+.60*v.crouch-.40*v.loaf);
 const flight=clamp(.68*v.hop+.006*v.slide);
 const tip=v.up*(.68*v.tail+.86*v.capPaw+.52*v.stamp-.40*v.peek);
 for(let i=0;i<angles.length;i++){
  const u=i/(angles.length-1);
  wave[i]+=(drive-wave[i])*(-Math.expm1(-(24-9*u)*dt));drive=wave[i];
  let target=tailRest[i]+(tailSit[i]-tailRest[i])*v.up+(.19+.99*u)*wave[i]+u*u*tip;
  target+=(3.23-target)*flight*u;
  // Damped angular follow-through; a pose change never resets the tip's momentum.
  const rate=15-5*u;
  const pull=.78*Math.tanh((target-angles[i])/.78);
  speed[i]+=(rate*rate*pull-2*(.94-.19*u)*rate*speed[i])*dt;
  angles[i]+=speed[i]*dt;
 }
}
function startTask(){s.trick=null;s.active.push(++s.serial);if(s.woke===null||s.rest!==null){s.woke=s.t;s.blinkAt=s.t+2.45;s.rest=null}}
function finishTask(){if(!s.active.length)return; s.trick=null;s.startle=null;s.active.shift();if(!s.active.length)keepAwake();s.done++;if(s.end===null)s.end=s.t;else s.pending++}
function react(name){s.gesture=name;s.gestureAt=s.t;s.hold=false;poke()}
function keepAwake(){s.awakeUntil=Date.now()+600000}
function poke(){keepAwake();s.poked=s.t;if(s.woke===null||s.rest!==null){s.woke=s.t;s.blinkAt=s.t+2.45;s.rest=null}}
function capOffset(){const phase=s.playTime%12,u=phase%6;return (phase<6?1:-1)*(smooth(.68,2.8,u)-.5)}
function blink(t){const a=t-s.blinkAt;return smooth(0,.072,a)*(1-smooth(.11,.255,a))}
s.eye=blink;
function tick(dt){
 s.t+=dt;if(s.auto){if(!s.didStart&&s.t>=1.45){s.didStart=true;startTask()}if(!s.didEnd&&s.didStart&&s.workTime>=9){s.didEnd=true;finishTask()}}
 if(s.end!==null&&s.t-s.end>=(s.endLaptop?2.16:2.7)){s.delivered=!s.endLaptop;s.releaseHold=null;if(s.pending){s.pending--;s.end=s.t}else{s.end=null;if(s.active.length)startPiece()}}
 if(s.woke!==null&&!s.active.length&&s.end===null&&s.rest===null&&s.t-s.woke>5&&Date.now()>=s.awakeUntil)s.rest=s.t;
 if(s.rest!==null&&s.t-s.rest>3.6)s.woke=null;
 if(s.woke!==null&&s.t>s.blinkAt+.39){s.blinks++;s.blinkAt+=4.3+.9*sin(s.blinks*2.1)}
 const age=s.woke===null?-1:s.t-s.woke,settle=s.rest===null?1:1-smooth(.5,2.9,s.t-s.rest);
 const e=s.end===null?-1:s.t-s.end;const work=Number(s.active.length>0||e>=0);
 if(s.earSession?.scene==='idle'&&(work||s.drag||s.rest!==null))stopHeadphones();
 // The job feed and completion queue stay live; only the visible work animation waits.
 if(s.trick){
  const {key,at}=s.trick;
  const length=key==='back'?cycles.back*2:tricks[key]||cycles[key];
  if(s.t-at<length){
   const a={...neutral,up:1,lids:1,brace:1};
   perform(a,key,s.t-at);followPose(a,dt);return;
  }
  s.trick=null;s.antic='home';s.anticTime=0;
 }
 if(onBreak(dt)){
  const pose={...neutral,up:1,lids:1,brace:1};
  const scene=s.startle||s.breakScene;
  perform(pose,s.startle?'startle':scene.clip,s.t-scene.at);
  followPose(pose,dt);return;
 }
 {
  const a={...neutral};a.ear=smooth(0,.39,age)*(1-smooth(.45,1.6,age))*settle;
  a.lids=smooth(.27,.61,age)*settle;a.up=smooth(.68,2.04,age)*settle;
  // Wake in stages, with the front paws planted until the chest comes up.
  a.stretch=.68*smooth(.52,.96,age)*(1-smooth(1.04,1.67,age));
  a.squint=.86*smooth(.64,.93,age)*(1-smooth(1.09,1.52,age));
  a.yawn=.78*smooth(.68,.95,age)*(1-smooth(1.08,1.43,age));
  a.brace=smooth(.7,1.12,age)*settle;a.work=smooth(2.0,2.6,age)*work;
  a.poke=Math.exp(-4*Math.max(0,s.t-s.poked))*sin(9*(s.t-s.poked));
  a.gaze=(work ? .68+.26*sin(s.t*2) : .21*sin(s.t*.83))*smooth(.44,1.3,age)*settle;
  a.gazeY=.75*a.gaze;
  {a.paper=a.work;a.reach=a.work*(.76+.16*sin(s.t*2));a.gaze+=a.work*.6*sin(s.t*2.2);a.dip=a.work*.17}
  const busy=s.active.length>0;
  if(busy&&!s.wasBusy&&e<0){if(!s.workSpan)beginWorkPose(++s.shift%2===1);else startPiece()}
  s.wasBusy=busy;
  if(busy&&e<0&&age>1.9){s.workTime+=dt;s.poseTime+=dt;if(s.poseTime>=s.workSpan)beginWorkPose(!s.endLaptop)}
  const beat=s.workTime,left=s.workSpan-s.poseTime,computer=(busy||e>=0)&&s.endLaptop;
  if(busy||e>=0)s.delivered=false;
  if(!computer && busy && e<0){
   a.paper=a.work;a.gazeY=1;a.dip=.14;
   a.penPaw=smooth(0,.45,beat)*smooth(0,.45,left);
   a.penHold=smooth(.45,1.12,beat)*smooth(.45,1.2,left);
   if(beat>=s.nextBreak){s.penBreak=beat+.6+Math.random()*1.2;s.nextBreak=s.penBreak+4+Math.random()*8}
   if(beat>=1.3&&s.rig.penHold>.98&&s.rig.penLift<.04&&left>1.2&&beat>=s.penBreak)s.penTime+=dt;
   a.penLift=beat<s.penBreak?1:0;
   a.gaze=.8+.4*sin(s.penTime*2);a.dip+=.05*sin(s.penTime*5);
  }
  if(computer){
   a.laptop=a.work*(e<0?1:1-smooth(1.3,2.08,e));a.reach=0;a.paper=0;
   a.lid=smooth(.52,1.48,beat)*smooth(.28,1.15,left)*(e<0?1:1-smooth(.25,1.2,e));
   a.grip=e<0?smooth(.12,.48,beat)*(1-smooth(1.45,1.85,beat))+smooth(0,.28,left)*(1-smooth(1.2,1.6,left)):a.lid;
   a.typing=e<0?smooth(1.55,2,beat)*smooth(1.3,1.75,left):0;
   const burst=1-smooth(.72,.95,sin(beat*2.4+.55*sin(beat*1.8)));
   const rhythm=beat*18+1.4*sin(beat*2.1);
   a.keyL=a.typing*burst*(.5+.5*sin(rhythm));a.keyR=a.typing*burst*(.5+.5*sin(rhythm+3.4));
   a.gaze=.95;a.gazeY=burst*.8;a.dip=.12+.10*a.keyL;a.tail=a.typing*(.3+.55*burst);
  }
  if(e>=0){
   a.up=Math.max(a.up,.92);a.lids=Math.max(a.lids,.94);a.gaze=.9;a.tail=0;
   a.reach=.97*(1-smooth(1.4,2.04,e));
   if(!computer){
    if(s.releaseHold===null)s.releaseHold=s.rig.penHold;
    const f=e-.18;a.paper=1;
    if(f<0&&s.releaseHold>.98&&s.rig.penLift<.04&&beat>=s.penBreak)s.penTime+=dt;
    a.penPaw=1-smooth(.50,.84,f);a.penHold=s.releaseHold*(1-smooth(0,.50,f));
    a.seal=smooth(.64,1.11,f)*(1-smooth(1.58,1.88,f));
    a.stamp=smooth(.64,1.07,f)*(1-smooth(1.12,1.33,f));
    a.ink=smooth(1.33,1.41,f);a.push=smooth(1.70,2.33,f);
    a.reach=1-smooth(1.82,2.40,f);
   }else a.reach=0;
  }
  if(s.delivered && !work && e<0){a.ink=1;a.push=1;a.paper=1}
  if(!work && age>2.2 && s.rest===null && !s.drag){
   const expired=s.antic==='back'&&s.earSession ? headphonesFinished():s.anticTime>=anticLength(s.antic);
   if(!s.antic||expired){
    if(s.antic==='back')s.earSession=null;
    if(s.antic!=='home'){s.antic='home';s.anticTime=0}else pickAntic();
   }
   const u=s.anticTime+=dt;
   if(cycles[s.antic]||tricks[s.antic])perform(a,s.antic,u);
   else if(s.antic==='cap'){a.cap=1;s.playTime+=dt;const beat=s.playTime%6;
   a.capPaw=smooth(.1,.65,beat)*(1-smooth(.8,1.25,beat));
   a.gaze=-.65+.7*capOffset();a.gazeY=.95;a.dip=.24*a.capPaw;a.tail=.12*smooth(1,2,beat)*(1-smooth(3,4,beat));
   }
  }
  if(work){s.antic=null;s.anticTime=0}
  const glance=beat%13.7;
  if(computer&&e<0&&glance>6&&glance<8){const pause=smooth(6,6.35,glance)*(1-smooth(7.5,8,glance));a.keyR*=1-pause;a.keyL*=1-pause;a.cover=.72*pause;a.peek=pause;a.gazeY-=.9*pause}
  const g=s.t-s.gestureAt,envelope=smooth(0,.23,g)*(1-smooth(.75,1.75,g));
  const hover=s.hover*(1-a.work*.8), dragging=s.drag;
  a.lids=Math.max(a.lids,hover*.84*settle*Number(s.woke!==null),dragging*.92);
  a.ear+=hover*.55+dragging*.45;a.gaze+=hover*s.pointer;
  a.faceX+=6*hover*s.pointer*(1-a.loaf);a.lean-=.21*dragging;
  if(s.gesture==="smile"){a.smile=envelope;a.squint=Math.max(a.squint,.91*envelope);a.wave=.36*envelope}
  if(s.gesture==="sideeye"){a.squint=Math.max(a.squint,.50*envelope);a.gaze-=envelope;a.ear+=envelope*.8}
  if(s.gesture==="land"){a.dip+=.74*envelope*(.65+.35*Math.cos(g*9));a.ear+=.55*envelope}
  if(busy&&e<0){const u=s.t-s.caughtAt,glance=smooth(0,.12,u)*(1-smooth(.3,.83,u));
   a.ear+=1.1*glance;a.gaze+=(s.pointer-a.gaze)*glance;a.gazeY*=1-glance}
  // Always start from the current pose, including during input interruptions.
  followPose(a,dt);
 }
}
function advance(d){while(d>1e-8){let step=Math.min(d,1/120);tick(step);d-=step}}

// Desktop and local web view consume the same task transitions.
function syncTasks(ids,finished){
  if(finished||ids.some(id=>!s.active.includes(id))){s.trick=null;if(s.earSession)stopHeadphones()}
  if(s.breakScene&&(finished||!ids.some(id=>s.active.includes(id))))endBreak(false);
  if(s.startle&&(finished||!ids.some(id=>s.startle.ids.includes(id))))s.startle=null;
  if((ids.length||finished)&&(s.woke===null||s.rest!==null)){s.woke=s.t;s.rest=null}
  if(!ids.length&&(s.active.length||finished))keepAwake();
  s.active=ids;
  if(finished>0){s.done+=finished;if(s.end===null){s.end=s.t;finished--}s.pending+=finished}
 }
