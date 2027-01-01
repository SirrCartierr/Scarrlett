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
    let json = #"{"contents":{"singleColumnMusicWatchNextResultsRenderer":{"tabbedRenderer":{"watchNextTabbedResultsRenderer":{"tabs":[{"tabRenderer":{"content":{"musicQueueRenderer":{"content":{"playlistPanelRenderer":{"contents":[{"playlistPanelVideoWrapperRenderer":{"primaryRenderer":{"playlistPanelVideoRenderer":{"videoId":"abcdefghijk"}},"counterpart":[{"counterpartRenderer":{"playlistPanelVideoRenderer":{"videoId":"abcdefghijz","navigationEndpoint":{"watchEndpoint":{"watchEndpointMusicSupportedConfigs":{"watchEndpointMusicConfig":{"musicVideoType":"MUSIC_VIDEO_TYPE_OMV"}}}}}},"segmentMap":{"segment":[{"counterpartVideoStartTimeMilliseconds":"8000","primaryVideoStartTimeMilliseconds":"3000"}]}}]}}]}}}}}}]}}}}}"#
    let root=try! JSONSerialization.jsonObject(with:Data(json.utf8)) as! MusicRows.Obj
    let video=MusicRows.pairedVideo(root,song:"abcdefghijk")
    precondition(video?.link(at:23)?.absoluteString=="https://www.youtube.com/watch?v=abcdefghijz&t=28s")
    precondition(MusicRows.pairedVideo(root,song:"wrong")==nil)
    precondition(VideoOption(id:"invalid&",title:"").link(at:0)==nil)
    print("PASS remix metadata, original rejection, named remix separation, paired video, offset and invalid IDs")
  }
}
