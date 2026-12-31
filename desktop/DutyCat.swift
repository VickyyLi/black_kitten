import AppKit
import WebKit
import SQLite3
import ApplicationServices
import CoreLocation

let app = NSApplication.shared
let defaults = UserDefaults.standard
let loginFile = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/local.dutycat.pet.plist")
let ballLimit = 6
let ballRowPitch:CGFloat = 29, baseHeight:CGFloat = 184
let wrap = CGFloat(ballLimit * 44 + 2)
let shelfMargin:CGFloat = 68
private let catScale:CGFloat = 0.90
private func scaledArt(_ r:NSRect,around a:NSPoint,scale:CGFloat=catScale)->NSRect{
    NSRect(x:a.x+(r.minX-a.x)*scale,y:a.y+(r.minY-a.y)*scale,width:r.width*scale,height:r.height*scale)
}
private let catAnchor=NSPoint(x:89,y:8+200*186.0/290)
func col(_ n: Int) -> NSColor { NSColor(srgbRed:CGFloat(n >> 16)/255,green:CGFloat((n >> 8)&255)/255,blue:CGFloat(n&255)/255,alpha:1) }
let ink=col(0x664C48), ivory=col(0xFFF1DA), apricot=col(0xF1BA97), pink=col(0xEBA6A5), tea=col(0x638B7D)
func p(_ x: CGFloat,_ y: CGFloat)->NSPoint{ NSPoint(x:x,y:y) }
final class PetSurface:WKWebView{
    override func hitTest(_ point:NSPoint)->NSView?{nil}
    override var acceptsFirstResponder:Bool{false}
}
final class ParentChoices:NSMenu{var childID=0}
final class Cat:NSView,WKNavigationDelegate,NSMenuDelegate,NSMenuItemValidation{
    override var isFlipped:Bool{true}
    override var acceptsFirstResponder:Bool{false}
    var tick=0.0, drag=false
    var anchor=NSPoint.zero,origin=NSPoint.zero
    let surface=PetSurface(frame:NSRect(x:0,y:14,width:178,height:145),configuration:WKWebViewConfiguration())
    var ready=false, pendingEnds=0
    var trip=TripClock(), validDesk=false, sleeping=false, wasAway=false
    lazy var mail=Mailbag(dir:Bundle.main.resourceURL!.appendingPathComponent("Postcards"),store:defaults)
    let pack=BagButton(frame:NSRect(x:4,y:116,width:38,height:40)), paws=NSButton(frame:NSRect(x:30,y:77,width:165,height:30))
    lazy var album=Album(mail)
    let chest=NSButton(frame:scaledArt(NSRect(x:-66,y:23,width:100,height:128),around:NSPoint(x:-16,y:151),scale:0.75).offsetBy(dx:22,dy:0))
    let pop=NSPopover()
    let music=HeadphoneMusic(directory:Bundle.main.resourceURL!.appendingPathComponent("Workbench/desktop/Music"),store:defaults)
    private var sentEarDeparture:Double?
    var postedAt = -10.0
    func travelUI(){
        pack.count=mail.unreadCount;pack.unread=pack.count>0
        chest.toolTip="树洞信件屋 · "+String(mail.letters.count-pack.count)+" 封历史来信";chest.setAccessibilityValue(chest.toolTip!)
        let contents="\(pack.count) 张明信片"+(pack.unread ? " · 有新信":"")
        pack.toolTip=contents+"；点开读信，右键换书包";pack.setAccessibilityValue(contents);pack.needsDisplay=true
        if pop.isShown{album.render()}
    }
    private var outing:(place:Place,due:Double)?
    private lazy var travelPermission = CLLocationManager()
    private var away:Bool { trip.away || outing != nil }
    private var deskIsIdle:Bool { validDesk && !jobs.contains{$0.status=="busy"} }
    private var canStartOuting:Bool { deskIsIdle && !sleeping && !away }
    func interactionMenu()->NSMenu{
        let menu=NSMenu()
        for (name,key) in [("摸摸头","smile"),("伸个懒腰","stretch"),("扑叶子","leaf"),("捂脸偷看","peek"),("抱尾打滚","roll"),("翻身窝好","flop"),("戴耳机","back"),("趴着打盹","nap")] {
            let item=menu.addItem(withTitle:name,action:#selector(performTrick(_:)),keyEquivalent:"")
            item.target=self;item.representedObject=key
        }
        return menu
    }
    @objc func performTrick(_ item:NSMenuItem){
        guard let key=item.representedObject as? String else{return}
        if away {recall()}
        surface.evaluateJavaScript("pet.trick('\(key)')")
    }
    @objc func startOuting(){
        readDeskJobs()
        guard canStartOuting else{return}
        if mail.archiveProblem || mail.unreadCount>=3 {openBag();return}
        guard let place=mail.outingPlace() else{
            let a=NSAlert();a.messageText="暂无可选的旅行地点"
            a.informativeText="短途旅行会跳过书包和足迹里已有的城市。空闲时小黑还会自动探索新地点。"
            a.runModal();return
        }
        pop.close();mail.cancelScout();trip.reset();outing=(place,tick+30);showTrip();runTrip()
    }
    lazy var studio=Workbench(cat:self)
    @objc func openStudio(){studio.show(music:false)}
    @objc func openMusic(){studio.show(music:true)}
    func showTrip(){
        paws.isHidden = !away;setNeedsDisplay(surface.frame)
        if away{
            music.hideScene()
            paws.title="🐾 小黑出门了 · 点我召回"
        }
        if ready{surface.evaluateJavaScript(away ? "pet.trip(true)":"pet.trip(false)")}
        wasAway=away
    }
    func runTrip(){
        guard !sleeping,deskIsIdle else{return}
        if let route=outing {
            let left=Int(ceil(route.due-tick))
            if left>0 {
                let caption="🐾 \(route.place.city) · \(left) 秒后回家"
                if paws.title != caption {paws.title=caption}
                return
            }
            outing=nil
            if mail.bringPostcard(from:route.place){
                postedAt=tick;travelUI()
            }else{
                showTrip()
                let a=NSAlert();a.messageText="这张明信片未能保存";a.informativeText="请检查书包和本地存档。";a.runModal()
            }
            input("recall")
        }
        switch trip.step(tick,count:mail.unreadCount,route:mail.nextStop){
        case .findRoute:mail.scout()
        case .departed(let band):mail.departed(band)
        case .returned(let place):if let place=place{mail.arrived(place)}
        case .none:break
        }
        if mail.deliver(){postedAt=tick;travelUI()}
        if away != wasAway{showTrip()}
        if let due=trip.returnAt{
            let left=max(0,Int(ceil(due-tick))),caption=String(format:"🐾 %d:%02d 后回家",left/60,left%60)
            if paws.title != caption{paws.title=caption}
        }
        syncEarWindow()
    }
    func syncEarWindow(){
        guard ready else{return}
        var departure=trip.departure ?? Double.infinity
        if !validDesk || away{departure=0}
        else if departure<=tick,mail.retryAt>ProcessInfo.processInfo.systemUptime{departure = .infinity}
        guard departure != sentEarDeparture else{return};sentEarDeparture=departure
        let remaining=departure.isFinite ? max(0,departure-tick) : -1
        surface.evaluateJavaScript("pet.earWindow("+String(remaining)+")")
    }
    @objc func snooze(){sleeping=true;trip.pause(ProcessInfo.processInfo.systemUptime-start);mail.cancelScout();music.sleep();if ready{surface.evaluateJavaScript("pet.suspendEars(true)")}}
    @objc func shelfClockChanged(){mail.syncShelfClock()}
    @objc func resumeDesk(){tick=ProcessInfo.processInfo.systemUptime-start;trip.resume(tick);sleeping=false;mail.syncShelfClock();sentEarDeparture=nil;music.wake();if ready{surface.evaluateJavaScript("pet.suspendEars(false)")};lastPoll = -5;lastDate=nil;updateDesk()}
    private func stopTravel(){
        outing=nil;mail.cancelScout();trip.reset()
        if wasAway{showTrip()}
        syncEarWindow()
    }
    @objc func recall(){guard away else{return};stopTravel();runTrip();input("recall")}
    @objc func openBag(){openMail(pack,history:false)}
    @objc func openChest(){openMail(chest,history:true)}
    func openMail(_ anchor:NSButton,history:Bool){
        if pop.isShown{let same=album.history==history;pop.close();if same{return}}
        if pop.contentViewController !== album{
            pop.contentViewController=album;pop.behavior = .transient
            album.sizeChanged={ [weak pop] size in if let pop=pop,pop.contentSize != size{pop.contentSize=size} }
        }
        album.open(history:history)
        let right=(window?.frame.midX ?? 0)>(window?.screen?.visibleFrame.midX ?? 0)
        pop.show(relativeTo:anchor.bounds,of:anchor,preferredEdge:right ? .minX:.maxX)
    }
    let codex=CodexFeed()
    func mount(){
        codex.changed={ [weak self] in self?.mergeJobs() }
        codex.start(muted:mutedSources)
        surface.setValue(false,forKey:"drawsBackground");surface.underPageBackgroundColor = .clear
        surface.navigationDelegate=self;addSubview(surface)
        surface.configuration.userContentController.add(music,name:"headphoneSong");addSubview(music.button);music.start()
        noteButton.frame=NSRect(x:120,y:115,width:124,height:34);noteButton.bezelStyle = .rounded
        noteButton.font = .systemFont(ofSize:11,weight:.medium);noteButton.cell?.lineBreakMode = .byTruncatingTail
        noteButton.target=self;noteButton.action=#selector(openNotice);addSubview(noteButton)
        closeNote.frame=NSRect(x:244,y:118,width:20,height:25);closeNote.title="×";closeNote.isBordered=false
        closeNote.toolTip="收起这张纸条";closeNote.target=self;closeNote.action=#selector(takeNote);addSubview(closeNote);showNote()
        pack.isBordered=false;pack.target=self;pack.action=#selector(openBag);pack.installStyleMenu();pack.setAccessibilityLabel("小黑的明信片书包");addSubview(pack,positioned:.below,relativeTo:surface)
        chest.title="";chest.image=Bundle.main.url(forResource:"tree-shelf",withExtension:"svg",subdirectory:"Bags").flatMap{NSImage(contentsOf:$0)};chest.imageScaling = .scaleProportionallyUpOrDown
        chest.isBordered=false;chest.target=self;chest.action=#selector(openChest);chest.setAccessibilityLabel("树洞信件屋 · 旅行足迹");addSubview(chest,positioned:.below,relativeTo:pack)
        paws.isBordered=false;paws.font = .systemFont(ofSize:12,weight:.medium)
        paws.target=self;paws.action=#selector(recall);paws.isHidden=true;paws.toolTip="拖动可移动桌宠，点按会提前召回小黑"
        paws.appearance=NSAppearance(named:.aqua);paws.wantsLayer=true;paws.layer?.cornerRadius=12
        paws.layer?.backgroundColor=col(0xfff9ea).cgColor;addSubview(paws)
        mail.shelfChanged={ [weak self] in self?.travelUI() };album.closeAlbum={ [weak self] in self?.pop.performClose(nil) };travelUI()
        NotificationCenter.default.addObserver(self,selector:#selector(shelfClockChanged),name:.NSSystemClockDidChange,object:nil)
        let nc=NSWorkspace.shared.notificationCenter
        nc.addObserver(self,selector:#selector(snooze),name:NSWorkspace.willSleepNotification,object:nil)
        nc.addObserver(self,selector:#selector(resumeDesk),name:NSWorkspace.didWakeNotification,object:nil)
        let dir=Bundle.main.resourceURL!.appendingPathComponent("Character")
        surface.loadFileURL(dir.appendingPathComponent("pet.html"),allowingReadAccessTo:dir)
    }
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
        ready=true;sentEarDeparture=nil;sendJobs();showTrip();syncEarWindow()
    }
    func webViewWebContentProcessDidTerminate(_ webView:WKWebView){ready=false;music.hideScene();webView.reload()}
    func sendJobs(){
        guard ready else{return}
        let ids=jobs.filter{$0.status=="busy"}.map{String($0.number)}.joined(separator:",")
        let ends=pendingEnds;pendingEnds=0
        surface.evaluateJavaScript("pet.tasks(["+ids+"],"+String(ends)+")")
    }
    func input(_ name:String,_ x:Double=0){guard ready else{return};surface.evaluateJavaScript("pet.input('"+name+"',"+String(x)+")")}
    static let sources = [
        ("desktop","Codex 桌面版"), ("cloud","Codex 云端"),
        ("codex","Codex 命令与 Hook"), ("agy","Antigravity"), ("claude","Claude Code"),
        ("gemini","Gemini CLI"), ("trae","TRAE"), ("custom","自定义")
    ]
    var mutedSources = Set(defaults.stringArray(forKey:"deskMutedSources") ?? [])
    struct Job:Codable {
        let label:String;let number:Int;var status:String;let updated:Double
        var isUnfinished:Bool {status=="busy" || status=="waiting"}
        var sessionID:String?,accountID:String?,parentSessionID:String?
        var source:String?,wrapped:Bool?
        // Original desk entries had no source. Keep their existing TRAE route.
        var origin:String { source ?? "trae" }
        var sourceName:String { Cat.sources.first { $0.0 == origin }?.1 ?? "本地任务" }
        var shortID:String { origin=="desktop" || origin=="cloud" ? String(number,radix:16).suffix(5).uppercased() : String(number) }
        var resumeCommand:String? {
            guard wrapped != true, let id=sessionID, let uuid=UUID(uuidString:id),
                  uuid.uuidString.lowercased()==id.lowercased() else{return nil}
            switch origin {
            case "codex": return "codex resume " + id
            case "claude": return "claude --resume " + id
            default: return nil
            }
        }
        var isSideChat:Bool?,sideCreatedAt:Double?,sideTitle:String?
        var endedAt:Double?,endStatus:String?
        var conversationURL:URL?{
            guard origin=="trae",let sid=sessionID,let uid=accountID,!sid.isEmpty,!uid.isEmpty else{return nil}
            return Job.link(sid,uid)
        }
        static func link(_ sid:String,_ uid:String)->URL?{
            var link=URLComponents(string:"trae-cn://trae.ai-ide/analytics/open-session")!
            link.queryItems=[URLQueryItem(name:"version",value:"1"),URLQueryItem(name:"u",value:uid),URLQueryItem(name:"app_id",value:"6eefa01c-1036-4c7e-9ca5-d891f63bfcd8"),URLQueryItem(name:"session_id",value:sid)]
            return link.url
        }
    }
    struct Slot{let job:Job,rect:NSRect,parent:Int?}
    var slots:[Slot]=[], parents:[Int:Int]=[:], familyPool:[Job]=[], flatTop:CGFloat?
    var manualParents=defaults.dictionary(forKey:"deskParents.v1") as? [String:Int] ?? [:]
    func clickedBall(_ point:NSPoint)->Job?{slots.first{$0.rect.contains(point)}?.job}
    var pressedJob:Job?
    let tabOpener=TabOpener()
    struct WatchBook:Codable{var armed:[String:Double]=[:];var notes:[Job]=[]}
    var watch=defaults.data(forKey:"watchBook.v1").flatMap{try? JSONDecoder().decode(WatchBook.self,from:$0)} ?? WatchBook()
    let noteButton=NSButton(),closeNote=NSButton()
    func saveWatch(){if let data=try? JSONEncoder().encode(watch){defaults.set(data,forKey:"watchBook.v1")}}
    func showNote(){
        let j=watch.notes.first;noteButton.isHidden=j==nil;closeNote.isHidden=j==nil
        guard let j=j else{return}
        let state=j.status=="done" ? "好了":"已停止"
        noteButton.title="🐾 "+state+" · "+j.label
        noteButton.toolTip="#"+j.shortID+" "+j.label+" · "+state+(j.origin=="trae" ? "。点击回到对话":"。点击查看任务")
    }
    @objc func takeNote(){guard !watch.notes.isEmpty else{return};watch.notes.removeFirst();saveWatch();showNote()}
    func showTask(_ j:Job){
        let alert=NSAlert()
        alert.messageText=jobLabel(j)
        if let sid=j.sessionID, j.origin=="desktop" || j.origin=="cloud" {
            if UUID(uuidString:sid) != nil,let url=URL(string:"codex://threads/"+sid),NSWorkspace.shared.open(url){return}
            alert.informativeText="无法打开会话，请在 Codex 中查看。"
            alert.runModal();return
        }
        if let command=j.resumeCommand {
            alert.informativeText="在原项目的终端中运行以下命令以继续会话。\n"+command
            alert.addButton(withTitle:"复制命令")
            alert.addButton(withTitle:"关闭")
            if alert.runModal() == .alertFirstButtonReturn {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command,forType:.string)
            }
        }else{
            alert.informativeText=j.wrapped==true ? "由命令包装器跟踪，请在原终端查看输出。" : "请在来源应用中查看任务。"
            alert.runModal()
        }
    }
    @objc func openNotice(){guard let j=watch.notes.first else{return}
        if j.origin != "trae"{showTask(j);takeNote();return}
        let url=jobs.first{$0.number==j.number}?.conversationURL ?? j.conversationURL
        if let url=url,NSWorkspace.shared.open(url){takeNote()}else{
            let m=NSMenu();m.addItem(withTitle:"尚未取得对话链接，纸条已保留",action:nil,keyEquivalent:"")
            m.popUp(positioning:nil,at:NSPoint(x:0,y:noteButton.bounds.height),in:noteButton)
        }
    }
    @objc func toggleWatch(_ item:NSMenuItem){
        guard let selected=item.representedObject as? Job else{return}
        let key=String(selected.number)
        if watch.armed[key] != nil{watch.armed.removeValue(forKey:key)}
        else{watch.armed[key]=selected.updated}
        saveWatch();lastDate=nil;lastPoll = -5;updateDesk()
    }
    func checkWatches(_ all:[Job]){
        let empty=watch.notes.isEmpty;var changed=false
        for var j in all.sorted(by:{($0.endedAt ?? $0.updated,$0.number)<($1.endedAt ?? $1.updated,$1.number)}){
            let key=String(j.number)
            guard let armed=watch.armed[key] else{continue}
            let end=j.endedAt ?? (j.isUnfinished ? 0:j.updated)
            guard end>armed else{continue}
            j.status=j.endStatus ?? j.status;watch.notes.append(j);watch.armed.removeValue(forKey:key);changed=true
        }
        if changed{saveWatch();showNote();if empty{
            NSAnimationContext.runAnimationGroup{c in c.duration=0.32;c.allowsImplicitAnimation=true
                let target=noteButton.frame;noteButton.frame=target.offsetBy(dx:-14,dy:2);noteButton.animator().setFrameOrigin(target.origin)
            }
            if ready && !trip.away{surface.evaluateJavaScript("react('smile')")}
        }}
    }
    let categories=["工作","玩耍","旅行","探索"]
    var labels=defaults.dictionary(forKey:"deskLabels") as? [String:String] ?? [:]
    var touches=defaults.dictionary(forKey:"deskTouches") as? [String:Double] ?? [:]
    let ballLifetime:TimeInterval = 30 * 60
    var nextBallExpiry:TimeInterval = .infinity
    func group(_ j:Job)->String{labels[String(j.number)] ?? "工作"}
    func ancestry(_ id:Int,_ links:[Int:Int])->[Int]{
        var chain=[id],n=id
        while let up=links[n]{chain.append(up);n=up};return chain
    }
    func updatePanelRows(_ rows:Int){
        guard let win=window else{return}
        let frame=win.frame,h=baseHeight+ballRowPitch*CGFloat(max(0,rows-1))
        guard h != frame.height else{return}
        if flatTop==nil{flatTop=frame.maxY}
        var y=flatTop!-h
        if let screen=win.screen?.visibleFrame{y=max(screen.minY,min(y,screen.maxY-h))}
        win.setFrame(NSRect(x:frame.minX,y:y,width:frame.width,height:h),display:true)
        setBoundsOrigin(p(-shelfMargin,0))
        if rows<=1{flatTop=nil}
    }
    func refreshBalls(){
        let now=Date().timeIntervalSince1970
        func recent(_ j:Job)->Double{max(j.updated,touches[String(j.number)] ?? 0)}
        let eligible=jobs.filter{$0.origin=="trae" && $0.updated+ballLifetime>now}.sorted{
            let a=recent($0),b=recent($1);return a==b ? $0.number>$1.number : a>b
        }
        let trae=familyPool.filter{$0.origin=="trae"}
        let byID=Dictionary(trae.map{($0.number,$0)},uniquingKeysWith:{a,_ in a})
        let bySession=Dictionary(trae.compactMap{j in j.sessionID.map{($0,j.number)}},uniquingKeysWith:{a,_ in a})
        parents.removeAll(keepingCapacity:true)
        for j in trae.sorted(by:{$0.number<$1.number}){
            if let up=manualParents[String(j.number)] ?? j.parentSessionID.flatMap({bySession[$0]}),
               byID[up] != nil, !ancestry(up,parents).contains(j.number){parents[j.number]=up}
        }
        var ids:[Int]=[]
        for j in eligible where ids.count<ballLimit {
            for id in ancestry(j.number,parents).reversed() where !ids.contains(id) && ids.count<ballLimit {ids.append(id)}
        }
        slots.removeAll(keepingCapacity:true)
        var column=0,rows=1
        func place(_ id:Int,_ depth:Int)->CGFloat{
            let children=ids.filter{parents[$0]==id},center:CGFloat
            if children.isEmpty{center=CGFloat(column)*44+22;column+=1}
            else{let centers=children.map{place($0,depth+1)};center=(centers.first!+centers.last!)/2}
            rows=max(rows,depth+1)
            slots.append(Slot(job:byID[id]!,rect:NSRect(x:center-21,y:158+ballRowPitch*CGFloat(depth),width:42,height:22),parent:parents[id]))
            return center
        }
        for root in ids where parents[root]==nil{_=place(root,0)}
        nextBallExpiry=eligible.map{$0.updated+ballLifetime}.min() ?? .infinity
        toolTip=slots.isEmpty ? nil : slots.sorted{$0.rect.minY<$1.rect.minY}.map{jobLabel($0.job)}.joined(separator:"\n")
        updatePanelRows(rows);needsDisplay=true
    }
    func touchBall(_ id:Int){touches[String(id)]=Date().timeIntervalSince1970;defaults.set(touches,forKey:"deskTouches")}
    @objc func assignGroup(_ item:NSMenuItem){
        guard let id=item.representedObject as? Int,categories.contains(item.title) else{return}
        labels[String(id)]=item.title;defaults.set(labels,forKey:"deskLabels")
        if familyPool.contains(where:{$0.number==id && $0.origin=="trae"}){touchBall(id);refreshBalls()}
    }
    @objc func assignParent(_ item:NSMenuItem){
        guard let id=item.representedObject as? Int else{return}
        if item.tag<0{manualParents.removeValue(forKey:String(id))}
        else if item.tag==0 || !ancestry(item.tag,parents).contains(id){manualParents[String(id)]=item.tag}
        defaults.set(manualParents,forKey:"deskParents.v1");touchBall(id);refreshBalls()
    }
    @objc func openJobFromMenu(_ item:NSMenuItem){
        guard let j=item.representedObject as? Job else{return}
        openJob(j)
    }
    func openJob(_ j:Job){
        if j.origin=="trae"{tabOpener.open(j,jobs:familyPool.filter{$0.origin=="trae"})}
        else{showTask(j)}
    }
    func labelMenu(_ j:Job)->NSMenu{
        let m=NSMenu()
        if j.origin=="trae"{m.addItem(withTitle:jobLabel(j),action:nil,keyEquivalent:"")}
        let open=m.addItem(withTitle:["trae","desktop","cloud"].contains(j.origin) ? "打开会话":"查看任务",action:#selector(openJobFromMenu(_:)),keyEquivalent:"")
        open.target=self;open.representedObject=j;m.addItem(.separator())
        for name in categories{
            let item=m.addItem(withTitle:name,action:#selector(assignGroup(_:)),keyEquivalent:"")
            item.target=self;item.representedObject=j.number;item.state=name==group(j) ? .on:.off
        }
        if j.origin=="trae"{
            let parentMenu=ParentChoices();parentMenu.childID=j.number;parentMenu.delegate=self
            m.addItem(.separator());m.setSubmenu(parentMenu,for:m.addItem(withTitle:"所属主任务",action:nil,keyEquivalent:""))
        }
        if j.isUnfinished{m.addItem(.separator());let armed=watch.armed[String(j.number)] != nil
            let w=m.addItem(withTitle:armed ? "取消盯这轮":"这轮好了叫我",action:#selector(toggleWatch(_:)),keyEquivalent:"")
            w.target=self;w.representedObject=j;w.state=armed ? .on:.off
        };return m
    }
    func menuNeedsUpdate(_ menu:NSMenu){
        guard let parentMenu=menu as? ParentChoices else{return};let id=parentMenu.childID
        parentMenu.removeAllItems()
        func choice(_ title:String,_ tag:Int,_ checked:Bool){
            let item=parentMenu.addItem(withTitle:title,action:#selector(assignParent(_:)),keyEquivalent:"")
            item.target=self;item.tag=tag;item.representedObject=id;item.state=checked ? .on:.off
        }
        choice("跟随任务来源",-1,manualParents[String(id)]==nil)
        choice("作为独立任务",0,manualParents[String(id)]==0)
        parentMenu.addItem(.separator())
        for candidate in jobs where candidate.origin=="trae" && !ancestry(candidate.number,parents).contains(id){
            choice("#\(candidate.number)  \(candidate.label)",candidate.number,parents[id]==candidate.number)
        }
    }
    let ball=Bundle.main.url(forResource:"taskball",withExtension:"png",subdirectory:"Hei").flatMap{NSImage(contentsOf:$0)}
    let stateURL=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/DutyCat/desk.json")
    var feed:Process?; var nextFeedCheck = -1.0
    func ensureFeed(){
        guard !mutedSources.contains("trae"), tick>=nextFeedCheck else{return};nextFeedCheck=tick+3
        let logs=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Trae CN/logs")
        guard feed?.isRunning != true,FileManager.default.fileExists(atPath:logs.path),
              let url=Bundle.main.url(forResource:"pet_renderer_feed",withExtension:"py") else{return}
        let child=Process();child.executableURL=URL(fileURLWithPath:"/usr/bin/python3");child.arguments=[url.path]
        child.standardOutput=FileHandle.nullDevice;child.standardError=FileHandle.standardError
        if (try? child.run()) != nil {feed=child}
    }
    var observedEnds:[Int:Double]=[:]
    var lastDate:Date?;var jobs:[Job]=[]; var lastPoll = -5.0
    func updateDesk(){ensureFeed();guard tick-lastPoll>=0.20 else{return};lastPoll=tick
        if Date().timeIntervalSince1970>=nextBallExpiry{refreshBalls()}
        readDeskJobs();runTrip()
    }
    private func readDeskJobs(){
        if !FileManager.default.fileExists(atPath:stateURL.path) {
            if !validDesk || lastDate != nil {lastDate=nil;localJobs=[];mergeJobs()}
            return
        }
        // The event writer replaces this file; URL resource values can still describe the old file.
        let date=(try? FileManager.default.attributesOfItem(atPath:stateURL.path))?[.modificationDate] as? Date
        if validDesk,let date=date,date==lastDate{return}
        guard let d=date,let bytes=try? Data(contentsOf:stateURL),let map=try? JSONDecoder().decode([String:Job].self,from:bytes) else{
            validDesk=false;stopTravel();return
        }
        lastDate=d;localJobs=Array(map.values);mergeJobs()
    }
    var localJobs:[Job]=[]
    let launched=Date().timeIntervalSince1970
    func mergeJobs(){
        validDesk=true
        let live=codex.jobs
        let desktop=Set(live.filter{$0.origin=="desktop"}.compactMap{$0.sessionID})
        // The same turn may also arrive from an existing Codex hook.
        familyPool=localJobs.filter{!mutedSources.contains($0.origin) && !($0.origin=="codex" && desktop.contains($0.sessionID ?? ""))}+live
        let seen=defaults.double(forKey:"deskSeen")
        jobs=familyPool.filter{j in
            if j.isUnfinished{return true}
            if (j.origin=="desktop" || j.origin=="cloud") && j.updated<launched {return false}
            return j.updated>seen
        }.sorted{$0.updated>$1.updated}
        if !deskIsIdle{stopTravel()}
        var finished=0
        for j in jobs {
            guard let end=j.endedAt, end>launched, end>(observedEnds[j.number] ?? 0) else{continue}
            observedEnds[j.number]=end
            if j.endStatus=="done"{finished+=1}
        }
        if ProcessInfo.processInfo.environment["DUTYCAT_VERIFY"]=="1" {
            NSLog("Codex desktop %@, cloud %@",codex.status("desktop"),codex.status("cloud"))
        }
        pendingEnds+=finished;sendJobs()
        if !watch.armed.isEmpty{checkWatches(familyPool)}
        refreshBalls()
    }
    func jobLabel(_ j:Job)->String{
        let state:String
        switch j.status{
        case "busy":state="打工中"
        case "waiting":state="等你确认"
        case "done":state="本轮结束 ✓"
        default:state="已停止"
        }
        let label = j.label==j.sourceName ? "" : "  "+j.label
        return "\(j.sourceName) #\(j.shortID)"+label+" · "+state
    }
    func paintDesk(){
        for child in slots{
            guard let up=child.parent,let r=slots.first(where:{$0.job.number==up})?.rect else{continue}
            let path=NSBezierPath(),mid=(r.maxY+child.rect.minY)/2
            path.move(to:p(r.midX,r.maxY));path.line(to:p(r.midX,mid));path.line(to:p(child.rect.midX,mid));path.line(to:p(child.rect.midX,child.rect.minY))
            col(0x927e66).setStroke();path.lineWidth=1.2;path.stroke()
        }
        for slot in slots{let j=slot.job,x=slot.rect.minX,y=slot.rect.minY
            let b=NSBezierPath(roundedRect:slot.rect,xRadius:9,yRadius:9);col(j.status=="busy" ? 0xFAE7BE:0xCEEFDC).setFill();b.fill()
            let busy=j.status=="busy"
            NSGraphicsContext.saveGraphicsState()
            let tr=NSAffineTransform();tr.translateX(by:x+10,yBy:y+11);if busy{tr.rotate(byDegrees:15*sin(tick*5+Double(j.number)))};tr.concat()
            ball?.draw(in:NSRect(x:-9,y:-8,width:18,height:16),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil);NSGraphicsContext.restoreGraphicsState()
            (group(j) as NSString).draw(at:p(x+19,y+4),withAttributes:[.font:NSFont.systemFont(ofSize:10,weight:.semibold),.foregroundColor:ink])}
    }
    @objc func clearDesk(){defaults.set(Date().timeIntervalSince1970,forKey:"deskSeen");mergeJobs()}
    @objc func toggleSource(_ item:NSMenuItem){
        guard let key=item.representedObject as? String else{return}
        if mutedSources.contains(key){mutedSources.remove(key)}
        else{mutedSources.insert(key)}
        defaults.set(mutedSources.sorted(),forKey:"deskMutedSources")
        if key=="desktop" || key=="cloud"{codex.start(muted:mutedSources)}
        if key=="trae" {
            if mutedSources.contains(key),let reader=feed,reader.isRunning{reader.terminate()}
            nextFeedCheck = -1
        }
        mergeJobs()
    }
    @objc private func askForTravelLocation(){
        NotificationCenter.default.removeObserver(self,name:NSApplication.didBecomeActiveNotification,object:NSApp)
        travelPermission.requestWhenInUseAuthorization()
    }
    @objc private func enableTravelLocation(){
        if NSApp.isActive{askForTravelLocation();return}
        NotificationCenter.default.addObserver(self,selector:#selector(askForTravelLocation),name:NSApplication.didBecomeActiveNotification,object:NSApp)
        NSApp.activate()
    }
    func validateMenuItem(_ item:NSMenuItem)->Bool{
        if item.action == #selector(startOuting){return canStartOuting}
        if item.action == #selector(recall){return away}
        return true
    }
    func menuExtras(_ m:NSMenu){
        m.addItem(withTitle:"工作台",action:#selector(openStudio),keyEquivalent:"").target=self
        m.addItem(withTitle:away ? "召回":"出游",action:away ? #selector(recall):#selector(startOuting),keyEquivalent:"").target=self
        if travelPermission.authorizationStatus == .notDetermined{
            m.addItem(withTitle:"允许自动旅行使用城市定位…",action:#selector(enableTravelLocation),keyEquivalent:"").target=self
        }
        m.setSubmenu(interactionMenu(),for:m.addItem(withTitle:"互动",action:nil,keyEquivalent:""))
        m.addItem(withTitle:"选歌",action:#selector(openMusic),keyEquivalent:"").target=self
        m.addItem(.separator())
        let sources=NSMenu()
        for (key,name) in Cat.sources {
            let automatic=key=="desktop" || key=="cloud"
            let title=automatic ? name+" · "+(mutedSources.contains(key) ? "已关闭":codex.status(key)) : name
            let item=sources.addItem(withTitle:title,action:#selector(toggleSource(_:)),keyEquivalent:"")
            item.representedObject=key;item.target=self;item.state=mutedSources.contains(key) ? .off:.on
        }
        sources.addItem(.separator())
        sources.addItem(withTitle:"Codex 桌面和云端自动连接 · 其他工具可用事件接入",action:nil,keyEquivalent:"")
        m.setSubmenu(sources,for:m.addItem(withTitle:"任务来源",action:nil,keyEquivalent:""))
        music.addMenu(to:m);m.addItem(.separator())
        let sm=NSMenu();for j in jobs{let it=sm.addItem(withTitle:"["+group(j)+"] "+jobLabel(j),action:nil,keyEquivalent:"");sm.setSubmenu(labelMenu(j),for:it);if let icon=ball?.copy() as? NSImage{icon.size=NSSize(width:19,height:17);it.image=icon}}
        if !jobs.isEmpty{sm.addItem(.separator());sm.addItem(withTitle:"收起已结束的任务",action:#selector(clearDesk),keyEquivalent:"").target=self}
        else{sm.addItem(withTitle:"等待下一项任务",action:nil,keyEquivalent:"")}
        m.setSubmenu(sm,for:m.addItem(withTitle:"任务簿（\(jobs.count)）",action:nil,keyEquivalent:""));m.addItem(.separator())
    }

    var tracking:NSTrackingArea?,tappedAt = -10.0,streak=0
    override func updateTrackingAreas(){super.updateTrackingAreas();if let a=tracking{removeTrackingArea(a)}
        let a=NSTrackingArea(rect:scaledArt(NSRect(x:14,y:8,width:150,height:147),around:catAnchor),options:[.mouseEnteredAndExited,.mouseMoved,.activeAlways],owner:self,userInfo:nil);addTrackingArea(a);tracking=a}
    override func mouseEntered(with event:NSEvent){mouseMoved(with:event)}
    override func mouseMoved(with event:NSEvent){input("hover", max(-1,min(1,(convert(event.locationInWindow,from:nil).x-catAnchor.x)/(72*catScale))))}
    override func mouseExited(with event:NSEvent){input("exit")}
    // While the cat is gone most visible pixels are buttons. Wait for mouse-up
    // before activating one so a drag cannot recall the cat or open a window.
    private var pressedAway=false
    private weak var tripButton:NSButton?
    override func draw(_ dirty:NSRect){
        if away {
            // Fully transparent pixels on a borderless panel pass clicks through.
            NSColor(white:0,alpha:0.01).setFill();surface.frame.fill()
        }
        if !slots.isEmpty && dirty.maxY>=158{paintDesk()}
    }
    override func hitTest(_ point:NSPoint)->NSView?{
        let hit=super.hitTest(point)
        if away,hit != nil,NSApp.currentEvent?.type == .leftMouseDown{return self}
        return hit
    }
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{
        if let event=event,clickedBall(convert(event.locationInWindow,from:nil)) != nil{return true}
        return away || super.acceptsFirstMouse(for:event)
    }
    override func mouseDown(with e:NSEvent){
        anchor=window!.convertPoint(toScreen:e.locationInWindow);origin=window!.frame.origin;drag=false
        pressedJob=clickedBall(convert(e.locationInWindow,from:nil))
        pressedAway=away
        if pressedAway && pressedJob==nil {
            tripButton=super.hitTest(superview!.convert(e.locationInWindow,from:nil)) as? NSButton
        }
    }
    override func mouseDragged(with e:NSEvent){
        let q=window!.convertPoint(toScreen:e.locationInWindow),x=q.x-anchor.x,y=q.y-anchor.y
        if !drag && hypot(x,y)>3{drag=true;if !pressedAway{input("carry")}}
        if drag{window?.setFrameOrigin(p(origin.x+x,origin.y+y))}
    }
    override func mouseUp(with e:NSEvent){
        defer{tripButton=nil;pressedJob=nil;pressedAway=false;drag=false}
        if drag{
            let f=window!.frame
            if f.height != baseHeight{flatTop=f.maxY}
            defaults.set(NSStringFromPoint(p(f.minX+shelfMargin,f.maxY-baseHeight)),forKey:"location")
            if !pressedAway{input("land")}
            return
        }
        let point=convert(e.locationInWindow,from:nil)
        if let j=pressedJob{
            if clickedBall(point)?.number==j.number{touchBall(j.number);refreshBalls();openJob(j)}
            return
        }
        if pressedAway{
            if away,let b=tripButton,!b.isHidden,b.bounds.contains(b.convert(e.locationInWindow,from:nil)){
                b.performClick(nil)
            }
            return
        }
        guard !away else{return}
        guard surface.frame.contains(point) else{return}
        mail.cancelScout();trip.reset();showTrip();runTrip()
        streak=tick-tappedAt<1.25 ? streak%3+1:1;tappedAt=tick;input(streak==3 ? "play":streak==2 ? "sideeye":"smile")}
    override func rightMouseDown(with e:NSEvent){
        if let j=clickedBall(convert(e.locationInWindow,from:nil)){NSMenu.popUpContextMenu(labelMenu(j),with:e,for:self);return}
        let m=NSMenu();updateDesk();menuExtras(m);let item=m.addItem(withTitle:"登录时让小黑上班",action:#selector(toggleLogin),keyEquivalent:"");item.target=self;item.state=FileManager.default.fileExists(atPath:loginFile.path) ? .on:.off
        m.addItem(.separator());m.addItem(withTitle:"让小黑下班",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"").target=app;NSMenu.popUpContextMenu(m,with:e,for:self)}
    @objc func toggleLogin(){do{let fm=FileManager.default;if fm.fileExists(atPath:loginFile.path){try fm.removeItem(at:loginFile)}else{
        try fm.createDirectory(at:loginFile.deletingLastPathComponent(),withIntermediateDirectories:true)
        let d:[String:Any]=["Label":"local.dutycat.pet","ProgramArguments":["/usr/bin/open","-g",Bundle.main.bundlePath],"RunAtLoad":true]
        try PropertyListSerialization.data(fromPropertyList:d,format:.xml,options:0).write(to:loginFile,options:.atomic)
    }}catch{NSAlert(error:error).runModal()}}
}
// TRAE's history URL addresses a main task. Its floating Side Chat panel owns the
// children. Read the client's account-scoped tab list; never use the pet's manual grouping.
private struct SideTabIndex {
    struct Tabs:Decodable{let ids:[String];var closedIds:[String]?}
    let db:URL,scope:String,parent:String,owner:String,ids:[String],closed:[String]
    static func values(_ url:URL,_ pattern:String)->[(String,String)]{
        var conn:OpaquePointer?,st:OpaquePointer?
        guard sqlite3_open_v2(url.path,&conn,SQLITE_OPEN_READONLY|SQLITE_OPEN_NOMUTEX,nil)==SQLITE_OK else{sqlite3_close(conn);return []}
        defer{sqlite3_close(conn)}
        guard sqlite3_prepare_v2(conn,"SELECT key,value FROM ItemTable WHERE key GLOB ?",-1,&st,nil)==SQLITE_OK else{return []}
        defer{sqlite3_finalize(st)}
        _=sqlite3_bind_text(st,1,pattern,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self))
        var rows=[(String,String)]()
        while sqlite3_step(st)==SQLITE_ROW,let k=sqlite3_column_text(st,0),let v=sqlite3_column_text(st,1){rows.append((String(cString:k),String(cString:v)))}
        return rows
    }
    var current:Bool{Self.values(db,"ai-chat-v2.lastActiveSessionId").first?.1.trimmingCharacters(in:CharacterSet(charactersIn:"\""))==parent}
    func tabIndex(for job:Cat.Job,titles:[String],jobs:[Cat.Job])->Int?{
        if let title=job.sideTitle{
            let hits=titles.indices.filter{titles[$0]==title}
            if hits.count==1{return hits[0]}
        }
        let members=ids+closed.filter{!ids.contains($0)}
        let created=Dictionary(jobs.compactMap{j -> (String,Double)? in
            guard j.accountID==owner,j.parentSessionID==parent,let s=j.sessionID,let t=j.sideCreatedAt else{return nil}
            return(s,t)
        },uniquingKeysWith:max)
        // Floating tabs have a fixed creation-time order. Use the client's open list
        // for older records; don't guess when a closed tab or an incomplete UI disagrees.
        let ordered=members.allSatisfy{created[$0] != nil} ? members.sorted{(created[$0]!,$0)<(created[$1]!,$1)} : (closed.isEmpty ? ids:[])
        guard titles.count==ordered.count,let id=job.sessionID else{return nil}
        return ordered.firstIndex(of:id)
    }
    static func find(_ job:Cat.Job,jobs:[Cat.Job])->SideTabIndex?{
        guard let sid=job.sessionID else{return nil}
        let root=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Trae CN/User/workspaceStorage")
        var matches=[SideTabIndex]()
        for dir in (try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)) ?? []{
            let db=dir.appendingPathComponent("state.vscdb")
            for (key,raw) in values(db,"sideChat.openTabs.v1:*"){
                let owner=String(key.dropFirst("sideChat.openTabs.v1:".count))
                if let a=job.accountID,a != owner{continue}
                guard let rows=try? JSONDecoder().decode([String:Tabs].self,from:Data(raw.utf8)) else{continue}
                for (parent,tabs) in rows where tabs.ids.contains(sid) || (tabs.closedIds ?? []).contains(sid){
                    guard job.accountID==owner || jobs.contains(where:{$0.sessionID==parent && $0.accountID==owner}),
                          job.isSideChat != true || job.parentSessionID==nil || job.parentSessionID==parent,
                          let bytes=try? Data(contentsOf:dir.appendingPathComponent("workspace.json")),
                          let ws=(try? JSONSerialization.jsonObject(with:bytes)) as? [String:Any],
                          let ref=(ws["folder"] ?? ws["workspace"]) as? String,let u=URL(string:ref) else{continue}
                    let scope=(u.pathExtension=="code-workspace" ? u.deletingPathExtension():u).lastPathComponent
                    matches.append(Self(db:db,scope:scope,parent:parent,owner:owner,ids:tabs.ids,closed:tabs.closedIds ?? []))
                }
            }
        }
        if matches.count==1{return matches[0]}
        let active=matches.filter{$0.current};return active.count==1 ? active[0]:nil
    }
}
final class TabOpener{
    private let queue:OperationQueue={let q=OperationQueue();q.maxConcurrentOperationCount=1;q.qualityOfService = .userInitiated;return q}()
    private var ticket=UUID()
    func open(_ job:Cat.Job,jobs:[Cat.Job]){
        let number=UUID();ticket=number;queue.cancelAllOperations()
        let op=BlockOperation()
        op.addExecutionBlock{[weak op,weak self] in
            guard let op=op,let self=self,!op.isCancelled else{return}
            func tell(_ message:String,_ permission:Bool=false){
                DispatchQueue.main.async{[weak self] in
                    guard self?.ticket==number else{return};let a=NSAlert();a.messageText="小黑球 #"+String(job.number);a.informativeText=message
                    if permission{a.addButton(withTitle:"打开辅助功能设置");a.addButton(withTitle:"稍后")}
                    if a.runModal() == .alertFirstButtonReturn && permission{
                        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    }
                }
            }
            func launch(_ url:URL?)->Bool{
                guard let url=url,!op.isCancelled else{return false}
                return DispatchQueue.main.sync{self.ticket==number && NSWorkspace.shared.open(url)}
            }
            let route=SideTabIndex.find(job,jobs:jobs)
            guard !op.isCancelled else{return}
            guard let r=route else{
                if job.isSideChat==true{
                    if let p=job.parentSessionID,let u=job.accountID ?? jobs.first(where:{$0.sessionID==p})?.accountID{_=launch(Cat.Job.link(p,u))}
                    tell("没有找到这个侧聊的标签记录。请从所属主任务打开「侧边对话」，再点一次小黑球。")
                }else if !launch(job.conversationURL){tell("尚未取得这条任务的 TRAE 会话链接。")}
                return
            }
            let parentURL=Cat.Job.link(r.parent,r.owner)
            guard AXIsProcessTrusted() else{
                _=launch(parentURL);tell("侧聊是主任务里的一个标签。请在「隐私与安全性 → 辅助功能」允许“罗小黑”选择 TRAE 中的已有标签，然后再点一次。",true);return
            }
            var openedParent = !r.current || NSRunningApplication.runningApplications(withBundleIdentifier:"cn.trae.app").isEmpty
            if openedParent && !launch(parentURL){tell("TRAE 未能接收所属主任务的链接。");return}
            var pressed=false,expanded=false,raised=false
            let started=Date(),deadline=started.addingTimeInterval(7)
            while !op.isCancelled && Date()<deadline{
                if r.current,let app=NSRunningApplication.runningApplications(withBundleIdentifier:"cn.trae.app").first{
                    let ax=AXUIElementCreateApplication(app.processIdentifier);AXUIElementSetMessagingTimeout(ax,0.4)
                    // Chromium may expose only its outer shell until an accessibility client subscribes.
                    if !raised{_=AXUIElementSetAttributeValue(ax,"AXManualAccessibility" as CFString,kCFBooleanTrue)}
                    let wins=(Self.attr(ax,"AXWindows") as? [AXUIElement] ?? []).filter{
                        let title=Self.string($0,"AXTitle");return title==r.scope || title.hasSuffix(" — "+r.scope) || title.hasSuffix(" - "+r.scope)
                    }
                    if wins.isEmpty && !openedParent && Date().timeIntervalSince(started)>1.5{
                        openedParent=true;_=launch(parentURL)
                    }
                    if wins.count==1{
                        let win=wins[0]
                        if !raised{DispatchQueue.main.sync{if self.ticket==number{_=app.activate(options:[]);_=AXUIElementPerformAction(win,kAXRaiseAction as CFString)}};raised=true}
                        let panels=Self.seek(win){e in let name=Self.string(e,"AXDescription")
                            return ["侧边对话","側邊對話","Side Chat"].contains(name)}
                        if let panel=panels.first(where:{Self.string($0,"AXRole")=="AXGroup"}){
                            // Scope to the header, never to the transcript / composer or the '+' button.
                            let bar=Self.children(panel).first{Self.hasClass($0,"tabBar-")}
                            let tabs=bar.map{Self.seek($0){Self.hasClass($0,"tabItem-")}} ?? []
                            let names=tabs.map{tab in Self.children(tab).first{Self.string($0,"AXRole")=="AXStaticText"}.map{Self.string($0,"AXValue")} ?? ""}
                            if let i=r.tabIndex(for:job,titles:names,jobs:jobs),!op.isCancelled{
                                if Self.hasClass(tabs[i],"tabItemActive-"){return}
                                if !pressed{pressed=AXUIElementPerformAction(tabs[i],kAXPressAction as CFString) == .success}
                            }
                        }else if !expanded,let b=panels.first(where:{Self.string($0,"AXRole")=="AXButton"}),!op.isCancelled{
                            expanded=AXUIElementPerformAction(b,kAXPressAction as CFString) == .success
                        }
                    }
                }
                Thread.sleep(forTimeInterval:0.22)
            }
            if !op.isCancelled{tell("没有确认选中这个侧聊。请在 TRAE 的所属任务展开「侧边对话」后重试。")}
        }
        queue.addOperation(op)
    }
    private static func attr(_ e:AXUIElement,_ k:String)->CFTypeRef?{var v:CFTypeRef?;return AXUIElementCopyAttributeValue(e,k as CFString,&v) == .success ? v:nil}
    private static func string(_ e:AXUIElement,_ k:String)->String{attr(e,k) as? String ?? ""}
    private static func children(_ e:AXUIElement)->[AXUIElement]{attr(e,"AXChildren") as? [AXUIElement] ?? []}
    private static func hasClass(_ e:AXUIElement,_ prefix:String)->Bool{(attr(e,"AXDOMClassList") as? [String] ?? []).contains{$0.hasPrefix(prefix)}}
    private static func seek(_ root:AXUIElement,_ match:(AXUIElement)->Bool)->[AXUIElement]{
        var todo=[root],result=[AXUIElement](),i=0
        while i<todo.count && i<1600{let e=todo[i];i+=1
            if match(e){result.append(e);continue}
            let role=string(e,"AXRole")
            if ["AXGroup","AXSplitGroup","AXWebArea","AXWindow","AXScrollArea","AXToolbar","AXTabGroup","AXList"].contains(role){todo+=children(e)}
        };return result
    }
}
let panel=NSPanel(contentRect:NSRect(x:0,y:0,width:wrap+shelfMargin,height:baseHeight),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
app.setActivationPolicy(.accessory);panel.backgroundColor = .clear;panel.isOpaque=false;panel.hasShadow=false;panel.level = .floating;panel.hidesOnDeactivate=false;panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
let cat=Cat(frame:NSRect(x:0,y:0,width:wrap+shelfMargin,height:baseHeight));panel.contentView=cat;cat.setBoundsOrigin(p(-shelfMargin,0));cat.mount()
let f=NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1000,height:700)
var whereTo=p(f.maxX-wrap-shelfMargin-18,f.minY+12)
if let val=defaults.string(forKey:"location"){let old=NSPointFromString(val);if let screen=NSScreen.screens.first(where:{$0.visibleFrame.contains(p(old.x+74,old.y+61))}){let frame=screen.visibleFrame;whereTo=p(max(frame.minX,min(old.x-shelfMargin,frame.maxX-wrap-shelfMargin)),max(frame.minY,min(old.y,frame.maxY-baseHeight)))}}
panel.setFrameOrigin(whereTo);panel.orderFrontRegardless()
let start=ProcessInfo.processInfo.systemUptime
let timer=Timer(timeInterval:0.05,repeats:true){_ in
    cat.tick=ProcessInfo.processInfo.systemUptime-start;cat.updateDesk()
    let age=cat.tick-cat.postedAt;if age<0.65{cat.pack.bounce=min(1,age/0.5);cat.pack.needsDisplay=true}
    if cat.slots.contains(where:{$0.job.status=="busy"}){cat.setNeedsDisplay(NSRect(x:0,y:157,width:wrap,height:cat.bounds.height-157))}
}
timer.tolerance=0.012;RunLoop.main.add(timer,forMode:.common);app.run()
