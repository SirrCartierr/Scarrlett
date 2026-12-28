import Foundation

// Optional online check uses only public-domain text. Never request any audio.
@main struct Direct132 {
  static func main() async throws {
    let song=SongInfo(title:"Silent Night",artist:"Bing Crosby",album:"Merry Christmas",duration:156)
    var order=LyricOrder()
    order.disabled=[]
    let qq=DirectLyrics.timed(#"<QrcInfos LyricContent="[1000,800]one (1000,350)two(1350,450)[1800,700]three(1800,700)"/>"#,qq:true)
    let net=DirectLyrics.timed("[1000,800](1000,350,0)one (1350,450,0)two\n[1800,700](1800,700,0)three",qq:false)
    precondition(qq==net && qq.count==2 && qq[0].cues.count==2 && qq[1].time==1.8)
    let lrc=DirectLyrics.NetText.Part(lyric:"[00:01.00]one two")
    let payload=DirectLyrics.NetText(lrc:lrc,yrc:.init(lyric:"[1000,800](1000,350,0)one (1350,450,0)two"),tlyric:nil,romalrc:nil)
    for v in [LyricSource.NeteaseWord,.NeteaseSynced,.NeteasePlain] {
      precondition(LyricSource.identify(DirectLyrics.netSheet(payload,order:order))==v)
      order.disabled.insert(v.rawValue)
    }
    precondition(DirectLyrics.netSheet(payload,order:order).empty)
    let edit=SongInfo(title:"Example (Sped Up)",artist:"Fixture",album:"",duration:80)
    let record=Recording(id:1,trackName:"Example",artistName:"Fixture",duration:100,syncedLyrics:"[00:10.00]test")
    let mapped=DirectLyrics.retimed(edit,rows:[record])
    precondition(mapped.approximate && mapped.lines.first?.time==8)
    precondition(DirectLyrics.retimed(song,rows:[record]).empty)
    print("PASS QQ and YRC timings, three NetEase formats, disablement and guarded retiming")
    guard ProcessInfo.processInfo.environment["SCARRLETT_LIVE_132"]=="1" else{return}
    let dir=URL.temporaryDirectory.appending(path:UUID().uuidString)
    defer {try? FileManager.default.removeItem(at:dir)}
    let depot=LyricDepot(directory:dir)
    let candidates=try? await MusicAPI.shared.get(.search("Bing Crosby Silent Night",.song)).songs
    let track=candidates?.first(where:{song.recordingScore($0.song) != nil})
    let id=track?.uri
    order.disabled=[]
    if id==nil {
      print("No verified YouTube ID. Skipping ID lookup.")
      order.disabled.formUnion(["YoutubeSynced","YoutubePlain","UnisonRich","UnisonSynced","UnisonPlain","UnisonWord"])
      let u=await Catalog.unison(song)
      print("Unison by metadata",u.quality,u.status)
    }
    var result=LyricDepot.Result()
    for await hit in await depot.listen(song,id:id ?? "offline",unison:true,force:true,better:true,order:order) {result=hit}
    for key in result.reports.keys.sorted(){ print(key,result.reports[key]!) }
    for sheet in result.sheets {
      precondition(sheet.valid(for:song))
      print(sheet.credit,sheet.quality,sheet.lines.count,"rows",sheet.lines.filter{!$0.cues.isEmpty}.count,"timed")
    }
    precondition(!result.sheets.isEmpty)
  }
}
