import Carbon
import AppKit
import WebKit
import AVFoundation
import UniformTypeIdentifiers

enum MusicPlatform:String,CaseIterable {
    case apple = "Apple Music"
    case bili = "哔哩哔哩"
    case netease = "网易云音乐"

    var home:URL {
        switch self {
        case .apple: return URL(string:"https://music.apple.com/")!
        case .bili: return URL(string:"https://www.bilibili.com/")!
        case .netease: return URL(string:"https://music.163.com/")!
        }
    }
    var appID:String? {
        switch self {
        case .apple: return "com.apple.Music"
        case .bili: return nil
        case .netease: return "com.netease.163music"
        }
    }
    func link(for track:EarTrack)->URL {
        if self == .netease { return track.page }
        let apple = self == .apple
        var url = URLComponents()
        url.scheme="https"
        url.host=apple ? "music.apple.com" : "search.bilibili.com"
        url.path=apple ? "/search" : "/all"
        url.queryItems=[URLQueryItem(name:apple ? "term" : "keyword",value:track.name+" "+track.artist)]
        url.percentEncodedQuery=url.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
        return url.url ?? home
    }
}

final class SongAction:NSButton{
    var header="",isHeart=false,liked=false
    private(set) var pressedID:Int?
    override var isFlipped:Bool{true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
    override func mouseDown(with e:NSEvent){pressedID=tag;super.mouseDown(with:e);pressedID=nil}
    override func draw(_ dirtyRect:NSRect){
        if isHighlighted{col(0xD0DFD0).setFill();NSBezierPath(roundedRect:bounds.insetBy(dx:2,dy:3),xRadius:7,yRadius:7).fill()}
        if isHeart{
            let y=bounds.midY-9,heart=NSBezierPath();heart.move(to:NSPoint(x:14,y:y+16))
            heart.curve(to:NSPoint(x:4,y:y+5),controlPoint1:NSPoint(x:10,y:y+13),controlPoint2:NSPoint(x:4,y:y+10))
            heart.curve(to:NSPoint(x:14,y:y+4),controlPoint1:NSPoint(x:4,y:y-1),controlPoint2:NSPoint(x:11,y:y-2))
            heart.curve(to:NSPoint(x:24,y:y+5),controlPoint1:NSPoint(x:17,y:y-2),controlPoint2:NSPoint(x:24,y:y-1))
            heart.curve(to:NSPoint(x:14,y:y+16),controlPoint1:NSPoint(x:24,y:y+10),controlPoint2:NSPoint(x:18,y:y+13));heart.close()
            if liked{col(0xD46573).setFill();heart.fill()};(liked ? col(0xA84D5C):col(0x648572)).setStroke();heart.lineWidth=1.35;heart.stroke();return
        }
        let para=NSMutableParagraphStyle();para.lineBreakMode = .byTruncatingTail
        (header as NSString).draw(in:NSRect(x:7,y:4,width:bounds.width-10,height:12),withAttributes:[.font:NSFont.systemFont(ofSize:9,weight:.semibold),.foregroundColor:col(0x4D685B),.paragraphStyle:para])
        (title as NSString).draw(in:NSRect(x:7,y:16,width:bounds.width-10,height:18),withAttributes:[.font:NSFont.systemFont(ofSize:12,weight:.semibold),.foregroundColor:col(0x263C33),.paragraphStyle:para])
    }
}

final class SongBadge:NSView{
    let song=SongAction(frame:NSRect(x:1,y:0,width:93,height:39)),heart=SongAction(frame:NSRect(x:94,y:0,width:28,height:39))
    let paper=SongAction(frame:NSRect(x:0,y:0,width:123,height:39))
    override var isFlipped:Bool{true}
    init(){
        super.init(frame:NSRect(x:141,y:36,width:123,height:39));isHidden=true
        heart.isHeart=true
        for b in [song,heart,paper]{b.isBordered=false;b.setButtonType(.momentaryChange);addSubview(b)}
        paper.isHidden=true
    }
    required init?(coder:NSCoder){fatalError()}
    override func draw(_ dirtyRect:NSRect){
        if !paper.isHidden{
            let sheet=NSBezierPath();sheet.move(to:NSPoint(x:1,y:2));sheet.line(to:NSPoint(x:111,y:1))
            sheet.line(to:NSPoint(x:122,y:11));sheet.line(to:NSPoint(x:121,y:37));sheet.line(to:NSPoint(x:2,y:38));sheet.close()
            col(0xfff5dd).setFill();sheet.fill();col(0xb69a64).setStroke();sheet.stroke()
            let fold=NSBezierPath();fold.move(to:NSPoint(x:111,y:1));fold.line(to:NSPoint(x:111,y:11))
            fold.line(to:NSPoint(x:122,y:11));fold.close();col(0xe8d6a7).setFill();fold.fill()
            return
        }
        let shape=NSBezierPath(roundedRect:bounds.insetBy(dx:0.8,dy:0.8),xRadius:12,yRadius:12)
        col(0xFFFBED).setFill();shape.fill();col(0x648572).setStroke();shape.lineWidth=1.15;shape.stroke()
        let seam=NSBezierPath();seam.move(to:NSPoint(x:94,y:9));seam.line(to:NSPoint(x:94,y:30));col(0xE7DECB).setStroke();seam.stroke()
    }
    func display(_ track:EarTrack,liked:Bool,pinned:Bool,platform:MusicPlatform){
        isHidden=false;paper.isHidden=true;song.isHidden=false;heart.isHidden=false;song.tag=track.id;heart.tag=track.id
        song.title=track.name;song.header=(pinned ? "★ " : "♫ ")+platform.rawValue
        song.toolTip=track.name+" · "+track.artist+"｜"+(platform == .netease ? "在网易云播放":"在"+platform.rawValue+"搜索")
        song.setAccessibilityLabel(platform.rawValue+" · "+track.name+"，"+track.artist)
        heart.liked=liked;heart.toolTip=liked ? "小黑已记住 · 再点撤销":"喜欢这首（只记录在小黑里）"
        heart.setAccessibilityLabel((liked ? "撤销喜欢 ":"喜欢 ")+track.name)
        heart.setAccessibilityValue(liked ? "已喜欢":"未喜欢")
        needsDisplay=true;song.needsDisplay=true;heart.needsDisplay=true
    }
    func display(_ note:MusicLibraryNote){
        let help:String
        switch note{
        case .permissionDenied:
            paper.header="网易云歌单"
            paper.title="需要访问权限"
            help="点一下纸签，查看授权方法。"
        case .unavailable:
            paper.header="暂时读不到网易云歌单"
            paper.title="点此重新检查歌单"
            help="请在网易云音乐客户端登录并打开「我喜欢的音乐」，等列表加载后再重试。"
        case .chooseAccount:
            paper.header="网易云歌单来源待确认";paper.title="点此选择账号"
            help="缓存中无法确认当前账号；无需再次授权。"
        case .noRecommendations:
            paper.header="这回没找到能推荐的新歌"
            paper.title="查看推荐检查结果"
            help="点一下纸签，查看歌单、语言筛选和候选歌曲数量。"
        }
        paper.toolTip=paper.title+" "+paper.header+"。"+help
        paper.setAccessibilityLabel(paper.title+" "+paper.header);paper.setAccessibilityHelp(help)
        song.isHidden=true;heart.isHidden=true;paper.isHidden=false;isHidden=false
        needsDisplay=true;paper.needsDisplay=true
    }
}
final class HeadphoneMusic:NSObject,WKScriptMessageHandler{
    var changed:(()->Void)?
    var showPermissions:((PermissionGuide.Step)->Void)?
    private let cacheAccessKey="dutycat.music.netease.cache.enabled"
    var netEaseCacheEnabled:Bool{store.bool(forKey:cacheAccessKey)}
    var recommendationChanged:(()->Void)?
    var recommendationProgress:RecommendationProgress{radio.progress}
    private(set) var selectedOwner:String?
    func checkNetEaseCache(owner:String?){selectedOwner=owner;checkNetEaseCache()}
    func checkNetEaseCache(){refreshLibrary(at:Date(),force:true);refresh()}
    private func refreshLibrary(at now:Date,force:Bool=false){
        radio.refresh(at:now,owner:selectedOwner,force:force){[weak self] in self?.refresh()}
    }
    private var player:AVAudioPlayer?
    private let builtIn:URL
    private var trackName="窗边小憩"
    private var playTitle:String { (player?.isPlaying == true ? "暂停" : "播放")+" · "+trackName }
    // Keep both the search text and track IDs out of the AppleScript source.
    private let musicQueue=DispatchQueue(label:"local.dutycat.music",qos:.userInitiated)
    private let library = NSAppleScript(source: """
        on deskMusic(op, arg)
            tell application id "com.apple.Music"
                if op is "list" then
                    set trackList to {}
                    if arg is "" then
                        set n to count tracks of library playlist 1
                        if n > 30 then set n to 30
                        if n > 0 then set trackList to tracks 1 thru n of library playlist 1
                    else
                        set trackList to search library playlist 1 for arg
                    end if
                    set rows to {}
                    repeat with t in trackList
                        set end of rows to {persistent ID of t, name of t, artist of t}
                        if (count rows) is 30 then exit repeat
                    end repeat
                    return rows
                else if op is "play" then
                    play (first track of library playlist 1 whose persistent ID is arg)
                else if op is "toggle" then
                    playpause
                else if op is "pause" then
                    pause
                else if op is "next" then
                    next track
                else if op is "previous" then
                    previous track
                else if op is "state" then
                    if player state is stopped then return {false, "", ""}
                    set playingTrack to current track
                    return {player state is playing, name of playingTrack, artist of playingTrack}
                else
                    error "无效的播放操作"
                end if
                return (op is "play" or player state is playing)
            end tell
        end deskMusic
        """)!

    func appleMusic(_ command:String, reply:@escaping (Any?,String?)->Void){
        let parts=command.split(separator:":",maxSplits:1,omittingEmptySubsequences:false)
        guard let first=parts.first else{reply(nil,"音乐操作为空");return}
        let op=String(first),arg=parts.count==2 ? String(parts[1]):""
        if op=="open" {
            var url=URLComponents(string:"musics://music.apple.com/")!
            if !arg.isEmpty {
                url.path="/search"
                url.queryItems=[URLQueryItem(name:"term",value:arg)]
            }
            guard NSWorkspace.shared.open(url.url!) else{reply(nil,"无法打开 Mac 上的「音乐」");return}
            reply(true,nil);return
        }
        // A first connection waits for the macOS prompt. Keep the pet responsive
        // and run one script at a time, in the order of the user's actions.
        musicQueue.async { [self] in
            requestMusic(op,arg){value,error in
                DispatchQueue.main.async { [self] in
                    if value as? Bool == true {
                        player?.pause();changed?()
                    }
                    reply(value,error)
                }
            }
        }
    }
    private func requestMusic(_ op:String,_ arg:String,reply:(Any?,String?)->Void){
        let event=NSAppleEventDescriptor(eventClass:AEEventClass(kASAppleScriptSuite),
            eventID:AEEventID(kASSubroutineEvent),targetDescriptor:nil,
            returnID:AEReturnID(kAutoGenerateReturnID),transactionID:AETransactionID(kAnyTransactionID))
        event.setParam(NSAppleEventDescriptor(string:"deskmusic"),forKeyword:AEKeyword(keyASSubroutineName))
        let args=NSAppleEventDescriptor.list()
        args.insert(NSAppleEventDescriptor(string:op),at:1)
        args.insert(NSAppleEventDescriptor(string:arg),at:2)
        event.setParam(args,forKeyword:AEKeyword(keyDirectObject))
        var error:NSDictionary?
        let result=library.executeAppleEvent(event,error:&error)
        if let error=error {
            if error[NSAppleScript.errorNumber] as? Int == -1743 {
                reply(nil,"未获「音乐」控制权限，可在系统设置 → 隐私与安全性 → 自动化中为小黑开启。")
            } else { reply(nil,error[NSAppleScript.errorMessage] as? String ?? error.description) }
            return
        }
        if op=="list" {
            var rows=[[String:String]]()
            for i in 0..<result.numberOfItems {
                guard let row=result.atIndex(i+1),let id=row.atIndex(1)?.stringValue,let name=row.atIndex(2)?.stringValue else{
                    reply(nil,"「音乐」未返回歌曲编号或标题");return
                }
                rows.append(["id":id,"name":name,"artist":row.atIndex(3)?.stringValue ?? ""])
            }
            reply(rows,nil)
        } else if op=="state" {
            guard let playing=result.atIndex(1)?.booleanValue,let name=result.atIndex(2)?.stringValue else{
                reply(nil,"「音乐」未返回播放状态");return
            }
            reply(["playing":playing,"name":name,"artist":result.atIndex(3)?.stringValue ?? ""],nil)
        } else {reply(result.booleanValue,nil)}
    }
    func control(_ command:String)->[String:Any]?{
        switch command {
        case "state":break
        case "toggle":togglePlay()
        case "file":chooseFile()
        case "pause":player?.pause()
        case "window":resetTrack()
        case "rain","soda":
            let url=builtIn.deletingLastPathComponent().appendingPathComponent(command+".mp3")
            play(url,name:command=="rain" ? "檐下听雨":"橘子汽水")
        default:return nil
        }
        return ["name":trackName,"playing":player?.isPlaying == true]
    }
    private func play(_ url:URL,name:String?=nil){
        do {
            let audio=try AVAudioPlayer(contentsOf:url)
            audio.numberOfLoops = -1
            guard audio.play() else { throw CocoaError(.fileReadUnknown) }
            player=audio
            trackName=name ?? (url==builtIn ? "窗边小憩" : url.deletingPathExtension().lastPathComponent)
            changed?()
        }catch{ NSAlert(error:error).runModal() }
    }
    @objc private func togglePlay(){
        guard let audio=player else {play(builtIn);return}
        if audio.isPlaying {audio.pause()}
        else if !audio.play(){ NSAlert(error:CocoaError(.fileReadUnknown)).runModal() }
        changed?()
    }
    @objc private func chooseFile(){
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.audio];panel.prompt="播放"
        if panel.runModal() == .OK,let url=panel.url {play(url)}
    }
    @objc private func resetTrack(){play(builtIn)}

    let button=SongBadge()
    private let store:UserDefaults,radio:DailyRecommendations
    private let key="dutycat.music.diary.v1"
    private var platform:MusicPlatform
    private var diary:EarDiary,round:String?,scene="off",sleeping=false,timer:Timer?
    init(directory:URL,store:UserDefaults){
        builtIn=directory.appendingPathComponent("window.mp3")
        self.store=store;radio=DailyRecommendations(directory:directory,store:store)
        // Keep existing listeners on their current service.
        let initial:MusicPlatform = store.data(forKey:key) != nil ||
            NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.netease.163music") != nil ? .netease : .apple
        platform=store.string(forKey:"dutycat.music.platform").flatMap(MusicPlatform.init(rawValue:)) ?? initial
        diary=store.data(forKey:key).flatMap{try? JSONDecoder().decode(EarDiary.self,from:$0)} ?? EarDiary()
        super.init()
        store.set(platform.rawValue,forKey:"dutycat.music.platform")
        radio.progressChanged={[weak self] in
            guard let self=self else{return}
            if self.radio.progress.readSucceeded && !self.netEaseCacheEnabled{self.store.set(true,forKey:self.cacheAccessKey)}
            if self.radio.progress == .failed(.permissionDenied){self.store.set(false,forKey:self.cacheAccessKey)}
            self.recommendationChanged?()
        }
        button.song.target=self;button.song.action=#selector(openTag(_:))
        button.heart.target=self;button.heart.action=#selector(toggleHeart(_:))
        button.paper.target=self;button.paper.action=#selector(showLibraryPermission)
    }
    func start(){
        for name in [NSNotification.Name.NSCalendarDayChanged,.NSSystemTimeZoneDidChange,.NSSystemClockDidChange]{
            NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:name,object:nil)
        }
        refresh()
    }
    private func save(){if let data=try? JSONEncoder().encode(diary){store.set(data,forKey:key)}}
    private func permits(_ track:EarTrack)->Bool{platform != .netease || radio.pool.taste?.permits(track)==true}
    @objc private func refresh(){
        guard !sleeping else{return}
        let now=Date()
        let before=diary.card;var rng=SystemRandomNumberGenerator()
        var track:EarTrack?
        if platform == .netease{
            if netEaseCacheEnabled{
                refreshLibrary(at:now)
                do{
                    track=try diary.present(round:round,scene:scene,at:now,pool:radio.pool,using:&rng)
                    if track != nil{radio.recordSelection(found:true,at:now)}
                }catch{radio.recordSelection(found:false,at:now)}
            }
        }else{
            track=diary.presentBundled(round:round,scene:scene,at:now,tracks:radio.offline,sources:radio.sources,using:&rng)
        }
        if before?.track.id != diary.card?.track.id || before?.firstShown != diary.card?.firstShown{save()}
        if let track=track{button.display(track,liked:diary.likedID(track) != nil,pinned:diary.card?.pinned(now)==true,platform:platform)}
        else if platform == .netease,let note=radio.note{button.display(note)}
        else if platform == .netease,!netEaseCacheEnabled,radio.progress == .idle,scene != "off"{button.display(.permissionDenied)}
        else{button.isHidden=true}
        let cal=Calendar.autoupdatingCurrent
        var dates=[cal.date(byAdding:.day,value:1,to:cal.startOfDay(for:now))!]
        if platform == .netease,radio.retryAt>now{dates.append(radio.retryAt)}
        if let c=diary.card{
            if let pin=c.pinUntil,pin>now{dates.append(pin)}
            else if round != nil,c.openedIn==nil,c.isFresh(now){dates.append(c.firstShown.addingTimeInterval(3600))}
        }
        timer?.invalidate()
        let alarm=Timer(fire:dates.min()!,interval:0,repeats:false){[weak self] _ in self?.refresh()}
        timer=alarm;RunLoop.main.add(alarm,forMode:.common)
    }
    func hideScene(){setScene("off",round:nil)}
    func sleep(){player?.pause();changed?();sleeping=true;round=nil;scene="off";timer?.invalidate();button.isHidden=true}
    func wake(){sleeping=false;if platform == .netease{radio.recheckSource()};refresh()}
    private func setScene(_ mode:String,round id:String?){
        guard !sleeping,mode != scene || id != round else{return}
        scene=mode;round=id;refresh()
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage){
        guard message.frameInfo.isMainFrame,message.frameInfo.request.url?.isFileURL==true,
              let m=message.body as? [String:String],let mode=m["scene"] else{return}
        if mode=="off"{hideScene()}
        else if (mode=="break" || mode=="idle"),let id=m["round"],!id.isEmpty{setScene(mode,round:id)}
    }
    @objc private func openTag(_ b:SongAction){openSong(b.pressedID ?? b.tag)}
    @objc private func showLibraryPermission(){showPermissions?(.netease)}
    func netEaseMusic(_ action:String,reply:@escaping (Any?,String?)->Void){
        if action=="open"{
            openClient(.netease){reply($0==nil ? true:nil,$0)};return
        }
        if action.hasPrefix("play:"),let id=Int(action.dropFirst(5)),id>0{
            playNetEase(id,page:URL(string:"https://music.163.com/song?id=\(id)")!){result in
                reply(result,result==nil ? "无法打开网易云客户端或歌曲网页。":nil)
            };return
        }
        guard let command=NetEasePlayer.Command(rawValue:action) else{reply(nil,"无效的网易云操作");return}
        NetEasePlayer.send(command){error in reply(error==nil ? true:nil,error)}
    }
    private func playNetEase(_ id:Int,page:URL,reply:@escaping (String?)->Void){
        func fallback(){reply(NSWorkspace.shared.open(page) ? "web":nil)}
        guard let url=NetEasePlayer.songURL(id),let client=NetEasePlayer.client else{fallback();return}
        NSWorkspace.shared.open([url],withApplicationAt:client,configuration:.init()){_,error in
            DispatchQueue.main.async { [self] in
                if error != nil{fallback();return}
                player?.pause();changed?();reply("client")
            }
        }
    }
    private func openSong(_ id:Int){
        guard let c=diary.card,c.track.id==id,permits(c.track) else{return}
        let service=platform,openedIn=round
        func finish(_ ok:Bool){
            diary.touch(id:id,at:Date(),opened:ok,in:openedIn);save();refresh()
            if !ok{button.song.toolTip="未能打开"+service.rawValue+"，请重试"}
        }
        if service == .netease{playNetEase(id,page:c.track.page){finish($0 != nil)}}
        else{finish(NSWorkspace.shared.open(service.link(for:c.track)))}
    }
    @objc private func toggleHeart(_ b:SongAction){
        let id=b.pressedID ?? b.tag
        guard let c=diary.card,c.track.id==id,permits(c.track) else{return}
        diary.heart(id:id,at:Date());save();refresh()
    }
    @objc private func menuSong(_ item:NSMenuItem){openSong(item.tag)}
    @objc private func openSelectedClient(){openClient(platform){error in
        guard let error=error else{return}
        let alert=NSAlert();alert.messageText="无法打开客户端";alert.informativeText=error;alert.runModal()
    }}
    private func openClient(_ service:MusicPlatform,reply:@escaping (String?)->Void){
        if let appID=service.appID,let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:appID){
            NSWorkspace.shared.openApplication(at:url,configuration:.init()){_,error in
                DispatchQueue.main.async{reply(error?.localizedDescription)}
            }
        }else{reply(NSWorkspace.shared.open(service.home) ? nil:"无法打开"+service.rawValue)}
    }
    @objc private func choosePlatform(_ item:NSMenuItem){
        guard let choice=MusicPlatform(rawValue:item.title) else{return}
        if choice != platform{radio.recheckSource()}
        platform=choice;store.set(choice.rawValue,forKey:"dutycat.music.platform")
        refresh()
    }
    @objc private func controlNetEase(_ item:NSMenuItem){
        guard let command=item.representedObject as? NetEasePlayer.Command else{return}
        netEaseMusic(command.rawValue){_,error in
            guard let error=error else{return}
            let alert=NSAlert();alert.messageText="未能控制网易云音乐";alert.informativeText=error
            let needsPermission = !PermissionGuide.accessibilityAllowed
            if needsPermission{alert.addButton(withTitle:"查看辅助功能授权");alert.addButton(withTitle:"稍后")}
            if alert.runModal() == .alertFirstButtonReturn && needsPermission{self.showPermissions?(.accessibility)}
        }
    }
    // Send Apple events only for explicit user actions, never for a song recommendation.
    @objc private func controlMusic(_ item:NSMenuItem){
        let actions=["toggle","next","previous"]
        guard platform == .apple, actions.indices.contains(item.tag) else{return}
        appleMusic(actions[item.tag]){_,error in
            guard let error=error else{return}
            let alert=NSAlert()
            alert.messageText="未能控制音乐"
            alert.informativeText=error
            alert.runModal()
        }
    }
    func addMenu(to menu:NSMenu){
        menu.addItem(withTitle:playTitle,action:#selector(togglePlay),keyEquivalent:"").target=self
        menu.addItem(withTitle:"选择本地音乐…",action:#selector(chooseFile),keyEquivalent:"").target=self
        if let url=player?.url, url != builtIn {
            menu.addItem(withTitle:"播放内置曲 · 窗边小憩",action:#selector(resetTrack),keyEquivalent:"").target=self
        }
        let sub=NSMenu()
        for service in MusicPlatform.allCases {
            let item=sub.addItem(withTitle:service.rawValue,action:#selector(choosePlatform(_:)),keyEquivalent:"")
            item.target=self;item.state=service==platform ? .on:.off
        }
        sub.addItem(.separator())
        sub.addItem(withTitle:"打开"+platform.rawValue,action:#selector(openSelectedClient),keyEquivalent:"").target=self
        if platform == .netease {
            sub.addItem(withTitle:"检查网易云歌单与权限…",action:#selector(showLibraryPermission),keyEquivalent:"").target=self
            if NetEasePlayer.client != nil{
                let controls=NSMenu()
                for command in NetEasePlayer.Command.allCases{
                    let item=controls.addItem(withTitle:command.title,action:#selector(controlNetEase(_:)),keyEquivalent:"")
                    item.target=self;item.representedObject=command
                }
                sub.setSubmenu(controls,for:sub.addItem(withTitle:"网易云播放控制",action:nil,keyEquivalent:""))
            }
        }
        if platform == .apple {
            for (tag,title) in ["播放 / 暂停","下一首","上一首"].enumerated() {
                let item=sub.addItem(withTitle:title,action:#selector(controlMusic(_:)),keyEquivalent:"")
                item.tag=tag;item.target=self
            }
        }
        let now=Date()
        if let c=diary.card,permits(c.track),(!button.isHidden && !button.song.isHidden) || c.pinned(now) || (c.openedIn==nil && c.isFresh(now)){
            let item=sub.addItem(withTitle:(platform == .netease ? "去听「":"搜索「")+c.track.name+"」",action:#selector(menuSong(_:)),keyEquivalent:"")
            item.target=self;item.tag=c.track.id;item.toolTip=c.track.artist+" · "+platform.rawValue
        }
        menu.setSubmenu(sub,for:menu.addItem(withTitle:"耳机歌签 · "+platform.rawValue,action:nil,keyEquivalent:""))
    }
}
