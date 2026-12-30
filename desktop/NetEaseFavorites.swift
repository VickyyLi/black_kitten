import Foundation
import SQLite3

// One consistent read transaction. Nothing from the player, login store or listening history.
struct NetEaseFavorites {
    let playlist:Int, updated:Date, songs:[EarTrack]
    private struct Member:Decodable { let id:String }
    private struct Added:Decodable { let id:Int, at:Int64 }
    private struct Artist:Decodable { let name:String }

    static func read()->NetEaseFavorites? {
        let file=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Containers/com.netease.163music/Data/Documents/storage/sqlite_storage.sqlite3")
        var db:OpaquePointer?
        guard sqlite3_open_v2(file.path,&db,SQLITE_OPEN_READONLY|SQLITE_OPEN_NOMUTEX,nil)==SQLITE_OK else{sqlite3_close(db);return nil}
        defer{sqlite3_close(db)}
        sqlite3_busy_timeout(db,1200)
        guard sqlite3_exec(db,"BEGIN",nil,nil,nil)==SQLITE_OK else{return nil}
        defer{sqlite3_exec(db,"ROLLBACK",nil,nil,nil)}
        // A request cache key is a JSON envelope followed by a suffix. Its uid must
        // match the playlist owner, AND there must still be a current membership index.
        let sql="""
        WITH c AS (
         SELECT substr(id,1,instr(id,'}')) AS k,json_extract(jsonStr,'$.cache') AS b
         FROM requestCache WHERE id LIKE '%/playlist/detail%' AND json_valid(jsonStr)
        )
        SELECT CAST(p.id AS INTEGER),json_extract(p.jsonStr,'$.trackIds'),
               json_extract(b,'$.playlist.trackIds'),json_extract(b,'$.playlist.trackCount'),
               json_extract(p.jsonStr,'$.updateTime')
        FROM c JOIN playlistTrackIds p ON p.id=CAST(json_extract(b,'$.playlist.id') AS TEXT)
        WHERE json_valid(k) AND json_valid(b) AND json_valid(p.jsonStr)
          AND json_extract(b,'$.playlist.specialType')=5
          AND CAST(json_extract(k,'$.uid') AS TEXT)=CAST(json_extract(b,'$.playlist.userId') AS TEXT)
        ORDER BY json_extract(b,'$.playlist.trackUpdateTime') DESC
        """
        var st:OpaquePointer?
        guard sqlite3_prepare_v2(db,sql,-1,&st,nil)==SQLITE_OK else{return nil}
        defer{sqlite3_finalize(st)}
        let decoder=JSONDecoder()
        func data(_ stmt:OpaquePointer?,_ col:Int32)->Data?{
            guard let p=sqlite3_column_text(stmt,col) else{return nil}
            return Data(bytes:p,count:Int(sqlite3_column_bytes(stmt,col)))
        }
        var source:Int?, ordered:[Int]?, stamp:TimeInterval=0, rc=sqlite3_step(st)
        while rc==SQLITE_ROW {
            let id=Int(sqlite3_column_int64(st,0))
            guard id>0,source==nil || source==id else{return nil};source=id
            if ordered==nil,let m=data(st,1),let a=data(st,2),
               let members=try? decoder.decode([Member].self,from:m),
               let added=try? decoder.decode([Added].self,from:a),
               added.count==Int(sqlite3_column_int64(st,3)),members.count==added.count,
               members.map(\.id)==added.map({String($0.id)}), added.allSatisfy({$0.id>0 && $0.at>0}) {
                var seen=Set<Int>()
                ordered=added.enumerated().sorted{l,r in
                    l.element.at==r.element.at ? l.offset<r.offset : l.element.at>r.element.at
                }.compactMap{seen.insert($0.element.id).inserted ? $0.element.id:nil}
                stamp=sqlite3_column_double(st,4)
            }
            rc=sqlite3_step(st)
        }
        guard rc==SQLITE_DONE,let id=source,let ids=ordered else{return nil}
        var track:OpaquePointer?
        guard sqlite3_prepare_v2(db,"SELECT json_extract(jsonStr,'$.name'),json_extract(jsonStr,'$.artists') FROM dbTrack WHERE id=CAST(? AS TEXT)",-1,&track,nil)==SQLITE_OK else{return nil}
        defer{sqlite3_finalize(track)}
        var songs=[EarTrack]()
        for i in ids {
            sqlite3_reset(track);sqlite3_bind_int64(track,1,Int64(i))
            guard sqlite3_step(track)==SQLITE_ROW,let p=sqlite3_column_text(track,0),let a=data(track,1),
                  let artists=try? decoder.decode([Artist].self,from:a) else{return nil}
            let name=String(cString:p),artist=artists.map(\.name).filter{!$0.isEmpty}.joined(separator:" / ")
            guard !name.isEmpty,!artist.isEmpty else{return nil}
            songs.append(EarTrack(id:i,name:name,artist:artist,mood:"",styles:[]))
        }
        return NetEaseFavorites(playlist:id,updated:Date(timeIntervalSince1970:stamp>10_000_000_000 ? stamp/1000:stamp),songs:songs)
    }
}
