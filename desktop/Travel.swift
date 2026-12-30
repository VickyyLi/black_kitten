import AppKit
import MapKit

// A trip's deadline starts with a confirmed map pin and actual departure.
struct TripClock {
    var randomDelay:(ClosedRange<Double>)->Double = { Double.random(in:$0) }
    enum Event { case none, findRoute, departed(Int), returned(Place?) }
    private enum Phase { case home, waiting(Double), outside(Place,Double,Bool) }
    private var phase:Phase = .home, sleptAt:Double?, usedFullBagWalk=false
    var departure:Double?{if case let .waiting(due)=phase{return due};return nil}
    var returnAt:Double?{if case let .outside(_,due,_)=phase{return due};return nil}
    var away:Bool{returnAt != nil}
    mutating func reset(){phase = .home;usedFullBagWalk=false;sleptAt=nil}
    mutating func pause(_ now:Double){if sleptAt==nil{sleptAt=now}}
    mutating func resume(_ now:Double){
        guard let start=sleptAt else{return};sleptAt=nil
        let elapsed=max(0,now-start)
        switch phase{
        case .waiting(let due):phase = .waiting(due+elapsed)
        case let .outside(place,due,post):phase = .outside(place,due+elapsed,post)
        case .home:break
        }
    }
    mutating func step(_ now:Double,busy:Bool,count:Int,route:Place?)->Event{
        guard sleptAt==nil else{return .none}
        if busy{reset();return .none}
        if count<3{usedFullBagWalk=false}
        switch phase{
        case .home:
            if !usedFullBagWalk{phase = .waiting(now+randomDelay(90...420))}
        case .waiting(let due):
            guard now>=due else{break}
            guard let place=route,let journey=place.journey else{return .findRoute}
            let post=count<3
            if !post{usedFullBagWalk=true}
            phase = .outside(place,now+Double(journey.seconds),post)
            return .departed(journey.band)
        case let .outside(place,due,post):
            guard now>=due else{break}
            phase = .home
            return .returned(post && count<3 ? place:nil)
        }
        return .none
    }
}
struct PostOrigin:Codable{
    let name,kind:String;let latitude,longitude:Double
    var identifiers:[String]?,aliases:[String]?,address:String?
    var siteType:StopKind?,countryCode:String?,locality:String?
}
// Primary and alternate source identifiers handle renames. Small latitude buckets
// also catch legacy records and cross-provider pins without comparing the whole atlas.
struct OriginLedger{
    private struct Mark{
        let point:PostOrigin,names:Set<String>,address:String,providers:Set<String>
        init(_ p:PostOrigin){
            point=p;names=Set(([p.name]+(p.aliases ?? [])).map(InkText.plain).filter{!$0.isEmpty})
            address=p.address.map(InkText.plain) ?? ""
            // A Wikipedia page ID is stable only within its own language edition.
            providers=Set((p.identifiers ?? []).compactMap{id in id.lastIndex(of:":").map{String(id[..<$0])}})
        }
    }
    private var ids=Set<String>(),addresses=Set<String>(),bands=[Int:[Mark]]()
    private func band(_ lat:Double)->Int{Int(floor(lat*100))}
    mutating func add(_ p:PostOrigin){
        let m=Mark(p);ids.formUnion(p.identifiers ?? [])
        if !m.address.isEmpty{for n in m.names{addresses.insert(m.address+"|"+n)}}
        bands[band(p.latitude),default:[]].append(m)
    }
    func contains(_ p:PostOrigin)->Bool{
        if !ids.isDisjoint(with:p.identifiers ?? []){return true}
        let m=Mark(p)
        if !m.address.isEmpty && m.names.contains(where:{addresses.contains(m.address+"|"+$0)}){return true}
        let b=band(p.latitude),q=CLLocation(latitude:p.latitude,longitude:p.longitude)
        for k in (b-1)...(b+1){for other in bands[k] ?? []{
            let d=q.distance(from:CLLocation(latitude:other.point.latitude,longitude:other.point.longitude))
            if d>300{continue}
            let sameName = !m.names.isDisjoint(with:other.names)
            let independentIDs = !m.providers.isDisjoint(with:other.providers)
            let differentAddress = !m.address.isEmpty && !other.address.isEmpty && m.address != other.address
            if sameName && !(independentIDs && differentAddress){return true}
            if d<=60 && !(independentIDs && (!sameName || differentAddress)) && !(differentAddress && !sameName){return true}
        }}
        return false
    }
}
struct Place:Codable{let id,city,country,zone,stamp,icon:String;let notes:[String];var latitude:Double?,longitude:Double?,countryCode:String?,origin:PostOrigin?,visit:PostOrigin?
    var journey:TravelRoute?
    var mapURL:URL?{
        guard let a=origin?.latitude ?? latitude,let b=origin?.longitude ?? longitude else{return nil}
        var c=URLComponents(string:"https://www.google.com/maps/search/")!
        c.queryItems=[URLQueryItem(name:"api",value:"1"),URLQueryItem(name:"query",value:"\(a),\(b)")];return c.url
    }
}
struct Letter:Codable{
    let id:String,note:Int,sent:Date
    var read:Bool,destination:Place?,edition:LetterEdition?
    var shelvedAt:Date?=nil,favorite:Bool?=nil
    var isFavorite:Bool{favorite==true}
    var shelfDeadline:Date?{shelvedAt?.addingTimeInterval(72*3600)}
    var expiresAt:Date?{read && !isFavorite ? shelfDeadline:nil}
}
struct ShelfArchive:Codable{let version:Int,letters:[Letter],retired:InkLedger}
private struct Lookup:Decodable{
    struct Hit:Decodable{let id:Int,name:String,latitude:Double,longitude:Double;let feature_code:String?,country:String?,country_code:String?,timezone:String?,population:Int?}
    let results:[Hit]?
}
enum OriginSearch{
    private struct Nearby:Decodable{
        struct Results:Decodable{
            struct Row:Decodable{let pageid:Int,title:String;let lat,lon,dist:Double}
            let geosearch:[Row]
        }
        let query:Results
    }
    static func pick(_ sites:[PostOrigin],excluding past:OriginLedger)->PostOrigin?{
        let groups=Dictionary(grouping:sites.filter{!past.contains($0)},by:{$0.kind})
        return groups.values.randomElement()?.randomElement()
    }
    private static let mailingTypes:[MKPointOfInterestCategory]=[.postOffice,.museum,.aquarium,.zoo,.nationalPark,.park,.theater]
    private static func mapSite(_ item:MKMapItem,addressCity:String?)->PostOrigin?{
        let mark=item.placemark
        guard let name=item.name,!name.isEmpty,let pt=mark.location,let category=item.pointOfInterestCategory else{return nil}
        let type:StopKind?
        switch category{
        case .postOffice:type = .postOffice;case .park,.nationalPark:type = .park;case .museum:type = .museum
        case .aquarium:type = .aquarium;case .zoo:type = .zoo;case .theater:type = .theater
        default:if #available(macOS 15,*),category == .castle || category == .fortress{type = .historic}else{type=nil}
        }
        var ids=[String]()
        if #available(macOS 15.0, *){ids=([item.identifier].compactMap{$0}+Array(item.alternateIdentifiers)).map{"apple:"+$0.rawValue}}
        let addr=mark.subThoroughfare.flatMap{n in mark.thoroughfare.map{[mark.isoCountryCode ?? "",mark.locality ?? addressCity ?? "",$0,n].joined(separator:" ")}}
        return PostOrigin(name:name,kind:category == .postOffice ? "邮局":"景点",latitude:pt.coordinate.latitude,longitude:pt.coordinate.longitude,identifiers:ids,address:addr,siteType:type,countryCode:mark.isoCountryCode,locality:mark.locality)
    }
    @MainActor static func walk(from office:PostOrigin) async -> [PostOrigin] {
        let q=MKLocalPointsOfInterestRequest(center:CLLocationCoordinate2D(latitude:office.latitude,longitude:office.longitude),radius:1000)
        var types=mailingTypes.filter{$0 != .postOffice}
        if #available(macOS 15,*){types += [.landmark,.castle,.fortress]}
        q.pointOfInterestFilter=MKPointOfInterestFilter(including:types)
        let search=MKLocalSearch(request:q)
        let response=await travelMapResult(seconds:2.5,cancel:{search.cancel()},{try await search.start()})
        return (response?.mapItems ?? []).compactMap{mapSite($0,addressCity:office.locality)}
    }
    @MainActor static func find(in city:TravelCity,from home:CLLocationCoordinate2D,band:Int,excluding past:OriginLedger) async -> (Place,[PostOrigin])? {
        let center=CLLocation(latitude:city.point.latitude,longitude:city.point.longitude)
        let q=MKLocalPointsOfInterestRequest(center:center.coordinate,radius:3000)
        q.pointOfInterestFilter=MKPointOfInterestFilter(including:mailingTypes)
        let search=MKLocalSearch(request:q)
        let response=await travelMapResult(cancel:{search.cancel()},{try await search.start()})
        let sites=(response?.mapItems ?? []).filter{$0.pointOfInterestCategory.map(mailingTypes.contains) ?? false}
            .compactMap{mapSite($0,addressCity:city.name)}.filter{
                $0.countryCode==city.code && CLLocation(latitude:$0.latitude,longitude:$0.longitude).distance(from:center)<=3000
            }
        func destination(_ sites:[PostOrigin])->(Place,[PostOrigin])?{
            func route(_ s:PostOrigin)->TravelRoute?{TravelRoute(from:home,to:.init(latitude:s.latitude,longitude:s.longitude),band:band)}
            guard let site=pick(sites.filter{route($0) != nil},excluding:past),let journey=route(site) else{return nil}
            let p=Place(id:city.id,city:site.locality ?? city.name,country:city.country,zone:city.zone,stamp:"旅行爪印",icon:"🐾",notes:[],
                        latitude:site.latitude,longitude:site.longitude,countryCode:city.code,origin:site,journey:journey)
            return (p,sites)
        }
        if let found=destination(sites){return found}
        guard !Task.isCancelled else{return nil}
        let articles=await nearbyArticles(lat:city.point.latitude,lon:city.point.longitude,city:city.name)
        return destination(articles)
    }
    private static func nearbyArticles(lat:Double,lon:Double,city:String) async -> [PostOrigin]{
        var u=URLComponents(string:"https://en.wikipedia.org/w/api.php")!
        u.queryItems=[("action","query"),("format","json"),("list","geosearch"),("gscoord","\(lat)|\(lon)"),("gsradius","3000"),("gslimit","100")].map{URLQueryItem(name:$0.0,value:$0.1)}
        var req=URLRequest(url:u.url!);req.timeoutInterval=12
        guard let (data,response)=try? await URLSession.shared.data(for:req),(response as? HTTPURLResponse)?.statusCode==200,
              let rows=(try? JSONDecoder().decode(Nearby.self,from:data))?.query.geosearch else{return []}
        return rows.compactMap{r->PostOrigin? in
                let n=r.title.lowercased()
                guard r.dist<=3000,abs(r.lat)<=90,abs(r.lon)<=180,
                      n.range(of:#"\b(battle|siege|attack|bombing|shooting|fire|massacre|district|station|election|protest|list|former|demolished|closed)\b"#,options:.regularExpression)==nil else{return nil}
                let office=n.range(of:#"\bpost office\b"#,options:.regularExpression) != nil
                guard office || n.range(of:#"\b(museum|gallery|cathedral|shrine|temple|castle|palace|botanical gardens?|aquarium|zoo|national park)\b"#,options:.regularExpression) != nil else{return nil}
                let aliases=[", "+city," ("+city+")"].filter{r.title.hasSuffix($0)}.map{String(r.title.dropLast($0.count))}
                return PostOrigin(name:r.title,kind:office ? "邮局":"景点",latitude:r.lat,longitude:r.lon,identifiers:["wikipedia:en:"+String(r.pageid)],aliases:aliases,siteType:office ? .postOffice:StopKind.article(r.title))
        }
    }
    private static func cities() async -> [TravelCity] {
        let abc="abcdefghijklmnopqrstuvwxyz",consonants="bcdfghjklmnpqrstvwxyz",vowels="aeiou"
        let pools=Int.random(in:0..<5)==0 ? [abc,abc,abc]:[consonants,vowels,consonants]
        let fragment=String(pools.map{$0.randomElement()!})
        let url=URL(string:"https://geocoding-api.open-meteo.com/v1/search?name="+fragment+"&count=100&language=zh&format=json")!
        var req=URLRequest(url:url);req.timeoutInterval=9
        guard let (data,response)=try? await URLSession.shared.data(for:req),(response as? HTTPURLResponse)?.statusCode==200,
              let hits=(try? JSONDecoder().decode(Lookup.self,from:data))?.results else{return []}
        return hits.compactMap{h in
            let code=h.feature_code ?? "",pin=CLLocationCoordinate2D(latitude:h.latitude,longitude:h.longitude)
            guard ["PPL","PPLC","PPLA","PPLA2","PPLA3","PPLA4"].contains(code),
                  (h.population ?? 0)>=10000 || code=="PPLC" || code=="PPLA",
                  !h.name.isEmpty,CLLocationCoordinate2DIsValid(pin),let country=h.country,let zone=h.timezone,let region=h.country_code else{return nil}
            return TravelCity(id:"geo-"+String(h.id),name:h.name,country:country,code:region,zone:zone,point:pin)
        }
    }
    @MainActor static func journey(from home:TravelCity,band:Int,excluding past:OriginLedger) async -> (Place,[PostOrigin])?{
        let target=TravelRoute.randomTarget(from:home.point,band:band)
        var attempts=3
        if band==5 && Int.random(in:0..<6)==0{
            let opposite=home.otherSide()
            if let site=opposite.origin,!past.contains(site){return (opposite,[])}
            attempts-=1
        }
        if band==0 {
            // Always keep a lookup at the public city centre for the last attempt.
            for pin in [target,TravelRoute.randomTarget(from:home.point,band:0)]{
                guard !Task.isCancelled else{return nil}
                if let city=await TravelCity.lookup(at:pin,cityCenter:false),
                   let stop=await find(in:city,from:home.point,band:band,excluding:past){return stop}
            }
            guard !Task.isCancelled else{return nil}
            return await find(in:home,from:home.point,band:band,excluding:past)
        }
        let catalog=await cities()
        let nearby=catalog.filter{TravelRoute(from:home.point,to:$0.point,band:band) != nil}
            .sorted{TravelRoute.distance($0.point,target)<TravelRoute.distance($1.point,target)}
        for candidate in nearby.prefix(attempts-1){
            guard !Task.isCancelled else{return nil}
            if let stop=await find(in:candidate,from:home.point,band:band,excluding:past){return stop}
        }
        guard !Task.isCancelled,let city=await TravelCity.lookup(at:target,cityCenter:false) else{return nil}
        return await find(in:city,from:home.point,band:band,excluding:past)
    }
}
final class Mailbag{
    let dir:URL,places:[Place],store:UserDefaults
    private(set) var letters=[Letter]()
    private(set) var unreadCount=0,archiveProblem=false
    static let key="dutycat.postcards.v3",previousKey="dutycat.postcards.v2",legacyKey="dutycat.postcards.v1"
    private let writer:LetterWriter?
    private var past=InkHistory(),retired=InkLedger(),shelfOrigins=OriginLedger()
    private var nextExpiry:Date?,shelfAlarm:Timer?
    var shelfChanged:(()->Void)?
    private var intent:LetterIntent?,pending:Letter?,retryWriting=0.0
    private static let legacySlips=[
        "本来夹了朵花，合信封时打了个喷嚏。现在寄给你的是花香。",
        "回程票压在爪子底下。另一只爪子，空着给你牵。",
        "给邮票舔了一下，没贴直。又舔了一下，更歪了。",
        "带了块很像月亮的小石头。太沉了，给你画个圈：○",
        "邮递员问我寄给谁。我在桌角的形状上，认真画了一个你。",
        "这行字是头顶那只写的。我只负责踮脚。——小黑"
    ]
    private let bands:TravelBands
    private(set) var nextStop:Place?, retryAt=0.0
    private var arrival:Place?, scoutID:UUID?, scouting:Task<Void,Never>?, locator:TravelCityLocator?
    @MainActor func cancelScout(){
        scoutID=nil;scouting?.cancel();scouting=nil;locator?.cancel();locator=nil;nextStop=nil
    }
    @MainActor func scout(){
        guard !archiveProblem,let writer=writer,arrival==nil,nextStop==nil,scoutID==nil,
              ProcessInfo.processInfo.systemUptime>=retryAt else{return}
        expireDue()
        let id=UUID(),fix=TravelCityLocator(),band=bands.next()
        scoutID=id;locator=fix
        scouting=Task{ @MainActor [weak self] in
            guard let self=self else{return}
            defer{if self.scoutID==id{self.scoutID=nil;self.locator=nil;self.scouting=nil}}
            let home=await fix.currentCity()
            guard self.scoutID==id,!Task.isCancelled else{return}
            guard let home=home else{self.deferBand(band);return}
            let found=await OriginSearch.journey(from:home,band:band,excluding:self.shelfOrigins)
            guard self.scoutID==id,!Task.isCancelled else{return}
            guard var (place,peers)=found,let site=place.origin else{self.deferBand(band);return}
            place.visit=writer.atlas.nearby(place,among:peers)
            if place.visit==nil,writer.atlas.canLookAround(place){
                peers=await OriginSearch.walk(from:site)
                place.visit=writer.atlas.nearby(place,among:peers)
            }
            guard self.scoutID==id,!Task.isCancelled else{return}
            guard !self.shelfOrigins.contains(site) else{self.deferBand(band);return}
            self.nextStop=place
        }
    }
    private func deferBand(_ band:Int){
        bands.finish(band,departed:false);retryAt=ProcessInfo.processInfo.systemUptime+60
    }
    func departed(_ band:Int){bands.finish(band,departed:true);nextStop=nil}
    func arrived(_ place:Place){
        guard arrival==nil,unreadCount<3,let site=place.origin,!shelfOrigins.contains(site) else{return}
        arrival=place
    }
    init(dir:URL,store:UserDefaults){
        self.dir=dir;self.store=store;self.bands=TravelBands(store:store)
        places=(try? JSONDecoder().decode([Place].self,from:Data(contentsOf:dir.appendingPathComponent("places.json")))) ?? []
        writer=LetterWriter(dir:dir)
        do{
            let now=Date(),decoder=JSONDecoder()
            var needsSave=false
            if let raw=store.object(forKey:Self.key){
                guard let data=raw as? Data else{throw CocoaError(.coderReadCorrupt)}
                let archive=try decoder.decode(ShelfArchive.self,from:data)
                guard archive.version==3 else{throw CocoaError(.coderReadCorrupt)}
                letters=archive.letters;retired=archive.retired
            }else if let raw=store.object(forKey:Self.previousKey){
                guard let data=raw as? Data else{throw CocoaError(.coderReadCorrupt)}
                letters=try decoder.decode([Letter].self,from:data);needsSave=true
            }else if let raw=store.object(forKey:Self.legacyKey){
                guard let data=raw as? Data else{throw CocoaError(.coderReadCorrupt)}
                letters=try decoder.decode([Letter].self,from:data)
                for i in letters.indices{
                    let l=letters[i]
                    guard let p=l.destination ?? places.first(where:{$0.id==l.id}),p.notes.indices.contains(l.note) else{throw CocoaError(.coderReadCorrupt)}
                    letters[i].destination=p
                    letters[i].edition=LetterEdition(version:2,uid:UUID(),body:p.notes[l.note],insert:.folded(Self.legacySlips[i % Self.legacySlips.count]),storyKey:nil,paperKey:nil,hook:nil,parent:nil)
                }
                needsSave=true
            }
            guard letters.allSatisfy({l in l.edition?.version==2 && !(l.edition?.body.isEmpty ?? true) && destination(l) != nil}),
                  Set(letters.compactMap{$0.edition?.uid}).count==letters.count else{throw CocoaError(.coderReadCorrupt)}
            // Old read flags don't say WHEN the letter was read. Start a full grace period once.
            for i in letters.indices where letters[i].read && letters[i].shelvedAt==nil{letters[i].shelvedAt=now;needsSave=true}
            if needsSave && !write(letters,retired){throw CocoaError(.fileWriteUnknown)}
            // Only the verified canonical copy can authorize retiring superseded plaintext stores.
            let obsolete=[Self.previousKey,Self.legacyKey].filter{store.object(forKey:$0) != nil}
            if !obsolete.isEmpty,store.data(forKey:Self.key) != nil{
                for k in obsolete{store.removeObject(forKey:k)};_=store.synchronize()
            }
            rebuildInk();reindexShelf();syncShelfClock()
        }catch{archiveProblem=true;NSLog("小黑邮局：未能读取或迁移来信，已保留原存档。")}
    }
    deinit{shelfAlarm?.invalidate()}
    private func destination(_ l:Letter)->Place?{l.destination ?? places.first{$0.id==l.id}}
    private func write(_ rows:[Letter],_ ink:InkLedger)->Bool{
        guard let bytes=try? JSONEncoder().encode(ShelfArchive(version:3,letters:rows,retired:ink)) else{return false}
        let before=store.data(forKey:Self.key);store.set(bytes,forKey:Self.key)
        if store.synchronize() && store.data(forKey:Self.key)==bytes{return true}
        if let before=before{store.set(before,forKey:Self.key)}else{store.removeObject(forKey:Self.key)}
        _=store.synchronize();return false
    }
    private func rebuildInk(){
        past=InkHistory(retired:retired)
        for l in letters{if let ed=l.edition,let p=destination(l){past.remember(ed,at:p)}}
    }
    private func clearArrival(){arrival=nil;pending=nil;intent=nil;retryWriting=0}
    private func reindexShelf(){
        shelfOrigins=OriginLedger();nextExpiry=nil;unreadCount=0
        for l in letters{
            guard l.read else{unreadCount+=1;continue}
            if let site=destination(l)?.origin{shelfOrigins.add(site)}
            if let due=l.expiresAt{nextExpiry=min(nextExpiry ?? due,due)}
        }
        if let p=nextStop,let s=p.origin,shelfOrigins.contains(s){
            nextStop=nil;if let band=p.journey?.band{deferBand(band)}
        }
        if let s=arrival?.origin,shelfOrigins.contains(s){clearArrival()}
        if let choice=intent,let parent=choice.parent,!letters.contains(where:{$0.edition?.uid==parent && $0.read}){
            intent=LetterIntent(hasSlip:choice.hasSlip,parent:nil,hook:nil);pending=nil
        }
    }
    private func armShelfAlarm(_ fire:Date?){
        shelfAlarm?.invalidate();shelfAlarm=nil
        guard let fire=fire,!archiveProblem else{return}
        let alarm=Timer(fire:fire,interval:0,repeats:false){[weak self] _ in self?.syncShelfClock()}
        shelfAlarm=alarm;RunLoop.main.add(alarm,forMode:.common)
    }
    func syncShelfClock(){
        let now=Date()
        if let due=nextExpiry,due<=now{_=expireDue(at:now)}else{armShelfAlarm(nextExpiry)}
    }
    @discardableResult func expireDue(at now:Date=Date())->Bool{
        guard !archiveProblem,let due=nextExpiry,due<=now else{return false}
        return updateShelf(letters,at:now)
    }
    private func updateShelf(_ rows:[Letter],at now:Date)->Bool{
        var kept=[Letter](),ink=retired
        for l in rows{
            if let due=l.expiresAt,due<=now,let ed=l.edition,let p=destination(l){ink.remember(ed,at:p)}
            else{kept.append(l)}
        }
        // Removing the contents and remembering their fingerprints is one durable change.
        guard write(kept,ink) else{
            if let due=nextExpiry,due<=now{armShelfAlarm(Date().addingTimeInterval(60))}
            return false
        }
        letters=kept;retired=ink
        if kept.count != rows.count{rebuildInk()}
        reindexShelf();armShelfAlarm(nextExpiry);shelfChanged?();return true
    }
    func read(_ i:Int){
        guard !archiveProblem,letters.indices.contains(i),!letters[i].read else{return}
        let now=Date();var v=letters;v[i].read=true;v[i].shelvedAt=now;_=updateShelf(v,at:now)
    }
    @discardableResult func setFavorite(_ favorite:Bool,for uid:UUID)->Bool{
        let now=Date()
        guard !archiveProblem,let i=letters.firstIndex(where:{$0.edition?.uid==uid && $0.read}) else{return false}
        if let due=letters[i].expiresAt,due<=now{expireDue(at:now);return false}
        guard letters[i].isFavorite != favorite else{return true}
        var v=letters;v[i].favorite=favorite ? true:nil;return updateShelf(v,at:now)
    }
    func outingPlace()->Place? {
        expireDue()
        let visited=Set(letters.map{$0.id})
        return places.filter{!visited.contains($0.id)}.randomElement()
    }
    func bringPostcard(from place:Place)->Bool {
        guard !archiveProblem,unreadCount<3,let i=place.notes.indices.randomElement() else{return false}
        let edition=LetterEdition(version:2,uid:UUID(),body:place.notes[i],insert:.empty,
                                  storyKey:nil,paperKey:nil,hook:nil,parent:nil)
        return append(Letter(id:place.id,note:i,sent:Date(),read:false,destination:place,edition:edition))
    }
    private func append(_ letter:Letter)->Bool {
        guard let edition=letter.edition,let place=letter.destination else{return false}
        let updated=letters+[letter]
        guard write(updated,retired) else{return false}
        letters=updated;unreadCount+=1;past.remember(edition,at:place)
        return true
    }
    func deliver()->Bool{
        guard let place=arrival else{return false}
        expireDue()
        guard !archiveProblem,unreadCount<3,let writer=writer,let site=place.origin,!shelfOrigins.contains(site) else{clearArrival();return false}
        let now=ProcessInfo.processInfo.systemUptime
        guard now>=retryWriting else{return false}
        if pending==nil{
            var rng=SystemRandomNumberGenerator()
            let choice=intent ?? LetterIntent.choose(from:letters,history:past,using:&rng);intent=choice
            guard let edition=writer.seal(at:place,intent:choice,past:past,using:&rng) else{retryWriting=now+3;return false}
            pending=Letter(id:place.id,note:0,sent:Date(),read:false,destination:place,edition:edition)
        }
        guard let letter=pending,append(letter) else{retryWriting=now+3;return false}
        clearArrival();return true
    }
}
final class BagButton:NSButton{
    enum Style:String,CaseIterable {
        case bunny,frog
        var title:String{self == .bunny ? "蜜桃兔兔包":"薄荷蛙邮差包"}
    }
    override var isFlipped:Bool{true}
    var unread=false, count=0,bounce=0.0
    var style=Style(rawValue:UserDefaults.standard.string(forKey:"dutycat.bagStyle") ?? "") ?? .bunny
    private static let art:[String:NSImage]={
        var images=[String:NSImage]()
        for name in ["bunny","frog","letter","card"] {
            if let url=Bundle.main.url(forResource:name,withExtension:"svg",subdirectory:"Bags"){
                images[name]=NSImage(contentsOf:url)
            }
        }
        return images
    }()
    func installStyleMenu(){
        let choices=NSMenu()
        for option in Style.allCases {
            let item=choices.addItem(withTitle:option.title,action:#selector(selectStyle(_:)),keyEquivalent:"")
            item.target=self;item.representedObject=option.rawValue;item.state=option==style ? .on:.off
        }
        menu=choices
    }
    @objc func selectStyle(_ item:NSMenuItem){
        guard let name=item.representedObject as? String,let next=Style(rawValue:name) else{return}
        style=next;UserDefaults.standard.set(name,forKey:"dutycat.bagStyle")
        menu?.items.forEach{$0.state=$0===item ? .on:.off};needsDisplay=true
    }
    override func rightMouseDown(with event:NSEvent){if let choices=menu{NSMenu.popUpContextMenu(choices,with:event,for:self)}}
    override func draw(_ rect:NSRect){
        NSGraphicsContext.saveGraphicsState();defer{NSGraphicsContext.restoreGraphicsState()}
        let scale=min(bounds.width/64,(bounds.height-2)/64),tr=NSAffineTransform()
        tr.translateX(by:bounds.midX-32*scale,yBy:bounds.height-64*scale-CGFloat(1.8*sin(bounce * .pi)))
        tr.scaleX(by:scale,yBy:scale);tr.concat()
        func image(_ name:String,_ r:NSRect){Self.art[name]?.draw(in:r,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)}
        for depth in (0..<min(count,3)).reversed(){
            NSGraphicsContext.saveGraphicsState()
            let pose=NSAffineTransform(),d=CGFloat(depth)
            pose.translateX(by:23-6.5*d,yBy:(unread ? 12:17)-4*d);pose.rotate(byDegrees:-11+13*d);pose.concat()
            image(depth==1 ? "card":"letter",NSRect(x:0,y:0,width:33,height:22));NSGraphicsContext.restoreGraphicsState()
        }
        let loaded=count>0
        image(style.rawValue,NSRect(x:loaded ? -1:0,y:loaded ? 3:0,width:loaded ? 66:64,height:loaded ? 61:64))
    }
}
// The slip is tucked into the UI, never into a saved letter's text.
private final class PencilSlip:NSButton{
    let words:String
    init(_ words:String){
        self.words=words;super.init(frame:NSRect(x:18,y:78,width:280,height:86))
        isBordered=false;title="";toolTip="轻点，把小纸条折回邮戳下面"
        setAccessibilityLabel("邮戳里的附言："+words+"。点按收起")
    }
    required init?(coder:NSCoder){fatalError()}
    override var isFlipped:Bool{true}
    override func draw(_ rect:NSRect){
        let paper=NSBezierPath();paper.move(to:NSPoint(x:3,y:5));paper.line(to:NSPoint(x:259,y:2))
        paper.line(to:NSPoint(x:277,y:17));paper.line(to:NSPoint(x:274,y:82));paper.line(to:NSPoint(x:5,y:84));paper.close()
        col(isHighlighted ? 0xf0e4c8:0xfff9e9).setFill();paper.fill();col(0xc7b696).setStroke();paper.lineWidth=1;paper.stroke()
        let corner=NSBezierPath();corner.move(to:NSPoint(x:259,y:2));corner.line(to:NSPoint(x:258,y:18));corner.line(to:NSPoint(x:277,y:17))
        col(0xe8d8b5).setFill();corner.fill();corner.stroke()
        let rules=NSBezierPath();for y in [51,72]{rules.move(to:NSPoint(x:15,y:y));rules.line(to:NSPoint(x:263,y:y-1))}
        col(0xe9e2cf).setStroke();rules.lineWidth=0.6;rules.stroke()
        ("铅笔附言  ·  小黑" as NSString).draw(at:NSPoint(x:14,y:10),withAttributes:[.font:NSFont.systemFont(ofSize:10,weight:.medium),.foregroundColor:col(0x7a8067)])
        (words as NSString).draw(with:NSRect(x:14,y:29,width:248,height:51),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:[.font:NSFont(name:"Kaiti SC",size:15) ?? .systemFont(ofSize:14),.foregroundColor:col(0x534e43)])
    }
}
final class Album:NSViewController{
    struct Postmarks:Decodable{let motifs,countries,names:[String:String]}
    lazy var marks:Postmarks?=(try? Data(contentsOf:bag.dir.appendingPathComponent("postmarks.json"))).flatMap{try? JSONDecoder().decode(Postmarks.self,from:$0)}
    func postmark(_ place:Place,_ frame:NSRect){
        let local=bag.places.first{$0.id==place.id || ($0.city==place.city && $0.country==place.country)}
        let locale=Locale(identifier:"zh_CN")
        let code=place.countryCode ?? marks?.names[place.country] ?? Locale.Region.isoRegions.first{locale.localizedString(forRegionCode:$0.identifier)==place.country}?.identifier
        let path=local.flatMap{marks?.motifs[$0.id]} ?? code.flatMap{marks?.countries[$0]} ?? "M8 21h26M21 8q-12 13 0 26q12-13 0-26z M10 14q11 4 22 0m-22 14q11-4 22 0"
        let svg="<svg xmlns='http://www.w3.org/2000/svg' width='84' height='84' viewBox='0 0 42 42'><g fill='none' stroke='#936c56' stroke-width='1.4' stroke-linecap='round' stroke-linejoin='round'><circle cx='21' cy='21' r='20'/><circle cx='21' cy='21' r='17'/><path d='"+path+"'/></g></svg>"
        let im=NSImageView(frame:frame);im.image=NSImage(data:Data(svg.utf8));im.imageScaling = .scaleProportionallyUpOrDown;view.addSubview(im)
    }
    let bag:Mailbag;var index=0,back=false;var closeAlbum:(()->Void)?
    var sizeChanged:((NSSize)->Void)?
    var history=false,station:String?,sheet=0
    private var selectedUID:UUID?,pencilUID:UUID?
    var selected:Int?{
        get{selectedUID.flatMap{uid in bag.letters.firstIndex(where:{$0.edition?.uid==uid})}}
        set{selectedUID=newValue.flatMap{i in bag.letters.indices.contains(i) ? bag.letters[i].edition?.uid:nil}}
    }
    private struct ReadingPosition{let uid:UUID,history:Bool,station:String?,sheet:Int,back:Bool,pencil:Bool}
    private var returnTo:ReadingPosition?
    var pages:[Int]{
        let current=selected
        if returnTo != nil{return current.map{[$0]} ?? []}
        return bag.letters.indices.filter{let l=bag.letters[$0];return (l.read==history || $0==current) && (!history || l.id==station)}
    }
    init(_ bag:Mailbag){self.bag=bag;super.init(nibName:nil,bundle:nil)}
    required init?(coder:NSCoder){fatalError()}
    override func loadView(){view=NSView(frame:NSRect(x:0,y:0,width:316,height:252));view.wantsLayer=true;view.layer?.backgroundColor=col(0xfff5dc).cgColor}
    private lazy var pageWidth=view.widthAnchor.constraint(equalToConstant:316)
    private lazy var pageHeight=view.heightAnchor.constraint(equalToConstant:252)
    private func fitPage(_ width:Int,_ height:Int){
        let size=NSSize(width:width,height:height)
        // The host recalculates its fitting size after navigation. Its constraints
        // and the popover must both describe the new page on that layout pass.
        view.translatesAutoresizingMaskIntoConstraints=false
        pageWidth.constant=size.width;pageHeight.constant=size.height
        if !pageWidth.isActive{NSLayoutConstraint.activate([pageWidth,pageHeight])}
        if preferredContentSize != size{preferredContentSize=size}
        if view.frame.size != size{view.setFrameSize(size)}
        sizeChanged?(size)
    }
    func open(history:Bool=false){bag.expireDue();self.history=history;returnTo=nil;station=nil;sheet=0;selected=nil;if !history{selected=pages.first};back=false;render()}
    func text(_ str:String,_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ size:CGFloat,bold:Bool=false){
        let t=NSTextField(wrappingLabelWithString:str);t.frame=NSRect(x:x,y:y,width:w,height:h);t.textColor=col(0x3c4d46);t.font = bold ? .boldSystemFont(ofSize:size):.systemFont(ofSize:size);view.addSubview(t)
    }
    func button(_ str:String,_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ action:Selector,plain:Bool=false)->NSButton{
        let b=NSButton(title:str,target:self,action:action);b.frame=NSRect(x:x,y:y,width:w,height:h);b.isBordered=false;b.attributedTitle=NSAttributedString(string:str,attributes:[.font:NSFont.systemFont(ofSize:14,weight:.medium),.foregroundColor:col(0x455e55)])
        if !plain{b.wantsLayer=true;b.layer?.backgroundColor=col(0xe6e6c9).cgColor;b.layer?.cornerRadius=7}
        view.addSubview(b);return b
    }
    private func favoriteButton(_ l:Letter,_ x:Int,_ y:Int,compact:Bool){
        guard l.read,let uid=l.edition?.uid else{return}
        let mark=l.isFavorite ? "★":"☆",title=compact ? mark:mark+(l.isFavorite ? " 已收藏":" 收藏")
        let b=button(title,x,y,compact ? 34:84,compact ? 23:26,#selector(favorite(_:)),plain:true)
        b.identifier=NSUserInterfaceItemIdentifier(uid.uuidString)
        b.attributedTitle=NSAttributedString(string:title,attributes:[.font:NSFont.systemFont(ofSize:compact ? 18:13,weight:.semibold),.foregroundColor:col(l.isFavorite ? 0x9c6020:0x626c59)])
        let fmt=DateFormatter();fmt.locale=Locale(identifier:"zh_CN");fmt.dateFormat="M月d日 HH:mm"
        let until=l.shelfDeadline.map{fmt.string(from:$0)} ?? ""
        b.toolTip=l.isFavorite ? "已收藏，永久保留。点击可取消收藏。":"收藏这封信，永久保留。未收藏将于"+until+"到期。"
        b.setAccessibilityLabel(l.isFavorite ? "取消收藏这封信":"收藏这封信");b.setAccessibilityValue(l.isFavorite ? "已收藏":"未收藏")
    }
    @objc private func favorite(_ b:NSButton){
        guard let uid=b.identifier.flatMap({UUID(uuidString:$0.rawValue)}),let l=bag.letters.first(where:{$0.edition?.uid==uid && $0.read}) else{return}
        if l.isFavorite,let due=l.shelfDeadline,due<=Date(){
            let ask=NSAlert();ask.messageText="取消收藏并删除这封信？";ask.informativeText="这封信入架已满三天。保留星标就能继续留在书架上。"
            let keep=ask.addButton(withTitle:"保留收藏");keep.keyEquivalent="\r"
            ask.addButton(withTitle:"取消收藏并删除")
            guard ask.runModal() == .alertSecondButtonReturn else{return}
        }
        _=bag.setFavorite(!l.isFavorite,for:uid);render()
    }
    // Expiry can change array offsets while a card, its insert or its parent is open.
    private func restore(_ mark:ReadingPosition,at i:Int){
        returnTo=nil;history=mark.history;station=mark.station;sheet=mark.sheet;selected=i;back=mark.back
        pencilUID=mark.pencil ? mark.uid:nil
    }
    private func reconcileSelection(){
        if let mark=returnTo,!bag.letters.contains(where:{$0.edition?.uid==mark.uid}){
            returnTo=nil
            if let i=selected{history=true;station=bag.letters[i].id}
        }
        if selectedUID != nil && selected==nil{
            if let mark=returnTo,let i=bag.letters.firstIndex(where:{$0.edition?.uid==mark.uid}){restore(mark,at:i)}
            else{returnTo=nil;selected=nil;station=nil;back=false;pencilUID=nil}
        }
    }
    func render(){
        reconcileSelection()
        view.subviews.forEach{$0.removeFromSuperview()}
        if !back{pencilUID=nil}
        let overview=history && station==nil && returnTo==nil
        let parentID=back ? selected.flatMap{bag.letters[$0].edition?.parent}:nil
        let parent=parentID.flatMap{uid in bag.letters.first{$0.edition?.uid==uid && $0.read}}
        let footnote=returnTo != nil || parent != nil
        if overview && !bag.archiveProblem{renderStations();return}
        fitPage(316,footnote ? 276:252)
        if bag.archiveProblem{text("旧信还在，暂时读不到存档。",23,125,282,30,16,bold:true);_=button("×",278,220,26,24,#selector(closeIt),plain:true);return}
        if returnTo != nil{text("小黑邮局   /   前一封来信",16,221,230,21,13,bold:true)}
        else if history{_=button("‹ 旅行足迹",12,218,95,27,#selector(toStations),plain:true)}
        else{text("小黑邮局   /   未读来信",16,221,220,21,13,bold:true)}
        _=button("×",278,220,26,24,#selector(closeIt),plain:true)
        let items=pages
        guard let current=selected ?? items.first,let position=items.firstIndex(of:current) else{text("✉",136,124,64,45,34);text(history ? "读过的信，会好好收在这里。":"点「出游」，小黑会带回明信片。",28,75,270,28,15);return}
        selected=current;index=position
        let l=bag.letters[current];guard let edition=l.edition,let place=l.destination ?? bag.places.first(where:{$0.id==l.id}) else{return}
        favoriteButton(l,187,218,compact:false)
        let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.timeZone=TimeZone(identifier:place.zone);f.dateFormat="yyyy.MM.dd"
        if !back {
            let image=NSImageView(frame:NSRect(x:16,y:76,width:284,height:140));image.imageScaling = .scaleAxesIndependently
            if let lat=place.latitude,let lon=place.longitude{
                let sky=NSBox(frame:image.frame);sky.boxType = .custom;sky.fillColor=col(0xdce9dc);sky.borderColor=col(0xa9bca9);view.addSubview(sky)
                text("小 黑 航 空   /   PAR AVION",32,180,218,24,12,bold:true)
                text(place.city,30,115,243,55,25,bold:true)
                if let origin=place.origin{text("寄自 · "+origin.name,30,78,175,43,12,bold:true);view.subviews.last?.toolTip=place.journey.map{origin.name+" · "+$0.hint} ?? origin.name}
                else{text(String(format:"%.2f° %@   ·   %.2f° %@",abs(lat),lat<0 ? "S":"N",abs(lon),lon<0 ? "W":"E"),30,84,174,27,12)}
                text("🐾",252,172,46,38,25)
            }else{image.image=NSImage(contentsOf:bag.dir.appendingPathComponent(place.id+".svg"));view.addSubview(image)}
            text(place.country.isEmpty ? place.city:place.city+" · "+place.country,16,47,200,24,16,bold:true);text(f.string(from:l.sent),211,48,92,21,12)
        }else{
            text("寄给桌边的你：",17,179,190,28,16,bold:true)
            postmark(place,NSRect(x:248,y:163,width:52,height:52))
            if pencilUID != edition.uid{text(edition.body,22,78,267,79,15)}
            if let origin=place.origin{text("小黑寄自 · "+origin.name,22,46,274,31,12);view.subviews.last?.toolTip=origin.name}
            else{text("—— 小黑   /   "+place.city,135,47,165,25,13)}
        }
        let flip=button("",15,45,285,171,#selector(turn),plain:true);flip.setAccessibilityLabel(back ? "翻到风景面":"翻开读信")
        if back,let words=edition.insert.text{
            let stamp=button("",247,163,54,52,#selector(liftStamp),plain:true)
            stamp.toolTip="邮戳的边缘翘起了一点";stamp.setAccessibilityLabel("掀一掀邮戳")
            if pencilUID==edition.uid{
                let slip=PencilSlip(words)
                slip.target=self;slip.action=#selector(liftStamp);view.addSubview(slip)
            }
        }
        if !back && place.mapURL != nil{let map=button("看地图 ↗",209,83,78,24,#selector(mapIt));map.toolTip=place.journey?.hint}
        if footnote{
            for v in view.subviews{v.setFrameOrigin(NSPoint(x:v.frame.minX,y:v.frame.minY+24))}
            if returnTo != nil{_=button("↩ 回到续信",15,43,285,23,#selector(resumeSequel),plain:true)}
            else if let old=parent{_=button("接上回 · "+(old.destination?.city ?? "前信"),15,43,285,23,#selector(openParent),plain:true)}
        }
        let prev=button("‹",15,9,36,27,#selector(older));prev.isEnabled=index>0
        text("\(index+1) / \(items.count)",57,11,65,20,13)
        _=button(back ? "看风景":"翻开读信",129,8,113,29,#selector(turn))
        let nxt=button("›",257,9,40,27,#selector(newer));nxt.isEnabled=index+1<items.count
    }
    func renderStations(){
        let groups=Dictionary(grouping:bag.letters.indices.filter{bag.letters[$0].read},by:{bag.letters[$0].id})
        let stops=groups.values.compactMap{$0.last}.sorted{bag.letters[$0].sent>bag.letters[$1].sent}
        let total=max(1,(stops.count+5)/6);sheet=min(sheet,total-1)
        // Keep all pages of a multi-page atlas the same size, even its last page.
        let cells=min(6,max(1,stops.count)),columns=min(3,cells),rows=(cells+columns-1)/columns
        let tileWidth=columns==1 ? 280:190, width=36+columns*tileWidth+(columns-1)*8
        let height=76+rows*96+(rows-1)*8+(total>1 ? 50:18)
        fitPage(width,height)
        text("来信入架留三天   ·   ★ 收藏永久保留",18,height-29,width-70,16,10,bold:true)
        text("小黑的旅行足迹",16,height-68,width-138,33,22,bold:true)
        shelfLine("架上 \(stops.count) 站",width-132,height-61,114,21,13,align:.right)
        _=button("×",width-44,height-38,28,30,#selector(closeIt),plain:true)
        if stops.isEmpty{
            text("书架暂时空着。",18,69,width-36,28,18,bold:true)
            text("读完的新信会放到这里。点亮星星，就能一直留着。",18,24,width-36,39,13)
        }
        for (slot,i) in stops.dropFirst(sheet*6).prefix(6).enumerated(){
            let l=bag.letters[i];guard let p=l.destination ?? bag.places.first(where:{$0.id==l.id}) else{continue}
            let x=18+slot%columns*(tileWidth+8),y=height-76-96-slot/columns*104
            let panel=NSBox(frame:NSRect(x:x,y:y,width:tileWidth,height:96));panel.boxType = .custom;panel.fillColor=col([0xe0eadb,0xf5dfc8,0xdce8e9,0xece1cf,0xe1e8d3,0xecdccf][slot]);panel.borderColor=col(0xc4c6ad);panel.cornerRadius=8;view.addSubview(panel)
            let date=DateFormatter();date.dateFormat="yyyy.MM.dd";date.timeZone=TimeZone(identifier:p.zone)
            shelfLine("邮戳  "+date.string(from:l.sent),x+12,y+66,tileWidth-63,17,10)
            shelfLine(p.city,x+12,y+32,tileWidth-70,24,18,bold:true)
            postmark(p,NSRect(x:x+tileWidth-52,y:y+29,width:42,height:42))
            let members=groups[l.id] ?? [i],stars=members.filter{bag.letters[$0].isFavorite}.count
            let caption=p.country+"  ·  "+String(members.count)+" 封"
            shelfLine(caption,x+12,y+8,tileWidth-24,19,12)
            let tile=button("",x,y,tileWidth,96,#selector(enterStation(_:)),plain:true)
            tile.identifier=l.edition.map{NSUserInterfaceItemIdentifier($0.uid.uuidString)}
            tile.setAccessibilityLabel("查看"+p.city+"的来信");tile.toolTip=p.city+" · "+caption
            if members.count==1{favoriteButton(l,x+tileWidth-45,y+71,compact:true)}
            else{
                let group=button((stars>0 ? "★ ":"☆ ")+String(stars),x+tileWidth-52,y+71,45,23,#selector(enterStation(_:)),plain:true)
                group.identifier=tile.identifier;group.toolTip="已收藏 \(stars)/\(members.count) 封，点开可逐封收藏"
                group.setAccessibilityLabel(group.toolTip!)
            }
        }
        guard total>1 else{return}
        let prev=button("‹",18,10,40,28,#selector(prevSheet));prev.isEnabled=sheet>0
        shelfLine("第 \(sheet+1) / \(total) 页",(width-120)/2,13,120,22,13,align:.center)
        let next=button("›",width-58,10,40,28,#selector(nextSheet));next.isEnabled=sheet+1<total
        prev.alphaValue=prev.isEnabled ? 1:0.45;next.alphaValue=next.isEnabled ? 1:0.45
    }
    private func shelfLine(_ string:String,_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ size:CGFloat,bold:Bool=false,align:NSTextAlignment = .left){
        let label=NSTextField(labelWithString:string);label.frame=NSRect(x:x,y:y,width:w,height:h)
        label.font = bold ? .boldSystemFont(ofSize:size):.systemFont(ofSize:size)
        label.textColor=col(0x3c4d46);label.lineBreakMode = .byTruncatingTail;label.maximumNumberOfLines=1
        label.alignment=align;view.addSubview(label)
    }
    @objc func prevSheet(){sheet=max(0,sheet-1);render()}
    @objc func nextSheet(){sheet+=1;render()}
    @objc func enterStation(_ b:NSButton){
        guard let uid=b.identifier.flatMap({UUID(uuidString:$0.rawValue)}),let i=bag.letters.firstIndex(where:{$0.read && $0.edition?.uid==uid}) else{render();return}
        selected=i;station=bag.letters[i].id;back=false;render()
    }
    @objc func toStations(){station=nil;selected=nil;back=false;render()}
    @objc func liftStamp(){guard back,let i=selected,let ed=bag.letters[i].edition,ed.insert.text != nil else{return};pencilUID=pencilUID==ed.uid ? nil:ed.uid;render()}
    @objc func openParent(){
        guard returnTo==nil,back,let i=selected,let ed=bag.letters[i].edition,let uid=ed.parent,
              let prior=bag.letters.firstIndex(where:{$0.edition?.uid==uid && $0.read}) else{return}
        returnTo=ReadingPosition(uid:ed.uid,history:history,station:station,sheet:sheet,back:back,pencil:pencilUID==ed.uid)
        selected=prior;pencilUID=nil;back=true;render()
    }
    @objc func resumeSequel(){
        guard let mark=returnTo,let i=bag.letters.firstIndex(where:{$0.edition?.uid==mark.uid}) else{return}
        restore(mark,at:i);render()
    }
    @objc func closeIt(){closeAlbum?()}
    @objc func mapIt(){if let i=selected,let url=bag.letters[i].destination?.mapURL{NSWorkspace.shared.open(url)}}
    @objc func older(){let items=pages;guard index>0,index<=items.count else{return};selected=items[index-1];back=false;render()}
    @objc func newer(){let items=pages;guard index+1<items.count else{return};selected=items[index+1];back=false;render()}
    @objc func turn(){guard let i=selected else{return};back.toggle();if back && !bag.letters[i].read{bag.read(i)};render()}
}
