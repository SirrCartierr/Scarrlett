import Foundation

// Supply the loopback rendition generated as described in Tests/README.md.
@main @MainActor struct Continuous142 {
  static func main() async throws {
    let url=URL(string:CommandLine.arguments.dropFirst().first ?? "http://127.0.0.1:49426/media.m3u8")!
    precondition(url.host=="127.0.0.1")
    let key=UUID().uuidString
    let defaults=UserDefaults(suiteName:key)!
    defer{defaults.removePersistentDomain(forName:key)}
    let player=Player(likes:Likes(defaults),resolve:{_ in
      let unused=AudioSource(url:url,length:1024,duration:42,readRange:{_ in preconditionFailure("unexpected AAC request")})
      return TrackStreams(files:[unused],playlist:url)
    },artwork:{_ in nil})
    player.resolveRendition={uri,_ in uri}
    player.select("YouTube Music")
    player.online=false
    player.autoplay=false
    player.control(.volume(0))
    player.startClock()
    let tracks=(1...2).map{LikedTrack(song:PreviewSong.info,source:"YouTube Music",uri:"TestTrack0\($0)",file:nil)}
    var last=0.0, change=Date(),maxGap=0.0,passed=false
    player.trace={_,event in print(event)}
    player.startCollection(tracks,at:tracks[0])
    let limit=Date().addingTimeInterval(58)
    while Date()<limit {
      try await Task.sleep(for:.milliseconds(20))
      if player.time != last {
        if (24...38).contains(player.time) {maxGap=max(maxGap,Date().timeIntervalSince(change))}
        last=player.time;change=Date()
      }
      if player.time>38 && player.playingHLS {passed=true}
      if player.uri==tracks[1].uri && player.playing && player.time>1 {break}
    }
    print("Maximum progress interval",maxGap)
    precondition(passed && maxGap<0.35 && player.uri==tracks[1].uri && player.playingHLS && player.playing)
    player.stop()
    print("PASS continuous playback through 30 seconds and automatic handoff")
  }
}
