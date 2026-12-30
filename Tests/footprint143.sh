#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
[[ "$1" =~ ^[a-zA-Z0-9]+$ ]]
dir=.build/$1-bench
mkdir -p "$dir"
cp "$2"/*.swift "$dir/"
python3 - "$dir" <<'PY'
import sys,pathlib
p=pathlib.Path(sys.argv[1])/'Services.swift'
s=p.read_text().replace('    guard let (data,response)=try? await MusicNetwork.artwork','''    if url.host=="fixture.invalid" {
          let c=CGContext(data:nil,width:pixels,height:pixels,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:1)!
          var seed = UInt32(Int(url.lastPathComponent) ?? 0)
          let ptr=c.data!.assumingMemoryBound(to:UInt32.self)
          for i in 0..<(pixels*pixels) {
            seed = seed &* 1664525 &+ 1013904223
            ptr[i]=seed | 0xff
          }
          return DecodedArt(image:c.makeImage()!,accent:0xaa2222)
        }
        guard let (data,response)=try? await MusicNetwork.artwork''')
p.write_text(s)
p=p.with_name('Discovery.swift')
s=p.read_text().replace('    fetching = true','''    sections=[Shelf("Songs",(0..<1000).map{ k in MusicCard.recording(LikedTrack(song:SongInfo(title:"Song \\(k)",artist:"Artist",album:"Album",duration:180),source:"YouTube Music",uri:String(k),file:nil,image:"https://fixture.invalid/\\(k)",artistID:"UC1")) })]
    fetching=false
    return
    fetching = true''',1)
p.write_text(s)
PY
sed '/^NSUnbufferedIO=/d' Tests/ui.sh > "$dir/../compile-$1.sh"
bash ".build/compile-$1.sh" "$dir" Footprint143 "$1"
for i in 1 2 3; do
 NSUnbufferedIO=YES ".build/v1/$1" > ".build/$1-$i.txt" &
 sleep 7
done
wait
cat .build/"$1"-[123].txt
