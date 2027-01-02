@preconcurrency import MultipeerConnectivity
import Network
import SwiftUI

@MainActor @Observable final class RemoteControls {
  weak var player: Player?
  var volume = 50
  func apply(_ cmd: String) {
    guard let p = player else { return }
    switch cmd {
    case "toggle": p.control(.toggle)
    case "previous": p.control(.previous)
    case "next": p.control(.next)
    case "up": p.control(.volume(min(100, p.volume + p.volumeStep)))
    case "down": p.control(.volume(max(0, p.volume - p.volumeStep)))
    case "mute":
      if p.volume > 0 {
        volume = p.volume
        p.control(.volume(0))
      } else {
        p.control(.volume(volume))
      }
    default: break
    }
  }
  var deck = false
  var connected = false
  var deckError = ""
  private var listener: NWListener?
  private var device: NWConnection?
  private var lastState = ""
  func setDeck(_ on: Bool) {
    listener?.cancel()
    listener = nil
    device?.cancel()
    device = nil
    connected = false
    deckRequest = false
    deck = on
    deckError = ""
    guard on else { return }
    do {
      let params = NWParameters.tcp
      params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: 49371)
      let server = try NWListener(using: params)
      listener = server
      server.stateUpdateHandler = { [weak self] state in
        if case .failed = state {
          Task { @MainActor in
            guard let self, self.listener === server else { return }
            self.setDeck(false)
            self.deckError = "Local port unavailable"
          }
        }
      }
      server.newConnectionHandler = { [weak self] c in
        Task { @MainActor in
          guard let self, self.listener === server, self.device == nil else {
            c.cancel()
            return
          }
          self.device = c
          c.start(queue: .main)
          self.receive(c, "")
        }
      }
      server.start(queue: .main)
    } catch {
      deck = false
      deckError = "Cannot start local controls"
    }
  }
  var deckCode = ""
  var deckRequest = false
  func approveDeck(_ allow: Bool) {
    deckRequest = false
    if allow {
      connected = true
      lastState = ""
      publish()
    } else {
      device?.cancel()
      device = nil
    }
  }
  private func receive(_ c: NWConnection, _ prefix: String) {
    c.receive(minimumIncompleteLength: 1, maximumLength: 256) { [weak self] data, _, done, error in
      Task { @MainActor in
        guard let self, self.device === c else { return }
        let buffer = prefix + String(decoding: data ?? Data(), as: UTF8.self)
        guard !done, error == nil, buffer.count < 512 else {
          self.connected = false
          self.approveDeck(false)
          return
        }
        var lines = buffer.components(separatedBy: "\n")
        let tail = lines.removeLast()
        for line in lines {
          if self.connected {
            self.apply(line)
          } else if line.hasPrefix("Scarrlett Deck 1 "), line.count == 23,
            line.suffix(6).allSatisfy({ $0.isNumber })
          {
            self.deckCode = String(line.suffix(6))
            self.deckRequest = true
          }
        }
        self.receive(c, tail)
      }
    }
  }
  func publish() {
    guard let p = player else { return }
    if connected {
      let state = (p.playing ? "Playing" : "Paused") + " " + String(p.volume) + "\n"
      if state != lastState {
        device?.send(content: Data(state.utf8), completion: .idempotent)
        lastState = state
      }
    }
    if phoneConnected {
      var state: [String: Any] = [
        "title": p.info?.title ?? "", "artist": p.info?.artist ?? "", "position": p.time,
        "duration": p.duration, "playing": p.playing,
        "queue": p.upcoming.prefix(20).map { $0.song.title }, "selection": p.selectionID.uuidString,
      ]
      if let art = p.current?.image, let url = URL(string: art), url.scheme == "https",
        let host = url.host,
        host.hasSuffix(".ytimg.com") || host.hasSuffix(".googleusercontent.com")
          || host.hasSuffix(".ggpht.com")
      {
        state["art"] = art
      }
      send(state)
    }
  }
  var bridgePending: Bool { bridge?.reply != nil }
  var phone = false
  var phoneConnected = false
  var code = ""
  var request = ""
  var phoneStatus = ""
  var onPhone = false
  var phoneTime = 0.0
  var phonePlaying = false
  private var session: MCSession?
  private var advertiser: MCNearbyServiceAdvertiser?
  private var bridge: PhoneBridge?
  private var expiry: Task<Void, Never>?
  private var handoff: UUID?
  func setPhone(_ enabled: Bool) {
    expiry?.cancel()
    advertiser?.stopAdvertisingPeer()
    session?.disconnect()
    session = nil
    advertiser = nil
    bridge = nil
    request = ""
    phoneConnected = false
    phone = enabled
    code = ""
    phoneStatus = ""
    onPhone = false
    handoff = nil
    guard enabled else { return }
    let peer = MCPeerID(displayName: "Scarrlett " + String(Int.random(in: 100...999)))
    let s = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
    let a = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: nil, serviceType: "scarrlett-link")
    let b = PhoneBridge(self)
    session = s
    advertiser = a
    bridge = b
    s.delegate = b
    a.delegate = b
    code = String(Int.random(in: 100000...999999))
    a.startAdvertisingPeer()
    expiry = Task { [weak self] in
      try? await Task.sleep(for: .seconds(90))
      if !Task.isCancelled, self?.phoneConnected == false {
        self?.setPhone(false)
        self?.phoneStatus = "Pairing expired"
      }
    }
  }
  func invite(_ source: PhoneBridge, _ name: String, _ input: String, _ reply: InviteReply) {
    guard bridge === source, !code.isEmpty, input == code, request.isEmpty else {
      reply.call(false, nil)
      return
    }
    code = ""
    request = name
    source.reply = reply
  }
  func approvePhone(_ allow: Bool) {
    bridge?.reply?.call(allow, allow ? session : nil)
    bridge?.reply = nil
    if !allow {
      setPhone(false)
    } else {
      advertiser?.stopAdvertisingPeer()
      phoneStatus = "Connecting…"
    }
  }
  func state(_ source: PhoneBridge, _ active: Bool) {
    guard source === bridge else { return }
    if active {
      phoneConnected = true
      expiry?.cancel()
      phoneStatus = request
      publish()
    } else {
      setPhone(false)
      phoneStatus = "Disconnected"
    }
  }
  func send(_ object: [String: Any]) {
    if let session, let d = try? JSONSerialization.data(withJSONObject: object) {
      try? session.send(d, toPeers: session.connectedPeers, with: .reliable)
    }
  }
  func transfer() {
    guard let p = player, phoneConnected else { return }
    if onPhone {
      send(["command": "return"])
    } else {
      handoff = p.selectionID
      send(["command": "prepare", "selection": p.selectionID.uuidString])
    }
  }
  func command(_ source: PhoneBridge, _ data: Data) {
    guard source === bridge, phoneConnected, let p = player,
      let msg = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let cmd = msg["command"] as? String
    else { return }
    switch cmd {
    case "progress":
      guard onPhone else { return }
      if let time = msg["position"] as? Double, time.isFinite, (0...86400).contains(time) {
        phoneTime = time
      }
      phonePlaying = msg["playing"] as? Bool ?? false
    case "transfer": transfer()
    case "ready":
      guard handoff == p.selectionID, msg["selection"] as? String == p.selectionID.uuidString,
        p.playing
      else { return }
      p.control(.toggle)
      onPhone = true
      phoneTime = p.time
      phonePlaying = true
      send(["command": "play", "position": p.time])
    case "missing":
      phoneStatus = "No matching local song on phone"
      handoff = nil
    case "returned":
      guard onPhone else { return }
      onPhone = false
      if p.selectionID == handoff, let t = msg["position"] as? Double {
        p.seek(t)
        if !p.playing { p.control(.toggle) }
      }
      handoff = nil
    default: if !onPhone { apply(cmd) }
    }
  }
  func reconcile() {
    if onPhone, let p = player, p.playing || p.selectionID != handoff {
      send(["command": "stop"])
      onPhone = false
      handoff = nil
    }
  }
}

final class InviteReply: @unchecked Sendable {
  let call: (Bool, MCSession?) -> Void
  init(_ handler: @escaping (Bool, MCSession?) -> Void) { call = handler }
}
final class PhoneBridge: NSObject, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate,
  @unchecked Sendable
{
  @MainActor weak var remote: RemoteControls?
  @MainActor var reply: InviteReply?
  @MainActor init(_ r: RemoteControls) { remote = r }
  func advertiser(
    _ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peer: MCPeerID,
    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void
  ) {
    let name = peer.displayName
    let code = String(decoding: context ?? Data(), as: UTF8.self)
    let response = InviteReply(invitationHandler)
    Task { @MainActor in remote?.invite(self, name, code, response) }
  }
  func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error)
  {
    Task { @MainActor in remote?.state(self, false) }
  }
  func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
    guard state != .connecting else { return }
    Task { @MainActor in remote?.state(self, state == .connected) }
  }
  func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
    Task { @MainActor in remote?.command(self, data) }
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
