import SwiftUI

struct ShareEditor:View {
    @Environment(Remote.self) private var remote
    var share:J = .null
    let done:()->Void
    @State private var user = ""
    @State private var picked = Set<String>()
    @State private var downloads = false
    @State private var loaded = false
    private var inviting:Bool { share == .null }
    private var name:String { share.first("username","email") }
    var body:some View {
        DeskPage(title:inviting ? "Invite to Plex" : name,group:"Plex") {
            if inviting {
                TextField("Email or Plex username",text:$user).textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.emailAddress)
            }
            DeskRead(name:"plex.libraries") { data in
                VStack(alignment:.leading,spacing:12) {
                    ForEach(data.rows,id:\.self) { library in
                        let title = library["title"].text
                        Toggle(title,isOn:Binding(get:{ picked.contains(title) },set:{ on in
                            if on { picked.insert(title) } else { picked.remove(title) }
                        }))
                    }
                    Divider()
                    Toggle("Allow downloads",isOn:$downloads)
                }.padding(12).panel("Libraries").onAppear {
                    guard !loaded else { return }
                    loaded = true
                    downloads = share["allowSync"].yes
                    picked = share["allLibraries"].yes ? Set(data.rows.map { $0["title"].text }) : Set(share["sections"].array.map { $0["title"].text })
                }
            }
            let titles = J.list(picked.sorted().map(J.string))
            let summary = picked.sorted().joined(separator:", ")+(downloads ? "\nDownloads allowed" : "\nDownloads off")
            if inviting {
                ActionButton(title:"Send invitation",icon:"person.badge.plus",tool:"plex.invite",
                    args:["user":.string(user.trimmed),"libraryTitles":titles,"allowDownloads":.flag(downloads)],
                    context:user.trimmed+"\n"+summary,success:"Invitation sent") { _ in done() }
                    .disabled(user.trimmed.isEmpty || picked.isEmpty)
            } else {
                ActionButton(title:"Save access",icon:"checkmark.shield",tool:"plex.update_share",
                    args:["sharedServerId":share["sharedServerId"],"libraryTitles":titles,"allowDownloads":.flag(downloads)],
                    context:name+"\n"+summary+"\nPlex removes the share and sends a new invitation. If the invitation fails, access stays removed.",destructive:true) { _ in done() }
                    .disabled(picked.isEmpty || !loaded)
                ActionButton(title:"Remove access",icon:"person.badge.minus",tool:"plex.revoke",
                    args:["sharedServerId":share["sharedServerId"]],context:"Remove "+name+" from this Plex server.",destructive:true) { _ in done() }
            }
        }
    }
}

struct ImportDesk:View {
    @Environment(Remote.self) private var remote
    @State private var source = ""
    @State private var release = ""
    @State private var request:[String:J]?
    private var args:[String:J] { ["sourcePath":.string(source),"releaseName":.string(release.trimmed)] }
    var body:some View {
        DeskPage(title:"Import to library",group:"Library") {
            VStack(alignment:.leading,spacing:10) {
                ChoiceButton(kind:"media",value:$source,title:"Choose a staged video") { option in
                    if let leaf = ChoiceRules.leaf(option.value) { release = (leaf as NSString).deletingPathExtension }
                }
                if !source.isEmpty { Text(source).font(.caption.monospaced()).foregroundStyle(Color.dim).textSelection(.enabled) }
                TextField("Release name",text:$release,axis:.vertical).textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Text("Include the year for a movie, or SxxExx for an episode.").font(.caption).foregroundStyle(Color.dim)
                Button("Preview import") { request = args }.buttonStyle(.borderedProminent).tint(Color.liveFill)
                    .disabled(source.isEmpty || release.trimmed.isEmpty || !remote.connected)
            }.padding(12).panel("Source")
            if let request, request == args {
                DeskRead(name:"library.plan",args:request) { plan in
                    EntryCard(title:plan.inventoryTitle,subtitle:"Will be filed as",tint:.good) {
                        Text(plan["destinationPath"].text).font(.caption.monospaced()).textSelection(.enabled)
                        Text(plan["expectedLength"].bytesLabel)
                    }
                    ActionButton(title:"Import file",icon:"tray.and.arrow.down",tool:"library.import",args:request,
                        context:plan["destinationPath"].text+"\nMoves the staged file after verification. Existing files are never replaced. If dry run is on, nothing is moved.",destructive:true)
                }
            }
        }
    }
}

struct SimulateDesk:View {
    @Environment(Remote.self) private var remote
    private let categories = ["skiplist","priority","sectionMapping","announceRule","excludedCategories","wishlistPrune","poolSizing","affils","downloadOnly","requestFiller"]
    @State private var category = "priority"
    @State private var target = ""
    @State private var value = ""
    @State private var request:[String:J]?
    @State private var run = 0
    @State private var issue = ""
    var body:some View {
        DeskPage(title:"Simulate a change",group:"Tuning agent") {
            Text("Tests a change against the agent’s safety checks. Nothing is saved.").font(.footnote).foregroundStyle(Color.dim)
            VStack(alignment:.leading,spacing:10) {
                Picker("Type of change",selection:$category) { ForEach(categories,id:\.self) { Text($0.pretty).tag($0) } }
                ChoiceButton(kind:"settings",value:$target,title:"Choose a setting")
                TextField("Settings path",text:$target,axis:.vertical)
                TextField("New value",text:$value,axis:.vertical)
                Button("Run simulation") { Task { await prepare() } }.buttonStyle(.borderedProminent).tint(Color.liveFill)
                    .disabled(!target.trimmed.hasPrefix("/") || value.isEmpty || !remote.connected)
                if !issue.isEmpty { Text(issue).font(.footnote).foregroundStyle(Color.failure) }
            }.textFieldStyle(.roundedBorder).textInputAutocapitalization(.never).autocorrectionDisabled().padding(12).panel("Change")
            if let request {
                DeskRead(name:"agent_simulate",args:request,revision:run) { result in
                    ForEach(result["rows"].array,id:\.self) { row in
                        let ok = row["previewAccepted"].yes
                        EntryCard(title:ok ? "Would be accepted" : "Would be rejected",subtitle:row["target"].text,tint:ok ? .good : .warning) {
                            if !row["rejectionReason"].text.isEmpty { Text(row["rejectionReason"].text.pretty) }
                            if row["impact"] != .null { Tree(value:row["impact"]) }
                        }
                    }
                }
            }
        }
    }
    private func prepare() async {
        issue = ""; request = nil
        do {
            let before = try await remote.run("config_get",["pointer":.string(target.trimmed)])["value"]
            let after = (try? JSONDecoder().decode(J.self,from:Data(value.utf8))) ?? .string(value)
            request = ["changes":.list([.object(["category":.string(category),"target":.string(target.trimmed),"before":before,"after":after,
                "reasoning":.string("Simulated from iPhone"),"confidence":.number(1)])])]
            run += 1
        } catch { issue = error.localizedDescription }
    }
}

struct ChannelInfo:View {
    @Environment(Remote.self) private var remote
    let site:String
    let target:String
    @State private var query = ""
    @State private var topic = ""
    @State private var reload = 0
    private var args:[String:J] { ["serverId":.string(site)] }
    var body:some View {
        DeskPage(title:target,group:"IRC") {
            DeskRead(name:"irc.status",args:args,revision:reload) { info in
                let channel = info["channels"].array.first { $0["name"].text.lowercased() == target.lowercased() } ?? .null
                EntryCard(title:"Topic") { Text(channel["topic"].text.isEmpty ? "No topic" : channel["topic"].text).textSelection(.enabled) }
                if remote.tool("irc.topic") != nil && channel != .null {
                    DisclosureGroup("Change topic") {
                        TextField("New topic",text:$topic,axis:.vertical).textFieldStyle(.roundedBorder).padding(.vertical,8)
                        ActionButton(title:"Set topic",icon:"pencil",tool:"irc.topic",args:args.merging(["target":.string(target),"text":.string(topic)]) { _,new in new },
                            context:target+"\n"+topic) { _ in topic = ""; reload += 1 }
                            .disabled(topic.trimmed.isEmpty || topic.contains(where:\.isNewline))
                    }.rowStyle()
                }
                let nicks = channel["nicks"].array.map(\.text)
                FindBox(text:$query,prompt:"Find among \(nicks.count) members")
                ForEach(nicks.filter { query.trimmed.isEmpty || $0.localizedCaseInsensitiveContains(query.trimmed) }.sorted { $0.localizedStandardCompare($1) == .orderedAscending },id:\.self) { nick in
                    let plain = String(nick.drop { "@+%&~!".contains($0) })
                    NavigationLink(value:Route.chat(site,plain)) { Label(nick,systemImage:"person").rowStyle() }.disabled(!ChatTarget.valid(plain))
                }
            }
        }.refreshable { reload += 1 }
    }
}

// The PC sends these itself, so they arrive while this app is closed.
struct ClosedAppAlerts:View {
    @Environment(Remote.self) private var remote
    @State private var server = "https://ntfy.sh"
    @State private var topic = "gldrive-"+UUID().uuidString.replacingOccurrences(of:"-",with:"").lowercased()
    @State private var token = ""
    @State private var minimum = 1
    @State private var releases = false
    @State private var confirm = false
    @State private var busy = false
    @State private var issue = ""
    @State private var ready = false
    @State private var tested = ""
    @State private var reload = 0
    @State private var id = "iphone-"+String(UUID().uuidString.prefix(8)).lowercased()
    private var url:URL? {
        guard let base = URLComponents(string:server.trimmed),base.scheme == "https",base.host?.isEmpty == false,base.user == nil,base.password == nil,base.query == nil,
              topic.range(of:"^[A-Za-z0-9_-]{16,64}$",options:.regularExpression) != nil else { return nil }
        return base.url?.appending(path:topic)
    }
    var body:some View {
        Form {
            Section {
                Text("Your PC can send alerts through ntfy, a separate free app. They arrive even when GlDrive Remote is closed. Requests waiting for your approval are included; tap one to review it.")
                SwiftUI.Link("Get ntfy from the App Store",destination:URL(string:"https://apps.apple.com/app/ntfy/id1625396347")!)
            }
            Section("Active targets") {
                DeskRead(name:"config_get",args:["pointer":.string("/alerts")],revision:reload) { data in
                    let alerts = data["value"]
                    let targets = alerts["targets"].array.filter { $0["kind"].text == "ntfy" }
                    if targets.isEmpty { Text("None yet").foregroundStyle(Color.dim) }
                    ForEach(targets,id:\.self) { row in
                        LabeledContent(row["id"].text,value:row["enabled"].yes && alerts["enabled"].yes ? "On" : "Off")
                    }
                    if remote.tool("alerts.test") != nil,alerts["enabled"].yes,targets.contains(where:{ $0["enabled"].yes }) {
                        Button("Send a test alert",systemImage:"bell.badge") { Task { await test() } }.disabled(busy)
                    }
                    if !tested.isEmpty { Text(tested).foregroundStyle(Color.dim) }
                }
            }
            if ready {
                Section("Last step") {
                    Text("In ntfy, tap + and subscribe to this topic. If you use your own server, enter its address there too.")
                    Text(topic).font(.callout.monospaced()).textSelection(.enabled)
                    Button("Copy topic",systemImage:"doc.on.doc") { UIPasteboard.general.string = topic }
                }
            } else {
                Section {
                    TextField("Server",text:$server)
                    TextField("Topic",text:$topic,axis:.vertical)
                    SecureField("Access token (optional)",text:$token)
                    Picker("Send",selection:$minimum) {
                        Text("Everything").tag(0); Text("Warnings and errors").tag(1); Text("Errors only").tag(2)
                    }
                    Toggle("Include release names",isOn:$releases)
                } footer: {
                    Text("The ntfy server can read each alert’s type, severity and site name, plus release names if you include them. Anyone who knows the topic can read it, so keep the random name private.")
                }.textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(busy ? "Saving…" : "Set up on PC") { confirm = true }.disabled(url == nil || busy || !remote.connected)
            }
            if !issue.isEmpty { Text(issue).foregroundStyle(Color.failure) }
        }.navigationTitle("When GlDrive is closed").navigationBarTitleDisplayMode(.inline)
            .alert("Send alerts through \(url?.host ?? "ntfy")?",isPresented:$confirm) {
                Button("Turn on") { Task { await save() } }
                Button("Cancel",role:.cancel) {}
            } message: { Text("This also turns on the PC’s alert inbox if it’s off.") }
    }
    private func test() async {
        busy = true; tested = ""; issue = ""
        defer { busy = false }
        do {
            let rows = try await remote.run("alerts.test",[:])["targets"].array
            let failed = rows.filter { !$0["accepted"].yes }
            if rows.isEmpty { issue = "No alert target is turned on." }
            else if failed.isEmpty { tested = "Sent. It should appear on this phone in a few seconds." }
            else { issue = "Couldn’t send: " + failed.map { $0["targetId"].text + " (" + $0["failure"].text + ")" }.joined(separator:", ") }
        } catch { issue = error.localizedDescription }
    }
    private func save() async {
        guard let url else { return }
        busy = true; issue = ""
        defer { busy = false; token = "" }
        var secret:[String:J] = ["url":.string(url.absoluteString)]
        if !token.isEmpty { secret["token"] = .string(token) }
        do {
            // Store the address first, so the target is never enabled without one.
            _ = try await remote.run("credentials_manage",["action":.string("set"),"kind":.string("api"),"service":.string("alerts-"+id),"value":.string(J.object(secret).json)])
            let current = try await remote.run("config_get",["pointer":.string("/alerts")])
            let target = J.object(["id":.string(id),"kind":.string("ntfy"),"enabled":.flag(true),"includeReleaseNames":.flag(releases),"minimumSeverity":.number(Decimal(minimum))])
            _ = try await remote.run("config_patch",["expectedRevision":current["revision"],"operations":.list([
                ConfigForm.patch("add","/alerts/targets/-",target),ConfigForm.patch("replace","/alerts/enabled",.flag(true))])])
            ready = true; reload += 1
        } catch { issue = error.localizedDescription }
    }
}

struct ArrowRow:View {
    let title:String
    let icon:String
    var body:some View {
        HStack {
            Label(title,systemImage:icon)
            Spacer()
            Image(systemName:"chevron.right").font(.caption).foregroundStyle(Color.dim)
        }.rowStyle()
    }
}
