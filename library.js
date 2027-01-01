const builtIns=[
 {id:'window',name:'窗边小憩',artist:'轻爵士 · 1:12'},
 {id:'rain',name:'檐下听雨',artist:'雨天钢琴 · 1:12'},
 {id:'soda',name:'橘子汽水',artist:'轻快节拍 · 1:17'}
];
const applePicks=[
 ['稻香','周杰倫',1721460924],['那個夏天','久石讓',883501723],
 ['Fireflies','Owl City',1440743767],['晴天','周杰倫',1721464906],
 ['Summer','久石讓',1498700482],['Kiss the Rain','Yiruma',485353580]
].map(([name,artist,id])=>({name,artist,id}));
const biliPicks=[
 ['Doria','Lofi · 爵士','BV1h355zGEjH'],['安安静静','钢琴与雨声 · 3 小时','BV1Cp4y1X7eN'],
 ['爵士 UP 效率 UP','咖啡馆音乐','BV11E4m1R7hr'],['纽约夜景与爵士乐','夜晚 · 8 小时','BV1P8411b7V8'],
 ['飘散','钢琴小曲','BV1Q5xVz6E8u'],['Komeda 咖啡店','Bossa Nova · 10 小时','BV1i6YdefEj4']
].map(([name,artist,id])=>({name,artist,id}));
const filePreview=!nativeDesk&&location.protocol==='file:';
const audio=$('audio'),libraryDialog=$('libraryDialog');
let localURL=null,source='local',searchRequest,trackError='';
// macOS plays the user's synced library through Music. Only the online tab uses an embed.
let musicStartedHere=false,refreshMusic;
async function macPlayer(action){
 try{
  const state=await nativeDesk.postMessage('music:'+action);
  if(action.startsWith('open:'))return;
  if(action!=='state'){
   musicStartedHere=state;
   if(musicStartedHere)stopStream();
   // Music briefly has no current track while a new selection buffers.
   clearTimeout(refreshMusic);
   refreshMusic=setTimeout(()=>macPlayer('state'),550);
   return;
  }
  $('macTitle').textContent=state.name||'Mac 上的「音乐」';
  $('macArtist').textContent=state.name?[(state.playing?'播放中':'已暂停'),state.artist].filter(Boolean).join(' · '):'尚未播放';
 }catch(error){$('collectionHint').textContent=error.message}
}
async function searchLibrary(query){
 searchRequest?.abort();searchRequest=new AbortController();
 const {signal}=searchRequest;
 renderChoices([],'正在连接 Mac 上的「音乐」… 首次连接需要允许自动化。');
 try{
  const rows=await nativeDesk.postMessage('music:list:'+query);
  if(signal.aborted)return;
  renderChoices(rows,rows.length?
   '点歌后由 Mac「音乐」播放 · '+(rows.length===30?'仅显示前 30 首，可搜索其他歌曲':rows.length+' 首'):
   (query?'资料库里没找到这首歌，可在「音乐」中搜索全曲库。':'资料库为空。Apple Music 的歌曲需已加入并同步到这台 Mac。'));
  macPlayer('state');
 }catch(error){if(!signal.aborted)renderChoices([],error.message)}
}
for(const btn of $('macPlayer').querySelectorAll('button'))btn.onclick=()=>macPlayer(btn.dataset.command);
$('macCatalog').onclick=()=>macPlayer('open:'+$('query').value.trim());
$('macLibrary').onclick=()=>chooseSource('mac');
$('applePreview').onclick=()=>chooseSource('apple');
function localState(name,playing,status){
 if(playing){stopStream();if(musicStartedHere)macPlayer('pause')}
 const title=playing?'暂停音乐':'播放音乐';
 for(const id of ['listen','playLocal'])setIcon(id,playing?'pause':'go',title);
 $('localName').textContent=$('tune').textContent=name;
 $('restoreMusic').hidden=name===builtIns[0].name;
 $('localState').textContent=$('audioStatus').textContent=status||(playing?'正在循环播放':'已暂停');
}
function audioState(){
 localState($('tune').textContent,!audio.paused,audio.error?'无法播放，请检查音频文件':'');
}
function playMusic(){
 audio.play().catch(error=>{
  if(error.name!=='AbortError')localState($('tune').textContent,false,'无法播放，请检查音频文件');
 });
}
async function updateLocalPlayer(command='state'){
 try{
  const {name,playing}=await nativeDesk.postMessage(command);
  localState(name,playing);
 }catch(error){localState($('tune').textContent,false,error.message)}
}
function setMusic(track,file){
 if(nativeDesk)return updateLocalPlayer(track.id);
 if(localURL)URL.revokeObjectURL(localURL);
 localURL=file?URL.createObjectURL(file):null;
 audio.src=localURL||'desktop/Music/'+track.id+'.mp3';
 $('tune').textContent=file?file.name:track.name;
 playMusic();
}
audio.onplaying=audio.onpause=audio.onerror=audioState;
$('listen').onclick=$('playLocal').onclick=()=>{
 if(nativeDesk)return updateLocalPlayer('toggle');
 if(audio.paused)playMusic();else audio.pause();
};
$('chooseMusic').onclick=$('importLocal').onclick=()=>nativeDesk?updateLocalPlayer('file'):$('localTrack').click();
$('localTrack').onchange=e=>{if(e.target.files.length)setMusic(null,e.target.files[0]);e.target.value=''};
$('restoreMusic').onclick=()=>setMusic(builtIns[0]);
if(nativeDesk)updateLocalPlayer();else localState('窗边小憩',false,'内置音乐 · 循环播放');

function stopStream(){
 $('embed').replaceChildren();$('stream').hidden=true;$('nowLocal').hidden=source==='mac';
 $('library').textContent='选歌';
}
$('stopStream').onclick=stopStream;
async function neteasePlayer(command,home=false){
 const report=text=>{
  if(home){if($('music').value==='netease'&&command==='play:'+tracks[index].id)$('songStatus').textContent=text}
  else if(source==='netease')$('collectionHint').textContent=text;
 };
 try{
  const result=await nativeDesk.postMessage('netease:'+command);
  if(result==='client'){
   stopStream();
   if(musicStartedHere)macPlayer('pause');
  }
  if(command.startsWith('play:'))report(result==='client'?
   '已把点播请求发给网易云客户端。播放结果以客户端为准。':'未能在客户端点播，已打开歌曲网页。');
  else if(['toggle','next','previous'].includes(command))report('已将操作交给网易云客户端。');
 }catch(error){report(error.message)}
}
$('openSong').onclick=event=>{
 if(!nativeDesk||$('music').value!=='netease')return;
 event.preventDefault();return neteasePlayer('play:'+tracks[index].id,true);
};
for(const btn of $('neteasePlayer').querySelectorAll('button'))btn.onclick=()=>neteasePlayer(btn.dataset.command);
function selectSong(track){
 if(source==='local'){setMusic(track);return}
 if(source==='mac')return macPlayer('play:'+track.id);
 if(nativeDesk&&source==='netease')return neteasePlayer('play:'+track.id);
 if(musicStartedHere)macPlayer('pause');
 const {id,name,artist}=track;
 const players={
  apple:['https://music.apple.com/hk/song/'+id,'https://embed.music.apple.com/hk/song/'+id,152,'Apple Music 香港区 · 首次载入可能较慢。点播放试听，完整播放受地区和订阅限制。'],
  netease:['https://music.163.com/song?id='+id,'https://music.163.com/outchain/player?type=2&id='+id+'&auto=0&height=66',90,'网易云官方外链播放器 · 部分歌曲仅允许在平台内播放。'],
  bili:['https://www.bilibili.com/video/'+id,'https://player.bilibili.com/player.html?bvid='+id+'&autoplay=0&danmaku=0',254,'哔哩哔哩官方播放器 · 点击播放，可在播放器中调节音量。']
 };
 const [link,url,height,limits]=players[source];
 if(nativeDesk)updateLocalPlayer('pause');else audio.pause();
 const frame=document.createElement('iframe');
 frame.title=name+' · '+artist;frame.allow='autoplay; encrypted-media; fullscreen; picture-in-picture';
 frame.height=height;frame.src=url;
 $('original').href=link;$('streamTitle').textContent=frame.title;$('limits').textContent=limits;
 $('nowLocal').hidden=true;$('stream').hidden=false;$('library').textContent='播放器';
 $('embed').replaceChildren(frame);
 libraryDialog.scrollTop=0;
}
function renderChoices(items,hint){
 $('collectionHint').textContent=hint;
 $('choices').replaceChildren();
 for(const track of items){
  const button=document.createElement('button'),name=document.createElement('strong'),artist=document.createElement('span');
  name.textContent=track.name;artist.textContent=track.artist;
  button.append(name,artist);button.onclick=()=>selectSong(track);$('choices').append(button);
 }
}
function chooseSource(next){
 searchRequest?.abort();source=next;$('query').value='';
 const mac=source==='mac';
 for(const button of $('platforms').children)button.setAttribute('aria-pressed',button.dataset.source===(mac?'apple':source));
 $('appleModes').hidden=!nativeDesk||(!mac&&source!=='apple');
 $('macLibrary').setAttribute('aria-pressed',mac);
 $('applePreview').setAttribute('aria-pressed',!mac);
 $('macPlayer').hidden=!mac;
 $('neteasePlayer').hidden=!nativeDesk||source!=='netease';
 $('nowLocal').hidden=mac||!$('stream').hidden;
 $('findMusic').hidden=source==='local';
 if(mac){
  $('query').placeholder='搜索已同步的歌曲、歌手或专辑';
  searchLibrary('');return;
 }
 const catalogs={
  local:[builtIns,'点选即播放 · 内置曲可离线循环，也可以打开本地音频。'],
  apple:[applePicks,filePreview?'当前可筛选精选曲目，打开桌宠或启动值班室可在线搜歌。':'Apple Music 精选 · 搜索香港区曲库','搜索歌名或歌手'],
  netease:[tracks,trackError||('网易云精选 · '+tracks.length+' 首，可粘贴单曲链接'),'筛选歌名、歌手或粘贴网易云单曲链接'],
  bili:[biliPicks,'哔哩哔哩精选 · 可粘贴视频链接或 BV 号','筛选标题、风格或粘贴 BV 号']
 };
 const [items,hint,placeholder]=catalogs[source];
 $('query').placeholder=placeholder||'';renderChoices(items,hint);
}
$('findMusic').onsubmit=async e=>{
 e.preventDefault();
 const query=$('query').value.trim();
 if(!query){chooseSource(source);return}
 if(source==='mac')return searchLibrary(query);
 if(source==='apple'&&filePreview){
  const matches=applePicks.filter(t=>(t.name+' '+t.artist).toLowerCase().includes(query.toLowerCase()));
  renderChoices(matches,'精选中找到 '+matches.length+' 首，打开桌宠或启动值班室可在线搜歌。');return;
 }
 if(source==='apple'){
  searchRequest?.abort();searchRequest=new AbortController();
  renderChoices([],'正在搜索 Apple Music…');
  const {signal}=searchRequest;
  try{
   let data;
   if(nativeDesk){
    data=await nativeDesk.postMessage('apple:'+query);
    if(signal.aborted)return;
   }else{
    const response=await fetch('https://itunes.apple.com/search?country=hk&media=music&entity=song&limit=20&term='+encodeURIComponent(query),
     {signal:AbortSignal.any([signal,AbortSignal.timeout(12000)])});
    if(!response.ok)throw Error('HTTP '+response.status);
    data=await response.json();
   }
   const matches=data.results.map(t=>({id:t.trackId,name:t.trackName,artist:[t.artistName,t.collectionName].filter(Boolean).join(" · ")}));
   renderChoices(matches,matches.length?'Apple Music · '+matches.length+' 首':'没有找到相关歌曲，请换个关键词');
  }catch(err){if(!signal.aborted)renderChoices([],'Apple Music 搜索失败 · '+err.message)}
  return;
 }
 const netease=source==='netease';
 const id=netease?query.match(/music\.163\.com\/(?:#\/)?(?:m\/)?song(?:\?[^\s]*?\bid=|\/)(\d+)/)?.[1]:query.match(/\bBV[a-zA-Z0-9]{10}\b/)?.[0];
 if(id){selectSong({id,name:netease?'网易云单曲':'哔哩哔哩视频',artist:id});return}
 const matches=(netease?tracks:biliPicks).filter(t=>(t.name+' '+t.artist).toLowerCase().includes(query.toLowerCase()));
 renderChoices(matches,matches.length?'精选中找到 '+matches.length+' 首':'精选中没有匹配项，可粘贴'+(netease?'网易云单曲链接':'视频链接或 BV 号'));
};
$('query').oninput=()=>{if(!$('query').value)chooseSource(source)};
for(const b of $('platforms').children)b.onclick=()=>chooseSource(nativeDesk&&b.dataset.source==='apple'?'mac':b.dataset.source);
function openLibrary(){
 if(!libraryDialog.open)libraryDialog.showModal();
 if(source==='mac')macPlayer('state');
}
$('library').onclick=openLibrary;
$('closeLibrary').onclick=()=>libraryDialog.close();
chooseSource('local');
async function loadCatalog(){
 if(filePreview)return;
 try{
  const data=nativeDesk?await nativeDesk.postMessage('tracks'):await (await fetch('desktop/Music/tracks.json')).json();
  const id=tracks[index].id;tracks=data;index=Math.max(0,data.findIndex(t=>t.id===id));renderTrack();
 }catch(err){trackError='网易云精选列表加载失败 · '+err.message}
 if(source==='netease')chooseSource(source);
}
loadCatalog();
