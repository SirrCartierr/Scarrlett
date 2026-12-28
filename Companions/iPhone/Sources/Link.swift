import AVFoundation
import MediaPlayer
import MultipeerConnectivity
import SwiftUI

final class Phone: NSObject, ObservableObject, MCNearbyServiceBrowserDelegate, MCSessionDelegate {
  let peer = MCPeerID(displayName: "Scarrlett iPhone")
  lazy var session = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
  lazy var browser = MCNearbyServiceBrowser(peer: peer, serviceType: "scarrlett-link")
  @Published var peers = [MCPeerID]()
  @Published var code = ""
  @Published var connected = false
  @Published var here = false
  @Published var state = [String: Any]()
  @Published var status = ""
  var audio: AVAudioPlayer?
  var selection: String { state["selection"] as? String ?? "" }
  func start() {
    session.delegate = self
    browser.delegate = self
    browser.startBrowsingForPeers()
  }
  func invite(_ target: MCPeerID) {
    browser.invitePeer(target, to: session, withContext: Data(code.utf8), timeout: 30)
    status = "Approve on the Mac"
  }
  func send(_ cmd: String) {
    let obj: [String: Any] = [
      "command": cmd, "playing": audio?.isPlaying == true, "selection": selection,
      "position": audio?.currentTime ?? 0,
    ]
    if let bytes = try? JSONSerialization.data(withJSONObject: obj) {
      try? session.send(bytes, toPeers: session.connectedPeers, with: .reliable)
    }
  }
  func stop() {
    audio?.stop()
    audio = nil
    here = false
  }
  func prepare() {
    let id = selection
    MPMediaLibrary.requestAuthorization { result in
      DispatchQueue.main.async {
        guard id == self.selection, self.connected else { return }
        guard result == .authorized, let title = self.state["title"] as? String,
          let artist = self.state["artist"] as? String
        else {
          self.send("missing")
          return
        }
        let query = MPMediaQuery.songs()
        query.addFilterPredicate(
          MPMediaPropertyPredicate(
            value: title, forProperty: MPMediaItemPropertyTitle, comparisonType: .equalTo))
        let duration = self.state["duration"] as? Double ?? 0
        guard
          let match = query.items?.first(where: {
            $0.artist == artist && abs($0.playbackDuration - duration) < 2 && $0.assetURL != nil
              && !$0.hasProtectedAsset
          }),
          let url = match.assetURL, let player = try? AVAudioPlayer(contentsOf: url),
          player.prepareToPlay()
        else {
          self.status = "Matching downloadable local file required"
          self.send("missing")
          return
        }
        self.audio = player
        self.send("ready")
      }
    }
  }
  func browser(
    _ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID,
    withDiscoveryInfo info: [String: String]?
  ) {
    DispatchQueue.main.async { if !self.peers.contains(peerID) { self.peers.append(peerID) } }
  }
  func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
    DispatchQueue.main.async { self.peers.removeAll { $0 == peerID } }
  }
  func session(_ session: MCSession, peer peerID: MCPeerID, didChange newState: MCSessionState) {
    DispatchQueue.main.async {
      if newState == .connected {
        self.connected = true
        self.status = ""
        self.code = ""
        self.browser.stopBrowsingForPeers()
      }
      if newState == .notConnected {
        self.connected = false
        self.stop()
        self.state = [:]
        self.status = "Disconnected"
        self.peers = []
        self.start()
      }
    }
  }
  func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
    DispatchQueue.main.async {
      guard let msg = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return
      }
      switch msg["command"] as? String {
      case "toggle":
        if self.audio?.isPlaying == true { self.audio?.pause() } else { self.audio?.play() }
      case "prepare": if self.selection == msg["selection"] as? String { self.prepare() }
      case "play":
        self.audio?.currentTime = msg["position"] as? Double ?? 0
        self.here = self.audio?.play() == true
        if !self.here { self.send("returned") }
      case "return":
        self.audio?.pause()
        self.send("returned")
        self.stop()
      case "stop": self.stop()
      default:
        self.state = msg
        if self.here { self.send("progress") }
      }
    }
  }
  func session(
    _ session: MCSession, didReceive stream: InputStream, withName name: String,
    fromPeer peerID: MCPeerID
  ) {}
  func session(
    _ session: MCSession, didStartReceivingResourceWithName name: String, fromPeer peerID: MCPeerID,
    with progress: Progress
  ) {}
  func session(
    _ session: MCSession, didFinishReceivingResourceWithName name: String,
    fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?
  ) {}
}
@main struct LinkApp: App {
  @StateObject var phone = Phone()
  var body: some Scene {
    WindowGroup {
      NavigationStack {
        List {
          if phone.connected {
            Section(phone.here ? "iPhone" : "Mac") {
              AsyncImage(url: URL(string: phone.state["art"] as? String ?? "")) { img in
                img.resizable().scaledToFit()
              } placeholder: {
                EmptyView()
              }
              Text(phone.state["title"] as? String ?? "").font(.title.bold())
              Text(phone.state["artist"] as? String ?? "")
              TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                ProgressView(
                  value: phone.here
                    ? phone.audio?.currentTime ?? 0 : phone.state["position"] as? Double ?? 0,
                  total: max(1, phone.state["duration"] as? Double ?? 1))
              }
              if !phone.here {
                HStack {
                  ForEach(["previous", "toggle", "next"], id: \.self) { cmd in
                    Button(cmd) { phone.send(cmd) }.buttonStyle(.bordered)
                  }
                }
              } else {
                Button("Play / Pause") {
                  if phone.audio?.isPlaying == true {
                    phone.audio?.pause()
                  } else {
                    phone.audio?.play()
                  }
                }
              }
              Button(phone.here ? "Return to Mac" : "Play on iPhone") { phone.send("transfer") }
              Button("Disconnect") {
                phone.session.disconnect()
                phone.stop()
              }
            }
            Section("Queue") {
              ForEach(Array((phone.state["queue"] as? [String] ?? []).enumerated()), id: \.offset) {
                item in Text(item.element)
              }
            }
          } else {
            SecureField("Pairing code", text: $phone.code).keyboardType(.numberPad)
            ForEach(phone.peers, id: \.self) { peer in
              Button(peer.displayName) { phone.invite(peer) }.disabled(phone.code.count != 6)
            }
          }
          Text(phone.status)
        }.navigationTitle("Scarrlett Link").onAppear { phone.start() }
      }.tint(.red)
    }
  }
}
