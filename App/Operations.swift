import SwiftUI

struct DeviceView: View {
    @AppStorage("introFrequency") private var frequency = IntroFrequency.unlock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(Remote.self) var remote
    @AppStorage("appearance") private var appearance = "light"
    @State var confirm = false
    var body: some View {
        @Bindable var device = remote
        Form {
            Section("Pairing") {
                LabeledContent("This device",value:remote.pairing?.name ?? "")
                LabeledContent("Access",value:remote.limited ? "Limited" : "Full")
                LabeledContent("This app",value:"Build " + (Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "unknown"))
                LabeledContent("GlDrive on your PC",value:remote.version)
                LabeledContent("Network",value:remote.cellular ? "Cellular" : "Wi-Fi or private network")
                ForEach(remote.pairing?.offer.endpoints ?? [],id:\.self) { address in
                    HStack {
                        Image(systemName:"circle.fill").font(.caption2)
                            .foregroundStyle(remote.connected && remote.activeEndpoint == address ? Color.good : .dim)
                        VStack(alignment:.leading) {
                            Text(Offer.tailnet(address) ? "Tailscale" : "Local or private VPN").font(.subheadline.weight(.medium))
                            Text(address).font(.caption.monospaced()).foregroundStyle(Color.dim)
                            if remote.pairing?.offer.enrolCode == nil && (!remote.connected || address != remote.activeEndpoint) {
                                Button("Connect using this address") { remote.reconnect(through:address) }
                                    .buttonStyle(.borderless).font(.footnote)
                            }
                        }
                    }
                }
                if let hint = remote.offlineHint { Text(hint).font(.footnote).foregroundStyle(Color.warning) }
                else if remote.pairing?.offer.endpoints.contains(where:Offer.tailnet) == false {
                    Text("For 5G, set up a VPN into your home network or connect both devices to Tailscale. Reconnect on home Wi-Fi once after setup.").font(.footnote).foregroundStyle(Color.dim)
                }
                if remote.connected {
                    LabeledContent("Using",value:Offer.tailnet(remote.activeEndpoint) ? "Tailscale" : "Local or private VPN")
                    Button("Test connection") { Task { await remote.probe() } }.disabled(remote.probing)
                    if !remote.pingResult.isEmpty { Text(remote.pingResult).font(.footnote).foregroundStyle(Color.dim) }
                }
                Button("Reconnect") { remote.reconnect() }
                AddressHelp()
                LinkView()
            }
            Section {
                Picker("ASCII eye",selection:$frequency) {
                    ForEach(IntroFrequency.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }
                Button {
                    NotificationCenter.default.post(name:.replayGlDriveEye,object:nil)
                } label: {
                    Label("Replay ASCII eye",systemImage:"play.circle")
                }
            } header: { Text("Startup") } footer: {
                Text(reduceMotion ? "Reduce Motion is on. Use Replay to see the eye." : "Tap the GLDRIVE logo to replay. Tap the animation to skip.")
            }
            Section("Appearance") {
                Picker("Theme",selection:$appearance) {
                    Text("Light").tag("light"); Text("Dark").tag("dark"); Text("Match iPhone").tag("system")
                }
            }
            UpdateChoices()
            Section {
                Picker("App lock",selection:$device.lockMinutes) {
                    Text("Off").tag(0)
                    ForEach([1,5,15],id:\.self) { Text("After \($0) min").tag($0) }
                }
                Toggle("Verify each sensitive approval",isOn:$device.freshApprovals)
                Toggle("Save encrypted overview",isOn:$device.snapshotEnabled)
                Button("Lock sensitive actions") { remote.lock() }.disabled(!remote.connected)
                Button("Unpair this iPhone",role:.destructive) { confirm = true }
            } header: { Text("Security") } footer: { Text("Unpairing removes device keys. If offline, also revoke the phone in Settings → Remote on your PC.") }
        }.navigationTitle("This iPhone").navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Delete this pairing?",isPresented:$confirm) {
                Button("Unpair",role:.destructive) { Task { await remote.unpair() } }
            }
    }
}

struct AddressHelp:View {
    @Environment(Remote.self) var remote
    @State private var editing = false
    @State private var ip = ""
    var body:some View {
        if let offer = remote.pairing?.offer, offer.enrolCode == nil,
           let first = offer.endpoints.first, let port = Offer.endpoint(first)?.port {
            let address = Offer.manualTailnet(ip,port:port)
            Button("Connect via Tailscale") {
                ip = offer.endpoints.compactMap { value -> String? in
                    guard Offer.tailnet(value), let host = Offer.endpoint(value)?.host, !host.contains(":") else { return nil }
                    return host
                }.first ?? ""
                editing = true
            }.alert("PC’s Tailscale IPv4 address",isPresented:$editing) {
                TextField("100.x.x.x",text:$ip).keyboardType(.numbersAndPunctuation)
                Button("Connect") { if let address { remote.reconnect(through:address) } }.disabled(address == nil)
                Button("Cancel",role:.cancel) {}
            } message: {
                Text("Copy the PC address from Tailscale. GlDrive will check the paired PC’s identity on port \(port) before signing in.")
            }
        }
    }
}

struct ToolLink: View {
    let tool:J
    var seed:[String:J] = [:]
    var body: some View {
        NavigationLink(value:Route.screen(tool.operation,seed)) {
            HStack {
                Image(systemName:tool.readOnly ? "list.bullet" : "slider.horizontal.3").foregroundStyle(Color.live)
                VStack(alignment:.leading,spacing:4) {
                    Text(tool.action.isEmpty ? tool.operation.pretty : tool.action)
                    Text(tool.operation).font(.caption.monospaced()).foregroundStyle(Color.dim)
                }
                Spacer(); Image(systemName:"chevron.right").foregroundStyle(Color.dim).font(.caption)
            }.foregroundStyle(Color.ink).rowStyle()
        }
    }
}
struct ToolGroup: View {
    @Environment(Remote.self) var remote
    let name:String
    var body: some View {
        let tools = remote.catalog.filter { SectionInfo.name($0.family) == name || name == "Statistics" && $0.operation == "spread.report" ||
            name == "Release dossier" && ["spread.sitebot_facts","spread.nukes"].contains($0.operation) }
        ScrollView {
            LazyVStack(alignment:.leading,spacing:8) {
                if name == "Alerts & problems" {
                    if remote.staleFeeds.isDisjoint(with:["alerts.list","problems.list"]) {
                        Inbox()
                    } else { ProgressView("Refreshing alerts") }
                }
                if name == "Approvals", remote.tool("approvals.list") != nil {
                    PendingRequests()
                }
                if name == "Wishlist", remote.tool("wishlist.upsert") != nil {
                    NavigationLink(value:Route.wishlist(.null)) { Label("Add a title",systemImage:"plus").rowStyle() }
                }
                if name == "Remote files" || name == "IRC" {
                    ForEach(remote.cache["servers.list"]?.rows ?? [],id:\.self) { server in
                        let id = server["id"].text
                        NavigationLink(value:name == "IRC" ? Route.action("irc.status",["serverId":.string(id)]) : Route.files(id,"/")) {
                            Label(server.label,systemImage:"server.rack").rowStyle()
                        }
                    }
                }
                if name == "Settings", remote.tool("config_get") != nil {
                    NavigationLink(value:Route.settings) { Label("Browse desktop settings",systemImage:"gearshape").rowStyle() }
                    if remote.tool("config_history") != nil {
                        NavigationLink { SettingsHistory() } label: { ArrowRow(title:"Settings history",icon:"clock.arrow.circlepath") }
                    }
                }
                ForEach([true,false],id:\.self) { read in
                    let items = tools.filter { $0.readOnly == read && $0.operation != "approvals.decide" }
                    if !items.isEmpty {
                        Text(read ? "Views" : "Actions").micro().foregroundStyle(Color.dim).padding(.top,6)
                        ForEach(items,id:\.operation) { ToolLink(tool:$0) }
                    }
                }
            }.padding(12)
        }.background(Color.canvas).navigationTitle(name).navigationBarTitleDisplayMode(.inline)
    }
}

struct Inspector: View {
    @Environment(Remote.self) var remote
    @Environment(\.dismiss) var dismiss
    let family:String
    let row:J
    @State private var current:J?
    @State private var failure = ""
    @State private var refreshID = UUID()
    var liveRow:J {
        guard let current else { return row }
        return .object(row.fields.merging(current.fields) { _,b in b })
    }
    var seed:[String:J] {
        var values = row.fields
        if family == "servers" { values["serverId"] = row["id"] }
        if family == "spread" { values["historyId"] = row["id"] }
        if family == "wishlist" { values["item"] = .object(["id":row["id"]]) }
        if family == "irc" { values["target"] = .string(row.first("target","channel","name")) }
        let path = row.first("path","remotePath","fullPath")
        if !path.isEmpty { values["path"] = .string(path); values["sourcePath"] = .string(path) }
        let title = row.first("releaseName","release","name")
        if !title.isEmpty { values["release"] = .string(title); values["releaseName"] = .string(title) }
        if family == "search" { values["sourceServerId"] = row["serverId"]; values["section"] = row["category"] }
        return values
    }
    var body: some View {
        let extras = family == "servers" ? ["irc.status","irc.reconnect","ftp.list"] :
            family == "search" ? ["downloads.enqueue","spread.start","release.trace"] :
            family == "ftp" ? ["downloads.enqueue","spread.start"] :
            ["downloads","spread"].contains(family) ? ["release.trace","spread.sitebot_facts","spread.nukes"] : []
        let tools = remote.catalog.filter { tool in
            if extras.contains(tool.operation) { return true }
            guard tool.family == family else { return false }
            if family == "downloads" {
                return tool.operation == "downloads.retry" && liveRow["requiresContentApproval"].yes
                    && ["Failed","Cancelled"].contains(liveRow["status"].text)
            }
            if family == "spread" {
                return tool.operation == "spread.start" && row["result"] != .null ||
                       tool.operation == "spread.queue_site" && row["state"] != .null
            }
            if tool.operation == "problems.preview" { return row["fixAvailable"].yes }
            return !tool.operation.hasSuffix(".list") && tool.operation != "problems.fix"
        }
        ScrollView {
            LazyVStack(alignment:.leading,spacing:9) {
                LiveRow(family:family,row:liveRow).background(Color.sheet)
                if family == "downloads" { DownloadSummary(row:liveRow); ReleaseLookup(row:liveRow); TransferRate(row:liveRow,chart:true); DownloadJourney(item:liveRow) }
                if family == "spread" { RaceDestinations(race:liveRow) }
                if family == "downloads" || family == "spread" {
                    TransferControls(family:family,row:liveRow) { value,close in
                        if close { dismiss(); return }
                        if family == "downloads" && value["id"] == row["id"] { current = value }
                        refreshID = UUID()
                    }
                }
                if family == "wishlist" && remote.tool("wishlist.upsert") != nil {
                    NavigationLink(value:Route.wishlist(row)) { Label("Edit title and quality",systemImage:"pencil").rowStyle() }
                }
                if family == "approvals" { Tree(value:row).padding(12).background(Color.sheet) }
                if family == "servers" && remote.tool("search.query") != nil {
                    JumpLink(title:"Search this site",icon:"magnifyingglass",route:.find("",row["id"].text,""))
                }
                if family == "servers" && remote.tool("ftp.list") != nil { NavigationLink(value:Route.files(row["id"].text,"/")) { Label("Browse files",systemImage:"folder").rowStyle() } }
                if !failure.isEmpty { Text(failure).font(.caption).foregroundStyle(Color.warning) }
                DisclosureGroup("Details") { Tree(value:current ?? row) }.padding(12).background(Color.sheet)
                ForEach(tools,id:\.operation) { ToolLink(tool:$0,seed:seed) }
            }.padding(12)
        }.background(Color.canvas).navigationTitle(SectionInfo.name(family)).navigationBarTitleDisplayMode(.inline)
        .task(id:remote.connected ? refreshID : nil) {
            guard remote.connected else { return }
            repeat {
                do {
                    if family == "downloads" {
                        let result = try await remote.run("downloads.list",["serverId":row["serverId"]])
                        try Task.checkCancellation()
                        current = result.rows.first { $0["id"] == row["id"] }
                        if let current, ["Completed","Failed","Cancelled"].contains(current["status"].text) { return }
                    } else if family == "spread", row["id"] != .null, row["state"] != .null {
                        let detail = try await remote.run("spread.detail",["id":row["id"]])
                        try Task.checkCancellation()
                        current = detail
                    } else if family == "servers" {
                        current = try await remote.run("servers.get",["serverId":row["id"]]); return
                    } else { return }
                    failure = ""
                    try await Task.sleep(for:.seconds(2))
                } catch { if !Task.isCancelled { failure = error.localizedDescription }; return }
            } while !Task.isCancelled
        }
    }
}
struct Tree: View {
    let value:J
    var sensitive = false
    var body: some View {
        VStack(alignment:.leading,spacing:7) {
            switch value {
            case .object(let fields):
                if fields.isEmpty { Text("No data").foregroundStyle(Color.dim) }
                ForEach(fields.keys.sorted(),id:\.self) { key in
                    let v = value[key]
                    if case .object = v { branch(key.pretty,v) }
                    else if case .list(let a) = v { branch("\(key.pretty) · \(a.count)",v) }
                    else {
                        VStack(alignment:.leading,spacing:3) {
                            Text(key.pretty).micro().foregroundStyle(Color.dim)
                            Text(v == .null ? "—" : v.text).font(.subheadline).fixedSize(horizontal:false,vertical:true)
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }
                    Divider()
                }
            case .list(let list):
                if list.isEmpty { Text("No entries").foregroundStyle(Color.dim) }
                ForEach(list.indices,id:\.self) { i in
                    let key = list[i].label
                    branch(key.isEmpty ? "Item \(i+1)" : key,list[i])
                }
            default: Text(value == .null ? "—" : value.text)
            }
        }.privacySensitive(sensitive)
    }
    private func branch(_ title:String,_ data:J) -> some View {
        DisclosureGroup { Tree(value:data,sensitive:sensitive).padding(.leading,10) } label: {
            Text(title).lineLimit(3).font(.subheadline.weight(.semibold))
        }
    }
}

struct InputField: View {
    let key:String
    let schema:J
    let required:Bool
    @Binding var text:String
    var secret = false
    var body: some View {
        let type = schema["type"].text
        let choices = type == "boolean" ? ["true","false"] : schema["enum"].array.map(\.text)
        let display = schema["x-enumNames"].array.map(\.text)
        let label = key.pretty + (required ? " *" : "")
        VStack(alignment:.leading,spacing:4) {
            Text(label).micro().foregroundStyle(Color.dim)
            if !choices.isEmpty {
                Picker(label,selection:$text) {
                    Text(required ? "Choose…" : "Default").tag("")
                    ForEach(choices.indices,id:\.self) { i in Text(i < display.count ? display[i] : choices[i]).tag(choices[i]) }
                }.labelsHidden()
            } else if secret {
                SecureField(label,text:$text).textFieldStyle(.roundedBorder)
            } else {
                TextField(type == "array" ? "JSON array" : type == "object" ? "JSON object" : key.pretty,
                          text:$text,axis:.vertical).lineLimit(1...8).textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            if !schema["description"].text.isEmpty { Text(schema["description"].text).font(.caption).foregroundStyle(Color.dim) }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    static func parse(_ text:String,_ type:String) throws -> J {
        guard ["array","object","boolean","integer","number"].contains(type) else { return .string(text) }
        guard let v = try? JSONDecoder().decode(J.self,from:Data(text.utf8)) else { throw Problem("Enter a valid \(type).") }
        switch (type,v) {
        case ("array",.list),("object",.object),("boolean",.flag),("integer",.number),("number",.number): return v
        default: throw Problem("Expected \(type).")
        }
    }
}
struct Operation: View {
    @Environment(Remote.self) var remote
    @Environment(\.scenePhase) var phase
    let name:String
    let seed:[String:J]
    @State private var fields = [String:String]()
    @State private var labels:[String:String] = [:]
    @State private var result:J?
    @State private var progress = ""
    @State private var error = ""
    @State private var confirm = false
    @State private var didLoad = false
    @State private var reveal = UUID()
    @State private var review = ""
    @State private var resultDays = 7
    var report:Bool { ["stats.summary","spread.report","ops.timeline","release.trace"].contains(name) }
    var tool:J { remote.tool(name) ?? .null }
    var schema:J { tool["inputSchema"] }
    var properties:[String:J] { schema["properties"].fields.filter { $0.key != "includeSecrets" } }
    var required:[String] { schema["required"].array.map(\.text) }
    var sensitive:Bool { name == "credentials_manage" || name == "app.jobs_get" }
    var area:String {
        switch tool.family {
        case "spread": "races"
        case "notifications","problems": "alerts"
        case "irc": "irc:" + (fields["serverId"] ?? "")
        default: tool.family
        }
    }
    var body: some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                VStack(alignment:.leading,spacing:12) {
                    if report {
                        DisclosureGroup("About these results") {
                            Text(tool["description"].text).font(.footnote).foregroundStyle(Color.dim)
                        }.font(.subheadline)
                    } else { Text(tool["description"].text).font(.footnote).foregroundStyle(Color.dim) }
                    ForEach(properties.keys.sorted { priority($0) == priority($1) ? $0 < $1 : priority($0) < priority($1) },id:\.self) { key in
                        input(key)
                    }
                    Button {
                        do {
                            let args = try arguments()
                            if tool.readOnly { launch() }
                            else {
                                review = sensitive ? "Confirm \(fields["action"] ?? "") for \(fields["kind"] ?? "") on \(fields["serverId"] ?? fields["service"] ?? "this PC")." :
                                    reviewText(args)
                                confirm = true
                            }
                        } catch { self.error = error.localizedDescription }
                    } label: {
                        Text(progress.isEmpty ? (tool.readOnly ? "Refresh" : "Review \(tool.action)") : progress)
                            .frame(maxWidth:.infinity)
                    }.buttonStyle(.borderedProminent).tint(Color.liveFill).disabled(!remote.connected || !progress.isEmpty || tool == .null)
                    if !error.isEmpty { Text(error).foregroundStyle(Color.failure).font(.footnote) }
                }.padding(12).panel(name)
                if let result { output(result) }
            }.padding(12)
        }.background(Color.canvas).navigationTitle(tool.action).navigationBarTitleDisplayMode(.inline)
            .alert("Confirm \(name)",isPresented:$confirm) {
                Button("Cancel",role:.cancel) { review = "" }
                Button("Send", role:tool["annotations"]["destructiveHint"].yes ? .destructive : nil) { review = ""; launch() }
            } message: { Text(review) }
            .task {
                guard !didLoad else { return }
                didLoad = true
                for key in properties.keys {
                    if let v = seed[key], v != .null, !["value","approved","allowSecrets","includeValue","overwrite"].contains(key) {
                        fields[key] = v.text.isEmpty ? v.json : v.text
                    }
                }
                if name == "irc.history" { fields["limit"] = "200" }
                if report && fields["days"] == nil { fields["days"] = "7" }
                if tool.readOnly && required.allSatisfy({ fields[$0] != nil }) { await execute() }
            }
            .onChange(of:remote.revision[area]) { _,_ in
                if result != nil && tool.readOnly && !sensitive && progress.isEmpty { launch() }
            }
            .onChange(of:phase) { _,phase in if phase == .background { erase() } }
            .onDisappear { erase() }
    }
    private func reviewText(_ args:[String:J])->String {
        if args.isEmpty { return tool["description"].text }
        return args.keys.sorted().compactMap { key -> String? in
            guard !key.lowercased().contains("password"),let value = args[key] else { return nil }
            let kind = DesktopChoices.kind(name,key)
            let line:String
            if kind == "servers" {
                line = (value.array.isEmpty ? [value.text] : value.array.map(\.text)).map { remote.siteName($0) }.joined(separator:", ")
            } else if kind != nil,case .list(let items) = value,items.allSatisfy({ !$0.text.isEmpty }) {
                line = items.map(\.text).joined(separator:"\n")
            } else if let label = labels[key],!label.isEmpty,label != value.text,!["folder","file","archive","media","siteFile","siteDocument","siteFolder"].contains(kind ?? "") {
                line = label+" · "+value.text
            } else {
                line = value.text.isEmpty ? value.json : value.text
            }
            return key.pretty+"\n"+line
        }.joined(separator:"\n\n")
    }
    private func priority(_ key:String)->Int {
        if ["serverId","sourceServerId","destinationServerId","root","movieTmdbId","itemId","runId"].contains(key) { return 0 }
        if ["path","sourcePath","remotePath","sessionId"].contains(key) { return 1 }
        return required.contains(key) ? 2 : 3
    }
    @ViewBuilder private func input(_ key:String) -> some View {
        let binding = Binding(get:{ fields[key] ?? "" },set:{ next in
            if next != fields[key] {
                labels[key] = nil
                for dependent in ChoiceRules.children(key,operation:name) where properties[dependent] != nil {
                    fields[dependent] = nil; labels[dependent] = nil
                }
            }
            fields[key] = next
        })
        if report && key == "days" {
            HStack {
                ForEach([1,7,30],id:\.self) { days in
                    Button {
                        binding.wrappedValue = String(days)
                        if required.allSatisfy({ !(fields[$0] ?? "").isEmpty }) { launch() }
                    } label: {
                        Text(days == 1 ? "1 day" : "\(days) days").font(.footnote.bold())
                            .frame(maxWidth:.infinity,minHeight:42)
                            .foregroundStyle(binding.wrappedValue == String(days) ? Color.white : .live)
                            .background(binding.wrappedValue == String(days) ? Color.liveFill : .liveTint,in:.rect(cornerRadius:5))
                    }.disabled(!progress.isEmpty || !remote.connected)
                }
            }
            DisclosureGroup("Custom period") {
                InputField(key:key,schema:properties[key] ?? .null,required:false,text:binding)
            }.font(.caption)
        } else {
            let schema = properties[key] ?? .null
            if let kind = DesktopChoices.kind(name,key),schema["enum"].array.isEmpty && ["string","array","integer"].contains(schema["type"].text) {
                let site = key == "destinationPath" ? fields["destinationServerId"] ?? fields["serverId"] ?? "" : fields["serverId"] ?? fields["sourceServerId"] ?? ""
                let multi = schema["type"].text == "array"
                let label = ChoiceRules.caption(key,name,multi:multi)
                let hint = prerequisite(key,kind)
                VStack(alignment:.leading,spacing:4) {
                    Text(key.pretty+(required.contains(key) ? " *" : "")).micro().foregroundStyle(Color.dim)
                    ChoiceButton(kind:kind,value:binding,site:site,root:fields["root"] ?? fields["itemId"] ?? fields["runId"] ?? "",multiple:multi,title:label) { selection in
                        use(selection,key:key,binding:binding)
                    }.disabled(hint != nil || !remote.connected)
                    if let hint { Text(hint).font(.caption).foregroundStyle(Color.dim) }
                    if !binding.wrappedValue.isEmpty {
                        ChoiceSummary(kind:kind,multiple:multi,label:labels[key],raw:binding)
                    }
                    if kind != "cleanup" {
                        DisclosureGroup("Enter manually") { InputField(key:key,schema:schema,required:required.contains(key),text:binding) }.font(.footnote)
                    }
                }
            } else {
            InputField(key:key,schema:properties[key] ?? .null,required:required.contains(key),text:binding,
                       secret:key.lowercased().contains("password") || key == "value" && sensitive)
            }
        }
    }
    private func prerequisite(_ key:String,_ kind:String)->String? {
        if key == "localPath" && ["downloads.enqueue","ftp.download"].contains(name) && (fields["path"] ?? "").isEmpty {
            return "Choose the source on the server first."
        }
        if key == "destinationPath" && (fields["sourcePath"] ?? fields["path"] ?? "").isEmpty { return "Choose a source first." }
        return ChoiceRules.prerequisite(key,kind,fields,required:required)
    }
    private func use(_ option:DesktopOption,key:String,binding:Binding<String>) {
        labels[key] = option.label
        if key == "localPath",name == "ftp.download" || name == "downloads.enqueue" {
            let release = fields["releaseName"] ?? ""
            let source = name == "downloads.enqueue" && !release.isEmpty ? release : (fields["path"] ?? "")
            if let target = ChoiceRules.outputPath(option.value,from:source,windows:true) { binding.wrappedValue = target }
            else { binding.wrappedValue = ""; error = "Choose a valid Windows filename." }
        }
        if key == "destinationPath" && option.directory,
           let target = ChoiceRules.outputPath(option.value,from:fields["sourcePath"] ?? fields["path"] ?? "",windows:false) {
            binding.wrappedValue = target
        }
        if key == "sourcePath" && name == "spread.fxp" { fields["directory"] = String(option.directory) }
        if key == "path" || key == "sourcePath",properties["releaseName"] != nil,let name = ChoiceRules.leaf(option.value) {
            fields["releaseName"] = name
        }
        if key == "sessionId",properties["mediaId"] != nil { fields["mediaId"] = option.related }
    }
    @ViewBuilder private func output(_ value:J) -> some View {
        if report { DesktopReport(name:name,data:value,days:resultDays) }
        if name == "problems.preview", let fix = remote.tool("problems.fix") {
            ToolLink(tool:fix,seed:["id":value["problemId"],"revision":value["revision"],"diff":value["diff"]])
        }
        if name == "irc.status" {
            ForEach(value["targets"].array,id:\.self) { target in
                let unread = value["unreadTargets"].array.first { $0["target"] == target }?["messages"].text ?? "0"
                NavigationLink(value:Route.chat(fields["serverId"] ?? "",target.text)) {
                    HStack { Text(target.text); Spacer(); Text(unread).foregroundStyle(Color.live) }.rowStyle()
                }
            }
        } else if !value.rows.isEmpty && !sensitive {
            ForEach(Array(value.rows.indices),id:\.self) { i in
                let item = value.rows[i]
                let merged = J.object(item.fields.merging(["serverId":.string(fields["serverId"] ?? "")]) { a,_ in a })
                NavigationLink(value:Route.detail(tool.family,merged)) {
                    Text(item.label.isEmpty ? "Item \(i+1)" : item.label).rowStyle()
                }
            }
        }
        VStack(alignment:.leading,spacing:8) {
            if sensitive { Text("Clears after 30 seconds").font(.caption).foregroundStyle(Color.warning) }
            if report || !value.rows.isEmpty && !sensitive {
                DisclosureGroup("All fields") { Tree(value:value) }
            } else { Tree(value:value,sensitive:sensitive) }
        }.padding(12).panel("Result")
    }
    private func erase() {
        if sensitive || name == "extractor.start" || tool.family == "irc" || name == "config_patch" { result = nil; fields.removeAll(); review = ""; reveal = UUID() }
    }
    private func arguments() throws -> [String:J] {
        var args = [String:J]()
        for (key,spec) in properties {
            let raw = fields[key] ?? ""
            if raw.isEmpty {
                if required.contains(key) { throw Problem("Enter \(key.pretty).") }
                continue
            }
            args[key] = try InputField.parse(raw,spec["type"].text)
        }
        if name == "irc.history" { args["limit"] = .number(Decimal(min(200,Int(fields["limit"] ?? "") ?? 200))) }
        return args
    }
    private func launch() { Task { await execute() } }
    private func execute() async {
        guard progress.isEmpty, remote.connected else { return }
        error = ""; progress = "Working…"; result = nil
        let token = UUID()
        reveal = token
        defer { progress = "" }
        do {
            let args = try arguments()
            resultDays = Int(args["days"]?.text ?? "") ?? 7
            if sensitive { fields["value"] = nil }
            let response = try await remote.run(name,args) { progress = $0 }
            guard token == reveal else { return }
            result = response
            if sensitive {
                Task { try? await Task.sleep(for:.seconds(30)); if reveal == token { result = nil } }
            }
        } catch { self.error = error.localizedDescription }
    }
}
