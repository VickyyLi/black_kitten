// The ears hear it first. Shoulder, feet, head and tail then follow at their own pace.
function perform(a,key,time){
 const t=time%(cycles[key]||Infinity);
 const beat=(p,q,r,z)=>smooth(p,q,t)*(1-smooth(r,z,t));
 if(key==='startle'){
  a.alarm=beat(0,.10,.35,.7);a.ear=1.4*a.alarm;
  const u=clamp((t-.05)/.31);
  a.hop=3.7*u*(1-u);a.crouch=.42*beat(.31,.42,.44,.69);
  a.tail=.85*a.hop;a.wave=.48*a.hop;a.gaze=0;a.gazeY=0;
 }else if(key==='look'){
  const notice=beat(.20,.32,2.74,2.88),tilt=beat(.60,1.15,2.72,3.48);
  const check=beat(3,3.32,3.62,4.29);
  a.gaze=1.18*notice-.65*check;
  a.gazeY=-.62*beat(.3,.48,1.68,2.1)+.26*check;
  a.ear=beat(.05,.18,.20,.46)+.65*beat(1.86,1.97,2.01,2.24);
  a.faceAngle=.29*tilt+.06*beat(1.48,1.85,2.2,2.76)-.09*check;
  a.faceX=10*tilt-5*check;
  a.faceY=-4*beat(.47,.88,1.57,2.06)+2*check;
  a.squint=beat(2.8,2.91,2.98,3.16);
  a.tail=.42*beat(.49,1.15,1.4,2.29);
 }else if(key==='back'){
  // Two unhurried weight shifts per phrase, with a smaller nod on each offbeat.
  const phase=2*pi*(t-.23)/cycles.back;
  const sway=sin(phase),nod=sin(2*phase-.65);
  const nodPause=beat(.79,.98,1.24,1.45)+beat(2.39,2.58,2.84,3.05);
  a.phones=1;a.squint=1;
  a.faceAngle=-.34*sway;
  a.faceX=-12*sin(phase-.20);a.faceY=-3+5*nod;
  a.nod=(.13-.22*sin(2*phase-1.08))*(1-nodPause);
  a.beatHop=11*Math.max(0,-sin(2*phase-.96))**2;
  a.tailSide=.79*cos(phase-.53);a.gaze=-.64*sway;a.gazeY=-.24;
  a.ear=.25*nod;
 }else if(key==='leaf'){
  // The centre of mass moves horizontally only while the feet are off the floor.
  const fly=clamp((t-1.70)/.46),home=clamp((t-3.91)/.39),fall=clamp((t-.04)/2.12);
  const follow=beat(.15,.33,3.37,3.88),windup=beat(.81,1.48,1.61,1.79);
  const land=beat(2.05,2.24,2.28,2.76);
  a.leaf=beat(0,.29,3.45,3.82);
  a.leafX=211+19*sin(3*pi*fall)*(1-fall)-17*fall+15*beat(2.77,3.1,3.88,4.1);
  a.leafY=52+146*fall-9*sin(4*pi*fall)*(1-fall)-7*beat(2.75,2.94,2.96,3.14);
  a.gaze=follow*(1.14-.67*fly);a.gazeY=follow*mix(-.88,1.23,fall);
  a.faceX=7*follow-15*windup+8*fly*(1-home);
  a.faceY=-4*beat(.14,.37,.64,1.32)+7*beat(1.37,1.72,2.06,2.44)+5*beat(2.74,3,3.22,3.6);
  a.crouch=.96*windup+.87*land+.36*beat(2.39,2.67,3.3,3.62)+
   .47*beat(3.56,3.81,3.85,4.01)+.36*beat(4.18,4.35,4.38,4.61);
  a.hop=4*fly*(1-fly)*1.34+4*home*(1-home)*.8;
  a.slide=43*(fly-home);a.reach=beat(1.61,1.93,3.29,3.67);
  a.wave=.58*beat(2.46,2.7,2.74,2.92);
  a.tail=.66*windup+.37*land;
  a.squint=.85*beat(2.11,2.19,2.24,2.39);
  a.faceAngle=-.10*windup+.13*beat(2.14,2.45,3.13,3.6)-.10*beat(3.66,4,4.13,4.42);
 }else if(key==='peek'){
  a.cover=beat(.29,.84,3.13,3.77);
  a.peek=beat(1.37,1.77,2.63,2.96);
  a.crouch=.47*a.cover-.17*a.peek;
  a.squint=beat(.37,.58,3.25,3.68);
  a.gaze=.81*a.peek;a.faceAngle=-.19*a.peek;a.faceX=6*a.peek;
  a.ear=.66*beat(1.04,1.18,1.25,1.48);
 }else if(key==='smile'){
  const rub=beat(.16,.60,1.34,1.99);
  a.smile=beat(.13,.4,1.22,1.89);a.squint=a.smile;
  a.faceAngle=-.21*rub+.06*beat(1.33,1.67,1.73,2.16);
  a.faceX=-8*rub;a.faceY=5*beat(.03,.2,.26,.49)-6*rub;
  a.ear=-1.29*rub;a.tail=.42*beat(.31,.89,1.21,1.87);
 }else if(key==='atlas'){
  a.map=1;a.gaze=sin(t*2.5);a.gazeY=1;a.dip=.15+.05*sin(t*2.2);
  a.faceAngle=.08*sin(t*2.2);a.ear=.36*sin(t*4.4-.6);
 }else if(key==='stretch'){
  a.stretch=beat(.33,1.17,1.84,2.64);
  a.loaf=.78*beat(.18,.87,1.95,2.88);
  a.squint=beat(.38,.84,2.06,2.48);
  a.yawn=beat(.62,1.24,1.52,2.12);
  a.ear=-.92*a.stretch;a.faceY=-4*beat(2.31,2.68,2.77,3.16);
 }else if(key==='nap'||key==='roll'||key==='flop'){
  const end=cycles[key],rise=smooth(end-1,end-.06,t);
  a.loaf=smooth(.08,.71,t)*(1-rise);
  a.lids=1-beat(.41,.82,end-1.36,end-.94);
  a.gaze=0;a.gazeY=.46*(1-a.loaf);
  a.stretch=.45*beat(.03,.43,.51,.89)+.46*beat(end-1.28,end-.92,end-.77,end-.23);
  if(key==='roll'){
   // Watch the tip curl in, gather it to the chest, rock once, then let it go.
   a.hug=beat(.71,1.46,3.19,4.04);
   a.fore=beat(.85,1.35,3.07,3.71);
   a.roll=beat(1.31,1.98,2.08,2.72)+.42*beat(2.63,2.94,3.02,3.46);
   a.kick=beat(1.5,1.92,1.99,2.36)+.57*beat(2.46,2.7,2.78,3.07);
   a.lids=1-beat(1.09,1.39,3.44,3.85);
   a.gaze=beat(.21,.58,1.39,1.6)+.7*beat(3.18,3.53,3.97,4.46);
   a.smile=.78*a.hug;
  }else if(key==='flop'){
   // Draw the near paw under the chin before rolling away from the viewer.
   a.fore=.78*beat(.68,1.09,1.33,1.77)+.53*beat(3.07,3.34,3.51,3.83);
   a.turn=beat(1.13,1.94,2.72,3.58);
   a.kick=.83*beat(1.28,1.67,1.7,2.14)+.48*beat(2.83,3.09,3.12,3.45);
   a.faceAngle=.16*beat(.68,1.06,1.16,1.46);
  }
 }
}

const jointRates={phones:6,beatHop:21,nod:17,tailSide:12,gaze:25,gazeY:24,lids:23,squint:31,hop:35,slide:35,crouch:23,leafX:50,leafY:50,
 roll:13,turn:15,fore:14,kick:16,hug:13,loaf:12,ear:18,keyL:40,keyR:40,poke:18,push:13,ink:22};
function followPose(a,dt){
 for(const key of Object.keys(a)){
  const rate=jointRates[key] ?? (s.startle?21:10);
  s.rig[key]+=(a[key]-s.rig[key])*(-Math.expm1(-rate*dt));
 }
 advanceTail(dt);
}

function drawPet(canvas){
 const rect=canvas.getBoundingClientRect();
 const w=Math.round(rect.width*devicePixelRatio),h=Math.round(rect.height*devicePixelRatio);
 if(canvas.width!==w||canvas.height!==h){canvas.width=w;canvas.height=h}
 paint(canvas,s);
}
