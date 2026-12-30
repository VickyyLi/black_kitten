import Foundation
import CryptoKit

// A present edition is a sealed letter: even an empty stamp is a final decision.
enum PaperInsert:Codable,Equatable{
    case empty, folded(String)
    var text:String?{if case let .folded(s)=self{return s};return nil}
}
struct LetterEdition:Codable{
    let version:Int,uid:UUID,body:String,insert:PaperInsert
    let storyKey:String?,paperKey:String?,hook:String?,parent:UUID?
}
enum InkText{
    static func fold(_ s:String)->String{
        s.folding(options:[.caseInsensitive,.diacriticInsensitive,.widthInsensitive],locale:Locale(identifier:"en_US_POSIX"))
    }
    static func plain(_ s:String)->String{fold(s).components(separatedBy:CharacterSet.alphanumerics.inverted).joined()}
    static func key(_ text:String,at place:Place)->String{
        var s=fold(text)
        for name in [place.origin?.name,place.visit?.name,place.city,place.country].compactMap({$0}).filter({!$0.isEmpty}).sorted(by:{$0.count>$1.count}){
            s=s.replacingOccurrences(of:fold(name),with:"此地")
        }
        return s.components(separatedBy:CharacterSet.alphanumerics.inverted).joined()
    }
    static func edges(_ text:String,at place:Place)->[String]{
        let lines=text.components(separatedBy:CharacterSet(charactersIn:"。！？!?；;\n")).filter{!$0.isEmpty}
        return [lines.first,lines.last].compactMap{$0}.map{key($0,at:place)}.filter{!$0.isEmpty}
    }
    static func passages(_ text:String,at place:Place)->Set<String>{
        let clauses=text.components(separatedBy:CharacterSet(charactersIn:"。！？!?；;，,\n")).filter{!$0.isEmpty}
        return Set(edges(text,at:place)+clauses.map{key($0,at:place)}.filter{$0.count>=5})
    }
}
// Only these non-displayable keys survive removal from the shelf. No address or prose.
struct InkLedger:Codable{
    private(set) var lines=Set<Data>(),plots=Set<Data>(),usedParents=Set<UUID>()
    private static func digest(_ text:String)->Data{Data(SHA256.hash(data:Data(text.utf8)))}
    func hasLine(_ key:String)->Bool{lines.contains(Self.digest(key))}
    func hasPlot(_ key:String)->Bool{plots.contains(Self.digest(key))}
    mutating func remember(_ ed:LetterEdition,at place:Place){
        for line in [ed.body,ed.insert.text].compactMap({$0}){lines.insert(Self.digest(InkText.key(line,at:place)))}
        for key in [ed.storyKey,ed.paperKey].compactMap({$0}){plots.insert(Self.digest(key))}
        if let parent=ed.parent{usedParents.insert(parent)}
    }
}
struct InkHistory{
    private(set) var ink:InkLedger
    var usedParents:Set<UUID>{ink.usedParents}
    init(retired:InkLedger=InkLedger()){ink=retired}
    private(set) var recent:[Set<String>]=[],lastScenes:[String]=[],lastVoices:[String]=[]
    func accepts(_ words:String,signature:String,place:Place)->Bool{
        guard !ink.hasPlot(signature),!ink.hasLine(InkText.key(words,at:place)) else{return false}
        let passages=InkText.passages(words,at:place);return recent.allSatisfy{$0.isDisjoint(with:passages)}
    }
    mutating func remember(_ edition:LetterEdition,at place:Place){
        let pieces=[edition.body]+[edition.insert.text].compactMap{$0}
        ink.remember(edition,at:place)
        recent.append(Set(pieces.flatMap{InkText.passages($0,at:place)}));if recent.count>12{recent.removeFirst()}
        if let key=edition.storyKey{
            let parts=key.split(separator:"/",maxSplits:2)
            if let scene=parts.first{lastScenes.append(String(scene));if lastScenes.count>7{lastScenes.removeFirst()}}
            if parts.count>1,parts[1]=="wry" || parts[1]=="dear"{lastVoices.append(String(parts[1]));if lastVoices.count>2{lastVoices.removeFirst()}}
        }
    }
}
struct LetterIntent{
    let hasSlip:Bool,parent:UUID?,hook:String?
    static func choose<R:RandomNumberGenerator>(from letters:[Letter],history:InkHistory,using rng:inout R)->Self{
        let slip=Int.random(in:0..<5,using:&rng)==0
        if letters.suffix(3).allSatisfy({$0.edition?.parent==nil}),Int.random(in:0..<8,using:&rng)==0{
            let parents=letters.lazy.filter{$0.read}.compactMap{$0.edition}.filter{$0.hook != nil && !history.usedParents.contains($0.uid)}
            if let p=parents.randomElement(using:&rng){return Self(hasSlip:slip,parent:p.uid,hook:p.hook)}
        }
        return Self(hasSlip:slip,parent:nil,hook:nil)
    }
}
struct LetterWriter{
    // The old insert series stays intact. Only the body of a newly sealed letter changes.
    struct Slip:Decodable{let id:String,parts:[[String]]}
    private struct Inserts:Decodable{let version:Int,slips:[Slip]}
    struct Moment:Decodable{
        let id,setting:String
        let props:[String]?,starts,wry,dear:[String]
        let hook:String?,anchor:String?
    }
    private struct Manuscript:Decodable{let version:Int,moments:[Moment]}
    let atlas:PostcardStop
    private let sections:[String:[Moment]],slips:[Slip]
    init?(dir:URL){
        func read<T:Decodable>(_ name:String,_ type:T.Type)->T?{
            (try? Data(contentsOf:dir.appendingPathComponent(name))).flatMap{try? JSONDecoder().decode(type,from:$0)}
        }
        guard let old=read("ink-v1.json",Inserts.self),old.version==1,!old.slips.isEmpty,
              old.slips.allSatisfy({!$0.parts.isEmpty && $0.parts.allSatisfy{!$0.isEmpty}}),
              let book=read("ink-v2.json",Manuscript.self),book.version==2,book.moments.contains(where:{$0.setting=="daily"}),
              book.moments.allSatisfy({!$0.starts.isEmpty && !$0.wry.isEmpty && !$0.dear.isEmpty && $0.props?.isEmpty != true}),
              let atlas=PostcardStop(dir:dir) else{return nil}
        self.atlas=atlas;sections=Dictionary(grouping:book.moments,by:\.setting);slips=old.slips
    }
    private struct Piece{let words,signature:String;let hook:String?}
    private func body<R:RandomNumberGenerator>(_ setting:String,stop:PostcardStop.Stop?,place:Place,past:InkHistory,voice:String,using rng:inout R)->Piece?{
        guard let group=sections[setting] else{return nil}
        let other=group.filter{!past.lastScenes.contains($0.id)}
        let rotation=group.sorted{(past.lastScenes.lastIndex(of:$0.id) ?? -1)<(past.lastScenes.lastIndex(of:$1.id) ?? -1)}
        // A rare landmark may have fewer than seven moments of its own.
        let preferred=other.isEmpty ? Array(rotation.prefix(max(1,group.count/2))):other
        let companionJustWrote=past.recent.suffix(3).contains{$0.contains(where:{$0.contains("头顶那只")})}
        for attempt in 0..<64{
            let m=(attempt<48 ? preferred:group).randomElement(using:&rng)!
            let endings=voice=="wry" ? m.wry:m.dear
            let a=Int.random(in:m.starts.indices,using:&rng),b=Int.random(in:endings.indices,using:&rng)
            let prop=m.props.map{Int.random(in:$0.indices,using:&rng)} ?? 0
            // Same action/object/result cannot be reissued by changing city, language or address.
            let signature="\(m.id)/\(voice)/\(a)/\(prop)/\(b)"
            if past.ink.hasPlot(signature){continue}
            var words=m.starts[a]+endings[b]
            if let props=m.props{words=words.replacingOccurrences(of:"{物}",with:props[prop])}
            if let stop=stop{
                words=words.replacingOccurrences(of:"{站}",with:stop.label)
                if stop.nearby{words=["来邮局前，","去寄信前，"][a%2]+words}
            }
            if companionJustWrote && words.contains("头顶那只"){continue}
            guard words.count<=68,words.filter({"。！？!?".contains($0)}).count<=3,
                  past.accepts(words,signature:signature,place:place) else{continue}
            let hook=m.anchor.map{words.contains($0)}==true ? m.hook:nil
            return Piece(words:words,signature:signature,hook:hook)
        };return nil
    }
    private func insert<R:RandomNumberGenerator>(place:Place,body:String,past:InkHistory,using rng:inout R)->Piece?{
        let bodyKey=InkText.key(body,at:place),bodyEnds=Set(InkText.edges(body,at:place))
        for _ in 0..<80{
            let s=slips.randomElement(using:&rng)!,idx=s.parts.map{Int.random(in:$0.indices,using:&rng)}
            let sig=([s.id]+idx.map(String.init)).joined(separator:"/")
            if past.ink.hasPlot(sig){continue}
            let words=zip(s.parts,idx).map{$0[$1]}.joined()
            guard (12...38).contains(words.count),past.accepts(words,signature:sig,place:place),
                  InkText.key(words,at:place) != bodyKey,bodyEnds.isDisjoint(with:InkText.edges(words,at:place)) else{continue}
            return Piece(words:words,signature:sig,hook:nil)
        };return nil
    }
    func seal<R:RandomNumberGenerator>(at place:Place,intent:LetterIntent,past:InkHistory,using rng:inout R)->LetterEdition?{
        let voice:String
        if past.lastVoices.count==2,past.lastVoices[0]==past.lastVoices[1]{voice=past.lastVoices[0]=="wry" ? "dear":"wry"}
        else{voice=Bool.random(using:&rng) ? "wry":"dear"}
        let stop=atlas.stop(at:place)
        var parent:UUID?,written:Piece?
        if place.origin?.kind=="坐标",place.journey?.band==5{
            written=body("antipode",stop:nil,place:place,past:past,voice:voice,using:&rng)
        }else if let hook=intent.hook,let id=intent.parent,!past.usedParents.contains(id){
            // A verified sight gets its own story. Only continue a thread here
            // if we have a scene in which the old object really belongs.
            let detail=stop?.detail
            written=body("reply:"+hook+(detail.map{"@"+$0} ?? ""),stop:detail==nil ? nil:stop,place:place,past:past,voice:voice,using:&rng)
            if written != nil{parent=id}
        }
        if written==nil,let stop=stop{
            if let detail=stop.detail{written=body("fact:"+detail,stop:stop,place:place,past:past,voice:voice,using:&rng)}
            if written==nil && (stop.detail != nil || Int.random(in:0..<3,using:&rng) != 0){
                written=body(stop.kind.rawValue,stop:stop,place:place,past:past,voice:voice,using:&rng)
            }
        }
        guard let letter=written ?? body("daily",stop:nil,place:place,past:past,voice:voice,using:&rng) else{return nil}
        var slip:Piece?
        if intent.hasSlip{slip=insert(place:place,body:letter.words,past:past,using:&rng);if slip==nil{return nil}}
        return LetterEdition(version:2,uid:UUID(),body:letter.words,insert:slip.map{.folded($0.words)} ?? .empty,
                             storyKey:letter.signature,paperKey:slip?.signature,hook:parent==nil ? letter.hook:nil,parent:parent)
    }
}
