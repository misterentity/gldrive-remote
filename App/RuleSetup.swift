import SwiftUI

private func setting(_ path:String,_ value:J,add:Bool = false)->J {
    .object(["op":.string(add ? "add" : "replace"),"path":.string(path),"value":value])
}
private struct ReviewSettings:View {
    let changes:[J]
    let revision:J
    let summary:String
    let reload:()->Void
    @State private var confirmed:[J] = []
    @State private var errorText = ""
    @State private var checking = false
    @Environment(Remote.self) var remote
    var body:some View {
        if !changes.isEmpty && !revision.text.isEmpty && remote.tool("config_patch") != nil {
            EntryCard(title:"Review changes",subtitle:"Applies to this PC") {
                Text(summary)
                ForEach(changes,id:\.self) { change in
                    Text(change["path"].text+" → "+change["value"].json).font(.system(.caption,design:.monospaced))
                }
                if confirmed == changes {
                    ActionButton(title:"Save on PC",icon:"checkmark.shield",tool:"config_patch",args:["expectedRevision":revision,"operations":.list(changes)],context:summary+"\nThis changes desktop automation for all devices.") { _ in reload() }
                } else {
                    Button("Validate on PC") {
                        let draft = changes
                        checking = true; errorText = ""
                        Task {
                            defer { checking = false }
                            do {
                                let response = try await remote.run("config_preview",["operations":.list(draft)])
                                guard response["valid"] != .flag(false),response["errors"].array.isEmpty else { throw Problem("The PC rejected these settings.") }
                                confirmed = draft
                            } catch { errorText = error.localizedDescription }
                        }
                    }.disabled(checking || !remote.connected)
                }
                if !errorText.isEmpty { Text(errorText).foregroundStyle(Color.warning) }
            }
        }
    }
}
struct WatchlistSetup:View {
    @State private var version = 0
    @Environment(Remote.self) var remote
    @Environment(WishStore.self) var store
    @State private var receipt:J = .null
    var body:some View {
        Text("Import Plex Watchlist titles into GlDrive. Manual wishlist choices are preserved. PC download rules can act on new titles. Nothing is written back to Plex.").font(.footnote)
        DeskRead(name:"plex.watchlist_status",revision:version) { value in
            let enabled = value["enabled"].yes
            let last = receipt == .null ? value["last"] : receipt
            EntryCard(title:enabled ? "Sync enabled" : "Sync off",subtitle:"Every "+value["intervalMinutes"].text+" minutes") {
                if last != .null {
                    Text(last["status"].text)
                    ForEach(["added","existing","completed","skipped"],id:\.self) { key in
                        if last[key] != .null { LabeledContent(key.capitalized,value:last[key].text) }
                    }
                }
                if enabled {
                    ActionButton(title:"Sync now",icon:"arrow.triangle.2.circlepath",tool:"plex.watchlist_sync",args:[:],context:"Import titles and update wishlist ownership on the PC.") { result in
                        receipt = result; version += 1; Task { await store.load(remote) }
                    }
                }
            }
            if remote.tool("config_patch") != nil {
                DisclosureGroup(enabled ? "Turn off sync" : "Set up sync") {
                    DeskRead(name:"config_get",revision:version) { config in
                        if config["value"]["plex"]["watchlistSyncEnabled"] == .flag(enabled) {
                            ReviewSettings(changes:[setting("/plex/watchlistSyncEnabled",.flag(!enabled))],revision:config["revision"],summary:enabled ? "Disable automatic watchlist imports." : "Enable recurring imports from the linked Plex account.") { version += 1 }
                        }
                    }
                }.rowStyle()
            }
        }
        JumpLink(title:"View wishlist",icon:"star",route:.wishes)
    }
}
struct RuleSetup:View {
    @State private var version = 0
    var body:some View {
        Text("Changes apply to future desktop decisions. Validate each draft and approve it before it runs.").font(.footnote)
        DeskRead(name:"config_get",revision:version) { config in
            RuleDraft(config:config) { version += 1 }.id(config["revision"])
        }
        JumpLink(title:"Review recovery options",icon:"wrench.and.screwdriver",route:.station("recovery"))
        JumpLink(title:"All desktop settings",icon:"gearshape",route:.group("Settings"))
    }
}
private struct RuleDraft:View {
    let config:J
    let reload:()->Void
    @State private var draft:[String:J] = [:]
    @State private var site = -1
    @State private var channel = ""
    @State private var section = ""
    @State private var race = false
    @State private var layout = 0
    private var value:J { config["value"] }
    private var servers:[J] { value["servers"].array }
    private func saved(_ key:String)->J {
        key.split(separator:"/").reduce(value) { $0[String($1)] }
    }
    @ViewBuilder private func toggle(_ title:String,_ path:String)->some View {
        if case .flag = saved(path) {
            Toggle(title,isOn:Binding(get:{ (draft[path] ?? saved(path)).yes },set:{ draft[path] = .flag($0) }))
        }
    }
    @ViewBuilder private func number(_ title:String,_ path:String,_ range:ClosedRange<Int>)->some View {
        if case .number = saved(path) {
            let val = Int((draft[path] ?? saved(path)).double)
            Stepper("\(title) · \(val)",value:Binding(get:{ val },set:{ draft[path] = .number(Decimal($0)) }),in:range)
        }
    }
    var body:some View {
        EntryCard(title:"Wishlist matching") {
            toggle("Download matching wishes","/downloads/autoDownloadWishlist")
            toggle("Skip incomplete releases","/downloads/skipIncompleteReleases")
            toggle("Prefer the fastest source","/downloads/preferFastestWantedSource")
            toggle("Wait for better matches","/downloads/wantedDecisionWindowEnabled")
            number("Decision window in minutes","/downloads/wantedDecisionWindowMinutes",1...120)
        }
        EntryCard(title:"Retry and repair") {
            number("Download retries","/downloads/maxRetries",0...10)
            number("Retry delay in seconds","/downloads/retryDelaySeconds",1...600)
            toggle("Repair using SFV checks","/downloads/sfvRepairEnabled")
            Text("For a server that stays offline, review its status before remounting in Recovery.")
        }
        EntryCard(title:"Race queue") {
            toggle("Consider release size","/spread/sizeAwareRaceQueue")
            toggle("Auto-race notifications","/spread/autoRaceOnNotification")
        }
        let changed = draft.keys.sorted().filter { saved($0) != draft[$0] }
        ReviewSettings(changes:changed.map { setting($0,draft[$0] ?? .null) },revision:config["revision"],
            summary:changed.map { key in String(key.split(separator:"/").last ?? "").pretty+" · "+saved(key).text+" → "+(draft[key]?.text ?? "") }.joined(separator:"\n"),reload:reload)
        EntryCard(title:"Channel announcement rule") {
            Picker("Server",selection:$site) {
                Text("Choose a server").tag(-1)
                ForEach(servers.indices,id:\.self) { index in Text(servers[index]["name"].text).tag(index) }
            }.onChange(of:site) { channel = ""; race = false }
            if servers.indices.contains(site) {
                let irc = servers[site]["irc"]
                if case .list(let existing) = irc["announceRules"] {
                    Text("\(existing.count) existing rules · adds one rule")
                    ChoiceButton(kind:"channels",value:$channel,site:servers[site]["id"].text,title:"Choose a channel")
                    TextField("#channel",text:$channel).textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder)
                    ChoiceButton(kind:"sections",value:$section,site:servers[site]["id"].text,title:"Choose a section")
                    TextField("Exact section, e.g. MOVIES",text:$section).textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder)
                    Picker("Message format",selection:$layout) {
                        Text("[SECTION] Release").tag(0)
                        Text("SECTION Release").tag(1)
                    }
                    Toggle("Auto-race matches",isOn:$race)
                    if race { Text("Any matching announcement on this channel can start a race, subject to PC rules.").foregroundStyle(Color.warning) }
                    if channel.range(of:"^#[a-zA-Z0-9._-]{1,60}$",options:.regularExpression) != nil,
                       section.range(of:"^[a-zA-Z0-9_-]{1,48}$",options:.regularExpression) != nil {
                        let capture = "(?<section>"+section+")"
                        let pattern = "^"+(layout == 0 ? "\\["+capture+"\\]" : capture)+"\\s+(?<release>\\S+)"
                        let new:J = .object(["channel":.string(channel),"pattern":.string(pattern),"autoRace":.flag(race),"enabled":.flag(true)])
                        ReviewSettings(changes:[setting("/servers/\(site)/irc/announceRules/-",new,add:true)],revision:config["revision"],
                            summary:"Add a \(race ? "race" : "notification") rule on \(servers[site]["name"].text) \(channel) for \(section).",reload:reload)
                    } else { Text("Enter a channel starting with # and one section. Use letters, numbers, hyphens or underscores.") }
                } else { Text("Set up IRC for this server first.") }
            }
        }
    }
}
