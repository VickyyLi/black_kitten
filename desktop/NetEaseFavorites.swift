import Foundation
import SQLite3

// One consistent read transaction. Nothing from the player, login store or listening history.
struct NetEaseFavorites {
    let playlist:Int, updated:Date
    let ids:Set<Int>, recordings:Set<String>, recent:[Int]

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
               json_extract(b,'$.playlist.trackIds'),
               json_extract(p.jsonStr,'$.updateTime'),json_extract(b,'$.playlist.trackUpdateTime')
        FROM c JOIN playlistTrackIds p ON p.id=CAST(json_extract(b,'$.playlist.id') AS TEXT)
        WHERE json_valid(k) AND json_valid(b) AND json_valid(p.jsonStr)
          AND json_extract(b,'$.playlist.specialType')=5
          AND CAST(json_extract(k,'$.uid') AS TEXT)=CAST(json_extract(b,'$.playlist.userId') AS TEXT)
        ORDER BY json_extract(b,'$.playlist.trackUpdateTime') DESC
        """
        var st:OpaquePointer?
        guard sqlite3_prepare_v2(db,sql,-1,&st,nil)==SQLITE_OK else{return nil}
        defer{sqlite3_finalize(st)}
        func rows(_ stmt:OpaquePointer?,_ col:Int32)->[[String:Any]]?{
            guard let p=sqlite3_column_text(stmt,col) else{return nil}
            let bytes=Data(bytes:p,count:Int(sqlite3_column_bytes(stmt,col)))
            guard let list=(try? JSONSerialization.jsonObject(with:bytes)) as? [Any] else{return nil}
            return list.compactMap{$0 as? [String:Any]}
        }
        func number(_ value:Any?)->Int?{(value as? Int) ?? (value as? String).flatMap(Int.init)}
        func seconds(_ value:Double)->TimeInterval{value>10_000_000_000 ? value/1000:value}
        var source:Int?,members=[Int](),ids=Set<Int>(),addedAt=[Int:Int]()
        var stamp:TimeInterval=0,newestDetail:TimeInterval=0
        var rc=sqlite3_step(st)
        while rc==SQLITE_ROW {
            let id=Int(sqlite3_column_int64(st,0))
            guard id>0,source==nil || source==id else{return nil}
            let detailStamp=seconds(sqlite3_column_double(st,4))
            if source==nil{
                guard let index=rows(st,1) else{return nil}
                for row in index{
                    if let song=number(row["id"]),song>0,ids.insert(song).inserted{members.append(song)}
                }
                source=id;stamp=seconds(sqlite3_column_double(st,3))
                newestDetail=detailStamp
            }
            // Pages are newest first. Older pages may fill a missing date for a current heart.
            for row in rows(st,2) ?? []{
                guard let song=number(row["id"]),song>0 else{continue}
                if detailStamp==newestDetail,detailStamp>stamp,ids.insert(song).inserted{members.append(song)}
                if ids.contains(song),addedAt[song]==nil,let date=number(row["at"]),date>0{
                    addedAt[song]=date
                }
            }
            rc=sqlite3_step(st)
        }
        guard rc==SQLITE_DONE,let id=source else{return nil}
        let recent=members.compactMap{song in addedAt[song].map{(id:song,date:$0)}}.sorted{$0.date>$1.date}.map(\.id)
        var recordings=Set<String>()
        var track:OpaquePointer?
        defer{sqlite3_finalize(track)}
        let metadata="SELECT json_extract(jsonStr,'$.name'),json_extract(jsonStr,'$.artists') FROM dbTrack WHERE id=CAST(? AS TEXT) AND json_valid(jsonStr)"
        if sqlite3_prepare_v2(db,metadata,-1,&track,nil)==SQLITE_OK{
            for song in members{
                sqlite3_reset(track);sqlite3_bind_int64(track,1,Int64(song))
                let step=sqlite3_step(track)
                if step==SQLITE_DONE{continue}
                guard step==SQLITE_ROW else{break}
                guard let p=sqlite3_column_text(track,0),let artists=rows(track,1) else{continue}
                let name=String(cString:p),artist=artists.compactMap{$0["name"] as? String}.filter{!$0.isEmpty}.joined(separator:" / ")
                if !name.isEmpty,!artist.isEmpty{recordings.insert(EarTrack.recording(name:name,artist:artist))}
            }
        }
        return NetEaseFavorites(playlist:id,updated:Date(timeIntervalSince1970:stamp),ids:ids,recordings:recordings,recent:recent)
    }
}
