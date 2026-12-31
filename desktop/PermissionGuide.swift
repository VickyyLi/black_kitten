import AppKit
import ApplicationServices
import CoreLocation

final class PermissionGuide:NSObject,NSWindowDelegate,CLLocationManagerDelegate{
    enum Step:Int,CaseIterable{
        case netease,location,accessibility,appleMusic
        var title:String{
            switch self{
            case .netease:return "网易云歌单 · 访问其他 App 的数据"
            case .location:return "自动旅行 · 定位服务"
            case .accessibility:return "播放控制及 TRAE 侧聊 · 辅助功能"
            case .appleMusic:return "Apple Music · 自动化"
            }
        }
        var instructions:String{
            switch self{
            case .netease:return "1. 在网易云音乐客户端登录，打开「我喜欢的音乐」，等歌曲列表加载。\n2. 回到这里点「检查并申请访问」。若 macOS 询问是否允许「罗小黑」访问其他 App 的数据，选「允许」。\n3. 如果刚允许但仍没读到，点「重新检查」。这里只读本机歌单缓存，不需要完全磁盘访问权限。单独点歌播放不需要此权限。"
            case .location:return "点「申请定位权限」，在 macOS 弹窗中允许「罗小黑」。若之前拒绝过，打开「系统设置 → 隐私与安全性 → 定位服务」，开启定位服务和「罗小黑」。只在准备旅行时识别所在城市；跳过后仍能手动出游。"
            case .accessibility:return "打开「系统设置 → 隐私与安全性 → 辅助功能」，开启「罗小黑」或「值班小猫」。如果列表里没有它，点「＋」，选择「应用程序 → 值班小猫」。回到这里检查状态。此权限只用于操作网易云自己的播放菜单，以及点小黑球时定位 TRAE 侧聊标签。"
            case .appleMusic:return "点「连接 Apple Music」，在 macOS 弹窗中允许「罗小黑」控制「音乐」。如果之前已拒绝，打开「系统设置 → 隐私与安全性 → 自动化」，展开「罗小黑」，开启「音乐」。不用 Apple Music 可以跳过；网易云不用此权限。"
            }
        }
        var pane:String?{
            switch self{
            case .netease:return nil
            case .location:return "Privacy_LocationServices"
            case .accessibility:return "Privacy_Accessibility"
            case .appleMusic:return "Privacy_Automation"
            }
        }
    }

    static let seenKey="dutycat.permissions.guide.v1"
    static var accessibilityAllowed:Bool{AXIsProcessTrusted()}
    private let music:HeadphoneMusic, store:UserDefaults
    private let location=CLLocationManager()
    private var step=Step.netease,appleChecking=false
    private var cacheLaunchError:String?,appleError:String?,appleChecked=false
    private var window:NSWindow?
    private let progress=NSTextField(labelWithString:""),title=NSTextField(labelWithString:""),
                instructions=NSTextField(wrappingLabelWithString:""),status=NSTextField(wrappingLabelWithString:"")
    private lazy var primary=NSButton(title:"",target:self,action:#selector(check))
    private lazy var settings=NSButton(title:"打开系统设置",target:self,action:#selector(openSettings))
    private lazy var auxiliary=NSButton(title:"",target:self,action:#selector(secondary))
    private lazy var back=NSButton(title:"上一步",target:self,action:#selector(previous))
    private lazy var forward=NSButton(title:"",target:self,action:#selector(next))

    init(music:HeadphoneMusic,store:UserDefaults){
        self.music=music;self.store=store;super.init()
        location.delegate=self
        music.recommendationChanged={[weak self] in self?.cacheLaunchError=nil;self?.update()}
        NotificationCenter.default.addObserver(self,selector:#selector(update),name:NSApplication.didBecomeActiveNotification,object:NSApp)
    }
    deinit{NotificationCenter.default.removeObserver(self)}
    func show(_ first:Step = .netease){
        step=first
        if window==nil{makeWindow()}
        update();NSApp.activate();window?.makeKeyAndOrderFront(nil)
    }
    private func makeWindow(){
        let w=NSWindow(contentRect:NSRect(x:0,y:0,width:610,height:400),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        let info=Bundle.main.infoDictionary ?? [:]
        w.title="值班小猫 · 权限向导 · \(info["CFBundleShortVersionString"] as? String ?? "")（构建 \(info["CFBundleVersion"] as? String ?? "")）"
        w.isReleasedWhenClosed=false;w.delegate=self;w.center()
        let intro=NSTextField(wrappingLabelWithString:"每项权限都对应一项功能，不使用可以跳过。以后可从小猫右键菜单重新打开此页。")
        title.font = .systemFont(ofSize:21,weight:.semibold)
        progress.textColor = .secondaryLabelColor
        status.font = .systemFont(ofSize:13,weight:.semibold)
        let actions=NSStackView(views:[primary,auxiliary,settings]);actions.spacing=8
        let spacer=NSView();spacer.setContentHuggingPriority(.defaultLow,for:.horizontal)
        let nav=NSStackView(views:[back,spacer,forward]);nav.spacing=8
        let details=NSStackView(views:[progress,title,intro,instructions,status,actions]);details.orientation = .vertical
        details.alignment = .leading;details.spacing=13
        let content=NSView();w.contentView=content
        for view in [details,nav]{view.translatesAutoresizingMaskIntoConstraints=false;content.addSubview(view)}
        NSLayoutConstraint.activate([
            details.leadingAnchor.constraint(equalTo:content.leadingAnchor,constant:24),
            details.trailingAnchor.constraint(equalTo:content.trailingAnchor,constant:-24),
            details.topAnchor.constraint(equalTo:content.topAnchor,constant:20),
            instructions.widthAnchor.constraint(equalTo:details.widthAnchor),
            status.widthAnchor.constraint(equalTo:details.widthAnchor),
            nav.leadingAnchor.constraint(equalTo:details.leadingAnchor),nav.trailingAnchor.constraint(equalTo:details.trailingAnchor),
            nav.topAnchor.constraint(greaterThanOrEqualTo:details.bottomAnchor,constant:12),
            nav.bottomAnchor.constraint(equalTo:content.bottomAnchor,constant:-18)
        ])
        window=w
    }
    func windowWillClose(_ notification:Notification){store.set(true,forKey:Self.seenKey)}
    func locationManagerDidChangeAuthorization(_ manager:CLLocationManager){update()}
    @objc private func update(){
        guard window != nil else{return}
        progress.stringValue="第 \(step.rawValue+1) / \(Step.allCases.count) 项 · 可选"
        title.stringValue=step.title;instructions.stringValue=step.instructions
        back.isEnabled=step.rawValue>0
        settings.isHidden=step.pane==nil;auxiliary.isHidden=true;primary.isEnabled=true
        var ready=false,message=""
        switch step{
        case .netease:
            let installed=NetEasePlayer.client != nil
            let progress=music.recommendationProgress
            ready=installed && progress.readSucceeded
            message=installed ? (cacheLaunchError ?? progress.message):"未找到网易云桌面客户端。请先安装客户端。"
            switch progress{
            case .idle:primary.title="检查并申请访问"
            case .learning,.finding:primary.title="重新检查（重启本轮）"
            default:primary.title="重新检查"
            }
            primary.isEnabled=installed && progress != .reading
            if case .failed(.chooseAccount)=progress{auxiliary.title="选择账号…"}
            else if let owner=music.selectedOwner{auxiliary.title="更换账号…";message="用户 ID：\(owner)\n"+message}
            else{auxiliary.title="打开网易云音乐"}
            auxiliary.isHidden = !installed
        case .location:
            let access=location.authorizationStatus
            ready=access == .authorizedAlways
            switch access{
            case .notDetermined:message="尚未授权。"
            case .denied,.restricted:message="未获定位授权或定位服务已关闭，请在系统设置检查。"
            default:message=ready ? "已获定位权限。":"无法确认定位状态。"
            }
            primary.title=access == .notDetermined ? "申请定位权限":"重新检查"
        case .accessibility:
            ready=Self.accessibilityAllowed;message=ready ? "已获辅助功能权限。":"尚未授权。"
            primary.title="重新检查"
        case .appleMusic:
            ready=appleChecked && appleError==nil
            message=appleChecking ? "正在连接「音乐」…" : (appleError ?? (ready ? "已连接 Mac 上的「音乐」。":"尚未检查。"))
            primary.title=appleChecked ? "重新检查":"连接 Apple Music"
            primary.isEnabled = !appleChecking
        }
        status.stringValue=message
        forward.title=step == .appleMusic ? (ready ? "完成":"跳过并完成") : (ready ? "下一步":"跳过此项")
    }
    @objc private func check(){
        switch step{
        case .netease:
            cacheLaunchError=nil;music.checkNetEaseCache()
        case .location:
            if location.authorizationStatus == .notDetermined{location.requestWhenInUseAuthorization()}
            update()
        case .accessibility:update()
        case .appleMusic:
            guard !appleChecking else{return}
            appleChecking=true;update()
            music.appleMusic("state"){[weak self] _,error in
                self?.appleChecking=false;self?.appleChecked=true;self?.appleError=error;self?.update()
            }
        }
    }
    @objc private func secondary(){
        guard step == .netease else{return}
        if case let .failed(.chooseAccount(accounts))=music.recommendationProgress{
            let menu=NSMenu()
            for id in accounts{
                let item=menu.addItem(withTitle:"用户 ID："+id,action:#selector(useAccount(_:)),keyEquivalent:"")
                item.target=self;item.representedObject=id
            }
            menu.popUp(positioning:nil,at:NSPoint(x:0,y:auxiliary.bounds.height),in:auxiliary)
        }else if music.selectedOwner != nil{music.checkNetEaseCache(owner:nil)}
        else{music.netEaseMusic("open"){[weak self] _,error in
            if let error=error{self?.cacheLaunchError=error;self?.update()}
        }}
    }
    @objc private func useAccount(_ item:NSMenuItem){
        guard let id=item.representedObject as? String else{return}
        cacheLaunchError=nil;music.checkNetEaseCache(owner:id)
    }
    @objc private func openSettings(){
        guard let pane=step.pane else{return}
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?"+pane)!)
    }
    @objc private func previous(){if let value=Step(rawValue:step.rawValue-1){step=value;update()}}
    @objc private func next(){
        if let value=Step(rawValue:step.rawValue+1){step=value;update()}
        else{window?.close()}
    }
}
