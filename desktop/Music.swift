import AppKit
import WebKit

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
            if liked{col(0xD46573).setFill();heart.fill()};(liked ? col(0xA84D5C):col(0x758C72)).setStroke();heart.lineWidth=1.35;heart.stroke();return
        }
        let para=NSMutableParagraphStyle();para.lineBreakMode = .byTruncatingTail
        (header as NSString).draw(in:NSRect(x:7,y:4,width:bounds.width-10,height:12),withAttributes:[.font:NSFont.systemFont(ofSize:9,weight:.semibold),.foregroundColor:col(0x4D685B),.paragraphStyle:para])
        (title as NSString).draw(in:NSRect(x:7,y:16,width:bounds.width-10,height:18),withAttributes:[.font:NSFont.systemFont(ofSize:12,weight:.semibold),.foregroundColor:col(0x263C33),.paragraphStyle:para])
    }
}

final class SongBadge:NSView{
    let song=SongAction(frame:NSRect(x:1,y:0,width:93,height:39)),heart=SongAction(frame:NSRect(x:94,y:0,width:28,height:39))
    override var isFlipped:Bool{true}
    init(){
        super.init(frame:NSRect(x:141,y:36,width:123,height:39));isHidden=true
        heart.isHeart=true
        for b in [song,heart]{b.isBordered=false;b.setButtonType(.momentaryChange);addSubview(b)}
    }
    required init?(coder:NSCoder){fatalError()}
    override func draw(_ dirtyRect:NSRect){
        let shape=NSBezierPath(roundedRect:bounds.insetBy(dx:0.8,dy:0.8),xRadius:9,yRadius:9)
        col(0xE9F1DB).setFill();shape.fill();col(0x758C72).setStroke();shape.lineWidth=1.15;shape.stroke()
        let seam=NSBezierPath();seam.move(to:NSPoint(x:94,y:9));seam.line(to:NSPoint(x:94,y:30));col(0xC6D4BC).setStroke();seam.stroke()
    }
    func display(_ track:EarTrack,liked:Bool,pinned:Bool){
        isHidden=false;song.tag=track.id;heart.tag=track.id
        song.title=track.name;song.header=pinned ? "♫ 小黑留给你":"♫ 小黑今日推荐"
        song.toolTip=track.name+" · "+track.artist+"｜去网易云听，歌签留五分钟"
        song.setAccessibilityLabel("去网易云听 "+track.name+"，"+track.artist)
        heart.liked=liked;heart.toolTip=liked ? "已喜欢 · 再点撤销":"喜欢这首，让小黑记住"
        heart.setAccessibilityLabel((liked ? "撤销喜欢 ":"喜欢 ")+track.name)
        heart.setAccessibilityValue(liked ? "已喜欢":"未喜欢")
        song.needsDisplay=true;heart.needsDisplay=true
    }
}
final class HeadphoneMusic:NSObject,WKScriptMessageHandler{
    let button=SongBadge()
    private let store:UserDefaults,radio:DailyRecommendations
    private let key="dutycat.music.diary.v1",appID="com.netease.163music"
    private var diary:EarDiary,round:String?,scene="off",sleeping=false,timer:Timer?
    init(directory:URL,store:UserDefaults){
        self.store=store;radio=DailyRecommendations(directory:directory,store:store)
        diary=store.data(forKey:key).flatMap{try? JSONDecoder().decode(EarDiary.self,from:$0)} ?? EarDiary()
        super.init()
        button.song.target=self;button.song.action=#selector(openTag(_:))
        button.heart.target=self;button.heart.action=#selector(toggleHeart(_:))
    }
    func start(){
        for name in [NSNotification.Name.NSCalendarDayChanged,.NSSystemTimeZoneDidChange,.NSSystemClockDidChange]{
            NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:name,object:nil)
        }
        refresh()
    }
    private func save(){if let data=try? JSONEncoder().encode(diary){store.set(data,forKey:key)}}
    @objc private func refresh(){
        guard !sleeping else{return}
        let now=Date()
        radio.refresh(at:now){[weak self] in self?.refresh()}
        let before=diary.card;var rng=SystemRandomNumberGenerator()
        let track=diary.present(round:round,scene:scene,at:now,pool:radio.pool,using:&rng)
        if before?.track.id != diary.card?.track.id || before?.firstShown != diary.card?.firstShown{save()}
        if let track=track{button.display(track,liked:diary.likedID(track) != nil,pinned:diary.card?.pinned(now)==true)}else{button.isHidden=true}
        let cal=Calendar.autoupdatingCurrent
        var dates=[cal.date(byAdding:.day,value:1,to:cal.startOfDay(for:now))!]
        if let c=diary.card{
            if let pin=c.pinUntil,pin>now{dates.append(pin)}
            else if round != nil,c.openedIn==nil,c.isFresh(now){dates.append(c.firstShown.addingTimeInterval(3600))}
        }
        timer?.invalidate()
        let alarm=Timer(fire:dates.min()!,interval:0,repeats:false){[weak self] _ in self?.refresh()}
        timer=alarm;RunLoop.main.add(alarm,forMode:.common)
    }
    func hideScene(){setScene("off",round:nil)}
    func sleep(){sleeping=true;round=nil;scene="off";timer?.invalidate();button.isHidden=true}
    func wake(){sleeping=false;refresh()}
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
    private func openSong(_ id:Int){
        guard let c=diary.card,c.track.id==id else{return}
        let ok=NSWorkspace.shared.open(c.track.page)
        diary.touch(id:id,at:Date(),opened:ok,in:round);save();refresh()
        if !ok{button.song.toolTip="没能打开网易云；点歌名可以重试。"}
    }
    @objc private func toggleHeart(_ b:SongAction){
        let id=b.pressedID ?? b.tag
        guard diary.card?.track.id==id else{return}
        diary.heart(id:id,at:Date());save();refresh()
    }
    @objc private func menuSong(_ item:NSMenuItem){openSong(item.tag)}
    @objc private func openClient(){
        if let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:appID){
            NSWorkspace.shared.openApplication(at:url,configuration:.init()){_,err in if let err=err{DispatchQueue.main.async{NSAlert(error:err).runModal()}}}
        }else{NSWorkspace.shared.open(URL(string:"https://music.163.com/")!)}
    }
    func addMenu(to menu:NSMenu){
        let sub=NSMenu();sub.addItem(withTitle:"打开网易云音乐",action:#selector(openClient),keyEquivalent:"").target=self
        let now=Date()
        if let c=diary.card,!button.isHidden || c.pinned(now) || (c.openedIn==nil && c.isFresh(now)){
            let item=sub.addItem(withTitle:"去听「"+c.track.name+"」",action:#selector(menuSong(_:)),keyEquivalent:"")
            item.target=self;item.tag=c.track.id;item.toolTip=c.track.artist+" · 网易云官方单曲页"
        }
        menu.setSubmenu(sub,for:menu.addItem(withTitle:"网易云音乐",action:nil,keyEquivalent:""))
    }
}
