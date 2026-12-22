import SwiftUI

struct AccountPanel:View {
  @Bindable var accounts:Accounts
  @State private var globalConfirm=false
  @State private var google:Bool?
  @State private var offline=false
  @State private var history=false
  @State private var resume=false
  private var p:Player {accounts.player}
  private var db:CollectionStore {accounts.store}
  var body:some View {
    VStack(alignment:.leading,spacing:17) {
      HStack {Text("Account").font(.title.bold());Spacer();if accounts.busy {ProgressView().controlSize(.small)}}
      ScrollView {
        VStack(alignment:.leading,spacing:14) {
          if let session=accounts.session {
            Text(session.user.email ?? "Scarrlett library").font(.headline)
            if accounts.busy {Text("Syncing…")}
            else if !db.pending.isEmpty {Text("\(db.pending.count) changes waiting to sync").foregroundStyle(.secondary)}
            else if let last=accounts.lastSync,accounts.note.isEmpty,db.conflicts.isEmpty {Text("Synced "+last.formatted()).foregroundStyle(.secondary)}
            if !db.conflicts.isEmpty {
              ForEach(db.conflicts,id:\.self){key in
                VStack(alignment:.leading) {
                  Text("Changed on both Macs · "+key.prefix(28)).font(.callout)
                  HStack {
                    Button("Keep this Mac"){db.resolve(key,keepMine:true);p.restoreLibrary();accounts.sync()}
                    Button("Use cloud"){db.resolve(key,keepMine:false);p.restoreLibrary();accounts.sync()}
                  }
                }
              }
            }
            if accounts.mergePrompt {
              let source=accounts.guest.library
              let items=source.transferable
              Text("Bring your guest saves to this account?").font(.headline)
              Text("\(accounts.guest.likes.items.compactMap(SavedRecording.init).count) likes · \(source.mixes.count) playlists · \(source.pins.count) saved collections")
              Text("\(items.filter{db.rows[$0.key] != nil}.count) existing items or removals stay unchanged. Guest saves remain on this Mac.").font(.callout).foregroundStyle(.secondary)
              HStack {
                Button("Merge my saves"){accounts.merge(true)}
                Button("Keep separate"){accounts.merge(false)}
              }
            } else if !accounts.guest.library.transferable.isEmpty {
              Button("Review guest saves…"){accounts.mergePrompt=true}
            }
            Divider()
            Toggle("Sync recently played songs",isOn:consent("syncHistory",$history))
            Toggle("Sync my playback position and queue",isOn:consent("syncResume",$resume))
            if resume,case .resume(let point)=db.rows["resume"]?.value {
              Button("Resume later · "+point.song.song.title){p.restorePosition(point);accounts.accountOpen=false}.lineLimit(1)
            }
            HStack {
              Button("Sync Now"){accounts.sync()}
              Button("Export Library…"){LibraryBackup.save(db)}
            }
            Divider()
            HStack {
              Button("Sign Out on This Mac"){accounts.signOut()}
              Menu("More") {
                Button("Sign In Again…"){accounts.signIn()}
                Button("Sign Out Everywhere…"){globalConfirm=true}
              }.fixedSize()
            }
          } else {
            Text("Take your library to another Mac").font(.headline)
            Text("Save likes, personal playlists, albums, artists and lyric styles to a private Scarrlett account. Your local audio and lyric files stay on this Mac.").fixedSize(horizontal:false,vertical:true)
            Button("Continue with Google"){accounts.signIn()}.disabled(google != true || offline)
            if offline {
              Text("Couldn’t check sign-in. Reopen Account when you’re online.").foregroundStyle(.secondary)
            } else if google==false {
              Text("Google sign-in isn’t enabled for this build yet. Your library is saved on this Mac.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            } else if google==nil {Text("Checking sign-in availability…").foregroundStyle(.secondary)}
            Button("Keep using Scarrlett without an account"){accounts.accountOpen=false}
            Button("Export Library…"){LibraryBackup.save(db)}
          }
          if !accounts.note.isEmpty {Text(accounts.note).foregroundStyle(.secondary)}
          if !db.issue.isEmpty {Text(db.issue).foregroundStyle(.pink)}
        }.buttonStyle(CollectionButton()).frame(maxWidth:.infinity,alignment:.leading).disabled(accounts.busy)
      }
      HStack {
        Link("Privacy",destination:URL(string:"https://github.com/SirrCartierr/Scarrlett/blob/main/Docs/Privacy.md")!)
        Spacer()
        Button("Done"){accounts.accountOpen=false}.keyboardShortcut(.cancelAction).buttonStyle(CollectionButton())
      }
    }.padding(22).frame(width:425,height:430).preferredColorScheme(.dark)
      .onChange(of:db.owner,initial:true) {
        history=db.defaults.bool(forKey:"syncHistory")
        resume=db.defaults.bool(forKey:"syncResume")
      }
      .task(id:accounts.session?.user.id) {if accounts.session==nil {
        offline=false
        do {google=try await Cloud.googleEnabled()} catch {offline=true}
      }}
      .confirmationDialog("Sign out on all devices?",isPresented:$globalConfirm) {
        Button("Sign Out Everywhere",role:.destructive){accounts.signOut(all:true)}
      }
  }
  func consent(_ key:String,_ state:Binding<Bool>)->Binding<Bool> {
    Binding(get:{state.wrappedValue},set:{enabled in
      state.wrappedValue=enabled
      db.defaults.set(enabled,forKey:key)
      if enabled {
        if key=="syncHistory" {db.edit([.history(p.recent.compactMap(SavedRecording.init))])}
        else {p.savePosition()}
      } else {db.edit([],remove:[key=="syncHistory" ? "history":"resume"])}
    })
  }
}
