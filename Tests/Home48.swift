import SwiftUI

@main @MainActor struct Home48 {
  static func main() throws {
    _ = NSApplication.shared
    let key=UUID().uuidString
    let storage=UserDefaults(suiteName:key)!
    defer {storage.removePersistentDomain(forName:key)}
    let p=Player(likes:Likes(storage))
    let d=p.browser
    let songs=(0..<32).map { i in
      LikedTrack(song:SongInfo(title:"Track "+String(i),artist:"Artist",album:"Album",duration:180),
        source:"YouTube Music",uri:String(i),file:nil,albumID:"album"+String(i))
    }
    d.home=songs.map(MusicCard.recording)
    let recent=[songs[0]]
    let before=d.visible(d.homeSections(recent),home:true)
    let cold=before.first{$0.title=="Made for You"}!
    precondition(cold.cards.isEmpty)
    storage.set(try JSONEncoder().encode(songs),forKey:"home.mix.v1")
    let restored=Discovery(storage)
    restored.home=d.home
    let after=restored.visible(restored.homeSections(recent),home:true)
    let warm=after.first{$0.title=="Made for You"}!
    precondition(warm.cards.count==18 && before.map(\.title)==after.prefix(before.count).map(\.title))
    func height(_ shelf:Shelf)->CGFloat {
      let view=Rail(p:p,shelf:shelf,canHide:true).frame(width:960)
      return NSHostingView(rootView:view).fittingSize.height
    }
    let a=height(cold),b=height(warm)
    print("Cold and warm shelf heights",a,b)
    precondition(a==b)
    restored.hidden.insert("Home · Made for You")
    precondition(!restored.visible(after,home:true).contains{$0.title=="Made for You"})
    p.manual.replace(recent)
    d.push(.search("Track"))
    d.select(.explore)
    d.select(.player)
    d.query="Track"
    d.returnHome()
    precondition(d.active == .home && d.path.isEmpty && d.query.isEmpty && p.upcoming.count==1)
    print("PASS Home order, cached mix, hidden section, signature navigation and queue")
  }
}
