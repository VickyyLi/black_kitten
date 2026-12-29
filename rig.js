// All poses use this one rig. Dimensions are in a 290 × 236 artboard.
// Face proportions and palette traced from the seated reference: wide rings,
// mint ear triangles, warm outline, second little face at the crown.
const coat='#0b0808', line='#352820', cream='#fcf8d9', mint='#b0cc93';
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
const curledTail=[[100,173],[84,169],[68,172],[57,183],[61,194],[76,199],[93,200],[108,199],[122,195]];
const mix=(a,b,u)=>a+(b-a)*u;
function tailOutline(angles,x,y,tuck,restX){
 const center=[],left=[],right=[];
 for(let i=0;i<=angles.length;i++){
  center.push([mix(x,restX(curledTail[i][0]),tuck),mix(y,curledTail[i][1],tuck)]);
  if(i<angles.length){x+=tailLengths[i]*cos(angles[i]);y+=tailLengths[i]*sin(angles[i])}
 }
 let nx,ny;
 for(let i=0;i<center.length;i++){
  const prev=center[Math.max(0,i-1)],next=center[Math.min(i+1,center.length-1)];
  const dx=next[0]-prev[0],dy=next[1]-prev[1],d=Math.hypot(dx,dy)||1;
  const r=7.1-3.8*smooth(.08,1,i/angles.length);nx=-r*dy/d;ny=r*dx/d;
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
const workFur=typeof Image==='function'?new Image():null;
if(workFur)workFur.src='stickers/work-cheeks.png';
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
 const c=canvas.getContext('2d');const scale=canvas.width/290;c.setTransform(scale,0,0,scale,0,0);c.clearRect(0,0,290,236);
 const t=s.t,v=s.rig,alarm=v.alarm||0,awake=v.up,work=v.work,blink=s.eye(t),tiny=s.eye(t-.12);
 const shape=(str,fill=coat,stroke=line,w=3)=>{const p=new Path2D(str);if(fill){c.fillStyle=fill;c.fill(p)}if(stroke){c.strokeStyle=stroke;c.lineJoin='round';c.lineCap='round';c.lineWidth=w;c.stroke(p)}};
 const oval=(x,y,rx,ry,fill,stroke=null,w=2)=>{c.beginPath();c.ellipse(x,y,rx,ry,0,0,2*pi);if(fill){c.fillStyle=fill;c.fill()}if(stroke){c.lineWidth=w;c.strokeStyle=stroke;c.stroke()}};
 const at=(x,y,angle,draw)=>{c.save();c.translate(x,y);c.rotate(angle);draw();c.restore()};
 const capX=87+26*capOffset(),capY=204;
 const settle=1-awake*(1-v.loaf),fold=smooth(0,.83,settle),chin=smooth(.23,1,settle);
 const leftNest=v.tuckLeft||0,rumpX=x=>x+59*leftNest,pawX=x=>x-42*leftNest;
 const haunch=v.haunch*(1-fold),yaw=1.43*v.back+.32*chin,profile=sin(yaw);
 oval(130+v.slide*.7-4*fold,203,57+14*fold,3.4,'#cdd3bc');
 if(s.portrait!==1)at(capX,capY,.16*sin(capOffset()*16),()=>{
  c.globalAlpha*=1-(s.portrait||0);
  oval(0,0,9,4,'#86bcb1','#526e65',1.4);oval(0,-2.8,9,3.8,'#ccede0','#526e65',1.4);oval(4*sin(10*capOffset()),-3,1.8,1,'#689e91');
 });
 if(v.leaf>.01){c.save();c.globalAlpha=v.leaf;at(v.leafX,v.leafY,.42*sin(t*4),()=>{shape('M-9 4 Q-7 -7 11 -7 Q11 5 -9 4Z','#c5ab55','#84713e',1.4);shape('M-12 6 L7 -4',null,'#84713e',1)});c.restore()}
 c.save();c.translate(130+v.slide,200-v.hop*17);c.scale(1+.11*v.crouch,1-.44*v.crouch);c.rotate(v.lean);c.translate(-130,-200);
 const hip=171+11*fold-2.3*alarm,breath=sin(t*mix(2.05,1.58,fold));
 const hy=107+(v.faceY||0)+18*fold+22*chin+v.dip*24+v.push*v.dip*7+breath*mix(1.15,.55,chin);
 const hx=(v.faceX||0)+mix(120,pawX(158),chin)-13*profile-4*haunch+v.push*v.dip*9+v.dip*9;
 const wrap=smooth(.27,1,settle),tail=tailOutline(s.tailPose.angles,106+14*haunch,hip+12,wrap,rumpX);
 shape(tail,coat,line,2.7);
 // The haunch settles first. The shoulder, cheek and curled paws have their own ground contacts.
 const pt=(x,y,X,Y)=>[mix(x,rumpX(X),fold),mix(y,Y,fold)];
 // The GIF's torso narrows under the jaw and rounds out into one seated haunch.
 // The planted belly and paw contacts are shared by rest and work.
 shape('M'+pt(96,200,63,193)+' C'+pt(69,198,49,182)+' '+pt(85,177,56,150)+' '+pt(hx-16,hy+43,79,135+breath)+
  ' Q'+pt(hx+5,hy+16,107,113+breath)+' '+pt(hx+23+11*haunch,hy+43,144,140)+
  ' C'+pt(149+12*haunch,171,152,143)+' '+pt(170+9*haunch,188,174,179)+' '+pt(158+7*haunch,198,168,193)+
  ' Q'+pt(145,205,128,210)+' '+pt(96,200,63,193)+'Z');
 const pawsOut=Math.max(work,fold,haunch,v.capPaw,v.wave,v.reach,v.cover);
 const nearStep=smooth(.30,1,haunch),farStep=smooth(0,.65,haunch);
 c.save();c.globalAlpha*=pawsOut;
 oval(mix(103+4*haunch,rumpX(85),fold),197,12-3*fold,5-2*fold,coat,line);oval(mix(145+6*haunch,rumpX(111),fold),197,12-3*fold,5-2*fold,coat,line);c.restore();
 if(pawsOut<1){c.save();c.globalAlpha*=.75*(1-pawsOut);shape('M96 196 Q99 200 105 199 M143 199 Q149 200 151 196',null,line,1.5);c.restore()}
 if(haunch>.01||fold>.01){const h=Math.max(haunch,fold),x=mix(153,rumpX(87),fold),y=mix(180,177,fold);shape('M'+x+' '+y+' q'+(-12*h)+' '+(-2*h)+' '+(-15*h)+' '+(9*h)+' q-1 '+(6*h)+' '+(8*h)+' '+(8*h),null,line,2*h)}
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
 const foreX=mix(mix(145+12*v.reach+37*v.seal,158,keys),edgeX,v.grip),foreY=mix(mix(198-5*v.reach-lift*14,191-14*v.keyR,keys),edgeY,v.grip);
 arm(mix(115-11*haunch,pawX(143),fold),hip-6,mix(mix(114+(capX+3-114)*v.capPaw,134,keys)+27*write-18*farStep,pawX(149),fold),mix(mix(198-v.brace*1.5-v.wave*25+4*v.capPaw,194-13*v.keyL,keys)-5*sin(pi*farStep),197,fold),v.capPaw>.02?-1:1);
 arm(mix(145-13*haunch,pawX(154),fold),hip-6,mix(mix(foreX,gripX,write)-22*nearStep,pawX(167),fold),mix(mix(foreY,gripY,write)-5*sin(pi*nearStep),198,fold),1);
 c.restore();
 if(wrap>.001){c.save();c.beginPath();c.rect(0,208-23*wrap,225,35);c.clip();shape(tail,coat,line,2.7);c.restore()}
 at(hx,hy,(v.faceAngle||0)-.12*chin-.045*v.back+.075*v.dip+.09*v.push+.05*v.poke-.072*smooth(.02,.96,work),()=>{
  c.scale((1-.12*profile*profile-.08*v.crouch)*(1-.025*chin),(1+.35*v.crouch)*(1-.04*chin));
  const sideView=smooth(.1,1.43,yaw),faceFit=smooth(.02,.96,work)*(1-sideView);
  const ear=(side,inFront=false)=>{
   const depth=side*profile;
   at(side*(47-22*sideView)+16*sideView,-31-8*sideView+2*depth,.12*side*chin-.09*v.ear*side,()=>{
    c.scale(-side*(1+.15*depth),1+.08*depth);
    if(inFront){c.beginPath();c.rect(-25,-32,50,11+30*sideView);c.clip()}
    const earFit=(1-sideView)*(.55+.45*faceFit);
    const e=(x,y,X,Y)=>[mix(x,X,earFit),mix(y,Y,earFit)],near=side>0;
    if(!inFront)shape('M'+e(-12,23,near?-17:-12,51)+' Q'+e(-22,-9,near?-45:-35,-4)+' '+e(-14,-27,near?-34:-25,near?-12:-17)+' Q'+e(-12,-32,near?-16:-7,near?-27:-31)+' '+e(14,-15,23,-18)+' L'+e(22,9,24,15)+'Z');
    c.scale(1-(side<0 ? .66 : .17)*sideView,1);
    const tip=e(-13,-21,near?-31:-23,near?-8:-15);
    shape('M'+tip+' L'+e(4,-8,near?-10:-5,near?7:-3)+' '+e(-13,8,near?-18:-15,40)+' Q'+e(-18,-6,near?-37:-31,10)+' '+tip+'Z',mint,null)
   });
  };ear(-1);ear(1);
  const headPt=(x,y,X,Y)=>[mix(x,X,sideView),mix(y,Y,sideView)];
  const skull=cheekOutline([headPt(-64,7,-65,9),headPt(-64,-41,-62,-39),headPt(-28,-49,-20,-48),headPt(5,-57,14,-55),headPt(33,-47,40,-43),headPt(65,-39,64,-29),headPt(65,4,61,4),headPt(68,43,60,37),headPt(39,49,29,47),headPt(0,60,-2,53),headPt(-36,49,-41,39),headPt(-62,43,-67,31),headPt(-64,7,-65,9)],faceFit,sideView);shape(skull);
  if(faceFit>.5 && workFur?.complete && workFur.naturalWidth){
   c.save();c.clip(new Path2D(skull));c.globalAlpha*=smooth(.5,.99,faceFit);
   c.drawImage(workFur,-66,-57,132,116);c.restore();
  }
  // In profile the near ear covers the crown. Its inner triangle stays readable at pet size.
  if(sideView>.01)ear(1,true);
  function eye(x,y,rx,ry,open,gaze,fit){
   c.save();c.translate(x,y);
   const surprise=rx>12?alarm:alarm*.33;
   rx*=1+.09*surprise;ry*=1-.17*surprise;
   const o=clamp(open),lid='M'+(-rx*.76)+' 2 Q0 '+(ry*.30*(1-o)-2.1*ry*o)+' '+(rx*.76)+' 1';
   if(o<.12){shape(lid,null,'#6a5342',2.5);c.restore();return}
   c.save();if(o<.97){const w=rx*(.76+.4*o);c.beginPath();c.moveTo(-w,2);c.bezierCurveTo(-w,-ry*1.57*o,w,-ry*1.57*o,w,1);c.bezierCurveTo(w,ry*(.20+1.4*o),-w,ry*(.20+1.4*o),-w,2);c.clip()}
   oval(0,0,rx,ry,cream,line,3.3);
   const pw=rx*(.56+.15*fit-.27*surprise),ph=ry*(.69+.035*fit-.39*surprise);
   const px=fit?clamp(gaze*rx*.20,-rx+pw+.8,rx-pw-.8):gaze*rx*.20;
   oval(px,2+v.gazeY*ry*.12,pw,ph,coat,line,3);c.restore();
   c.restore()
  }
  // Each eye wraps around the cheek; the far eye disappears behind the contour in profile.
  const g=v.gaze;
  function wrappedEye(side,r,rx,ry,open){
   const phi=side*.515-yaw,z=cos(phi);if(z<=.045)return;
   const f=r>40?1-sideView:0,near=side>0;
   at(mix(r*sin(phi)*(1-.17*sideView),mix(near?27.4:-29.2,near?34.56:-31.86,faceFit),f),mix(1+Math.abs(profile)*1.8,near?-.03:.40,f),-.06*sideView+f*(near?-.065:.045),()=>{
    c.scale(z/cos(.515),1);eye(0,0,mix(rx,mix(24.8,near?26.73:28.60,faceFit),f),mix(ry,mix(31.6,near?33.01:32.75,faceFit),f),open,g,f*(.45+.55*faceFit))
   });
  }
  c.save();c.clip(new Path2D(skull));
  for(const side of [-1,1])wrappedEye(side,62,26,35,v.lids*(1-blink)*(1-v.squint));
  at(-56*profile,0,0,()=>{c.scale(Math.max(.33,cos(yaw)),1);if(alarm>.05)oval(0,40,2.5*alarm,3.7*alarm,'#95d7d5',line,1.4);else shape('M-5 40 Q0 44 5 39',null,line,2.4);if(v.smile>.005){c.save();c.globalAlpha=v.smile;shape('M-5 39 Q0 40 5 39 L0 '+(40+8*v.smile)+' Z','#95d7d5',null);c.restore()}});
  c.restore();
  if(v.cover>.01){for(const side of [-1,1]){const lift=v.cover*(side<0?1:1-.72*v.peek);at(side*(26+8*(1-lift)),51-36*lift,side*.22,()=>{c.save();c.globalAlpha=v.cover;shape('M-9 5 Q-13 -10 -8 -14 Q-5 -18 -2 -14 Q2 -19 5 -14 Q10 -14 10 -6 L9 7 Q1 16 -9 5Z',coat,'#584336',2.8);c.restore()})}}
  at(3*profile,-58+8*chin+sin(t*2-.4)*.65,.16*chin+.025*sin(t*1.8),()=>{
   shape('M-20 9 Q-25 -2 -18 -13 L-16 -20 Q-14 -22 -9 -16 Q1 -20 11 -17 L16 -22 Q20 -24 21 -11 Q29 2 22 10 Q0 17 -20 9Z');
   const open=v.lids*(1-tiny)*(1-.94*chin);for(const side of [-1,1])wrappedEye(side,21,7.5,9.5,open);
  });
 });
 c.restore();
}

// The GIF and the short rise out of a curled pose use the very same drawing.
function startleState(t,loaf=0){
 const beat=(a,b,c,d)=>smooth(a,b,t)*(1-smooth(c,d,t));
 const eyes=beat(.025,.18,.49,.75),shoulders=beat(.075,.22,.46,.73);
 const flick=beat(.11,.29,.37,.64)-.28*beat(.37,.51,.55,.74);
 const v={...neutral,up:1,lids:1,capPaw:0,brace:1,alarm:eyes,loaf,tuckLeft:.35,
  ear:1.8*beat(.005,.12,.42,.7),dip:-.14*shoulders,poke:-.58*beat(.04,.21,.47,.76),
  gaze:.55*(1-eyes),gazeY:.52*(1-eyes),wave:.12*shoulders};
 return {t:1.1+t,rig:v,penTime:0,portrait:1,eye:()=>0,
  tailPose:{angles:tailSit.map((a,i)=>a+.85*flick*(i/7)**2)}};
}
function paintStartle(canvas,t,loaf=0,anchor=null,work=null){
 const v=startleState(t,loaf),r=v.rig;
 if(anchor){
  // Close on the old eye axis, then turn towards the viewer while the lids open.
  const align=1-smooth(.04,.24,t),fold=smooth(0,.83,loaf),chin=smooth(.23,1,loaf);
  r.faceX=(anchor[0]-(120+(38-42*.35)*chin-13*sin(.32*chin)))*align;
  r.faceY=(anchor[1]-(107+18*fold+22*chin))*align;r.faceAngle=anchor[2]*align;
  r.squint=.99*(1-smooth(.080,.156,t));
 }
 if(work){
  const u=smooth(.60,.78,t);
  if(u>=1){paint(canvas,work);return}
  for(const k of Object.keys(r))r[k]=mix(r[k],work.rig[k]||0,u);
  v.tailPose.angles=v.tailPose.angles.map((a,i)=>mix(a,work.tailPose.angles[i],u));
  v.portrait=1-u;v.penTime=work.penTime;v.eye=time=>u*work.eye(work.t+(time-v.t));
 }
 paint(canvas,v);
 const beat=(a,b,c,d)=>smooth(a,b,t)*(1-smooth(c,d,t));
 const c=canvas.getContext('2d');
 for(let i=0;i<3;i++){
  const show=beat(.11+i*.034,.195+i*.034,.46+i*.022,.55+i*.025);
  if(show<=0)continue;
  c.save();c.globalAlpha=show;c.translate(183+i*6,43+i*5);c.rotate(.17+i*.29);
  const rise=3*(1-show);c.translate(0,rise);
  const mark=new Path2D('M-1 -5 Q-4 -12 -3 -18 Q-2 -21 1 -20 Q4 -19 2 -13 L.6 -5 Z');
  c.strokeStyle=cream;c.lineWidth=2;c.stroke(mark);c.fillStyle=line;c.fill(mark);
  c.beginPath();c.ellipse(0,-1.7,1.5,1.6,0,0,2*pi);c.stroke();c.fill();c.restore();
 }
}
