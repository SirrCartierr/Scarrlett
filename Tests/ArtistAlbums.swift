import SwiftUI

@main @MainActor struct ArtistAlbums {
  static func main() async throws {
    let grid:MusicRows.Obj = [
      "items":[["musicTwoRowItemRenderer":[
        "title":["runs":[["text":"Edition"]]],
        "navigationEndpoint":["browseEndpoint":["browseId":"MPREtest"]]
      ]]], "continuations":[["nextContinuationData":["continuation":"next"]]]
    ]
    let (rows,token) = MusicRows.gridPage(["continuationContents":["gridContinuation":grid]])
    precondition(rows.first?.id == "MPREtest" && token == "next")
    for name in ["Drake","Taylor Swift","Coldplay"] {
      let hits = try await MusicAPI.shared.get(.search(name,.artist))
      guard let artist = hits.first(where:{$0.title == name}) else { throw URLError(.cannotFindHost) }
      let page = Page(.collection(artist))
      await page.load()
      let albums = page.sections.flatMap(\.cards).only(.album)
      let full = try await MusicAPI.shared.albums(for:artist.id)
      print(name,full.count,albums.count)
      precondition(!page.problem && full.count > 10 && albums.starts(with:full,by:{$0.id==$1.id}))
      if name=="Drake" {
        let search = Page(.search(name))
        await search.load()
        for title in ["Take Care (Deluxe)","Take Care (Deluxe Version)"] {
          guard let album=albums.first(where:{$0.title==title}) else { throw URLError(.resourceUnavailable) }
          precondition(search.sections.flatMap(\.cards).contains(where:{$0.id==album.id}))
          let songs = try await MusicAPI.shared.get(.collection(album.id),parent:album).songs
          print(title,songs.count)
          precondition(!songs.isEmpty)
        }
      }
    }
  }
}
