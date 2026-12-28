import SwiftUI

@MainActor @Observable final class ConnectionHub {
  let last = ListeningService(), brainz = ListeningService(), remote = RemoteControls()
  var options = PresenceOptions() {
    didSet { defaults?.set(try? JSONEncoder().encode(options), forKey: "discord137") }
  }
  var rpcStatus = "Disconnected"
  private var defaults: UserDefaults?
  private let pipe = DiscordPipe()
  func run(_ player: Player) async {
    defaults = player.library.defaults
    options =
      (try? JSONDecoder().decode(
        PresenceOptions.self, from: defaults?.data(forKey: "discord137") ?? Data()))
      ?? PresenceOptions()
    last.start(player, "lastfm")
    brainz.start(player, "listenbrainz")
    remote.player = player
    let worker = Task { await presence(player) }
    while !Task.isCancelled {
      remote.reconcile()
      remote.publish()
      let position = remote.onPhone ? remote.phoneTime : player.time
      let playing = remote.onPhone ? remote.phonePlaying : player.playing
      last.poll(player, position, playing)
      brainz.poll(player, position, playing)
      try? await Task.sleep(for: .milliseconds(500))
    }
    worker.cancel()
    last.stop()
    brainz.stop()
    remote.setDeck(false)
    remote.setPhone(false)
    await pipe.close()
  }
  private func presence(_ p: Player) async {
    var previous: Data?
    var client = ""
    var deadline = Date.distantPast
    var lastPosition = 0.0
    var lastSelection: UUID?
    var lastOptions: PresenceOptions?
    var lastPlaying = false
    while !Task.isCancelled {
      if options.enabled && options.valid {
        var card = PresenceCard(p, options)
        if remote.onPhone {
          card.playing = remote.phonePlaying
          card.position = remote.phoneTime
        }
        let data = card.payload()
        if lastSelection != p.selectionID || lastOptions != options || lastPlaying != card.playing
          || abs(card.position - lastPosition) > 3 || (data == nil) != (previous == nil)
          || client != options.client || Date() >= deadline
        {
          lastSelection = p.selectionID
          lastOptions = options
          lastPlaying = card.playing
          client = options.client
          previous = data
          let success = await pipe.update(client, data)
          rpcStatus =
            success
            ? (data == nil ? "Connected · hidden" : "Published")
            : "Check Discord and application ID"
          deadline = Date().addingTimeInterval(success ? 15 : 5)
        }
        lastPosition = card.position
      } else if !client.isEmpty {
        await pipe.close()
        client = ""
        rpcStatus = "Disconnected"
      }
      try? await Task.sleep(for: .milliseconds(750))
    }
  }
}
struct ConnectionLifecycle: ViewModifier {
  let p: Player
  @State private var hub = ConnectionHub()
  func body(content: Content) -> some View {
    content.environment(hub).task { await hub.run(p) }
  }
}

struct ConnectionsView: View {
  let p: Player, item: SettingItem
  @Environment(ConnectionHub.self) private var hub
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      switch item {
      case .listens:
        ServiceForm(model: hub.last, isLast: true)
        Divider()
        ServiceForm(model: hub.brainz, isLast: false)
      case .remote: DeviceForm(model: hub.remote)
      default: DiscordForm(hub: hub, p: p)
      }
    }.textFieldStyle(.roundedBorder).toggleStyle(.switch).buttonStyle(.bordered)
  }
}
private struct ServiceForm: View {
  let model: ListeningService, isLast: Bool
  @State private var key = ""
  @State private var secret = ""
  @State private var token = ""
  @State private var server = ""
  @State private var confirm = false
  private var endpoint: String? { try? ListenAccount.endpoint(server) }
  private func connect() {
    if isLast {
      model.connect(ListenAccount(key: key, secret: secret))
    } else if let endpoint {
      model.connect(ListenAccount(token: token, server: endpoint))
    }
  }
  var body: some View {
    HStack {
      Text(isLast ? "Last.fm" : "ListenBrainz").font(.headline)
      Spacer()
      if model.busy { ProgressView().controlSize(.small) }
      if model.user.isEmpty {
        if model.awaiting { Button("Cancel") { model.disconnect() } }
        Button(model.awaiting ? "Finish sign-in" : "Connect") {
          if !isLast && !server.isEmpty { confirm = true } else { connect() }
        }.disabled(
          model.busy
            || (!model.awaiting
              && (isLast ? key.isEmpty || secret.isEmpty : token.isEmpty || endpoint == nil))
        )
      } else {
        Button("Disconnect") { model.disconnect() }
      }
    }
    Text("Share current playback and listening history with this service.").font(.callout)
      .foregroundStyle(.secondary)
    if model.user.isEmpty && !model.awaiting {
      if isLast {
        SecureField("API key", text: $key)
        SecureField("Shared secret", text: $secret)
        Link(
          "My Last.fm applications", destination: URL(string: "https://www.last.fm/api/accounts")!
        ).buttonStyle(.plain).foregroundStyle(.tint).underline()
        Link(
          "Create an API account",
          destination: URL(string: "https://www.last.fm/api/account/create")!
        ).buttonStyle(.plain).foregroundStyle(.tint).underline()
      } else {
        SecureField("User token", text: $token)
        Link(
          "Get your ListenBrainz token",
          destination: URL(string: "https://listenbrainz.org/settings/")!
        ).buttonStyle(.plain).foregroundStyle(.tint).underline()
        TextField("Server · leave blank for ListenBrainz", text: $server).onChange(of: server) {
          token = ""
        }
        Text("Changing servers clears the token.").font(.caption).foregroundStyle(.secondary)
          .alert("Send token to this server?", isPresented: $confirm) {
            Button("Connect") { connect() }
            Button("Cancel", role: .cancel) {}
          } message: {
            Text(endpoint ?? "")
          }
      }
    } else if !model.user.isEmpty {
      Label(model.user, systemImage: "checkmark.circle")
    }
    if !model.status.isEmpty {
      Text(LocalizedStringKey(model.status)).font(.callout)
      if !model.user.isEmpty { Button("Retry") { model.retryNow() } }
    }
    Color.clear.frame(height: 0).onChange(of: model.user) {
      key = ""
      secret = ""
      token = ""
    }
  }
}
private struct DeviceForm: View {
  let model: RemoteControls
  var body: some View {
    Toggle("Stream Deck", isOn: Binding(get: { model.deck }, set: model.setDeck)).font(.headline)
    Text("Control this Mac using the Scarrlett Stream Deck plugin.").foregroundStyle(.secondary)
    if model.deckRequest {
      Text("Match this code on your Stream Deck before allowing control.")
      Text(model.deckCode).font(.title.monospacedDigit())
      HStack {
        Button("Allow") { model.approveDeck(true) }
        Button("Deny") { model.approveDeck(false) }
      }
    } else if model.deck {
      Text(model.connected ? "Connected" : "Waiting for plugin")
    }
    if !model.deckError.isEmpty { Text(model.deckError) }
    Divider()
    Text("Scarrlett on your phone").font(.headline)
    Toggle("Scarrlett Link", isOn: Binding(get: { model.phone }, set: model.setPhone))
    Text(
      "Open the iPhone companion nearby. Pair for this session to control playback or switch to a matching song in your phone library."
    ).foregroundStyle(.secondary)
    if !model.code.isEmpty {
      Text(model.code).font(.title.monospacedDigit())
      Text("Expires in 90 seconds")
    }
    if !model.request.isEmpty && model.bridgePending {
      Text(model.request)
      HStack {
        Button("Pair") { model.approvePhone(true) }
        Button("Decline") { model.approvePhone(false) }
      }
    }
    if !model.phoneStatus.isEmpty { Text(model.phoneStatus) }
    if model.phoneConnected {
      if model.onPhone {
        Text("iPhone · " + String(Int(model.phoneTime)) + " s")
        Button("Play / Pause") { model.send(["command": "toggle"]) }
      }
      HStack {
        Button(model.onPhone ? "Return to Mac" : "Play on iPhone") { model.transfer() }.disabled(
          !model.onPhone && model.player?.playing != true)
        Button("Forget") { model.setPhone(false) }
      }
    }
  }
}
private struct DiscordForm: View {
  @Bindable var hub: ConnectionHub
  let p: Player
  var body: some View {
    Text("Discord").font(.headline)
    Text("Show your listening activity on Discord.").foregroundStyle(.secondary)
    TextField("Application ID", text: $hub.options.client).disabled(hub.options.enabled)
    Link(
      "Discord Developer Portal",
      destination: URL(string: "https://discord.com/developers/applications")!
    ).buttonStyle(.plain).foregroundStyle(.tint).underline()
    Toggle("Rich Presence", isOn: $hub.options.enabled).disabled(
      !hub.options.valid && !hub.options.enabled)
    Text(LocalizedStringKey(hub.rpcStatus)).foregroundStyle(.secondary)
    Toggle("Show when paused", isOn: $hub.options.paused)
    Toggle("Hide details", isOn: $hub.options.hidden)
    Divider()
    PresencePreview(p: p, o: hub.options)
    Divider()
    VStack(alignment: .leading, spacing: 10) {
      Text("Discord status").font(.headline)
      choice("Status text", $hub.options.status, ["Line 1", "Line 2", "App name"])
      Text("App name follows the registered Discord application.").foregroundStyle(.secondary)
      Divider()
      Text("Discord card").font(.headline)
      let fields = ["Song title", "Artist", "Album", "None"]
      HStack {
        choice("Line 1", $hub.options.line1, fields)
        link($hub.options.link1)
      }
      HStack {
        choice("Line 2", $hub.options.line2, fields)
        link($hub.options.link2)
      }
      HStack {
        Toggle("Album art", isOn: $hub.options.art)
        link($hub.options.artLink).disabled(!hub.options.art)
      }
      choice("Badge", $hub.options.badge, ["None", "App icon", "Artist photo"]).disabled(
        !hub.options.art)
      choice("Line 3", $hub.options.line3, fields).disabled(!hub.options.art)
      Toggle("Time", isOn: $hub.options.time)
      Divider()
      Text("Discord buttons").font(.headline)
      Toggle("Buttons", isOn: $hub.options.buttons)
      let buttons = ["Song", "Album", "Artist", "None"]
      choice("First button", $hub.options.first, buttons).disabled(!hub.options.buttons)
      choice("Second button", $hub.options.second, buttons).disabled(!hub.options.buttons)
      Text("Only other viewers see available links.").foregroundStyle(.secondary)
    }.disabled(hub.options.hidden)
  }
  func link(_ binding: Binding<Bool>) -> some View {
    Toggle("Link", systemImage: "link", isOn: binding).toggleStyle(.button).labelsHidden().help(
      "Link to YouTube Music")
  }
  func choice(_ label: LocalizedStringKey, _ binding: Binding<String>, _ values: [String])
    -> some View
  {
    Picker(label, selection: binding) {
      ForEach(values, id: \.self) { value in Text(LocalizedStringKey(value)).tag(value) }
    }
  }
}
private struct PresencePreview: View {
  let p: Player, o: PresenceOptions
  var body: some View {
    let card = PresenceCard(p, o)
    HStack {
      Text("Local preview").bold()
      Spacer()
      Text(p.playing ? "Playing" : "Paused")
    }
    if !o.enabled || card.payload() == nil { Text("Activity hidden").foregroundStyle(.secondary) }
    ViewThatFits {
      HStack(alignment: .top) {
        profile(card).frame(width: 250)
        member(card).frame(width: 170)
      }
      VStack(alignment: .leading) {
        profile(card)
        member(card)
      }
    }
  }
  func profile(_ card: PresenceCard) -> some View {
    VStack(alignment: .leading) {
      Text("Profile card").font(.caption)
      Text("Listening to Scarrlett").bold()
      if !o.hidden {
        HStack {
          if o.art, let image = p.cover {
            Image(nsImage: image).resizable().scaledToFill().frame(width: 52, height: 52).clipShape(
              .rect(cornerRadius: 9))
          }
          VStack(alignment: .leading) {
            Text(card.text(o.line1)).bold()
            Text(card.text(o.line2))
            if o.art { Text(card.text(o.line3)) }
          }
        }
        if o.time && p.playing && p.duration > 0 {
          ProgressView(value: min(1, max(0, p.time / p.duration)))
        }
        ForEach(card.actions.indices, id: \.self) { i in
          Text(card.actions[i]["label"] ?? "").font(.caption).padding(6).crystal()
        }
      }
    }.lineLimit(1).padding(12).frame(maxWidth: .infinity, alignment: .leading).crystal()
  }
  func member(_ card: PresenceCard) -> some View {
    VStack(alignment: .leading) {
      Text("Member list").font(.caption)
      Label(
        o.hidden || o.status == "App name"
          ? "Scarrlett" : card.text(o.status == "Line 1" ? o.line1 : o.line2),
        systemImage: "music.note")
    }
    .padding(12).frame(maxWidth: .infinity, alignment: .leading).crystal()
  }
}
