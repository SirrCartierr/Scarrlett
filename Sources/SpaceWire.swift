import Foundation
import CryptoKit

// Both the room name and the encryption key come from the private invitation.
// The key itself never appears in the WebSocket URL or channel topic.
struct SpaceInvite: Sendable {
  let key:SymmetricKey
  var code:String { key.withUnsafeBytes {Data($0).base64EncodedString()}.replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"") }
  var topic:String { "realtime:space-"+SHA256.hash(data:Data(code.utf8)).prefix(16).map{String(format:"%02x",$0)}.joined() }
  static let prefix="scarrlett://soundspace/"
  init(){key=SymmetricKey(size:.bits128)}
  init?(_ input:String){
    var value=input.trimmingCharacters(in:.whitespacesAndNewlines)
    if value.hasPrefix(Self.prefix){value=String(value.dropFirst(Self.prefix.count))}
    guard value.count==22,let bytes=Data(base64Encoded:value.replacingOccurrences(of:"-",with:"+").replacingOccurrences(of:"_",with:"/")+"=="),bytes.count==16 else{return nil}
    key=SymmetricKey(data:bytes)
    guard code==value else{return nil}
  }
}

@MainActor final class SpaceWire {
  private let socket:URLSessionWebSocketTask
  private let invite:SpaceInvite
  private var reader:Task<Void,Never>?
  private var heartbeat:Task<Void,Never>?
  private var writer:Task<Void,Never>?
  private var serial=0
  private(set) var ready=false
  private var lastReply=0.0
  var connected:()->Void={}
  var received:(Data)->Void={_ in}
  var lost:()->Void={}
  init(_ invite:SpaceInvite) {
    self.invite=invite
    let base=Cloud.base.replacingOccurrences(of:"https://",with:"wss://")
    socket=Cloud.session.webSocketTask(with:URL(string:base+"/realtime/v1/websocket?apikey="+Cloud.publishable+"&vsn=1.0.0")!)
    socket.maximumMessageSize=65536
  }
  func start(){
    socket.resume()
    write("phx_join",["config":["broadcast":["ack":false,"self":false],"presence":["enabled":false],"postgres_changes":[],"private":false]])
    reader=Task { [weak self,socket] in
      do {
        while !Task.isCancelled {
          let message=try await socket.receive()
          guard let self,!Task.isCancelled else{return}
          if case .string(let raw)=message { self.read(raw) }
        }
      } catch {self?.fail()}
    }
    heartbeat=Task { [weak self] in
      try? await Task.sleep(for:.seconds(9))
      while !Task.isCancelled {
        guard self?.ready==true,ProcessInfo.processInfo.systemUptime-(self?.lastReply ?? 0)<38 else {self?.fail();return}
        self?.write("heartbeat",[:],topic:"phoenix")
        try? await Task.sleep(for:.seconds(20))
      }
    }
  }
  private func write(_ event:String,_ payload:[String:Any],topic:String?=nil){
    serial+=1
    let frame:[String:Any]=["topic":topic ?? invite.topic,"event":event,"ref":String(serial),"payload":payload]
    guard let bytes=try? JSONSerialization.data(withJSONObject:frame) else{return}
    writer=Task { [weak self,socket,writer] in
      await writer?.value
      guard !Task.isCancelled,self?.reader != nil else{return}
      do {try await socket.send(.string(String(decoding:bytes,as:UTF8.self)))}catch{self?.fail()}
    }
  }
  func send(_ data:Data){
    guard ready,data.count<40000,let box=try? AES.GCM.seal(data,using:invite.key).combined else{return}
    write("broadcast",["event":"space","type":"broadcast","payload":["box":box.base64EncodedString()]])
  }
  private func read(_ raw:String){
    guard let frame=try? JSONSerialization.jsonObject(with:Data(raw.utf8)) as? [String:Any] else{return}
    if frame["event"] as? String=="phx_reply" {lastReply=ProcessInfo.processInfo.systemUptime}
    guard
      frame["topic"] as? String == invite.topic, let payload=frame["payload"] as? [String:Any] else{return}
    switch frame["event"] as? String {
    case "phx_reply":
      guard payload["status"] as? String=="ok" else{fail();return}
      if !ready {ready=true;connected()}
    case "phx_close","phx_error":fail()
    case "broadcast":
      guard let value=payload["payload"] as? [String:String],let box=value["box"].flatMap({Data(base64Encoded:$0)}),
        let sealed=try? AES.GCM.SealedBox(combined:box),let bytes=try? AES.GCM.open(sealed,using:invite.key) else{return}
      received(bytes)
    default:break
    }
  }
  private func fail(){guard reader != nil else{return};close();lost()}
  func close(){
    ready=false
    reader?.cancel();reader=nil;heartbeat?.cancel();writer?.cancel()
    socket.cancel(with:.goingAway,reason:nil)
  }
}
