const assert=require('node:assert/strict');
const fs=require('node:fs');
const test=require('node:test');
const vm=require('node:vm');
const path=require('node:path');
const script=fs.readFileSync(path.join(__dirname,'../library.js'),'utf8');
const track={id:438803052,name:'Hot Milk',artist:"Snail's House"};

function workbench(native,playResult){
 const nodes=new Map(),calls=[];
 const element=()=>({children:[],dataset:{},hidden:true,append(...children){this.children.push(...children)},
  replaceChildren(...children){this.children=children},setAttribute(){},querySelectorAll(){return this.children},pause(){}});
 const $=id=>{if(!nodes.has(id))nodes.set(id,element());return nodes.get(id)};
 $('neteasePlayer').children=['open','previous','toggle','next','permissions'].map(command=>({dataset:{command}}));
 const nativeDesk=native?{async postMessage(command){
  calls.push(command);
  if(command==='tracks')return [track];
  if(command==='state')return {name:'窗边小憩',playing:false};
  if(command.startsWith('netease:play:'))return playResult;
  return true;
 }}:null;
 const context=vm.createContext({$,nativeDesk,location:{protocol:'file:'},index:0,tracks:[track],
  document:{createElement:element},renderTrack(){},setIcon(){}});
 vm.runInContext(script,context);
 return { $,calls,run:source=>vm.runInContext(source,context) };
}

for(const result of ['client','web'])test('desktop NetEase song delivery: '+result,async()=>{
 const { $,calls,run }=workbench(true,result);
 await new Promise(resolve=>setImmediate(resolve));
 run("chooseSource('netease')");
 assert.equal($('neteasePlayer').hidden,false);
 await $('choices').children[0].onclick();
 assert.ok(calls.includes('netease:play:438803052'));
 assert.match($('collectionHint').textContent,result==='client'?/发给网易云客户端/:/已打开歌曲网页/);
 await $('neteasePlayer').children[3].onclick();
 assert.equal(calls.at(-1),'netease:next');
});

test('homepage uses the selected recommendation and the shared native fallback',async()=>{
 const { $,calls,run }=workbench(true,'web');
 await new Promise(resolve=>setImmediate(resolve));
 run("tracks.push({id:1938199});index=1");$('music').value='netease';
 let prevented=false;await $('openSong').onclick({preventDefault(){prevented=true}});
 assert.equal(prevented,true);assert.equal(calls.at(-1),'netease:play:1938199');
 assert.match($('songStatus').textContent,/已打开歌曲网页/);
 for(const [native,platform] of [[false,'netease'],[true,'apple'],[true,'bili']]){
  const w=workbench(native);w.$('music').value=platform;
  w.$('openSong').onclick({preventDefault(){assert.fail('keep the normal link')}});
  assert.ok(!w.calls.some(x=>x.startsWith('netease:play:')));
 }
});

test('browser NetEase keeps the web player',()=>{
 const { $,calls,run }=workbench(false);
 run("chooseSource('netease')");
 assert.equal($('neteasePlayer').hidden,true);
 $('choices').children[0].onclick();
 assert.match($('embed').children[0].src,/outchain\/player\?type=2&id=438803052/);
 assert.equal(calls.length,0);
});
