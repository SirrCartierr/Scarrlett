import Foundation
@main @MainActor struct SpaceWireCheck {
 static func main() async {
  let invite=SpaceInvite()
  precondition(SpaceInvite("invalid")==nil)
  let a=SpaceWire(invite),b=SpaceWire(SpaceInvite(SpaceInvite.prefix+invite.code)!)
  var count=0,done=false
  for client in [a,b] {
    client.connected={count+=1;print("Joined",count);if count==2 {a.send(Data("test".utf8))}}
    client.lost={print("Connection failed")}
  }
  b.received={if String(decoding:$0,as:UTF8.self)=="test" {b.send(Data("ack".utf8))}}
  a.received={done=String(decoding:$0,as:UTF8.self)=="ack"}
  a.start();b.start()
  for _ in 0..<130 where !done {try? await Task.sleep(for:.milliseconds(100))}
  a.close();b.close()
  guard done else{exit(1)}
  print("PASS encrypted round trip")
 }
}
