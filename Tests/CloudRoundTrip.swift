import Foundation

// This harness never opens a personal account. Emit a synthetic request,
// then read the RPC's JSON response using a second, empty library.
@main @MainActor struct CloudRoundTrip {
  static func main() async throws {
    let files=FileManager.default
    let root=files.temporaryDirectory.appending(path:UUID().uuidString)
    let suite="test.cloud."+UUID().uuidString
    let defaults=UserDefaults(suiteName:suite)!
    defer {defaults.removePersistentDomain(forName:suite);try? files.removeItem(at:root)}
    let db=CollectionStore(directory:root,defaults:defaults,owner:UUID())
    switch CommandLine.arguments.last {
    case "provider":
      let enabled=try await Cloud.googleEnabled()
      print("Google available:",enabled)
      guard enabled else {throw StoreFailure.noConfig}
      // Stop at the first redirect. Never log OAuth state, codes or full URLs.
      let verifier=try Cloud.verifier()
      let (_,response)=try await Cloud.session.data(from:Cloud.loginURL(verifier))
      guard let http=response as? HTTPURLResponse,(300...399).contains(http.statusCode),
            let location=http.value(forHTTPHeaderField:"Location"),
            let google=URLComponents(string:location),google.scheme=="https",google.host=="accounts.google.com",
            let fields=google.queryItems,
            fields.contains(where:{$0.name=="redirect_uri" && $0.value==Cloud.base+"/auth/v1/callback"}),
            fields.contains(where:{$0.name=="response_type" && $0.value=="code"}) else {throw LoginFailure.route}
      print("PASS Google authorization redirect and registered Supabase callback")
    case "request":
      let a=SavedRecording(LikedTrack(song:PreviewSong.info,source:"YouTube Music",uri:"aaaaaaaaaaa",file:nil))!
      var b=a;b.video="bbbbbbbbbbb"
      let playlist=Mix(name:"After Rain")
      precondition(db.append([a,b,a],to:playlist,new:true))
      let book=StyleBook(defaults)
      book.apply(.garnet)
      precondition(db.edit([.reaction(a,1,Date()),.reaction(b,-1,Date()),.offset("video."+a.video,0.1),.styles(book.value),.preference("smartPlay","false")]))
      let data=try JSONEncoder().encode(Cloud.Push(since:db.cursor,edits:db.pending))
      FileHandle.standardOutput.write(data)
    case "restore":
      let data=FileHandle.standardInput.readDataToEndOfFile()
      let batch=try JSONDecoder().decode(SyncBatch.self,from:data)
      try db.receive(batch,sent:[])
      precondition(db.cursor==9 && db.pending.isEmpty && db.conflicts.isEmpty)
      let likes=Likes(defaults,directory:root.appending(path:"art"))
      let player=Player(library:db,likes:likes)
      precondition(likes.items.first?.uri=="aaaaaaaaaaa" && likes.items.count==1)
      precondition(likes.rating(PreviewSong.info,video:"bbbbbbbbbbb") == -1)
      precondition(db.mixes.count==1 && db.mixes[0].name=="After Rain")
      precondition(db.entries(db.mixes[0].id).map(\.recording.video)==["aaaaaaaaaaa","bbbbbbbbbbb","aaaaaaaaaaa"])
      precondition(!player.autoplay && defaults.double(forKey:"timing.video.aaaaaaaaaaa")==0.1)
      precondition(db.rows["styles"]?.value == .styles(player.styles.value))
      print("PASS fresh profile from RPC data, 9 records including A-B-A order, reactions, style, offset and autoplay")
    default: throw StoreFailure.invalid
    }
  }
}
