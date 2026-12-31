import Foundation
import SQLite3

@main
struct NetEaseFavoritesTests {
    static func expect(_ expected:NetEaseFavorites.ReadError,from file:URL){
        do throws(NetEaseFavorites.ReadError){
            _=try NetEaseFavorites.read(from:file)
            fatalError("Expected \(expected) for \(file.lastPathComponent)")
        }catch{
            precondition(error==expected,"Expected \(expected), got \(error)")
        }
    }

    static func main() throws {
        let fm=FileManager.default,dir=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:dir,withIntermediateDirectories:false)
        defer{try? fm.removeItem(at:dir)}
        expect(.unavailable,from:dir.appendingPathComponent("missing.sqlite3"))

        let file=dir.appendingPathComponent("favorites.sqlite3")
        var db:OpaquePointer?
        precondition(sqlite3_open(file.path,&db)==SQLITE_OK)
        precondition(sqlite3_exec(db,"""
            CREATE TABLE requestCache(id TEXT,jsonStr TEXT);
            CREATE TABLE playlistTrackIds(id TEXT,jsonStr TEXT);
            CREATE TABLE dbTrack(id TEXT,jsonStr TEXT);
            """,nil,nil,nil)==SQLITE_OK)
        expect(.unavailable,from:file)
        precondition(sqlite3_exec(db,"""
            INSERT INTO requestCache VALUES ('{"uid":42}/playlist/detail',
                '{"cache":{"playlist":{"id":7,"userId":42,"specialType":5,"trackUpdateTime":100,"trackIds":[{"id":10,"at":90}]}}}');
            INSERT INTO playlistTrackIds VALUES ('7','{"updateTime":100,"trackIds":[{"id":10}]}');
            INSERT INTO dbTrack VALUES ('10','{"name":"Song","artists":[{"name":"Artist"}]}');
            """,nil,nil,nil)==SQLITE_OK)
        precondition(sqlite3_close(db)==SQLITE_OK)
        let favorites=try NetEaseFavorites.read(from:file)
        precondition(favorites.playlist==7 && favorites.ids==[10] && favorites.recent==[10])
        precondition(favorites.recordings==["song|artist"])

        precondition(sqlite3_open(file.path,&db)==SQLITE_OK)
        precondition(sqlite3_exec(db,"""
            INSERT INTO requestCache VALUES ('{"uid":43}/playlist/detail',
                '{"cache":{"playlist":{"id":8,"userId":43,"specialType":5,"trackUpdateTime":200,"trackIds":[{"id":20}]}}}');
            INSERT INTO playlistTrackIds VALUES ('8','{"updateTime":200,"trackIds":[{"id":20}]}');
            """,nil,nil,nil)==SQLITE_OK)
        precondition(sqlite3_close(db)==SQLITE_OK)
        expect(.chooseAccount(["42","43"]),from:file)
        let first=try NetEaseFavorites.read(from:file,owner:"42"),second=try NetEaseFavorites.read(from:file,owner:"43")
        precondition(first.ids==[10] && first.recent==[10] && second.ids==[20] && second.recent.isEmpty)
        do throws(NetEaseFavorites.ReadError){_ = try NetEaseFavorites.read(from:file,owner:"missing");fatalError("Unknown account selected")}
        catch{precondition(error == .chooseAccount(["42","43"]))}

        if getuid() != 0{
            try fm.setAttributes([.posixPermissions:0o000],ofItemAtPath:file.path)
            expect(.permissionDenied,from:file)
        }else{
            print("Skipped permission-denied fixture: root can read mode-000 files")
        }
        print("NetEase favorites fixture tests passed")
    }
}
