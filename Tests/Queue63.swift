import SwiftUI

@main @MainActor struct Queue63 {
  static func main() {
    let domain=UUID().uuidString
    let d=UserDefaults(suiteName:domain)!
    defer {d.removePersistentDomain(forName:domain)}
    let p=Player(likes:Likes(d))
    p.networkChanged(available:false)
    let songs=(0..<12).map { i in
      LikedTrack(song:SongInfo(title:"Track \(i)",artist:"Artist \(i/3)",album:"Sleeve",duration:30),
                 source:"YouTube Music",uri:String(format:"%011d",i),file:nil)
    }
    p.startCollection(Array(songs.prefix(5)),at:songs[0])
    precondition(p.upcoming.count==4)
    p.playQueued(songs[1])
    precondition(p.upcoming.count==3)
    p.enqueue(songs[6],first:true)
    p.radio.replace([songs[7]])
    p.smartIDs.insert(songs[4].queueID)
    p.cycle=[songs[0]]
    d.set(true,forKey:"keepRequests")
    p.browser.play([songs[8]],at:songs[8],player:p)
    precondition(p.uri==songs[8].uri && p.upcoming.isEmpty && p.suggested.isEmpty)
    precondition(p.cycle.isEmpty && p.smartIDs.isEmpty && p.manual.original.isEmpty)
    precondition(p.omitted.contains(songs[3].uri!))
    p.enqueue(songs[9],first:true)
    precondition(p.nextTrack?.uri==songs[9].uri)
    p.startCollection(Array(songs.prefix(5)),at:songs[2])
    precondition(p.upcoming.last?.uri==songs[4].uri)
    let ranked=Player.spaceArtists(Array(songs.dropFirst()),seed:songs[0])
    precondition(ranked.first?.song.lead != songs[0].song.lead && ranked.count==11)
    print("PASS album, queue click, standalone reset, exclusions, manual next, new collection and artist spacing")
    for rgb in [0xf07b70,0x686868,0xdb4552] {
      var unique=Set<Int>()
      for song in songs {
        p.uri=song.uri
        p.applyArtworkTint(rgb)
        let value=p.artworkTint
        unique.insert(value)
        p.applyArtworkTint(rgb)
        precondition(value==p.artworkTint && value != p.secondaryTint)
      }
      print("Distinct accents",unique.count)
      precondition(unique.count>=10)
    }
    p.stop()
  }
}
