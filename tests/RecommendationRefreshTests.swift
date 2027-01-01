import Foundation

// Intercept every request, including the old round which waits for cancellation.
private final class Pages:URLProtocol {
    private static let lock=NSLock()
    private static var started=false,stopped=false
    static var pending:(Bool,Bool){lock.withLock{(started,stopped)}}
    override class func canInit(with request:URLRequest)->Bool{true}
    override class func canonicalRequest(for request:URLRequest)->URLRequest{request}
    override func startLoading(){
        let url=request.url!,id=URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.first{$0.name=="id"}?.value ?? ""
        if id=="10"{Self.lock.withLock{Self.started=true};return}
        if id=="40"{client?.urlProtocol(self,didFailWithError:URLError(.notConnectedToInternet));return}
        let body:String
        switch url.path{
        case "/api/song/lyric":body=id=="20" ? "{\"code\":200,\"lrc\":{\"lyric\":\"\"}}" : "{\"code\":200,\"lrc\":{\"lyric\":\"纯音乐，请欣赏\"}}"
        case "/playlist":body="<ul class='f-hide'><a href='/song?id=31'></a></ul>"
        case "/song":body="<meta property='og:type' content='music.song'><meta property='og:url' content='https://music.163.com/song?id=\(id)'><meta property='og:title' content='Song \(id)'><meta property='og:music:artist' content='Artist'><h3>相似歌曲</h3><ul class='m-sglist'><a href='/song?id=31'></a></ul>"
        default:body=""
        }
        client?.urlProtocol(self,didReceive:HTTPURLResponse(url:url,statusCode:200,httpVersion:nil,headerFields:nil)!,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:Data(body.utf8));client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading(){if request.url?.query?.contains("id=10")==true{Self.lock.withLock{Self.stopped=true}}}
}

@main struct RecommendationRefreshTests {
    @MainActor static func until(_ condition:()->Bool) async throws{
        for _ in 0..<500{if condition(){return};try await Task.sleep(nanoseconds:10_000_000)}
        fatalError("Timed out waiting for recommendation state")
    }
    @MainActor static func main() async throws{
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite="test.dutycat."+UUID().uuidString,store=UserDefaults(suiteName:suite)!
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
        defer{try? FileManager.default.removeItem(at:dir);store.removePersistentDomain(forName:suite)}
        try Data("[{\"style\":\"pop\",\"category\":\"pop\",\"mood\":\"test\",\"scenes\":[],\"terms\":[],\"playlists\":[1]}]".utf8).write(to:dir.appendingPathComponent("sources.json"))
        let config=URLSessionConfiguration.ephemeral;config.protocolClasses=[Pages.self]
        let radio=DailyRecommendations(directory:dir,store:store,configuration:config){owner throws(NetEaseFavorites.ReadError) in
            guard let owner=owner,let id=Int(owner) else{throw .chooseAccount(["10","20"])}
            return NetEaseFavorites(playlist:id,updated:Date(),ids:[id],recordings:[],recent:id==11 ? []:[id])
        }
        var seen=[RecommendationProgress]()
        radio.progressChanged={seen.append(radio.progress)}
        defer{radio.progressChanged=nil}
        radio.refresh(at:Date(),owner:"10"){}
        try await until{Pages.pending.0}
        precondition(radio.progress == .learning(total:1,dated:1))
        radio.refresh(at:Date(),owner:"11",force:true){}
        let undated=RecommendationProgress.finished(total:1,dated:0,seeds:0,candidates:0,incomplete:false)
        try await until{radio.progress==undated && Pages.pending.1}
        precondition(radio.note == .noRecommendations && undated.message.contains("缺少收藏时间"))
        radio.refresh(at:Date(),force:true){}
        try await until{radio.progress == .failed(.chooseAccount(["10","20"]))}
        precondition(radio.pool.taste==nil && radio.note == .chooseAccount)
        for (owner,expected) in [("20",RecommendationProgress.finished(total:1,dated:1,seeds:0,candidates:0,incomplete:false)),
                                 ("40",.finished(total:1,dated:1,seeds:0,candidates:0,incomplete:true)),
                                 ("30",.finished(total:1,dated:1,seeds:1,candidates:1,incomplete:false))]{
            radio.refresh(at:Date(),owner:owner,force:true){}
            try await until{radio.progress==expected}
        }
        precondition(seen.contains(.finding(total:1,dated:1,seeds:1)) && radio.note==nil)
        print("Recommendation refresh, cancellation, account isolation, diagnostics and unique candidates passed")
    }
}
