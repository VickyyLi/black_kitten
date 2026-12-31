import Foundation

@main struct NetEasePlayerTests {
    static func main(){
        let tested="orpheus://eyJ0eXBlIjoic29uZyIsImlkIjoiNDM4ODAzMDUyIiwiY21kIjoicGxheSJ9"
        precondition(NetEasePlayer.songURL(438803052)?.absoluteString==tested)
        precondition(NetEasePlayer.songURL(0)==nil && NetEasePlayer.songURL(-1)==nil)
        for id in [1,123,Int.max]{
            let url=NetEasePlayer.songURL(id)!
            let data=Data(base64Encoded:String(url.absoluteString.dropFirst("orpheus://".count)))!
            let payload=try! JSONDecoder().decode([String:String].self,from:data)
            precondition(payload==["type":"song","id":String(id),"cmd":"play"])
        }
        typealias Command=NetEasePlayer.Command
        let titles:[Command:[String]]=[
            .toggle:["Play / Pause","播放 ／ 暂停"],.previous:["Previous","上一个"],.next:["Next","下一个"],
            .repeatOff:["Off","关"],.repeatOne:["One","单曲"],.repeatAll:["All","全部"],
            .shuffle:["Shuffle","随机播放"],.volumeUp:["Increase Volume","升高音量"],
            .volumeDown:["Decrease Volume","降低音量"],.lyrics:["Show/Hide Lyrics","打开/关闭歌词"],
            .like:["Like","Dislike","喜欢歌曲","取消喜欢"]
        ]
        precondition(titles.count==Command.allCases.count)
        for (command,labels) in titles{
            for label in labels{precondition(Command.allCases.filter{$0.matches(label)}==[command])}
        }
        precondition(!Command.toggle.matches("立即播放全部"))
        print("NetEase play URL and playback-menu routing passed")
    }
}
