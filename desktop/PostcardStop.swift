import CoreLocation
import Foundation

// These labels describe the kind of visit, not an unverified feature of a building.
enum StopKind:String,Codable {
    case postOffice,park,museum,aquarium,theater,zoo,church,temple,shrine,historic
    var label:String{switch self{
    case .postOffice:return "邮局";case .park:return "公园";case .museum:return "博物馆"
    case .aquarium:return "水族馆";case .theater:return "剧院";case .zoo:return "动物园"
    case .church:return "教堂";case .temple:return "寺院";case .shrine:return "参拜处";case .historic:return "这处古迹"
    }}
    static func article(_ name:String)->Self?{
        let words=Set(InkText.fold(name).components(separatedBy:CharacterSet.letters.inverted))
        if words.contains("masonic"){return nil}
        if !words.isDisjoint(with:["ruins","demolished","former","archaeological"]){return .historic}
        if words.contains("museum") || words.contains("gallery"){return .museum}
        if words.contains("aquarium"){return .aquarium}
        if words.contains("zoo"){return .zoo}
        if (words.contains("botanical") && (words.contains("garden") || words.contains("gardens"))) || (words.contains("national") && words.contains("park")){return .park}
        if !words.isDisjoint(with:["cathedral","church","basilica"]){return .church}
        if words.contains("shrine"){return .shrine}
        if words.contains("temple"){return .temple}
        if !words.isDisjoint(with:["castle","palace","fortress","ruins"]){return .historic}
        return nil
    }
}
struct PostcardStop {
    struct Fact:Decodable{
        struct Pin:Decodable{let identifiers,names:[String];let lat,lon:Double}
        let id,label,country,detail:String,source:URL,type:StopKind
        let cities:[String],pins:[Pin],walkPin:Int?
        var visitPin:Pin{pins[walkPin ?? 0]}
    }
    private struct Table:Decodable{let version:Int,places:[Fact]}
    let facts:[Fact]
    init?(dir:URL){
        guard let data=try? Data(contentsOf:dir.appendingPathComponent("place-details.json")),
              let table=try? JSONDecoder().decode(Table.self,from:data),table.version==1,!table.places.isEmpty,
              table.places.allSatisfy({$0.pins.indices.contains($0.walkPin ?? 0) && !$0.cities.isEmpty}) else{return nil}
        facts=table.places
    }
    private static func distance(_ p:PostOrigin,_ a:Double,_ b:Double)->Double{
        CLLocation(latitude:p.latitude,longitude:p.longitude).distance(from:CLLocation(latitude:a,longitude:b))
    }
    func fact(for site:PostOrigin,country:String?)->Fact?{
        guard site.kind=="景点" else{return nil}
        let names=Set(([site.name]+(site.aliases ?? [])).map(InkText.plain))
        let ids=Set(site.identifiers ?? [])
        return facts.first{f in
            guard country.map({$0==f.country}) != false,site.countryCode.map({$0==f.country}) != false else{return false}
            return f.pins.contains{pin in
                let d=Self.distance(site,pin.lat,pin.lon)
                if !ids.isDisjoint(with:pin.identifiers){return d<=500}
                return (site.countryCode ?? country)==f.country && d<=220 && pin.names.contains{names.contains(InkText.plain($0))}
            }
        }
    }
    private func sameCity(_ a:String,_ b:String,region:String)->Bool{
        let x=InkText.plain(a),y=InkText.plain(b)
        guard !x.isEmpty,!y.isEmpty else{return false}
        return x==y || facts.contains{f in
            guard f.country==region else{return false}
            let names=f.cities.map(InkText.plain);return names.contains(x) && names.contains(y)
        }
    }
    private struct District{let office:PostOrigin,region:String,town:String}
    private func district(_ p:Place)->District?{
        guard let o=p.origin,o.kind=="邮局",let region=p.countryCode,o.countryCode==region,let town=o.locality,
              sameCity(town,p.city,region:region) else{return nil}
        return District(office:o,region:region,town:town)
    }
    func canLookAround(_ p:Place)->Bool{district(p) != nil}
    private func visit(_ s:PostOrigin,in area:District)->(fact:Fact?,distance:Double)?{
        guard s.kind=="景点" else{return nil}
        let d=Self.distance(area.office,s.latitude,s.longitude)
        guard d<=1000 else{return nil}
        let f=fact(for:s,country:area.region)
        if let f=f,Self.distance(area.office,f.visitPin.lat,f.visitPin.lon)>1000{return nil}
        guard s.siteType != nil || f != nil,(s.countryCode ?? f?.country)==area.region,
              let city=s.locality ?? f?.cities.first,sameCity(city,area.town,region:area.region) else{return nil}
        return (f,d)
    }
    func nearby(_ p:Place,among peers:[PostOrigin])->PostOrigin?{
        guard let area=district(p) else{return nil}
        // Known pins are possible visits, never extra candidates for the mailing address.
        let known=facts.filter{$0.country==area.region}.map{f in
            let pin=f.visitPin
            return PostOrigin(name:f.label,kind:"景点",latitude:pin.lat,longitude:pin.lon,identifiers:pin.identifiers,siteType:f.type,countryCode:f.country,locality:f.cities.first)
        }
        let matches=(peers+known).compactMap{s -> (PostOrigin,Bool,Double)? in
            guard let proof=visit(s,in:area) else{return nil}
            return (s,proof.fact != nil,proof.distance)
        }
        return matches.min{a,b in a.1==b.1 ? a.2<b.2 : a.1}?.0
    }
    struct Stop{let detail:String?,kind:StopKind,label:String,nearby:Bool}
    func stop(at p:Place)->Stop?{
        guard let origin=p.origin else{return nil}
        // Re-check the actual stored selection before letting it into a manuscript.
        var site=origin,walking=false
        if let candidate=p.visit,let area=district(p),visit(candidate,in:area) != nil{site=candidate;walking=true}
        if let f=fact(for:site,country:p.countryCode){return Stop(detail:f.id,kind:f.type,label:f.label,nearby:walking)}
        guard let kind=site.kind=="邮局" ? StopKind.postOffice:site.siteType else{return nil}
        let short=site.name.count<=8 && site.name.unicodeScalars.contains{(0x3400...0x9fff).contains(Int($0.value))}
        let label=short ? site.name:kind.label
        return Stop(detail:nil,kind:kind,label:label,nearby:walking)
    }
}
