// Painted on a separate, non-interactive layer so a pose transition cannot
// accidentally capture a note or a pawprint in its snapshot of the cat.
function createPocketArt(actor){
 const layer=document.createElement('canvas');
 layer.style.cssText='position:absolute;inset:0;pointer-events:none;display:none';
 layer.setAttribute('aria-hidden','true');actor.appendChild(layer);
 const g=layer.getContext('2d'),quiet=matchMedia('(prefers-reduced-motion: reduce)');
 let held=null,sang=false,lastSong=-Infinity,song=-Infinity,withdraw=null;
 let landed=-Infinity,lastLanding=-Infinity;
 const ease=(a,b,x)=>{const u=Math.max(0,Math.min(1,(x-a)/(b-a)));return u*u*(3-2*u)};
 function ellipse(x,y,rx,ry,angle,fill,outline){
  g.beginPath();g.ellipse(x,y,rx,ry,angle,0,2*Math.PI);g.fillStyle=fill;g.fill();
  if(outline){g.lineWidth=1.45;g.strokeStyle=outline;g.stroke()}
 }
 function paw(x,y,k,tilt){
  g.save();g.translate(x,y);g.rotate(tilt);g.scale(k,k);
  const mud='#9f7968',edge='#f5e0c3';
  ellipse(0,2,5.6,4.1,0,mud,edge);
  for(const [a,b,r] of [[-6,-2,-.5],[-2.6,-6,-.25],[2.6,-6,.25],[6,-2,.5]])ellipse(a,b,2.05,2.8,r,mud,edge);
  g.restore();
 }
 function sprig(x,y,k,tilt){
  g.save();g.translate(x,y);g.rotate(tilt);g.scale(k,k);
  g.lineCap='round';g.strokeStyle='#4c7561';g.lineWidth=2.2;
  g.beginPath();g.moveTo(0,0);g.quadraticCurveTo(1,7,-5,11);g.stroke();
  for(let i=0;i<4;i++){
   g.save();g.rotate((i+.43)*Math.PI/2);g.beginPath();g.moveTo(0,1);
   g.bezierCurveTo(-10,-4,-7.5,-11,-3.2,-9);g.quadraticCurveTo(-.8,-12,1.5,-9);
   g.quadraticCurveTo(4,-6,0,1);g.fillStyle=i%2?'#c1d69d':'#87b99b';g.fill();
   g.lineWidth=1.25;g.stroke();g.restore();
  }
  ellipse(0,0,1.9,1.9,0,'#ead091');g.restore();
 }
 function note(x,y,r,k){
  g.save();g.translate(x,y);g.rotate(r);g.scale(k,k);
  g.beginPath();g.moveTo(2,0);g.lineTo(2,-13);g.quadraticCurveTo(7,-13,9,-9);
  g.strokeStyle='#45685b';g.lineWidth=4;g.lineCap='round';g.lineJoin='round';g.stroke();
  g.strokeStyle='#b9ddbb';g.lineWidth=2;g.stroke();
  ellipse(-1.7,.4,4.9,3.4,-.45,'#b9ddbb','#45685b');g.restore();
 }
 function hide(){if(layer.style.display!=='none')layer.style.display='none'}
 function clear(){song=landed=-Infinity;held=withdraw=null;sang=false;hide()}
 function land(t){if(t-lastLanding>=18){landed=lastLanding=t}}
 function frame(t,reference,listening,hovering,blocked){
  if(blocked){clear();return}
  if(!listening){song=-Infinity;withdraw=null}
  if(listening&&hovering){
   if(held===null)held=t;
   if(!sang && t-held>=1 && t-lastSong>=9){song=lastSong=t;withdraw=null;sang=true}
  }else{
   if(held!==null && listening && t-song<2.4)withdraw=t;
   held=null;sang=false;
  }
  const m=t-song,f=t-landed,pull=withdraw===null?0:ease(0,.23,t-withdraw);
  const music=m<2.4&&pull<1,flower=f<3.3;
  if(!music&&!flower){hide();return}
  if(layer.width!==reference.width||layer.height!==reference.height){layer.width=reference.width;layer.height=reference.height}
  if(layer.style.display!=='block')layer.style.display='block';
  g.setTransform(layer.width/290,0,0,layer.height/236,0,0);g.clearRect(0,0,290,236);g.save();
  if(music){
   const earX=201,earY=77,still=quiet.matches;
   for(let i=0;i<2;i++){
    const age=m-i*.36;if(age<0)continue;
    const u=still?.72:ease(0,1.78,age);
    const x=(i?48:27)*u, y=i? 17*ease(.06,.48,u)-42*ease(.50,.99,u):-32*u;
    g.globalAlpha=ease(0,.15,age)*(1-ease(1.68,2.03,age))*(1-pull);
    note(earX+x*(1-pull),earY+y*(1-pull),i?-.26+.36*u:.14*u,i?.85:1);
   }
   g.globalAlpha=ease(.82,1.05,m)*(1-ease(1.52,1.85,m))*(1-pull);
   if(g.globalAlpha>0)paw(225,99,.68,.22);
  }else{
   const fade=1-ease(2.43,3.3,f),bloom=ease(.85,1.66,f);
   g.globalAlpha=ease(0,.19,f)*(1-ease(1.03,1.95,f));paw(168,209,1.05,-.29);
   g.globalAlpha=ease(.14,.36,f)*(1-bloom);paw(193,215,1.04,.13);
   g.globalAlpha=bloom*fade;
   if(bloom>0)sprig(193,212,quiet.matches?1:.75+.25*bloom,quiet.matches?-.08:.17*Math.sin(f*5.3)*fade);
  }
  g.restore();
 }
 return {land,clear,frame};
}
