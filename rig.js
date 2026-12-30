// All poses use this one rig. Dimensions are in a 290 × 236 artboard.
// Face proportions and palette traced from the seated reference: wide rings,
// mint ear triangles, warm outline, second little face at the crown.
const coat='#100f12', line='#392d26', cream='#fcf8d9', mint='#b0cc93';
const sin=Math.sin,cos=Math.cos,pi=Math.PI;
const clamp=(x,a=0,b=1)=>Math.min(b,Math.max(a,x));
function smooth(a,b,x){const u=clamp((x-a)/(b-a));return u*u*(3-2*u)}
const lineTime=3.15,writeTime=2.4,phrases=[[0,.27],[.33,.65],[.72,1]];
function pencilPoint(row,u){
 const angle=u*(29+3*row)+row*1.7;
 return [-24+(38-3*row)*u+.95*sin(angle),-7+row*6.7+1.55*sin(angle)+.65*sin(angle*1.7)];
}
function noteNib(t){
 const row=Math.floor(t/lineTime)%3,beat=t%lineTime,u=smooth(0,writeTime,beat);
 const pt=pencilPoint(row,u),next=pencilPoint((row+1)%3,0),r=smooth(writeTime+.12,lineTime,beat);
 const lift=(a,b)=>u>a&&u<b?1.8*sin(pi*(u-a)/(b-a)):0;
 return [pt[0]+(next[0]-pt[0])*r,pt[1]+(next[1]-pt[1])*r-6*sin(pi*r)-lift(.27,.33)-lift(.65,.72)];
}
// Only the current sheet is drawn. The newest mark ends at the same point as the nib.
function drawPencilMarks(c,t){
 c.beginPath();c.strokeStyle='#282422';c.lineWidth=1.85;c.lineCap='round';c.lineJoin='round';
 const page=t%(3*lineTime);
 for(let row=0;row<3;row++){
  const reached=smooth(0,writeTime,page-row*lineTime);
  for(const [from,to] of phrases){
   const end=Math.min(to,reached);if(end<=from)break;
   c.moveTo(...pencilPoint(row,from));
   for(let u=from+.025;u<end;u+=.025)c.lineTo(...pencilPoint(row,u));
   c.lineTo(...pencilPoint(row,end));
  }
 }
 c.stroke();
}
const tailLengths=[14,14,15,15,14,12,10,8];
const curledTail=[[166,181],[180,182],[193,184],[207,186],[218,184],[225,179],[230,172],[231,164],[230,157]];
const heldTail=[[175,177],[194,176],[204,162],[195,146],[178,139],[157,143],[136,145],[122,138],[121,126]];
const mix=(a,b,u)=>a+(b-a)*u;
function tailOutline(angles,x,y,tuck,flick,v){
 const center=[],left=[],right=[];
 for(let i=0;i<=angles.length;i++){
  const u=i/angles.length;
  const tx=mix(x,mix(curledTail[i][0],heldTail[i][0]-3*v.roll*u,v.hug),tuck);
  const ty=mix(y,mix(curledTail[i][1]+flick*u**3,heldTail[i][1]-10*v.roll*u,v.hug),tuck);
  // Sway from the base. A trailing bend at the tip keeps the length visible.
  const sway=v.tailSide*14*u*u;
  center.push([mix(tx,114-82*sin(u*1.67)+sway,v.phones),
               mix(ty,181+12*sin(pi*u)-u**3*(32+15*v.nod)-sway,v.phones)]);
  if(i<angles.length){x+=tailLengths[i]*cos(angles[i]);y+=tailLengths[i]*sin(angles[i])}
 }
 let nx,ny;
 for(let i=0;i<center.length;i++){
  const prev=center[Math.max(0,i-1)],next=center[Math.min(i+1,center.length-1)];
  const dx=next[0]-prev[0],dy=next[1]-prev[1],d=Math.hypot(dx,dy)||1;
  const r=7.1-(3.8-3*v.phones-2*v.hug)*smooth(.08,1,i/angles.length);nx=-r*dy/d;ny=r*dx/d;
  left.push([center[i][0]+nx,center[i][1]+ny]);right.push([center[i][0]-nx,center[i][1]-ny]);
 }
 // Midpoint quadratics round the joints; continue around the tip in its own tangent direction.
 function edge(points){let d='';for(let j=1;j<points.length-1;j++){const p=points[j],q=points[j+1];d+=' Q'+p+' '+[(p[0]+q[0])/2,(p[1]+q[1])/2]}return d+' L'+points[points.length-1]}
 const end=center[center.length-1],tip=[end[0]+2*ny,end[1]-2*nx];
 right.reverse();return 'M'+left[0]+edge(left)+' Q'+tip+' '+right[0]+edge(right)+' Z';
}
// Cubics fitted to the matted reference (ears, crown companion and neck excluded).
// Registered to the same 129-unit skull as the seated rig, not the picture's bounding box.
const workCheeks=[[-64.47,7.05],[-62.6,-16.48],[-48.96,-38.6],[-28.93,-50.63],[-9.1,-56.18],[15.24,-58.5],[32.53,-46.33],[48.09,-35.14],[65.4,-19.44],[63.85,3.93],[65.98,22.17],[57.82,42.12],[40.09,50.37],[15.76,60.66],[-12.11,59.29],[-36.22,49.3],[-55.84,42.58],[-59.2,24.25],[-64.47,7.05]];
// Crown and visible cheek/jaw samples from the first frame of look.gif, with the
// ear triangles and narrow neck omitted. Keep this curve even when the cat is idle.
const gifCheeks=[[-64.53,.89],[-67.82,-22.23],[-53.9,-47.35],[-29.82,-51.62],[-9.03,-56.7],[14.59,-57.43],[34.26,-48.06],[54.02,-43.51],[67.71,-22.57],[64.53,-2.67],[64.65,13.91],[58.55,30.77],[44.94,40.94],[18.32,60.53],[-20.56,58.94],[-47.62,40.94],[-60.19,31.9],[-66.91,16.01],[-64.53,.89]];
function cheekOutline(q,w,profile){
 const pt=(a,b,t)=>[mix(a[0],b[0],t),mix(a[1],b[1],t)];
 const point=(i,side)=>pt(pt(gifCheeks[i],workCheeks[i],w),side,profile*.78);
 let d='M'+point(0,q[0]);
 for(let j=1,i=1;j<q.length;j+=2,i+=3){
  d+=' C'+point(i,pt(q[j-1],q[j],2/3))+' '+point(i+1,pt(q[j+1],q[j],2/3))+' '+point(i+2,q[j+1])
 }
 return d+'Z';
}
function paint(canvas,s){
 const c=canvas.getContext('2d');c.setTransform(canvas.width/290,0,0,canvas.height/236,0,0);c.clearRect(0,0,290,236);
 const t=s.t,v=s.rig,alarm=v.alarm||0,awake=v.up,work=v.work,blink=s.eye(t),tiny=s.eye(t-.12);
 const shape=(str,fill=coat,stroke=line,w=3)=>{const p=new Path2D(str);if(fill){c.fillStyle=fill;c.fill(p)}if(stroke){c.strokeStyle=stroke;c.lineJoin='round';c.lineCap='round';c.lineWidth=w;c.stroke(p)}};
 const oval=(x,y,rx,ry,fill,stroke=null,w=2)=>{c.beginPath();c.ellipse(x,y,rx,ry,0,0,2*pi);if(fill){c.fillStyle=fill;c.fill()}if(stroke){c.lineWidth=w;c.strokeStyle=stroke;c.stroke()}};
 const at=(x,y,angle,draw)=>{c.save();c.translate(x,y);c.rotate(angle);draw();c.restore()};
 const capX=87+26*capOffset(),capY=204;
 const settle=1-awake*(1-v.loaf);
 const fold=smooth(0,.78,settle),chin=smooth(.26,1,settle);
 const curl=v.hug,rock=v.roll,back=v.turn,stretch=v.stretch;
 const music=v.phones,napTime=s.trick?.key==='nap'?s.t-s.trick.at:s.antic==='nap'?s.anticTime:t;
 const phase=2*pi*napTime/2.85,rest=chin*(1-curl);
 const shoulder=7*curl+8*rock-5*back;
 const rump=182-9*curl-7*rock+7*stretch;
 oval(130+v.slide+5*fold,203,57+34*fold-12*curl-12*v.hop,3.4-.8*v.hop,'#cdd3bc');
 const yaw=.38*back-.085*v.gaze,profile=sin(yaw);
 if(v.cap>.001)at(capX,capY,.16*sin(capOffset()*16),()=>{
  c.globalAlpha*=v.cap;
  oval(0,0,9,4,'#86bcb1','#526e65',1.4);oval(0,-2.8,9,3.8,'#ccede0','#526e65',1.4);oval(4*sin(10*capOffset()),-3,1.8,1,'#689e91');
 });
 if(v.leaf>.01){c.save();c.globalAlpha=v.leaf;at(v.leafX,v.leafY,.42*sin(t*4),()=>{shape('M-9 4 Q-7 -7 11 -7 Q11 5 -9 4Z','#c5ab55','#84713e',1.4);shape('M-12 6 L7 -4',null,'#84713e',1)});c.restore()}
 // Keep the planted feet fixed while the shoulder and neck compress.
 c.save();c.translate(130+v.slide,200-v.hop*16);c.rotate(v.lean);c.translate(-130,-200);
 const breath=mix(sin(t*2.05),sin(phase),fold);
 const hip=171+11*fold-2.3*alarm+12*v.crouch;
 const hy=107+v.faceY+18*fold+21*chin+24*v.crouch-3*curl+v.dip*24+v.push*v.dip*7+
  breath*mix(1.1,1.4,chin)-4*stretch-1.5*back-2.3*rock;
 const hx=v.faceX+9*v.crouch+mix(120,96,chin)+shoulder+5*music+v.push*v.dip*9+v.dip*9-11*stretch;
 const wrap=smooth(.21,.88,settle);
 const tail=tailOutline(s.tailPose.angles,106,hip+12,wrap,5*cos(phase-.6)+22*back-15*stretch,v);
 shape(tail,coat,line,2.7);
 // Lower the sternum before the chin. During a stretch the hips stay high
 // while the front paws reach forward and plant independently.
 const pt=(x,y,X,Y)=>[mix(x+(126-x)*.24*music,X,fold),mix(y,Y,fold)];
 const arch=37*stretch+9*curl+12*v.kick;
 shape('M'+pt(96,200,107+shoulder,197)+' C'+pt(69-6*v.crouch,198,90+shoulder,183)+' '+pt(85-5*v.crouch,177,107,159)+' '+pt(hx-16,hy+43,134,153+breath-arch*.35)+
  ' Q'+pt(hx+5,hy+16,rump-7,127+5*breath-arch)+' '+pt(hx+23,hy+43,rump+16,149+2*breath-arch)+
  ' C'+pt(149,171,rump+28,158-arch)+' '+pt(170,188,rump+38,196)+' '+pt(158,198,rump+19,197)+
  ' Q'+pt(145,205,157,202)+' '+pt(96,200,107+shoulder,197)+'Z');
 const pawsOut=Math.max(work,v.capPaw,v.wave,v.reach,v.map)*(1-fold);
 c.save();c.globalAlpha*=pawsOut;
 oval(103,197,12,5,coat,line);oval(145,197,12,5,coat,line);c.restore();
 if(pawsOut<1){c.save();c.globalAlpha*=.75*(1-pawsOut)*(1-fold);shape('M96 196 Q99 200 105 199 M143 199 Q149 200 151 196',null,line,1.5);c.restore()}
 // The prop stays on the table. Reach only starts after the gaze has arrived.
 const push=v.push,lift=v.stamp,place=v.paper,paperX=174+push*22,paperY=194,tilt=-.045+.07*push;
 if(place>.005){c.save();c.globalAlpha=place;
 at(paperX,paperY,tilt,()=>{
  const w=21+49*place,h=25,page='M'+(-w/2)+' '+(-h/2)+' l'+w+' -3 l5 25 l-'+w+' 4 Z';
  const sheet=()=>shape(page,'#fcf3cc','#a7936f',1.4);sheet();
  const curl=(1-v.reach)*4;shape('M'+(w/2-6)+' '+(-h/2-2)+' q6 '+(-curl-3)+' 7 '+curl,null,'#ae9774',1.4);
  const turn=smooth(2*lineTime+writeTime+.12,3*lineTime,s.penTime%(3*lineTime));
  c.save();if(turn>0){c.globalAlpha*=1-turn;c.translate(14*turn,-3*turn);sheet()}
  c.clip(new Path2D(page));drawPencilMarks(c,s.penTime);c.restore();
  if(v.ink>.005){c.save();c.globalAlpha*=v.ink;at(21,2,-.22,()=>{oval(0,0,6,5.6,null,'#ae5146',1.3);oval(0,1.5,3.1,2.4,'#b55c4a');for(let j=-1;j<=1;j++)oval(j*2.4,-1.9-Math.cos(j)*.8,1,1.35,'#b55c4a')});c.restore()}
 });
 c.restore()}
 // Seen from the left: the screen turns about the far edge of the keyboard.
 const angle=v.lid*1.55,dx=-43*cos(angle),dy=-43*sin(angle),edgeX=176+dx,edgeY=201+dy;
 if(v.laptop>.001){c.save();c.globalAlpha=v.laptop;
  shape('M122 199 L145 184 196 185 176 201 Z','#abc3bb','#455852',2);
  for(let row=0;row<3;row++)for(let k=0;k<6;k++){
   const x=132+row*4+k*6.9,y=196-row*3.5;
   shape('M'+x+' '+y+' l4.6 .12 2.3 -1.8 -4.6 -.12 Z','#536763',null);
  }
  shape('M176 201 l20 -16 '+ 'l'+dx+' '+dy+' l-20 16 Z','#526968','#344747',2.4);
  if(v.lid>.45){shape('M179 195 l14 -11 l'+(dx*.78)+' '+(dy*.78)+' l-14 11 Z','#aee4ce',null)}
  c.restore();
 }
 // One continuous fur outline from shoulder to curled toes, with a tucked elbow.
 function arm(x,y,px,py,side){
  c.save();c.translate(x,y);c.scale(side,1);
  const u=(px-x)*side,h=py-y;
  shape('M-6 0 Q-8 '+(h*.68)+' '+(u-8)+' '+(h+1)+' Q'+(u-5)+' '+(h+4)+' '+(u+1)+' '+(h+4)+' Q'+(u+9)+' '+(h+4)+' '+(u+8)+' '+(h-.8)+' Q'+(u+7)+' '+(h-5)+' '+(u+1)+' '+(h-5)+' Q-1 '+(h*.55)+' 6 0',coat,line,2.2);
  shape('M'+(u+3)+' '+(h+3)+' q1 -1.4 .5 -2.7',null,'#54443b',.95);c.restore();
 }
 const keys=v.typing;
 const nib=noteNib(s.penTime),hold=v.penHold;
 const nipX=mix(158,paperX+nib[0]*cos(tilt)-nib[1]*sin(tilt),hold);
 const nipY=mix(210,paperY+nib[0]*sin(tilt)+nib[1]*cos(tilt)-4*v.penLift,hold)-6*sin(pi*hold);
 const pencilAngle=mix(-.035,-1.18+.085*sin(s.penTime*12),hold);
 if(place>.005){c.save();c.globalAlpha=place;at(nipX,nipY,pencilAngle,()=>{
  shape('M0 0 L7 -2.7 L36 -2.7 Q40 -2.7 40 0 Q40 2.7 36 2.7 L7 2.7 Z','#e8aa50','#624b35',1.55);
  shape('M1 0 L7 -2.3 7 2.3 Z','#f4d4a0',null);shape('M0 0 L3 -1.1 3 1.1 Z','#36383a',null);
  shape('M33 -2.4 L36 -2.4 36 2.4 33 2.4Z','#e7d3b0',null);shape('M8 -1.2 L32 -1.2',null,'#ffe3a4',.95);
 });c.restore()}
 const gripX=nipX+11*cos(pencilAngle),gripY=nipY+11*sin(pencilAngle),write=v.penPaw;
 c.save();c.globalAlpha=(1-v.cover)*pawsOut;
 const pounce=v.leaf*v.reach;
 const foreX=mix(mix(145+12*v.reach+37*v.seal,158,keys),edgeX,v.grip)+12*pounce*v.hop;
 const foreY=mix(mix(198-5*v.reach-lift*14,191-14*v.keyR,keys),edgeY,v.grip)+pounce*(5-11*v.hop);
 arm(115,hip-6,mix(114+(capX+3-114)*v.capPaw+18*pounce,134,keys)+27*write,mix(198-v.brace*1.5-v.wave*25-10*pounce*v.hop+4*v.capPaw,194-13*v.keyL,keys),v.capPaw>.02?-1:1);
 arm(145,hip-6,mix(foreX,gripX,write),mix(foreY,gripY,write),1);
 c.restore();
 const bodySpace=music>.02||settle>.05?c.getTransform():null;
 const headTilt=v.faceAngle-.62*chin-.12*curl-.95*rock-.41*back+.42*stretch+.075*v.dip+.09*v.push+.05*v.poke-.072*smooth(.02,.96,work);
 const chinUp=smooth(.12,1,v.nod),gear=smooth(.45,.94,music);
 at(hx,hy,headTilt,()=>{
  const squash=.035*v.crouch+.022*stretch+.018*rock-.018*v.hop;
  c.scale((1-.07*profile*profile)*(1-.13*chin+squash),1-.11*chin-squash);
  const sideView=smooth(.1,1.43,yaw),faceFit=smooth(.02,.96,work)*(1-sideView);
  const ear=(side,inFront=false)=>{
   const depth=side*profile,near=side>0;
   const ex=side*(47-22*sideView-3*chin-5*rock)+16*sideView+8*back;
   const ey=-31-8*sideView+2*depth+18*chinUp-7*rest+6*rock;
   const twitch=.17*side*Math.max(0,sin(t*1.35+side))**32;
   at(ex,ey,.56*side*chinUp+.12*side*chin-.15*v.ear*side+.022*sin(t*2+side)+twitch,()=>{
    c.scale(-side*(1+.15*depth+.15*rest),1+.08*depth-.2*curl+.21*rest);
    if(inFront){c.beginPath();c.rect(-25,-32,50,11+30*sideView);c.clip()}
    const earFit=(1-sideView)*(.55+.45*faceFit);
    const e=(x,y,X,Y)=>[mix(x,X,earFit),mix(y,Y,earFit)];
    if(!inFront)shape('M'+e(-12,23,near?-17:-12,51)+' Q'+e(-22,-9,near?-45:-35,-4)+' '+e(-14,-27,near?-34:-25,near?-12:-17)+' Q'+e(-12,-32,near?-16:-7,near?-27:-31)+' '+e(14,-15,23,-18)+' L'+e(22,9,24,15)+'Z');
    c.scale(1-(side<0 ? .66 : .17)*sideView,1);
    c.globalAlpha*=1-smooth(.2,.79,back);
    const tip=e(-13,-21,near?-31:-23,near?-8:-15);
    shape('M'+tip+' L'+e(4,-8,near?-10:-5,near?7:-3)+' '+e(-13,8,near?-18:-15,40)+' Q'+e(-18,-6,near?-37:-31,10)+' '+tip+'Z',mint,null)
   });
  };ear(-1);ear(1);
  // Both cups use the bridge endpoints in head space. The skull always occludes the bridge.
  const mountY=-5*(1-gear)+2*chinUp;
  if(gear>0){
   c.save();c.globalAlpha*=gear;c.translate(0,mountY);
   const band='M-62 0 C-70 -80 70 -80 62 0';
   shape(band,null,line,10);shape(band,null,'#a47559',5);
   c.restore();
  }
  const headPt=(x,y,X,Y)=>[mix(x,X,sideView),mix(y,Y,sideView)];
  const skull=cheekOutline([headPt(-64,7,-65,9),headPt(-64,-41,-62,-39),headPt(-28,-49,-20,-48),headPt(5,-57,14,-55),headPt(33,-47,40,-43),headPt(65,-39,64,-29),headPt(65,4,61,4),headPt(68,43,60,37),headPt(39,49,29,47),headPt(0,60,-2,53),headPt(-36,49,-41,39),headPt(-62,43,-67,31),headPt(-64,7,-65,9)],faceFit,sideView);shape(skull);
  // In profile the near ear covers the crown. Its inner triangle stays readable at pet size.
  if(sideView>.01)ear(1,true);
  function eye(x,y,rx,ry,open,gaze,fit){
   c.save();c.translate(x,y);
   const surprise=rx>12?alarm:alarm*.33;
   rx*=1+.09*surprise;ry*=1-.17*surprise;
   const o=smooth(.12,.93,open),singing=rx>12?music:0;
   const edge=rx*(.74+.04*singing),curve=mix(ry*(.29-1.85*o),-9,Math.max(singing,rx>12?v.smile:0));
   const lid='M'+(-edge)+' 2 Q0 '+curve+' '+edge+' 1';
   if(o<.24){c.save();c.globalAlpha*=1-smooth(.06,.24,o);shape(lid,null,singing>.5?'#976447':'#bc9d78',2.8+.7*singing);c.restore()}
   if(o<=.06){c.restore();return}
   c.globalAlpha*=smooth(.06,.24,o);
   // Keep the pupil behind the two moving eyelids as they close.
   const aperture=mix(1,o,.38*singing);
   c.save();c.scale(1,aperture);
   if(o<.99){
    const w=rx+2,h=(ry+2)*o/aperture,low=1.5+ry*.12*(1-o);
    c.beginPath();c.moveTo(-w,low);
    c.bezierCurveTo(-w,low-1.44*h,w,low-1.44*h,w,low);
    c.bezierCurveTo(w,low+1.44*h,-w,low+1.44*h,-w,low);c.clip();
   }
   oval(0,0,rx,ry,cream,line,3.3);
   const pw=rx*(.56+.15*fit-.27*surprise-.11*singing),ph=ry*(.69+.035*fit-.39*surprise-.1*singing);
   const px=fit?clamp(gaze*rx*.20,-rx+pw+.8,rx-pw-.8):gaze*rx*.20;
   oval(px,2+v.gazeY*ry*.12,pw,ph,coat,line,3);c.restore();
   c.restore()
  }
  // Each eye wraps around the cheek; the far eye disappears behind the contour in profile.
  const g=v.gaze,closed=music*v.squint,eyeY=-21*v.nod;
  function wrappedEye(side,r,rx,ry,open){
   const phi=side*.515-yaw,z=cos(phi);if(z<=.045)return;
   const f=r>40?1-sideView:0,near=side>0;
   at(mix(r*sin(phi)*.93,mix(near?27.4:-29.2,near?34.56:-31.86,faceFit),f),mix(1+Math.abs(profile)*1.8,near?-.03:.40,f),-.06*sideView+f*(near?-.065:.045),()=>{
    if(r>40){c.translate(0,eyeY);c.rotate(-side*.06*closed)}
    c.scale(mix(z/cos(.515),1,f),1);eye(0,0,mix(rx,mix(24.8,near?26.73:28.60,faceFit),f),mix(ry,mix(31.6,near?33.01:32.75,faceFit),f),open,g,f*(.45+.55*faceFit))
   });
  }
  c.save();c.clip(new Path2D(skull));
  c.translate(3*g*(1-work),-66*back-6*chin+2*v.gazeY);
  c.globalAlpha*=1-smooth(.55,.87,back);
  const open=v.lids*(1-blink*(1-music))*(1-v.squint);
  for(const side of [-1,1]){
   const reveal=side>0?v.peek*v.cover:0;
   wrappedEye(side,62,26,35,Math.max(open,reveal));
  }
  at(-24*profile,0,0,()=>{
   c.scale(Math.max(.33,cos(yaw)),1);
   const mouth=mix(40,eyeY+17-7*chinUp,smooth(.28,.70,closed));
   if(alarm>.05)oval(0,40,2.5*alarm,3.7*alarm,'#95d7d5',line,1.4);
   else if(music>.1){
    const sing=music*clamp(.39+.29*open+v.nod);
    if(sing>.04)shape('M-7 '+mouth+' q7 3 14 0 q-7 '+(24*sing)+' -14 0Z','#8fc9c6',line,2);
    else shape('M-6 '+mouth+' q6 6 12 0',null,'#976447',2.8);
   }else{
    const sleepy=rest*(1-smooth(.08,.4,open))*(1-v.yawn);
    const mouthY=39-19*sleepy-9*v.yawn-9*curl;
    const gap=19*v.yawn+8*v.smile+sleepy*(7+5*cos(phase));
    if(gap>.55){
     const w=4+.35*gap;
     shape('M'+(-w)+' '+mouthY+' q'+w+' 3 '+(2*w)+' 0 q'+(-w)+' '+(1.8*gap)+' '+(-2*w)+' 0 Z','#95d7d5',line,1.4);
    }else shape('M-5 39 Q0 44 5 39',null,'#604333',2.3);
   }
  });
  c.restore();
  if(v.cover>.005){
   for(const side of [-1,1]){
    const lift=v.cover*(side<0?1:1-.76*v.peek),y=79-76*lift,x=side*(21+8*lift);
    const d='M'+(side*19)+' 66 Q'+(side*48)+' 54 '+x+' '+y;
    c.save();c.globalAlpha*=smooth(0,.31,v.cover);
    shape(d,null,'#493629',21);shape(d,null,coat,16);
    at(x,y,.12*side,()=>{
     shape('M-9 6 Q-13 -11 -7 -13 Q-4 -16 -2 -13 Q2 -18 6 -13 Q13 -13 9 6',coat,'#524031',2.4);
     shape('M-2 -13 L-2 -10 M6 -13 L5 -10',null,'#524031',1.4);
    });
    c.restore();
   }
  }
  if(gear>0){
   for(const side of [-1,1])at(side*62,mountY,side*.10,()=>{
    c.globalAlpha*=gear;c.scale(side,1);
    shape('M-10 -26 C0 -34 17 -29 18 -5 Q21 26 6 28 Q-8 31 -11 23 Q-4 2 -10 -26Z','#ad795c',line,3);
    oval(9,0,5,19,'#76503e');oval(9,-6,3,9,'#98674e');
   });
  }
  // The little cat springs to the shoulders before the cheek reaches the ground.
  // Both endpoints are in body space, so turning the head cannot drag the landing point.
  const top=-58+.65*sin(2*t-.4)+1.9*v.nod;
  const seat=smooth(.05,.7,settle),hopOff=smooth(.02,.94,music),off=seat+hopOff*(1-seat);
  c.save();
  if(off>0){
   const crown=new DOMPoint(3*profile,top).matrixTransform(bodySpace.inverse().multiply(c.getTransform()));
   const perchX=rump+7*curl;
   const perchY=133+3*breath-.94*arch+3*curl;
   c.setTransform(bodySpace);
   if(hopOff>0)oval(236,204,hopOff*(19-.23*v.beatHop),2.3,'#cdd3bc');
   c.translate(mix(crown.x,mix(perchX,236,hopOff),1-(1-off)**2),
               mix(crown.y,mix(perchY,189-v.beatHop,hopOff),off**2)-15*sin(pi*off));
   c.rotate(headTilt*(1-off)+.11*seat-.23*rock);
   c.scale(1-.12*seat,1-.21*seat);
  }else c.translate(3*profile,top);
  at(0,0,(.16*chin-.28*v.faceAngle)*(1-off)+.025*sin(t*1.8),()=>{
   shape('M-20 9 Q-25 -2 -18 -13 L-16 -20 Q-14 -22 -9 -16 Q1 -20 11 -17 L16 -22 Q20 -24 21 -11 Q29 2 22 10 Q0 17 -20 9Z');
   const open=(1-tiny)*(1-hopOff)*mix(v.lids*(1-v.squint),Math.max(curl,back*.81),seat);
   for(const side of [-1,1])wrappedEye(side,21,7.5,9.5,open);
   const note=smooth(4,23,v.beatHop);
   if(note>0)shape('M-3 3 L3 3 L0 '+(3+10*note)+' Z','#8fc9c6',null);
  });
  c.restore();
  if(alarm>.01){
   c.save();c.globalAlpha*=alarm;
   for(let i=0;i<3;i++)at(76+8*i,-44+8*i-6*alarm,.15+i*.32,()=>{
    shape('M0 -14 L0 -4',null,'#d38a45',4);oval(0,2,2,2,'#d38a45');
   });
   c.restore();
  }
 });
 // The heel stays on the floor as the knee bends. The toes follow the arc of the wrist.
 if(fold>.01){
  const plant=smooth(.10,.86,fold),reach=stretch*fold;
  // A continuous elbow and rounded paw, with a short crease where the toes meet.
  function leg(x,y,cx,cy,px,py,width){
   const d='M'+x+' '+y+' Q'+cx+' '+cy+' '+px+' '+py;
   shape(d,null,'#493629',width+4);shape(d,null,coat,width);
   at(px,py,Math.atan2(py-cy,px-cx),()=>{
    oval(0,0,width*.57,width*.49,coat);
    shape('M'+(width*.49)+' -2 l-3 1 M'+(width*.49)+' 2 l-3 .5',null,'#513a2c',1.25);
   });
  }
  const kick=v.kick,fore=v.fore;
  c.save();c.globalAlpha*=plant*(1-smooth(.58,.91,back));
  if(reach>.01){
   c.save();c.globalAlpha*=smooth(.01,.35,reach);
   leg(112,180,94,189,74-23*reach,192,14);
   c.restore();
  }
  if(curl>.01){
   // The far arm slips behind the tail and the near paw closes over it.
   c.save();c.globalAlpha*=smooth(.1,.8,curl);
   leg(146,171,173,151,146-7*rock,129-11*rock,15);
   c.beginPath();c.rect(78,80,155,96);c.clip();
   shape(tail,coat,line,2.7);c.restore();
  }
  const kneeX=mix(153,rump-1,plant);
  leg(kneeX,184-16*reach-8*kick,kneeX+17*kick-7,194-19*kick,
   kneeX+12-8*curl+9*kick,192-44*kick,16);
  const px=mix(113,81,plant)-15*reach+54*fore-6*rock,py=193-41*fore-9*rock;
  leg(mix(129,141,plant)+shoulder,185-9*fore,112-21*reach+53*fore,192-13*fore,px,py,16);
  c.restore();
 }
 if(rest>.1&&v.lids<.25&&(v.up<.95||s.trick?.key==='nap'||s.antic==='nap')){
  for(let i=0;i<3;i++){
   const u=(napTime%2.85)-.45-.36*i;
   if(u<0||u>1.14)continue;
   at(174+24*u+11*(2-i),103-23*u-9*(2-i),-.27,()=>{
    c.globalAlpha*=rest*(1-smooth(0,.25,v.lids))*smooth(0,.18,u)*(1-smooth(.77,1.14,u));
    c.scale(.75+.45*u,.75+.45*u);shape('M-6 -6 L6 -6 -6 6 6 6',null,'#705139',2.7);
   });
  }
 }
 if(v.map>.001){
  c.save();c.globalAlpha*=v.map;
  at(130,179+16*(1-v.map)+sin(t*2),.055*sin(t*2.5),()=>{
   shape('M-48 -17 L-15 -11 L15 -17 L48 -11 L45 20 L13 14 L-17 20 L-45 14Z','#f8e6bd','#986643',2);
   shape('M-15 -10 L-17 19 M15 -16 L13 13',null,'#ceb586',1.4);
   shape('M-36 2 Q-12 -11 -4 4 T30 1',null,'#669e92',3);
   shape('M26 -6 L36 5 M36 -6 L26 5',null,'#c05d4c',2.5);
   for(const side of [-1,1])oval(46*side,4,9,8,coat,line);
  });c.restore();
 }
 c.restore();
}
