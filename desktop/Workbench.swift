import AppKit
import WebKit

// Only the bundled top-level page may talk to the pet. Music embeds are remote frames.
final class Workbench: NSObject, WKNavigationDelegate, WKScriptMessageHandlerWithReply, NSWindowDelegate {
    unowned let cat: Cat
    let window = NSWindow(contentRect: NSRect(x:0,y:0,width:1160,height:800),
                          styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
    let web = WKWebView()
    private let root = Bundle.main.resourceURL!.appendingPathComponent("Workbench")
    private var showPicker = false
    private var ready = false
    private var search: URLSessionDataTask?

    init(cat: Cat) {
        self.cat=cat
        super.init()
        window.title="小黑工作台"
        window.isReleasedWhenClosed=false
        window.minSize=NSSize(width:440,height:490)
        window.contentView=web
        window.delegate=self
        window.center()
        web.navigationDelegate=self
        web.configuration.userContentController.addScriptMessageHandler(self,contentWorld:.page,name:"desk")
        cat.music.changed={ [weak self] in
            self?.web.evaluateJavaScript("window.updateLocalPlayer?.()")
        }
    }
    func show(music: Bool) {
        showPicker=music
        if web.url==nil {
            web.loadFileURL(root.appendingPathComponent("index.html"),allowingReadAccessTo:root)
        } else if ready {
            presentPage()
        }
        app.activate()
        window.makeKeyAndOrderFront(nil)
    }
    private func presentPage(){
        web.evaluateJavaScript(showPicker ? "openLibrary()" : "document.querySelector('dialog[open]')?.close()")
    }
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){ready=true;presentPage()}
    func webViewWebContentProcessDidTerminate(_ webView:WKWebView){ready=false;webView.reload()}
    func windowWillClose(_ notification: Notification){
        search?.cancel()
        web.evaluateJavaScript("stopStream()")
    }
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,
                 decisionHandler:@escaping (WKNavigationActionPolicy)->Void){
        guard let url=action.request.url else{decisionHandler(.cancel);return}
        if action.targetFrame?.isMainFrame==false {
            decisionHandler(["https","about","blob"].contains(url.scheme) ? .allow:.cancel)
        } else if url.isFileURL,url.path==root.appendingPathComponent("index.html").path {
            decisionHandler(.allow)
        } else {
            if url.scheme=="https",action.navigationType == .linkActivated { NSWorkspace.shared.open(url) }
            decisionHandler(.cancel)
        }
    }
    func userContentController(_ controller: WKUserContentController,didReceive message:WKScriptMessage,
                               replyHandler reply:@escaping (Any?,String?)->Void) {
        guard message.frameInfo.isMainFrame,let url=message.frameInfo.request.url,
              url.isFileURL,url.path==root.appendingPathComponent("index.html").path,
              let command=message.body as? String else{reply(nil,"工作台来源无效");return}
        switch command {
        case "tasks":
            let rows:[[String:Any]]=cat.jobs.map { job in
                ["number":job.number,"source":job.origin,"status":job.status,
                 "endedAt":job.endedAt ?? 0,"endStatus":job.endStatus ?? ""]
            }
            var connections=[String:String]()
            for key in ["desktop","cloud"] {
                connections[key]=cat.mutedSources.contains(key) ? "已关闭" : cat.codex.status(key)
            }
            reply(["rows":rows,"connections":connections],nil)
        case let identifier where identifier.hasPrefix("job:"):
            guard let number=Int(identifier.dropFirst(4)),let job=cat.jobs.first(where:{$0.number==number}) else{
                reply(nil,"任务已收起");return
            }
            cat.openJob(job)
            reply(true,nil)
        case let action where action.hasPrefix("music:"):
            cat.music.appleMusic(String(action.dropFirst(6)),reply:reply)
        case "netease:permissions":
            cat.permissions.show(.accessibility);reply(true,nil)
        case let action where action.hasPrefix("netease:"):
            cat.music.netEaseMusic(String(action.dropFirst(8)),reply:reply)
        case let term where term.hasPrefix("apple:"):
            search?.cancel()
            var url=URLComponents(string:"https://itunes.apple.com/search?country=hk&media=music&entity=song&limit=20")!
            url.queryItems!.append(URLQueryItem(name:"term",value:String(term.dropFirst(6))))
            search=URLSession.shared.dataTask(with:url.url!) { data,response,error in
                DispatchQueue.main.async {
                    if let error=error {reply(nil,error.localizedDescription);return}
                    guard let http=response as? HTTPURLResponse,http.statusCode==200,let data=data else {
                        reply(nil,"Apple Music 服务暂不可用");return
                    }
                    do {reply(try JSONSerialization.jsonObject(with:data),nil)}
                    catch {reply(nil,error.localizedDescription)}
                }
            }
            search!.resume()
        case "tracks":
            do {
                let data=try Data(contentsOf:root.appendingPathComponent("desktop/Music/tracks.json"))
                reply(try JSONSerialization.jsonObject(with:data),nil)
            }catch{reply(nil,error.localizedDescription)}
        default:
            guard let state=cat.music.control(command) else{reply(nil,"无效的音乐操作");return}
            reply(state,nil)
        }
    }
}
