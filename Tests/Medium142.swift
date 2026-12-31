import SwiftUI

@main @MainActor struct Medium142 {
  static func main() throws {
    let domain=UUID().uuidString,other=UUID().uuidString
    let d=UserDefaults(suiteName:domain)!, alt=UserDefaults(suiteName:other)!
    defer {d.removePersistentDomain(forName:domain);alt.removePersistentDomain(forName:other)}
    let p=Player(likes:Likes(d))
    let songs=(0..<8).map { i in
      LikedTrack(song:SongInfo(title:"Song \(i)",artist:"Artist \(i)",album:"Demo",duration:40),source:"YouTube Music",uri:"abcdefghij\(i)",file:nil)
    }
    p.manual.replace(Array(songs.prefix(6)))
    p.smartMix=true
    p.manual.weave(Array(songs.suffix(2)),existing:&p.smartIDs)
    precondition(p.upcoming.count==8 && p.upcoming[3].uri==songs[6].uri && p.upcoming[7].uri==songs[7].uri)
    p.shuffle=true;p.shuffle=false
    precondition(p.upcoming[3].uri==songs[6].uri)
    p.moveQueued(songs[2].queueID,to:songs[0])
    p.smartMix=false
    precondition(p.upcoming.map(\.uri)==[2,0,1,3,4,5].map{songs[$0].uri})
    p.hideDiscovery("Home · First");p.hideDiscovery("Home · Second")
    p.hideDiscovery("Song · "+songs[0].matchKey)
    p.hideDiscovery("Artist · "+SongInfo.normalized(songs[1].song.lead))
    p.browser.region="JP"
    let restored=Discovery(d)
    restored.hidden.remove("Home · First")
    let cards=songs.map(MusicCard.recording)
    let visible=Discovery(d).visible([Shelf("First",cards),Shelf("Second",cards)],home:true)
    precondition(visible.count==1 && visible[0].cards.count==6 && Discovery(d).region=="JP")
    precondition(Discovery(alt).hidden.isEmpty && Discovery(alt).region=="MY" && p.upcoming.count==6)
    print("PASS smart shuffle, reorder, removal, region and hidden profile data after reload")
    p.sheet=LyricSheet(lines:[Line(time:0,words:"One",translation:"Satu"),Line(time:5,words:"Two")])
    d.set("Paired",forKey:"miniReading")
    precondition(p.miniLine(0).contains("Satu") && p.miniLine(1)=="Two")
    d.set("Translation",forKey:"miniReading")
    precondition(p.miniLine(0)=="Satu")
    p.locate(at:6);precondition(p.active==1)
    p.locate(at:1);precondition(p.active==0)
    let url=URL.temporaryDirectory.appending(path:UUID().uuidString+".wav")
    defer {try? FileManager.default.removeItem(at:url)}
    precondition(LocalPeaks.read(url).isEmpty)
    try PreviewSong.audio().write(to:url)
    let bins=LocalPeaks.read(url)
    precondition(bins.count==176 && bins.max()==1)
    print("PASS paired, translation, missing translation, reverse seek and local waveform")
    var legacy=StyleBook.Collection(style:.make(.garnet))
    legacy.adaptiveVersion=nil
    legacy.upgradeArtworkStyle()
    precondition(legacy.style.source=="Album" && legacy.style.glow==0 && legacy.style.blur==0 && legacy.saved["Before 1.4.2"]?.source=="Fixed")
    legacy.style.source="Fixed"
    legacy.upgradeArtworkStyle()
    precondition(legacy.style.source=="Fixed")
    let style=LyricStyle()
    var shades=Set<Int>()
    for song in songs {
      p.uri=song.uri;p.applyArtworkTint(0x7180e1)
      shades.insert(p.accent)
      precondition(style.glow==0 && style.colours(accent:p.accent,theme:0,contrast:false)[1].rgb==p.accent)
    }
    precondition(shades.count>1)
    var neutral=Set<Int>()
    for song in songs {
      p.uri=song.uri
      p.applyArtworkTint(0xf07b70)
      neutral.insert(p.accent)
      precondition(p.accent != 0xf07b70 && style.colours(accent:p.accent,theme:0,contrast:false)[1].rgb==p.accent)
    }
    precondition(neutral.count>1)
    p.uri=nil;p.info=songs[0].song
    p.likes.protectOriginal=true
    d.set(true,forKey:"skipDisliked")
    p.rate(-1);precondition(p.failedDislike != nil && p.rating==0)
    p.likes.protectOriginal=false
    p.rate(-1);precondition(p.failedDislike==nil && p.rating == -1)
    print("PASS artwork, lyrics, dislike failure and retry")
  }
}
