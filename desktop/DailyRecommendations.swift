import Foundation

struct EarTrack:Codable,Equatable {
    let id:Int,name:String,artist:String,mood:String
    var styles:[String]
    var page:URL { URL(string:"https://music.163.com/song?id=\(id)")! }
    static func normalized(_ s:String)->String {
        s.folding(options:[.caseInsensitive,.diacriticInsensitive,.widthInsensitive],locale:Locale(identifier:"en_US_POSIX"))
            .components(separatedBy:CharacterSet.alphanumerics.inverted).joined()
    }
    var artistKey:String { Self.normalized(artist) }
    var recording:String { Self.normalized(name)+"|"+artistKey }
}
struct EarSource:Decodable {
    let style,category,mood:String
    let scenes,terms:[String],playlists:[Int]
}
struct EarShelf:Codable {
    var day=0,tracks=[EarTrack](),lists=[String:Int]()
}
struct EarPool {
    let sources:[EarSource],tracks:[EarTrack],online:Set<Int>
    init(sources:[EarSource],offline:[EarTrack],shelf:EarShelf){
        self.sources=sources
        var found=[EarTrack](),ids=[Int:Int](),titles=[String:Int](),fresh=Set<Int>()
        for (record,isOnline) in [(shelf.tracks,true),(offline,false)]{
            for song in record {
                let i:Int
                if let j=ids[song.id] ?? titles[song.recording]{
                    i=j
                    found[i].styles=Array(Set(found[i].styles+song.styles)).sorted()
                }else{i=found.count;found.append(song)}
                ids[song.id]=i;titles[song.recording]=i
                if isOnline{fresh.insert(found[i].id)}
            }
        }
        tracks=found;online=fresh
    }
}
struct EarDiary:Codable {
    struct Ticket:Codable {
        let track:EarTrack,firstShown:Date,day:Int,issuedIn:String
        var openedIn:String?,pinUntil:Date?
        func pinned(_ now:Date)->Bool { pinUntil.map{$0>now} ?? false }
        func isFresh(_ now:Date)->Bool { day==EarDiary.dayKey(now) && now.timeIntervalSince(firstShown)<3600 }
    }
    struct Seen:Codable {let id:Int,key:String,artist:String,at:Date}
    private(set) var card:Ticket?,likes=[Int:EarTrack](),recent=[Seen](),exposure=[String:Int]()
    private(set) var slots=[Bool]() // an actual new card, not a rendering, consumes a slot
    static func dayKey(_ date:Date)->Int{
        let p=Calendar.autoupdatingCurrent.dateComponents([.year,.month,.day],from:date)
        return ((p.year ?? 0)*100+(p.month ?? 0))*100+(p.day ?? 0)
    }
    var votes:[String:Double] {
        var result=[String:Double]()
        for song in likes.values where !song.styles.isEmpty{
            for style in song.styles{result[style,default:0]+=1/Double(song.styles.count)}
        };return result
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
    mutating func present<R:RandomNumberGenerator>(round:String?,scene:String,at now:Date,pool:EarPool,using rng:inout R)->EarTrack?{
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
        var available=pool.tracks.filter{!ids.contains($0.id) && !titles.contains($0.recording)}
        guard !available.isEmpty else{return nil}
        let order=slots.isEmpty ? [false,false,true].shuffled(using:&rng):slots
        let explore=order.last!,scores=likes.count<3 ? ["soft":1.0,"pixel":1.0,"pop":1.0]:votes
        let usable=Set(available.flatMap(\.styles))
        var routes=usable.filter{explore ? scores[$0]==nil:scores[$0] != nil}
        // If the listener already likes every style, explore the least visited one.
        if explore && routes.isEmpty && usable.allSatisfy({scores[$0] != nil}) &&
            Set(pool.sources.map(\.style)).subtracting(scores.keys).isEmpty{routes=usable}
        guard !routes.isEmpty else{return nil}
        if explore {
            let least=routes.map{exposure[$0,default:0]}.min()!
            routes=routes.filter{exposure[$0,default:0]==least}
        }
        let candidates=routes.sorted()
        let weights=candidates.map{key -> Double in
            let affinity=explore ? 1:(scores[key] ?? 1)
            let fit=pool.sources.first{$0.style==key}?.scenes.contains(scene)==true
            return affinity*(fit ? 1.35:1)
        }
        var needle=Double.random(in:0..<weights.reduce(0,+),using:&rng),route=candidates.last!
        for (key,w) in zip(candidates,weights){needle-=w;if needle<0{route=key;break}}
        available=available.filter{$0.styles.contains(route)}
        func prefer(_ test:(EarTrack)->Bool){let filtered=available.filter(test);if !filtered.isEmpty{available=filtered}}
        prefer{!visited.contains($0.recording)}
        let artists=Set(history.suffix(explore ? 12:3).map(\.artist))
        prefer{!artists.contains($0.artistKey)};prefer{pool.online.contains($0.id)}
        guard let song=available.randomElement(using:&rng) else{return nil}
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
    static func track(_ html:String,id:Int,source:EarSource)->EarTrack?{
        var meta=[String:String]()
        for g in parts(metas,html){let a=attributes(g[0]);if let key=a["property"]{meta[key]=a["content"]}}
        guard meta["og:type"]=="music.song",let canonical=meta["og:url"],let url=URLComponents(string:canonical),
              url.host=="music.163.com",url.path=="/song",url.queryItems?.first(where:{$0.name=="id"})?.value==String(id),
              let name=meta["og:title"]?.trimmingCharacters(in:.whitespacesAndNewlines),!name.isEmpty,
              let artist=meta["og:music:artist"]?.trimmingCharacters(in:.whitespacesAndNewlines),!artist.isEmpty else{return nil}
        return EarTrack(id:id,name:unescape(name),artist:unescape(artist),mood:source.mood,styles:[source.style])
    }
}
final class DailyRecommendations {
    let sources:[EarSource],offline:[EarTrack]
    private let store:UserDefaults,session:URLSession
    private let key="dutycat.music.publicShelf.v1"
    private(set) var shelf:EarShelf
    private var loading=false,retryAt=Date.distantPast
    init(directory:URL,store:UserDefaults){
        func read<T:Decodable>(_ file:String,_ type:T.Type)->T?{
            (try? Data(contentsOf:directory.appendingPathComponent(file))).flatMap{try? JSONDecoder().decode(type,from:$0)}
        }
        sources=read("sources.json",[EarSource].self) ?? [];offline=read("tracks.json",[EarTrack].self) ?? []
        self.store=store;shelf=store.data(forKey:key).flatMap{try? JSONDecoder().decode(EarShelf.self,from:$0)} ?? EarShelf()
        let conf=URLSessionConfiguration.ephemeral;conf.httpShouldSetCookies=false;conf.httpCookieStorage=nil;conf.urlCredentialStorage=nil
        conf.timeoutIntervalForRequest=7;conf.timeoutIntervalForResource=12;conf.httpMaximumConnectionsPerHost=3
        conf.httpAdditionalHeaders=["User-Agent":"Mozilla/5.0","Accept-Language":"zh-CN,zh;q=0.9"]
        session=URLSession(configuration:conf)
    }
    var pool:EarPool{EarPool(sources:sources,offline:offline,shelf:shelf)}
    private static func page(_ path:String,query:[URLQueryItem],session:URLSession) async ->String?{
        var url=URLComponents();url.scheme="https";url.host="music.163.com";url.path=path;url.queryItems=query
        guard let u=url.url,let (data,response)=try? await session.data(from:u),let http=response as? HTTPURLResponse,
              http.statusCode==200,http.url?.host=="music.163.com",data.count<=2_000_000 else{return nil}
        return String(data:data,encoding:.utf8)
    }
    private static func fetch(_ source:EarSource,previous:Int?,session:URLSession) async ->(String,Int,[EarTrack])?{
        let catalog=await page("/discover/playlist/",query:[.init(name:"order",value:"hot"),.init(name:"cat",value:source.category)],session:session)
        let found=catalog.map{CloudMusicPage.playlists($0,terms:source.terms)} ?? []
        let choices=Array(Set(found+source.playlists)),fresh=choices.filter{$0 != previous}.shuffled()
        for id in (fresh + (previous.flatMap{choices.contains($0) ? [$0]:nil} ?? [])).prefix(2){
            guard let list=await page("/playlist",query:[.init(name:"id",value:String(id))],session:session) else{continue}
            var songs=[EarTrack]()
            for n in CloudMusicPage.songs(list).shuffled().prefix(4){
                if let html=await page("/song",query:[.init(name:"id",value:String(n))],session:session),
                   let record=CloudMusicPage.track(html,id:n,source:source){songs.append(record)}
            }
            if !songs.isEmpty{return (source.style,id,songs)}
        };return nil
    }
    func refresh(at now:Date,changed:@escaping()->Void){
        let day=EarDiary.dayKey(now)
        guard !loading,day != shelf.day,now>=retryAt,!sources.isEmpty else{return}
        loading=true
        let old=shelf,available=sources,client=session
        Task{
            var result=EarShelf(day:day,tracks:[],lists:old.lists)
            // Two style readers at a time; a new day's batch is bounded, even offline.
            for start in stride(from:0,to:available.count,by:2){
                await withTaskGroup(of:(String,Int,[EarTrack])?.self){group in
                    for s in available[start..<min(available.count,start+2)]{group.addTask{await Self.fetch(s,previous:old.lists[s.style],session:client)}}
                    for await row in group{if let (style,id,songs)=row{result.lists[style]=id;result.tracks+=songs}}
                }
            }
            let batch=result
            await MainActor.run{
                self.loading=false
                guard EarDiary.dayKey(Date())==day else{self.refresh(at:Date(),changed:changed);return}
                guard !batch.tracks.isEmpty else{self.retryAt=Date().addingTimeInterval(1800);return}
                self.shelf=batch;if let data=try? JSONEncoder().encode(batch){self.store.set(data,forKey:self.key)};changed()
            }
        }
    }
}
