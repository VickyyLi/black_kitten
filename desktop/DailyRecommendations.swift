import Foundation
import NaturalLanguage

struct EarTrack:Codable,Equatable {
    let id:Int,name:String,artist:String,mood:String
    var styles:[String]
    var page:URL { URL(string:"https://music.163.com/song?id=\(id)")! }
    static func normalized(_ s:String)->String {
        s.folding(options:[.caseInsensitive,.diacriticInsensitive,.widthInsensitive],locale:Locale(identifier:"en_US_POSIX"))
            .components(separatedBy:CharacterSet.alphanumerics.inverted).joined()
    }
    var artistKey:String { Self.normalized(artist) }
    static func recording(name:String,artist:String)->String { normalized(name)+"|"+normalized(artist) }
    var recording:String { Self.recording(name:name,artist:artist) }
}
struct EarSource:Decodable {
    let style,category,mood:String
    let scenes,terms:[String],playlists:[Int]
}
struct EarShelf:Codable {
    var day=0,tracks=[EarTrack](),lists=[String:Int]()
}
struct EarTaste:Codable {
    struct Evidence:Codable {let language:String,day:Int}
    let playlist:Int
    var day=0,readAt=Date.distantPast,sourceUpdated=Date.distantPast
    var ids=Set<Int>(),recordings=Set<String>(),seeds=[Int](),cycle=[Int](),dailySeeds=[Int]()
    var evidence=[Int:Evidence](),similar=[Int:[EarTrack]](),discovery=EarShelf()
    func permits(_ s:EarTrack)->Bool {
        SungLanguage.allowed(evidence[s.id]?.language) && !ids.contains(s.id) && !recordings.contains(s.recording)
    }
    mutating func use(_ f:NetEaseFavorites,at now:Date){
        readAt=now;sourceUpdated=f.updated
        recordings=ids.isSubset(of:f.ids) ? recordings.union(f.recordings):f.recordings
        ids=f.ids
    }
    mutating func rotateSeeds(){
        cycle.removeAll{!seeds.contains($0)};dailySeeds=[]
        while dailySeeds.count<min(4,seeds.count){
            if cycle.count>=seeds.count{cycle=[]}
            guard let next=seeds.first(where:{!cycle.contains($0) && !dailySeeds.contains($0)}) else{break}
            cycle.append(next);dailySeeds.append(next)
        }
    }
}
enum MusicLibraryNote:Error { case permissionDenied,unavailable,chooseAccount,noRecommendations }

enum RecommendationProgress:Equatable {
    case idle,reading,failed(NetEaseFavorites.ReadError)
    case learning(total:Int,dated:Int)
    case finding(total:Int,dated:Int,seeds:Int)
    case finished(total:Int,dated:Int,seeds:Int,candidates:Int,incomplete:Bool)

    var readSucceeded:Bool{
        switch self{case .learning,.finding,.finished:return true;default:return false}
    }
    var message:String{
        switch self{
        case .idle:return "尚未检查本次歌单。"
        case .reading:return "正在读取本机「我喜欢的音乐」…"
        case .failed(.permissionDenied):return "系统阻止了读取。请在 macOS 弹窗中允许「罗小黑」访问其他 App 的数据，再重新检查。"
        case .failed(.unavailable):return "未读到有效歌单，不能确认授权状态。请在网易云打开「我喜欢的音乐」，待加载后再试。"
        case .failed(.chooseAccount):return "缓存中无法唯一确定当前账号。这不是权限问题。请点「选择账号」，按网易云个人主页链接中的用户 ID 选择；不会合并账号。"
        case let .learning(total,dated):return "已读 \(total) 首，\(dated) 首有收藏时间。正在核对歌曲语言（优先使用本机记录）…"
        case let .finding(total,dated,seeds):return "已读 \(total) 首，\(dated) 首有收藏时间，\(seeds) 首符合语言条件。正在整理候选歌曲…"
        case let .finished(total,dated,seeds,candidates,incomplete):
            let summary="已读 \(total) 首 → 有收藏时间 \(dated) 首 → 符合语言条件的样本 \(seeds) 首 → 候选 \(candidates) 首。"
            if total==0{return summary+"红心歌单为空。"}
            if dated==0{return summary+"缓存缺少收藏时间，请在网易云加载歌单详情后重试；无需重新授权。"}
            if incomplete{return summary+"在线资料未取全，稍后可重试。"}
            if seeds==0{return summary+"没有确认符合语言条件的样本，无需重新授权。"}
            return summary+(candidates==0 ? "暂无合适的新歌。":"戴耳机时会从候选中避开近期已推荐和已喜欢的歌曲。")
        }
    }
}
struct EarPool {
    typealias Candidate=(song:EarTrack,seed:Int,exploration:Bool)
    let taste:EarTaste?,offline:[EarTrack],sources:[EarSource]
    var candidates:[Candidate]{
        guard let taste=taste else{return []}
        let related=taste.seeds.flatMap{seed in (taste.similar[seed] ?? []).map{(song:$0,seed:seed,exploration:false)}}
        let artists=Dictionary(related.map{($0.song.artistKey,$0.seed)},uniquingKeysWith:{first,_ in first})
        var picks=related
        for track in taste.discovery.tracks+offline where !track.artistKey.isEmpty{
            if let seed=artists[track.artistKey]{picks.append((track,seed,true))}
        }
        return picks.filter{taste.permits($0.song)}
    }
}

enum SungLanguage {
    static func allowed(_ code:String?)->Bool {
        guard let c=code,!c.isEmpty,c != "und" else{return false}
        return !["zh","yue","cmn"].contains(where:{c.hasPrefix($0)})
    }
    private static let timeTags=try! NSRegularExpression(pattern:#"\[[^\]\n]{0,90}\]"#)
    private static let credit=try! NSRegularExpression(pattern:#"(?i)^(?:(?:作[词詞曲]|[编編][曲詞词]|[词詞]曲|[词詞曲]|製作|制作|原唱|翻唱|录音|錄音|混音|和声|发行|监制|母带|出品|演唱|作詩|作編曲)[\s:：/／]|(?:lyrics?|music|compos(?:er|ed)|arrang(?:ed|er)|produc(?:ed|er)|writt?en|mixed|vocals?|mastered|published)\s*(?:by\b|[:：]))"#)
    private static func guess(_ s:String)->(String,Double){
        let r=NLLanguageRecognizer();r.processString(s)
        guard let (lang,p)=r.languageHypotheses(withMaximum:3).max(by:{$0.value<$1.value}) else{return ("und",0)}
        return (lang.rawValue,p)
    }
    static func classify(_ original:String)->String {
        var lines=[String](),seen=Set<String>(),instrumental=false
        for raw in original.components(separatedBy:.newlines) where !raw.trimmingCharacters(in:.whitespaces).hasPrefix("{"){
            let s=timeTags.stringByReplacingMatches(in:raw,range:NSRange(raw.startIndex...,in:raw),withTemplate:"").trimmingCharacters(in:.whitespacesAndNewlines)
            let range=NSRange(s.startIndex...,in:s)
            if s.range(of:#"^[纯純]音[乐樂][，,、\s]*[请請]欣[赏賞][。！!.]?$"#,options:.regularExpression) != nil{instrumental=true;continue}
            if credit.firstMatch(in:s,range:range) != nil{continue}
            if s.contains(where:\.isLetter),seen.insert(s).inserted{lines.append(s)}
        }
        if instrumental{return lines.isEmpty ? "zxx":"und"}
        let text=lines.joined(separator:" ")
        guard text.filter(\.isLetter).count>=30 else{return "und"}
        let (lang,p)=guess(text)
        guard allowed(lang) else{return lang}
        guard p>=0.85 else{return "und"}
        func han(_ s:String)->Bool{s.range(of:#"\p{Han}"#,options:.regularExpression) != nil}
        func kanaHangul(_ s:String)->Bool{s.range(of:#"[\p{Hiragana}\p{Katakana}\p{Hangul}]"#,options:.regularExpression) != nil}
        if han(text){
            // A Chinese translation is never passed here. Check mixed verses as well as the whole song.
            if !kanaHangul(text){return "und"}
            for line in lines {
                for phrase in line.components(separatedBy:CharacterSet(charactersIn:"，,。！!?？;；")) where han(phrase) && !kanaHangul(phrase){
                    let (l,c)=guess(phrase);if !allowed(l) && c>=0.70{return "und"}
                }
            }
        }
        return lang
    }
    static func response(_ json:String)->String?{
        guard let obj=(try? JSONSerialization.jsonObject(with:Data(json.utf8))) as? [String:Any],obj["code"] as? Int==200 else{return nil}
        return classify((obj["lrc"] as? [String:Any])?["lyric"] as? String ?? "")
    }
}
struct EarDiary:Codable {
    struct Ticket:Codable {
        let track:EarTrack,firstShown:Date,day:Int,issuedIn:String
        var openedIn:String?,pinUntil:Date?
        func pinned(_ now:Date)->Bool { pinUntil.map{$0>now} ?? false }
        func isFresh(_ now:Date)->Bool { day==EarDiary.dayKey(now) && now.timeIntervalSince(firstShown)<3600 }
    }
    struct Seen:Codable {let id:Int,key:String,artist:String,at:Date;var seed:Int?}
    private(set) var card:Ticket?,likes=[Int:EarTrack](),recent=[Seen](),exposure=[String:Int]()
    private(set) var slots=[Bool]() // an actual new card, not a rendering, consumes a slot
    private var batchSeed:Int?
    static func dayKey(_ date:Date)->Int{
        let p=Calendar.autoupdatingCurrent.dateComponents([.year,.month,.day],from:date)
        return ((p.year ?? 0)*100+(p.month ?? 0))*100+(p.day ?? 0)
    }
    func likedID(_ song:EarTrack)->Int?{
        if likes[song.id] != nil{return song.id}
        return likes.first{$0.value.recording==song.recording}?.key
    }
    mutating func touch(id:Int,at now:Date,opened:Bool,in round:String?){
        guard card?.track.id==id else{return}
        if opened{let from=round ?? card!.issuedIn;card?.openedIn=from}
        card?.pinUntil=now.addingTimeInterval(300)
    }
    mutating func heart(id:Int,at now:Date){
        guard let track=card?.track,track.id==id else{return}
        if let key=likedID(track){likes.removeValue(forKey:key)}else{likes[id]=track}
        touch(id:id,at:now,opened:false,in:nil)
    }
    mutating func present<R:RandomNumberGenerator>(round:String?,scene:String,at now:Date,pool:EarPool,using rng:inout R)throws(MusicLibraryNote)->EarTrack?{
        guard let taste=pool.taste else{return nil}
        if let c=card{
            if !taste.permits(c.track){card=nil}
            else if c.pinned(now){return c.track}
            else if let r=round,(c.openedIn==r || (c.openedIn==nil && c.isFresh(now))),
                    let seed=recent.last(where:{$0.id==c.track.id})?.seed,taste.seeds.contains(seed){return c.track}
        }
        guard let round=round else{return nil}
        let cal=Calendar.autoupdatingCurrent,today=cal.startOfDay(for:now)
        let yesterday=cal.date(byAdding:.day,value:-1,to:today)!,week=cal.date(byAdding:.day,value:-7,to:today)!
        let history=recent.filter{$0.at>=week},blocked=history.filter{$0.at>=yesterday}
        var ids=Set(blocked.map(\.id)),titles=Set(blocked.map(\.key))
        if let last=card?.track{ids.insert(last.id);titles.insert(last.recording)}
        let visited=Set(history.map(\.key))
        if slots.isEmpty{slots=[false,false,true].shuffled(using:&rng);batchSeed=nil}
        let explore=slots.last!
        var available=pool.candidates.filter{!ids.contains($0.song.id) && !titles.contains($0.song.recording) && likedID($0.song)==nil}
        func prefer(_ test:(EarPool.Candidate)->Bool){let filtered=available.filter(test);if !filtered.isEmpty{available=filtered}}
        prefer{$0.exploration==explore}
        if !explore{prefer{$0.seed != batchSeed}}
        prefer{!visited.contains($0.song.recording)}
        let artists=Set(history.suffix(explore ? 12:3).map(\.artist))
        prefer{!artists.contains($0.song.artistKey)}
        if explore {
            let routes=Set(available.flatMap{$0.song.styles}),least=routes.map{exposure[$0,default:0]}.min()
            prefer{$0.song.styles.contains(where:{exposure[$0,default:0]==least})}
            let fit=Set(pool.sources.filter{$0.scenes.contains(scene)}.map(\.style));prefer{!fit.isDisjoint(with:$0.song.styles)}
            let online=Set(taste.discovery.tracks.map(\.id));prefer{online.contains($0.song.id)}
        }else{let likedArtists=Set(likes.values.map(\.artistKey));prefer{likedArtists.contains($0.song.artistKey)}}
        guard let picked=available.randomElement(using:&rng) else{throw .noRecommendations}
        let song=picked.song;slots.removeLast()
        if !explore{batchSeed=picked.seed}else if let style=song.styles.first{exposure[style,default:0]+=1}
        card=Ticket(track:song,firstShown:now,day:Self.dayKey(now),issuedIn:round)
        recent=history+[Seen(id:song.id,key:song.recording,artist:song.artistKey,at:now,seed:picked.seed)]
        return song
    }
}

// Apple Music and Bilibili use the bundled catalogue without reading the NetEase library.
extension EarDiary {
    private var votes:[String:Double] {
        var result=[String:Double]()
        for song in likes.values where !song.styles.isEmpty{
            for style in song.styles{result[style,default:0]+=1/Double(song.styles.count)}
        };return result
    }
    mutating func presentBundled<R:RandomNumberGenerator>(round:String?,scene:String,at now:Date,tracks:[EarTrack],sources:[EarSource],using rng:inout R)->EarTrack?{
        if let c=card{
            if c.pinned(now){return c.track}
            if let r=round,(c.openedIn==r || (c.openedIn==nil && c.isFresh(now))){return c.track}
        }
        guard let round=round else{return nil}
        let cal=Calendar.autoupdatingCurrent,today=cal.startOfDay(for:now)
        let yesterday=cal.date(byAdding:.day,value:-1,to:today)!,week=cal.date(byAdding:.day,value:-7,to:today)!
        let history=recent.filter{$0.at>=week},blocked=history.filter{$0.at>=yesterday}
        var ids=Set(blocked.map(\.id)),titles=Set(blocked.map(\.key))
        if let last=card?.track{ids.insert(last.id);titles.insert(last.recording)}
        let visited=Set(history.map(\.key))
        var available=tracks.filter{!ids.contains($0.id) && !titles.contains($0.recording)}
        guard !available.isEmpty else{return nil}
        let order=slots.isEmpty ? [false,false,true].shuffled(using:&rng):slots
        let explore=order.last!,scores=likes.count<3 ? ["soft":1.0,"pixel":1.0,"pop":1.0]:votes
        let usable=Set(available.flatMap(\.styles))
        var routes=usable.filter{explore ? scores[$0]==nil:scores[$0] != nil}
        // If the listener already likes every style, explore the least visited one.
        if explore && routes.isEmpty && usable.allSatisfy({scores[$0] != nil}) &&
            Set(sources.map(\.style)).subtracting(scores.keys).isEmpty{routes=usable}
        guard !routes.isEmpty else{return nil}
        if explore {
            let least=routes.map{exposure[$0,default:0]}.min()!
            routes=routes.filter{exposure[$0,default:0]==least}
        }
        let candidates=routes.sorted()
        let weights=candidates.map{key -> Double in
            let affinity=explore ? 1:(scores[key] ?? 1)
            let fit=sources.first{$0.style==key}?.scenes.contains(scene)==true
            return affinity*(fit ? 1.35:1)
        }
        var needle=Double.random(in:0..<weights.reduce(0,+),using:&rng),route=candidates.last!
        for (key,w) in zip(candidates,weights){needle-=w;if needle<0{route=key;break}}
        available=available.filter{$0.styles.contains(route)}
        func prefer(_ test:(EarTrack)->Bool){let filtered=available.filter(test);if !filtered.isEmpty{available=filtered}}
        prefer{!visited.contains($0.recording)}
        let artists=Set(history.suffix(explore ? 12:3).map(\.artist))
        prefer{!artists.contains($0.artistKey)}
        guard let song=available.randomElement(using:&rng) else{return nil}
        if slots.isEmpty{batchSeed=nil}
        slots=Array(order.dropLast());exposure[route,default:0]+=1
        card=Ticket(track:song,firstShown:now,day:Self.dayKey(now),issuedIn:round)
        recent=history+[Seen(id:song.id,key:song.recording,artist:song.artistKey,at:now)]
        return song
    }
}

// Only public website lists and official song metatags. No login, player API or audio.
enum CloudMusicPage {
    private static let lists=try! NSRegularExpression(pattern:#"(?is)<ul\b([^>]{0,2048})>(.*?)</ul\s*>"#)
    private static let anchors=try! NSRegularExpression(pattern:#"(?is)<a\b([^>]{1,4096})>"#)
    private static let metas=try! NSRegularExpression(pattern:#"(?is)<meta\b([^>]{1,4096})>"#)
    private static let attrs=try! NSRegularExpression(pattern:#"(?i)([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')"#)
    private static let entities=try! NSRegularExpression(pattern:#"&(#x[0-9a-fA-F]+|#[0-9]+|amp|quot|apos|nbsp|lt|gt);"#)
    private static func parts(_ regex:NSRegularExpression,_ html:String)->[[String]]{
        let str=html as NSString
        return regex.matches(in:html,range:NSRange(location:0,length:str.length)).map{m in
            (1..<m.numberOfRanges).map{let r=m.range(at:$0);return r.location==NSNotFound ? "":str.substring(with:r)}
        }
    }
    private static func unescape(_ s:String)->String{
        guard s.contains("&") else{return s}
        let out=NSMutableString(string:s),str=s as NSString
        for m in entities.matches(in:s,range:NSRange(location:0,length:str.length)).reversed(){
            let k=str.substring(with:m.range(at:1)),named=["amp":"&","quot":"\"","apos":"'","nbsp":" ","lt":"<","gt":">"]
            let number=k.hasPrefix("#x") ? UInt32(k.dropFirst(2),radix:16) : k.hasPrefix("#") ? UInt32(k.dropFirst()):nil
            if let v=named[k] ?? number.flatMap(Unicode.Scalar.init).map(String.init){out.replaceCharacters(in:m.range,with:v)}
        };return String(out)
    }
    private static func attributes(_ s:String)->[String:String]{
        var d=[String:String]();for g in parts(attrs,s){d[g[0].lowercased()]=unescape(g[1].isEmpty ? g[2]:g[1])};return d
    }
    private static func listing(_ html:String,id:String?,className:String?,path:String)->[(Int,String)]{
        for g in parts(lists,html){
            let a=attributes(g[0])
            guard (id != nil && a["id"]==id) || (className != nil && (a["class"] ?? "").split(separator:" ").contains(Substring(className!))) else{continue}
            var result=[(Int,String)](),seen=Set<Int>()
            for link in parts(anchors,g[1]){
                let attr=attributes(link[0]),href=attr["href"] ?? "",prefix="/"+path+"?id="
                guard href.hasPrefix(prefix),let n=Int(href.dropFirst(prefix.count)),n>0 else{continue}
                let label=attr["title"] ?? "";if id != nil && label.isEmpty{continue}
                if seen.insert(n).inserted{result.append((n,label))}
            };return result
        };return []
    }
    static func playlists(_ html:String,terms:[String])->[Int]{
        listing(html,id:"m-pl-container",className:nil,path:"playlist").compactMap{n,title in
            terms.contains(where:{title.localizedCaseInsensitiveContains($0)}) ? n:nil
        }
    }
    static func songs(_ html:String)->[Int]{listing(html,id:nil,className:"f-hide",path:"song").map{$0.0}}
    private static let related=try! NSRegularExpression(pattern:#"(?is)<h3\b[^>]*>\s*(?:<span\b[^>]*>\s*)?相似歌曲\s*(?:</span>\s*)?</h3\s*>\s*(<ul\b[^>]*>.*?</ul\s*>)"#)
    static func similar(_ html:String)->[Int]{
        guard let list=parts(related,html).first?.first else{return []}
        return Array(listing(list,id:nil,className:"m-sglist",path:"song").prefix(5).map{$0.0})
    }
    static func track(_ html:String,id:Int,source:EarSource?=nil)->EarTrack?{
        var meta=[String:String]()
        for g in parts(metas,html){let a=attributes(g[0]);if let key=a["property"]{meta[key]=a["content"]}}
        guard meta["og:type"]=="music.song",let canonical=meta["og:url"],let url=URLComponents(string:canonical),
              url.host=="music.163.com",url.path=="/song",url.queryItems?.first(where:{$0.name=="id"})?.value==String(id),
              let name=meta["og:title"]?.trimmingCharacters(in:.whitespacesAndNewlines),!name.isEmpty,
              let artist=meta["og:music:artist"]?.trimmingCharacters(in:.whitespacesAndNewlines),!artist.isEmpty else{return nil}
        return EarTrack(id:id,name:unescape(name),artist:unescape(artist),mood:source?.mood ?? "",styles:source.map{[$0.style]} ?? [])
    }
}
final class DailyRecommendations {
    static let sampleSize=50
    let sources:[EarSource],offline:[EarTrack]
    private let store:UserDefaults,session:URLSession
    private let key="dutycat.music.neteaseTaste.v1"
    private var taste:EarTaste?,verifiedDay:Int?,task:Task<Void,Never>?
    private(set) var retryAt=Date.distantPast
    private(set) var note:MusicLibraryNote?
    private(set) var progress:RecommendationProgress = .idle {didSet{progressChanged?()}}
    var progressChanged:(()->Void)?
    private var generation=UUID()
    typealias ReadLibrary=(String?) throws(NetEaseFavorites.ReadError)->NetEaseFavorites
    private let readLibrary:ReadLibrary
    init(directory:URL,store:UserDefaults,configuration:URLSessionConfiguration = .ephemeral,
         readLibrary:@escaping ReadLibrary = { owner throws(NetEaseFavorites.ReadError) in try NetEaseFavorites.read(owner:owner) }){
        self.readLibrary=readLibrary
        func read<T:Decodable>(_ file:String,_ type:T.Type)->T?{
            (try? Data(contentsOf:directory.appendingPathComponent(file))).flatMap{try? JSONDecoder().decode(type,from:$0)}
        }
        sources=read("sources.json",[EarSource].self) ?? [];offline=read("tracks.json",[EarTrack].self) ?? []
        self.store=store;taste=store.data(forKey:key).flatMap{try? JSONDecoder().decode(EarTaste.self,from:$0)}
        let conf=configuration;conf.httpShouldSetCookies=false;conf.httpCookieStorage=nil;conf.urlCredentialStorage=nil
        conf.timeoutIntervalForRequest=7;conf.timeoutIntervalForResource=12;conf.httpMaximumConnectionsPerHost=2
        conf.httpAdditionalHeaders=["User-Agent":"Mozilla/5.0","Accept-Language":"zh-CN,zh;q=0.9"]
        session=URLSession(configuration:conf)
    }
    var pool:EarPool{EarPool(taste:verifiedDay==EarDiary.dayKey(Date()) && taste?.seeds.isEmpty==false ? taste:nil,offline:offline,sources:sources)}
    func recheckSource(){
        generation=UUID();task?.cancel();task=nil;verifiedDay=nil;note=nil;retryAt = .distantPast;progress = .idle
    }
    func recordSelection(found:Bool,at now:Date){
        if found{if note == .noRecommendations{note=nil}}
        else if task==nil{
            note = .noRecommendations
            if retryAt<=now{retryAt=now.addingTimeInterval(1800)}
        }
    }
    private static func page(_ path:String,query:[URLQueryItem],session:URLSession) async throws ->String?{
        var url=URLComponents();url.scheme="https";url.host="music.163.com";url.path=path;url.queryItems=query
        guard let u=url.url else{return nil}
        let (data,response)=try await session.data(from:u)
        guard let http=response as? HTTPURLResponse,http.url?.host=="music.163.com" else{return nil}
        if http.statusCode==429 || (500...599).contains(http.statusCode){throw URLError(.resourceUnavailable)}
        guard http.statusCode==200,data.count<=2_000_000 else{return nil}
        return String(data:data,encoding:.utf8)
    }
    private static func fetch(_ source:EarSource,previous:Int?,session:URLSession) async ->(String,Int,[EarTrack])?{
        let catalog=try? await page("/discover/playlist/",query:[.init(name:"order",value:"hot"),.init(name:"cat",value:source.category)],session:session)
        let found=catalog.map{CloudMusicPage.playlists($0,terms:source.terms)} ?? []
        let choices=Array(Set(found+source.playlists)),fresh=choices.filter{$0 != previous}.shuffled()
        for id in (fresh + (previous.flatMap{choices.contains($0) ? [$0]:nil} ?? [])).prefix(2){
            guard let list=try? await page("/playlist",query:[.init(name:"id",value:String(id))],session:session) else{continue}
            var songs=[EarTrack]()
            for n in CloudMusicPage.songs(list).shuffled().prefix(4){
                if let html=try? await page("/song",query:[.init(name:"id",value:String(n))],session:session),
                   let record=CloudMusicPage.track(html,id:n,source:source){songs.append(record)}
            }
            if !songs.isEmpty{return (source.style,id,songs)}
        };return nil
    }
    /// nil is a temporary fetch failure; an actual 200 response with no usable original is "und".
    private static func check(_ ids:[Int],day:Int,cache:inout [Int:EarTaste.Evidence],session:URLSession) async -> (complete:Bool,offline:Bool) {
        var seen=Set<Int>(),ok=true
        let need=ids.filter{id in
            guard seen.insert(id).inserted else{return false}
            guard let last=cache[id] else{return true}
            return last.language=="und" && last.day != day
        }
        for start in stride(from:0,to:need.count,by:2){
            if Task.isCancelled{return (false,true)}
            var answered=0,offline=false
            await withTaskGroup(of:(Int,String?,Bool).self){group in
                for id in need[start..<min(start+2,need.count)]{group.addTask{
                    let q:[URLQueryItem]=[.init(name:"id",value:String(id)),.init(name:"lv",value:"-1"),.init(name:"tv",value:"-1")]
                    do{
                        let json=try await page("/api/song/lyric",query:q,session:session)
                        return (id,json.flatMap(SungLanguage.response),false)
                    }catch{return (id,nil,true)}
                }}
                for await (id,code,unreachable) in group{
                    if let code=code{cache[id] = .init(language:code,day:day);answered+=1}else{ok=false}
                    if unreachable{offline=true}
                }
            }
            if answered==0 && offline{return (false,true)}
        }
        return (ok,false)
    }
    private static func learn(_ favorites:NetEaseFavorites,day:Int,taste:inout EarTaste,session:URLSession) async -> Bool {
        var accepted=[Int](),complete=true,offline=false
        for i in stride(from:0,to:favorites.recent.count,by:2){
            if Task.isCancelled{return false}
            let ids=Array(favorites.recent[i..<min(i+2,favorites.recent.count)])
            if !offline{
                let checked=await check(ids,day:day,cache:&taste.evidence,session:session)
                if !checked.complete{complete=false};offline=checked.offline
            }
            for id in ids where SungLanguage.allowed(taste.evidence[id]?.language){
                accepted.append(id);if accepted.count==sampleSize{break}
            }
            if accepted.count==sampleSize{break}
        }
        if taste.day != day || taste.seeds != accepted{
            taste.seeds=accepted;taste.similar=taste.similar.filter{accepted.contains($0.key)}
            taste.rotateSeeds();taste.discovery.day=0;taste.day=day
        }
        return complete
    }
    private static func stock(day:Int,taste:inout EarTaste,sources:[EarSource],offline:[EarTrack],session:URLSession) async -> Bool {
        let old=taste.discovery
        var fresh=EarShelf(day:day,tracks:[],lists:old.lists),related=[Int:[EarTrack]](),relatedOK=true
        for seed in taste.dailySeeds{
            guard !Task.isCancelled,let html=try? await page("/song",query:[.init(name:"id",value:String(seed))],session:session),
                  CloudMusicPage.track(html,id:seed) != nil else{relatedOK=false;continue}
            var list=[EarTrack](),incomplete=false
            for id in CloudMusicPage.similar(html) where !taste.ids.contains(id){
                guard !Task.isCancelled else{return false}
                guard let songPage=try? await page("/song",query:[.init(name:"id",value:String(id))],session:session),
                      let song=CloudMusicPage.track(songPage,id:id) else{incomplete=true;continue}
                if !taste.recordings.contains(song.recording){list.append(song)}
            }
            if incomplete{
                relatedOK=false
                var seen=Set(list.map(\.id))
                list+=(taste.similar[seed] ?? []).filter{seen.insert($0.id).inserted}
            }
            related[seed]=Array(list.prefix(5))
        }
        for i in stride(from:0,to:sources.count,by:2){
            if Task.isCancelled{return false}
            await withTaskGroup(of:(String,Int,[EarTrack])?.self){group in
                for s in sources[i..<min(i+2,sources.count)]{group.addTask{await fetch(s,previous:old.lists[s.style],session:session)}}
                for await row in group{if let (style,id,tracks)=row{fresh.lists[style]=id;fresh.tracks+=tracks}}
            }
        }
        let candidates=(related.values.flatMap{$0}+fresh.tracks+offline).filter{!taste.ids.contains($0.id) && !taste.recordings.contains($0.recording)}
        let checked=await check(candidates.map(\.id),day:day,cache:&taste.evidence,session:session)
        for (seed,songs) in related where !songs.isEmpty{taste.similar[seed]=songs}
        if !fresh.tracks.isEmpty{taste.discovery=fresh}
        let stockedSeeds=related.values.filter{$0.contains(where:taste.permits)}.count
        let usable=stockedSeeds>=min(2,taste.dailySeeds.count) && fresh.tracks.contains(where:taste.permits)
        let ok = !fresh.tracks.isEmpty && ((relatedOK && checked.complete) || usable)
        if !ok{taste.discovery.day=0}
        return ok
    }
    func refresh(at now:Date,owner:String?=nil,force:Bool=false,changed:@escaping()->Void){
        if force{recheckSource()}
        let day=EarDiary.dayKey(now)
        guard task==nil,now>=retryAt,verifiedDay != day || taste?.day != day || taste?.discovery.day != day || retryAt != .distantPast else{return}
        let old=taste,styles=sources,fallback=offline,client=session
        let replenish=force || note == .noRecommendations,run=generation,load=readLibrary
        progress = .reading
        task=Task.detached(priority:.utility){
            let favorites:NetEaseFavorites
            do throws(NetEaseFavorites.ReadError){favorites=try load(owner)}
            catch{
                await MainActor.run{
                    guard self.generation==run,!Task.isCancelled else{return}
                    switch error{
                    case .chooseAccount:self.note = .chooseAccount
                    case .permissionDenied:self.note = .permissionDenied
                    case .unavailable:self.note = .unavailable
                    }
                    self.task=nil;self.verifiedDay=nil;self.retryAt=Date().addingTimeInterval(1800)
                    self.progress = .failed(error);changed()
                };return
            }
            guard !Task.isCancelled else{return}
            let total=favorites.ids.count,dated=favorites.recent.count
            await MainActor.run{
                guard self.generation==run,!Task.isCancelled else{return}
                self.progress = .learning(total:total,dated:dated)
            }
            let previous=old.flatMap{$0.playlist==favorites.playlist ? $0:nil}
            var next=previous ?? EarTaste(playlist:favorites.playlist)
            next.use(favorites,at:now)
            let checked=await Self.learn(favorites,day:day,taste:&next,session:client)
            guard !Task.isCancelled else{return}
            var stocked=true
            if !next.seeds.isEmpty{
                let hasCachedPicks = !EarPool(taste:next,offline:fallback,sources:styles).candidates.isEmpty
                let verified=next
                await MainActor.run{
                    guard self.generation==run,!Task.isCancelled,EarDiary.dayKey(Date())==day else{return}
                    self.progress = .finding(total:total,dated:dated,seeds:verified.seeds.count)
                    self.taste=verified;self.verifiedDay=day
                    if hasCachedPicks{self.note=nil}
                    changed()
                }
                if replenish || !hasCachedPicks || next.discovery.day != day{
                    stocked=await Self.stock(day:day,taste:&next,sources:styles,offline:fallback,session:client)
                }
            }
            // Cards from yesterday can still be pinned when today's seeds or stock change.
            var keep=next.ids.union(fallback.map(\.id))
            for batch in [previous,next].compactMap({$0}){
                keep.formUnion(batch.discovery.tracks.map(\.id));keep.formUnion(batch.similar.values.flatMap{$0}.map(\.id))
            }
            next.evidence=next.evidence.filter{keep.contains($0.key)}
            let result=next
            let candidates=Set(EarPool(taste:result,offline:fallback,sources:styles).candidates.map(\.song.id)).count
            let usable=candidates>0,incomplete = !checked || !stocked
            let retry = !usable || incomplete
            await MainActor.run{
                guard self.generation==run,!Task.isCancelled else{return};self.task=nil
                guard EarDiary.dayKey(Date())==day else{self.verifiedDay=nil;self.retryAt = .distantPast;changed();return}
                self.taste=result;self.verifiedDay=day;self.note=usable ? nil:.noRecommendations
                self.retryAt=retry ? Date().addingTimeInterval(1800):.distantPast
                self.progress = .finished(total:total,dated:dated,seeds:result.seeds.count,candidates:candidates,incomplete:incomplete)
                if let data=try? JSONEncoder().encode(result){self.store.set(data,forKey:self.key)};changed()
            }
        }
    }
}
