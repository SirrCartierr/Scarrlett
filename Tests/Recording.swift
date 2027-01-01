import Foundation
@main struct RecordingTests {
  static func main() {
    var remix=SongInfo(title:"Demo (feat. Example)",artist:"Artist",album:"Demo [Remix]",duration:282)
    let studio=SongInfo(title:"Demo",artist:"Artist",album:"Demo",duration:282)
    precondition(remix.recordingScore(studio)==nil)
    remix.title="Demo"
    var correct=remix
    correct.title="Demo (Remix)"
    precondition(remix.recordingScore(correct) != nil)
    correct.title="Demo (Dance Remix)"
    precondition(remix.recordingScore(correct)==nil)
    print("PASS remix metadata, original rejection and named remix separation")
  }
}
