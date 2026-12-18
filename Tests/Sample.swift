import Foundation
@main struct Sample {
  static func main() async throws {
    let queries = ["Siti Nurhaliza Aku Cinta Padamu","Yuna Terukir Di Bintang","Kau Ilhamku Man Bai","Noh Salleh Angin Kencang",
      "Tulus Teh Hijau","Raisa Kali Kedua","Hindia Evaluasi","Nadin Amizah Bertaut",
      "宇多田ヒカル First Love","YOASOBI アイドル","藤井風 きらり","IU 밤편지","NewJeans Ditto","BTS 봄날",
      "周杰倫 晴天","鄧麗君 月亮代表我的心","陈奕迅 十年","Billkin กีดกัน","Lipta แค่รู้ว่ารัก",
      "عمرو دياب تملي معاك","فيروز نسم علينا الهوا","محمد منير علي صوتك",
      "Rosalía Despechá","Bésame Mucho Natalia Lafourcade","Bad Bunny Tití Me Preguntó",
      "Drake Jungle","Nina Simone Feeling Good","The Weeknd Blinding Lights","Radiohead No Surprises","Phoebe Bridgers Garden Song",
      "P. Ramlee Getaran Jiwa","Ella Fitzgerald Dream a Little Dream","Daft Punk Something About Us"]
    let rows = await withTaskGroup(of:(Int,LikedTrack?).self,returning:[LikedTrack].self) { group in
      var songs=[Int:LikedTrack]()
      for (i,term) in queries.enumerated() {
        if i>=3, let (j,t) = await group.next() { songs[j]=t }
        group.addTask {
          for _ in 0..<2 {
            if let track = try? await MusicAPI.shared.get(.search(term,.song)).songs.first(where:{$0.song.duration>50}) { return (i,track) }
          }
          return (i,nil)
        }
      }
      for await (j,t) in group { songs[j]=t }
      var ids=Set<String>()
      return songs.keys.sorted().compactMap{songs[$0]}.filter{ids.insert($0.queueID).inserted}
    }
    try JSONEncoder().encode(rows).write(to:URL(fileURLWithPath:".build/catalog-sample.json"))
    for t in rows { print(t.queueID,t.song.title,t.song.artist,t.song.duration) }
  }
}
