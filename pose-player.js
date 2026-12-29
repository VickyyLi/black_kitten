// Desktop and storyboard sample the decoded GIF frames on the same clock. The rig
// continues to receive live jobs even while the display is settling into a new pose.
function createPosePlayer(){
 const sheets=new Map(), scratch=()=>document.createElement('canvas');
 const from=scratch(),target=scratch(),upper=scratch(),posed=scratch();
 let shown,departed,fromRig,entered=0,lastTime=-1,span=0,wasRig=null,width=0,height=0;
 let reactionArt=null,reactionReady=false,lastIndex=0,catchFace=null;
 function warmReaction(){
  if(reactionArt||!stickerClips.startle)return;
  const img=reactionArt=new Image();img.src='stickers/startle.png';
  img.decode().then(()=>{reactionReady=img.naturalWidth===stickerClips.startle.w*stickerClips.startle.cols},()=>{});
 }
 function sheet(key){
  let img=sheets.get(key);
  if(img){sheets.delete(key);sheets.set(key,img);return img}
  img=new Image();img.src='stickers/'+key+'.png';sheets.set(key,img);
  if(sheets.size>2)sheets.delete(sheets.keys().next().value);return img;
 }
 function frameAt(a,seconds,once=false){
  const e=a.ends,t=Math.max(0,seconds)*1000,ms=once?t:t%e[e.length-1];
  let lo=0,hi=e.length-1;while(lo<hi){const m=(lo+hi)>>1;if(e[m]>ms)hi=m;else lo=m+1}return lo;
 }
 function coords(c){const g=c.getContext('2d');g.setTransform(c.width/290,0,0,c.height/236,0,0);return g}
 function prepareRig(s,clip,weight){
  // Fold onto the paws for a low silhouette and blink through the change of eye style.
  const v=Object.create(s.rig),low=clip==='nap'||clip==='flop'||clip==='roll';
  if(low){v.loaf=Math.max(v.loaf,weight*.96);v.tuckLeft=clip==='roll' ? .35 : 1}
  v.squint=Math.max(v.squint,weight*.98);
  return {...s,rig:v};
 }
 function render(c,img,a,i,s){
  if(!a){paint(c,s);return}
  const g=coords(c);g.clearRect(0,0,290,236);
  g.drawImage(img,i%a.cols*a.w,Math.floor(i/a.cols)*a.h,a.w,a.h,a.x,a.y,a.w*a.scale,a.h*a.scale);
 }
 // Two complementary local masks swap the character from the paws or ears first.
 // Neither full face is faded or scaled and the transparent floor stays planted.
 function join(g,src,dst,u,face=null){
  g.clearRect(0,0,290,236);
  g.save();if(face&&u<1)g.globalAlpha=1-smooth(.03,.56,u);
  g.drawImage(u>=1?dst:src,0,0,290,236);g.restore();if(u<=0||u>=1)return;
  const b=258-278*u,r=Math.max(.01,294*u-2);
  const mask=face?g.createRadialGradient(face[0],face[1],Math.max(0,r-24),face[0],face[1],r):g.createLinearGradient(0,b-13,0,b+13);
  mask.addColorStop(0,face?'#000':'transparent');mask.addColorStop(1,face?'transparent':'#000');
  g.save();g.globalCompositeOperation='destination-out';g.fillStyle=mask;g.fillRect(0,0,290,236);g.restore();
  const top=coords(upper);top.clearRect(0,0,290,236);top.drawImage(dst,0,0,290,236);
  top.save();top.globalCompositeOperation='destination-in';top.fillStyle=mask;top.fillRect(0,0,290,236);top.restore();
  g.save();g.globalCompositeOperation='lighter';g.drawImage(upper,0,0,290,236);g.restore();
 }
 function display(c,s){
  if(s.breakScene)warmReaction();
  const g=coords(c),key=originalSticker(s),isScare=key==='startle',a=key&&stickerClips[key],img=a&&(isScare?reactionArt:sheet(key));
  const resized=c.width!==width||c.height!==height;
  if(resized){width=c.width;height=c.height;for(const buf of [from,target,upper,posed]){buf.width=width;buf.height=height}shown=undefined;span=0}
  if(shown===undefined){paint(c,s);shown=null}
  // Keep the last actual picture while another local sheet decodes.
  if(img&&(!img.complete||!img.naturalWidth)){if(img.complete&&!img.naturalWidth){paint(c,s);shown=null;span=0}return}
  const clock=s.breakScene?s.t-s.breakScene.at:key==='nap'&&s.rest!==null?s.t-s.rest:key==='roll'&&s.gesture==='play'&&s.t-s.gestureAt<1.75?s.t-s.gestureAt:s.antic===key?s.anticTime:s.t-(s.woke??0);
  const age=isScare?s.t-s.startle.at:0,i=a?frameAt(a,isScare?age:clock-gifEntry,isScare):0;
  if(shown!==key||s.t<lastTime||wasRig&&wasRig!==s.rig){
   const fg=coords(from);fg.clearRect(0,0,290,236);fg.drawImage(c,0,0,290,236);
   if(isScare){const track=startleFace[s.startle.clip];catchFace=track[Math.min(lastIndex,track.length-1)]}
   departed=shown;fromRig=shown===null&&!span?{...s,rig:{...(wasRig??s.rig)}}:null;
   entered=s.t;span=((s.active.length&&!s.breakScene)||s.end!==null) ? .18 : gifEntry;shown=key;
   // A normal end has already revealed the saved work pose during the last four frames.
   if(departed==='startle'&&!key&&s.t-s.caughtAt>=-1e-8&&s.t-s.caughtAt<.10)span=0;
  }
  wasRig=s.rig;lastTime=s.t;if(!isScare)lastIndex=i;
  if(isScare){
   if(s.t===entered){join(g,from,target,0);return}
   const low=s.startle.clip==='roll';
   if(age<.24){
    paintStartle(target,age,low ? .92*(1-smooth(.025,.24,age)) : 0,catchFace);
    join(g,from,target,smooth(.012,.158,age),catchFace);
   }else if(age>.60){paintStartle(c,age,0,null,s)}
   else render(c,img,a,i,s);
   return key;
  }
  const u=span?smooth(0,span,s.t-entered):1;
  if(u>=1){span=0;render(c,img,a,i,s);return key}
  if(u===0){g.clearRect(0,0,290,236);g.drawImage(from,0,0,290,236);return}
  let src=from;
  if(fromRig){paint(posed,prepareRig(fromRig,key,smooth(0,.59,u)));src=posed}
  const dest=a||departed==='startle'?s:prepareRig(s,departed,1-smooth(.55,1,u));render(target,img,a,i,dest);
  join(g,src,target,smooth(.19,.81,u));
 }
 display.canStartle=()=>reactionReady;
 return display;
}
