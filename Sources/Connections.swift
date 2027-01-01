import SwiftUI

@MainActor @Observable final class ConnectionHub {
  let spotify = PlaylistBridge(), brainz = ListeningService(), remote = RemoteControls()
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
    spotify.start(player)
    brainz.start(player, "listenbrainz")
    remote.player = player
    let worker = Task { await presence(player) }
    while !Task.isCancelled {
      remote.reconcile()
      remote.publish()
      let position = remote.onPhone ? remote.phoneTime : player.time
      let playing = remote.onPhone ? remote.phonePlaying : player.playing
      brainz.poll(player, position, playing)
      try? await Task.sleep(for: .milliseconds(500))
    }
    worker.cancel()
    spotify.task?.cancel()
    spotify.migration.task?.cancel()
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
        SpotifyForm(model: hub.spotify, p: p)
          .onAppear { hub.spotify.restoreIfNeeded(p) }
        Divider()
        ServiceForm(model: hub.brainz)
          .onAppear { hub.brainz.restoreIfNeeded() }
      case .remote: DeviceForm(model: hub.remote)
      default: DiscordForm(hub: hub, p: p)
      }
    }.textFieldStyle(.roundedBorder).toggleStyle(.switch).buttonStyle(ConnectionButton())
      .environment(\.colorScheme, .dark).foregroundStyle(.white)
  }
}
private struct ServiceForm: View {
  let model: ListeningService
  @State private var token = ""
  @State private var server = ""
  @State private var confirm = false
  private var endpoint: String? { try? ListenAccount.endpoint(server) }
  private func connect() {
    if let endpoint {
      model.connect(ListenAccount(token: token, server: endpoint))
    }
  }
  var body: some View {
    HStack {
      Text("ListenBrainz").font(.headline)
      Spacer()
      if model.busy { ProgressView().controlSize(.small) }
      if model.needsUnlock {
        Button("Unlock ListenBrainz…") { model.restoreIfNeeded(interactive: true) }
      } else if model.user.isEmpty {

        Button("Sign in") {
          model.connect(ListenAccount(server: "https://api.listenbrainz.org")) {
            try await Grant.login(spotify: false)
          }
        }.disabled(model.busy)
      } else {
        Button("Disconnect") { model.disconnect() }
      }
    }
    Text("Share current playback and listening history with this service.").font(.callout)
      .foregroundStyle(.secondary)

    if model.user.isEmpty && !model.needsUnlock {
      DisclosureGroup("Use a token or custom server") {
        VStack(alignment: .leading, spacing: 10) {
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

          Button("Connect") { if server.isEmpty { connect() } else { confirm = true } }.disabled(
            model.busy || token.isEmpty || endpoint == nil)
        }.padding(.top, 8)
      }
    } else if !model.user.isEmpty {
      Label(model.user, systemImage: "checkmark.circle")
      Toggle("Queue listens offline",isOn:Binding(get:{model.offline},set:{model.offline=$0}))
        .help("Hold new listens on this Mac and suspend Now Playing until switched off.")
      if model.browserLogin {
        Button("Sign in again") { model.renew() }.disabled(model.busy)
      } else if model.canRefresh {
        DisclosureGroup("Update token") {
          HStack {
            SecureField("Replacement user token", text: $token)
            Button("Update token") {
              model.renew(token)
              token = ""
            }.disabled(token.isEmpty || model.busy)
          }
        }
      }
    }
    if !model.status.isEmpty {
      Text(LocalizedStringKey(model.status)).font(.callout)
      if !model.user.isEmpty && model.status.contains("queued") && !model.offline {
        Button("Retry") { model.retryNow() }
      }
    }
    Color.clear.frame(height: 0).onChange(of: model.user) {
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
    PresencePreview(hub: hub, p: p)
    if !hub.options.hidden {
      VStack(alignment: .leading, spacing: 12) {
        Label("Discord card", systemImage: "rectangle.stack").font(.headline)
        choice("Status text", $hub.options.status, ["Line 1", "Line 2", "App name"])
        Text("App name follows the registered Discord application.").font(.caption).foregroundStyle(
          .secondary)
        Divider()
        let fields = ["Song title", "Artist", "Album", "None"]
        choice("Line 1", $hub.options.line1, fields, $hub.options.link1)
        choice("Line 2", $hub.options.line2, fields, $hub.options.link2)
        HStack {
          Text("Album art")
          Spacer()
          link($hub.options.artLink).disabled(!hub.options.art)
          Toggle("Album art", isOn: $hub.options.art).labelsHidden()
        }
        if hub.options.art {
          choice("Line 3", $hub.options.line3, fields)
          choice("Badge", $hub.options.badge, ["None", "App icon", "Artist photo"])
        }
        HStack {
          Text("Time")
          Spacer()
          Toggle("Time", isOn: $hub.options.time).labelsHidden()
        }
      }.padding(16).connectionPanel()
      VStack(alignment: .leading, spacing: 12) {
        Toggle(isOn: $hub.options.buttons) {
          Label("Discord buttons", systemImage: "link").font(.headline)
        }
        if hub.options.buttons {
          let actions = ["Song", "Album", "Artist", "None"]
          choice("First button", $hub.options.first, actions)
          choice("Second button", $hub.options.second, actions)
          Text("Only other viewers see available links.").font(.caption).foregroundStyle(.secondary)
        }
      }.padding(16).connectionPanel()
    }
  }
  func link(_ value: Binding<Bool>) -> some View {
    Button {
      value.wrappedValue.toggle()
    } label: {
      Image(systemName: "link").foregroundStyle(
        value.wrappedValue ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
    }.accessibilityLabel("Link").accessibilityValue(value.wrappedValue ? "On" : "Off").help(
      "Link to YouTube Music")
  }
  func choice(
    _ title: LocalizedStringKey, _ selected: Binding<String>, _ values: [String],
    _ linked: Binding<Bool>? = nil
  ) -> some View {
    HStack {
      Text(title)
      Spacer()
      if let linked { link(linked).disabled(selected.wrappedValue == "None") }
      Menu {
        ForEach(values, id: \.self) { value in
          Button {
            selected.wrappedValue = value
          } label: {
            if value == selected.wrappedValue {
              Label(LocalizedStringKey(value), systemImage: "checkmark")
            } else {
              Text(LocalizedStringKey(value))
            }
          }
        }
      } label: {
        Text(LocalizedStringKey(selected.wrappedValue)).frame(
          maxWidth: .infinity, alignment: .leading)
      }.menuStyle(.borderlessButton).frame(width: 120).padding(.horizontal, 10).padding(
        .vertical, 5
      ).background(.white.opacity(0.09), in: .rect(cornerRadius: 9)).accessibilityLabel(title)
    }
  }
}
private struct PresencePreview: View {
  let hub: ConnectionHub, p: Player
  var card: PresenceCard {
    var c = PresenceCard(p, hub.options)
    if hub.remote.onPhone {
      c.position = hub.remote.phoneTime
      c.playing = hub.remote.phonePlaying
    }
    return c
  }
  var body: some View {
    let c = card
    let o = hub.options
    let tint = Color(rgb: p.accent)
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Label("Local preview", systemImage: "waveform").font(.headline)
        Spacer()
        Text(c.payload() == nil ? "Activity hidden" : c.playing ? "Playing" : "Paused").font(
          .caption.weight(.medium)
        ).foregroundStyle(.secondary)
      }
      if c.song == nil || o.hidden {
        Label("Listening to Scarrlett", systemImage: "headphones").font(.title3.bold())
      } else {
        HStack(spacing: 14) {
          if o.art {
            Group {
              if let cover = p.cover {
                Image(nsImage: cover).resizable().scaledToFill()
              } else {
                Image(systemName: "music.note").font(.largeTitle)
              }
            }.frame(width: 72, height: 72).background(.thinMaterial).clipShape(
              .rect(cornerRadius: 14)
            )
            .overlay(alignment: .bottomTrailing) {
              if o.badge == "App icon" {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 26, height: 26)
              } else if o.badge == "Artist photo", let image = c.artistImage {
                AsyncImage(url: URL(string: image)) { i in
                  i.resizable().scaledToFill()
                } placeholder: {
                  Color.clear
                }.frame(width: 24, height: 24).clipShape(Circle())
              }
            }
          }
          VStack(alignment: .leading, spacing: 4) {
            Text("Listening to Scarrlett").font(.caption.weight(.medium)).foregroundStyle(
              .secondary)
            if !c.text(o.line1).isEmpty {
              Text(c.text(o.line1)).font(.system(.title3, design: .rounded, weight: .bold))
            }
            if !c.text(o.line2).isEmpty { Text(c.text(o.line2)).font(.body) }
            if o.art && !c.text(o.line3).isEmpty {
              Text(c.text(o.line3)).font(.caption).foregroundStyle(.secondary)
            }
          }.lineLimit(1)
        }
        if o.time && c.playing && c.duration > 0 {
          ProgressView(value: min(1, max(0, c.position / c.duration))).tint(tint)
        }
        if !c.actions.isEmpty {
          ViewThatFits {
            HStack { actions(c) }
            VStack { actions(c) }
          }
        }
        Divider()
        HStack {
          Text("Member list").foregroundStyle(.secondary)
          Spacer()
          Label(
            o.status == "App name" ? "Scarrlett" : c.text(o.status == "Line 1" ? o.line1 : o.line2),
            systemImage: "music.note"
          ).lineLimit(1)
        }.font(.caption)
      }
    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(
      LinearGradient(
        colors: [tint.opacity(0.20), tint.opacity(0.025)], startPoint: .topLeading,
        endPoint: .bottomTrailing), in: .rect(cornerRadius: 18)
    ).connectionPanel()
  }
  func actions(_ c: PresenceCard) -> some View {
    ForEach(c.actions.indices, id: \.self) { i in
      Text(c.actions[i]["label"] ?? "").font(.caption.bold()).fixedSize().padding(.horizontal, 12)
        .padding(.vertical, 7).background(.thinMaterial, in: Capsule())
    }
  }
}

struct ConnectionButton: ButtonStyle {
  @Environment(\.isEnabled) var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.callout.weight(.semibold)).foregroundStyle(.white).padding(
      .horizontal, 12
    ).padding(.vertical, 6).background(
      .white.opacity(configuration.isPressed ? 0.25 : 0.12), in: Capsule()
    ).opacity(enabled ? 1 : 0.5)
  }
}
extension View {
  fileprivate func connectionPanel() -> some View {
    self.scarrlettGlass(18)
  }
}
