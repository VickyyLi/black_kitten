import AppKit
import ApplicationServices

struct NetEasePlayer {
    static let appID="com.netease.163music"
    static var client:URL?{NSWorkspace.shared.urlForApplication(withBundleIdentifier:appID)}

    static func songURL(_ id:Int)->URL?{
        guard id>0 else{return nil}
        let json="""
        {"type":"song","id":"\(id)","cmd":"play"}
        """
        return URL(string:"orpheus://"+Data(json.utf8).base64EncodedString())
    }

    enum Command:String,CaseIterable {
        case toggle,previous,next,repeatOff,repeatOne,repeatAll,shuffle,volumeUp,volumeDown,lyrics,like
        var title:String{
            switch self{
            case .toggle:return "播放 / 暂停"
            case .previous:return "上一首"
            case .next:return "下一首"
            case .repeatOff:return "关闭循环"
            case .repeatOne:return "单曲循环"
            case .repeatAll:return "列表循环"
            case .shuffle:return "切换随机播放"
            case .volumeUp:return "升高客户端音量"
            case .volumeDown:return "降低客户端音量"
            case .lyrics:return "打开 / 关闭歌词"
            case .like:return "喜欢 / 取消喜欢当前歌曲（网易云）"
            }
        }
        var labels:Set<String>{
            switch self{
            case .toggle:return ["play","pause","play/pause","播放","暂停","播放/暂停"]
            case .previous:return ["previous","上一首","上一个"]
            case .next:return ["next","下一首","下一个"]
            case .repeatOff:return ["off","关"]
            case .repeatOne:return ["one","单曲"]
            case .repeatAll:return ["all","全部"]
            case .shuffle:return ["shuffle","随机播放"]
            case .volumeUp:return ["increasevolume","升高音量"]
            case .volumeDown:return ["decreasevolume","降低音量"]
            case .lyrics:return ["show/hidelyrics","打开/关闭歌词"]
            case .like:return ["like","dislike","喜欢歌曲","取消喜欢"]
            }
        }
        var isRepeat:Bool{self == .repeatOff || self == .repeatOne || self == .repeatAll}
        func matches(_ title:String)->Bool{labels.contains(NetEasePlayer.normalized(title))}
    }

    private static let queue=DispatchQueue(label:"local.dutycat.netease.controls",qos:.userInitiated)
    static func send(_ command:Command,reply:@escaping(String?)->Void){
        guard AXIsProcessTrusted() else{reply("允许「罗小黑」使用辅助功能后，才能操作网易云客户端菜单。");return}
        guard let app=NSRunningApplication.runningApplications(withBundleIdentifier:appID).first else{
            reply("请先打开网易云音乐客户端并点播一首歌。");return
        }
        let appElement=AXUIElementCreateApplication(app.processIdentifier)
        queue.async{
            AXUIElementSetMessagingTimeout(appElement,0.6)
            let error=perform(command,in:appElement)
            DispatchQueue.main.async{reply(error)}
        }
    }
    private static func perform(_ command:Command,in app:AXUIElement)->String?{
        // Use the app's own Controls menu, not global media keys (which may affect another player).
        guard let bar=attr(app,kAXMenuBarAttribute),CFGetTypeID(bar)==AXUIElementGetTypeID(),
              let controls=children(bar as! AXUIElement).first(where:{["controls","控制"].contains(normalized(title($0)))}) else{
            return "读不到网易云的「控制」菜单。请打开客户端窗口后重试。"
        }
        var items=menuItems(controls)
        if command.isRepeat {
            guard let repeatItem=items.first(where:{["repeat","循环播放"].contains(normalized(title($0)))}) else{
                return "当前网易云客户端没有提供循环播放菜单。"
            }
            items=menuItems(repeatItem)
        }
        let matches=items.filter{command.matches(title($0))}
        guard matches.count==1,let item=matches.first else{return "当前网易云客户端没有提供「\(command.title)」菜单项。"}
        guard attr(item,kAXEnabledAttribute) as? Bool == true else{return "当前不能「\(command.title)」，请先在网易云选择可播放的歌曲或队列。"}
        return AXUIElementPerformAction(item,kAXPressAction as CFString) == .success ? nil:"网易云没有接受「\(command.title)」，请在客户端中重试。"
    }
    private static func attr(_ e:AXUIElement,_ key:String)->CFTypeRef?{
        var value:CFTypeRef?;return AXUIElementCopyAttributeValue(e,key as CFString,&value) == .success ? value:nil
    }
    private static func children(_ e:AXUIElement)->[AXUIElement]{attr(e,kAXChildrenAttribute) as? [AXUIElement] ?? []}
    private static func menuItems(_ e:AXUIElement)->[AXUIElement]{
        children(e).filter{attr($0,kAXRoleAttribute) as? String == kAXMenuRole}.flatMap(children)
    }
    private static func title(_ e:AXUIElement)->String{attr(e,kAXTitleAttribute) as? String ?? ""}
    private static func normalized(_ title:String)->String{
        title.lowercased().filter{!$0.isWhitespace}.replacingOccurrences(of:"／",with:"/")
    }
}
