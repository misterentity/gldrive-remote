import SwiftUI

struct LibraryDesk:View {
    @Environment(Remote.self) var remote
    @State private var query = ""
    @State private var choice = "All"
    @State private var entries:[J] = []
    @State private var snapshot:J = .null
    @State private var total = 0
    @State private var busy = false
    @State private var issue = ""
    @State private var token = UUID()
    var body:some View {
        DeskPage(title:"Library",group:"Library") {
            FindBox(text:$query,prompt:"Search loaded titles, qualities or paths")
            Facets(labels:["All","Movies","Episodes","On disk","Unverified"],choice:$choice)
            if snapshot != .null {
                Text(["\(entries.count) of \(total) loaded",snapshot["refreshedAtUtc"].text.shortDate,snapshot["complete"].yes ? "" : "Partial scan"].summaryLine).font(.footnote).foregroundStyle(Color.dim)
            }
            ActionButton(title:"Refresh inventory",icon:"arrow.clockwise",tool:"library.index_refresh",args:[:],context:"Scan configured folders and owned Plex servers. This can complete synced watchlist items.") { _ in
                Task { await page(reset:true) }
            }.disabled(busy)
            if remote.tool("library.lookup") != nil { JumpLink(title:"Check a release",icon:"magnifyingglass",route:.action("library.lookup")) }
            if remote.tool("library.plan") != nil { NavigationLink { ImportDesk() } label: { Label("Import a staged video",systemImage:"tray.and.arrow.down").rowStyle() } }
            if !issue.isEmpty {
                ErrorNote(message:issue) { Task { await page(reset:entries.isEmpty) } }
            }
            let rows = entries.filter { row in
                let matches = query.trimmed.isEmpty || [row.inventoryTitle,row.inventoryDetail,row["path"].text].summaryLine.localizedCaseInsensitiveContains(query.trimmed)
                return matches && (choice == "All" || (choice == "Movies" && row["identity"]["kind"].text == "movie") ||
                    (choice == "Episodes" && row["identity"]["kind"].text == "episode") ||
                    (choice == "On disk" && row["verifiedOnDisk"].yes) || (choice == "Unverified" && !row["verifiedOnDisk"].yes))
            }
            if rows.isEmpty && !busy && issue.isEmpty { EmptyNote(title:"No matching titles",icon:"books.vertical",note:"Load another page or refresh the inventory.") }
            ForEach(Array(rows.enumerated()),id:\.offset) { _,row in
                DisclosureGroup {
                    Text(row["path"].text).font(.footnote).textSelection(.enabled)
                    if remote.tool("search.query") != nil {
                        JumpLink(title:"Search sites",icon:"magnifyingglass",route:.find(row["identity"]["title"].text,"",""))
                    }
                } label: {
                    VStack(alignment:.leading,spacing:6) {
                        Text(row.inventoryTitle)
                        Text(row.inventoryDetail).font(.caption).foregroundStyle(row["verifiedOnDisk"].yes ? Color.good : .dim)
                    }
                }.rowStyle()
            }
            if busy { ProgressView("Loading titles…") }
            else if entries.count < total && issue.isEmpty {
                Button("Load more titles") { Task { await page(reset:false) } }.buttonStyle(.bordered)
            }
        }.task { if snapshot == .null { await page(reset:true) } }
        .refreshable { await page(reset:true) }
    }
    private func page(reset:Bool) async {
        guard remote.tool("library.index") != nil, reset || !busy else { return }
        let request = UUID()
        token = request; busy = true; issue = ""
        if reset { entries = []; total = 0; snapshot = .null }
        defer { if token == request { busy = false } }
        do {
            let response = try await remote.run("library.index",["offset":.number(Decimal(entries.count)),"limit":.number(100)])
            guard request == token, !Task.isCancelled else { return }
            if !reset && response["refreshedAtUtc"] != snapshot["refreshedAtUtc"] { await page(reset:true); return }
            entries += response["entries"].array
            total = response["entries"].array.isEmpty ? entries.count : Int(response["total"].text) ?? entries.count
            snapshot = response
        } catch {
            if request == token && !Task.isCancelled { issue = error.localizedDescription + (entries.isEmpty ? "\nIf this is the first scan, refresh inventory above." : "") }
        }
    }
}

struct PlexDesk:View {
    @Environment(Remote.self) var remote
    @State private var section = "Libraries"
    @State private var query = ""
    @State private var reload = 0
    @State private var testing = false
    private let tabs = ["Libraries":"plex.libraries","People":"plex.shares","Servers":"plex.servers"]
    var body:some View {
        DeskPage(title:"Plex",group:"Plex") {
            if remote.tool("plex.watchlist_status") != nil { JumpLink(title:"Plex watchlist sync",icon:"arrow.triangle.2.circlepath",route:.station("watchlist")) }
            if remote.tool("plex.activity") != nil {
                NavigationLink { PlexActivity() } label: { Label("Health, recent additions and history",systemImage:"waveform.path.ecg").rowStyle() }
            }
            if remote.tool("plex.sessions") != nil {
                NavigationLink { StreamList() } label: { Label("Now playing and bandwidth",systemImage:"play.tv").rowStyle() }
            }
            DeskRead(name:"plex.status",revision:reload) { status in
                EntryCard(title:status["hasServer"].yes ? status["serverName"].text : "No server selected",
                          subtitle:status["loggedIn"].yes ? "Signed in" : "Signed out",tint:status["loggedIn"].yes ? .good : .warning) {
                    if status["hasServer"].yes && remote.tool("plex.test") != nil {
                        Button("Test connection") { testing = true; reloadTest += 1 }.buttonStyle(.bordered)
                        if testing {
                            DeskRead(name:"plex.test",revision:reloadTest) { result in
                                Label(result["message"].text,systemImage:result["ok"].yes ? "checkmark.circle" : "exclamationmark.triangle")
                            }
                        }
                    }
                }
                if status["loggedIn"].yes {
                    let labels = ["Libraries","People","Servers"].filter { remote.tool(tabs[$0]!) != nil && (status["hasServer"].yes || $0 == "Servers") }
                    let current = labels.contains(section) ? section : labels.first ?? ""
                    if let name = tabs[current] {
                        Facets(labels:labels,choice:Binding(get:{ current },set:{ section = $0; query = "" }))
                        FindBox(text:$query,prompt:"Filter "+current.lowercased())
                        DeskRead(name:name,revision:reload) { data in
                            list(data.rows,current,status["serverId"].text)
                        }
                    }
                } else if remote.tool("plex.login_start") != nil {
                    JumpLink(title:"Connect a Plex account",icon:"person.badge.plus",route:.action("plex.login_start"))
                }
            }
        }.refreshable { testing = false; reload += 1 }
    }
    @State private var reloadTest = 0
    @ViewBuilder private func list(_ data:[J],_ section:String,_ selected:String)->some View {
        let rows = data.filter { $0.matches(query,["title","name","type","username","email","librariesDisplay"]) }
        if section == "People" && remote.tool("plex.invite") != nil {
            NavigationLink { ShareEditor { reload += 1 } } label: { Label("Invite someone",systemImage:"person.badge.plus").rowStyle() }
        }
        if rows.isEmpty { Text("No matching "+section.lowercased()).rowStyle() }
        ForEach(rows,id:\.self) { row in
            if section == "People" {
                EntryCard(title:row.first("username","email"),subtitle:row["accepted"].yes ? "Accepted" : "Invited") {
                    Text(row["librariesDisplay"].text)
                    Text(row["allowSync"].yes ? "Downloads allowed" : "Downloads off")
                    if remote.tool("plex.update_share") != nil {
                        NavigationLink { ShareEditor(share:row) { reload += 1 } } label: { Label("Change access",systemImage:"person.crop.circle") }
                    }
                }
            } else if section == "Servers" {
                let current = row["clientIdentifier"].text == selected
                EntryCard(title:row.label,subtitle:current ? "Selected" : "Owned server") {
                    if !current && row["clientIdentifier"] != .null {
                        ActionButton(title:"Use this server",icon:"checkmark.circle",tool:"plex.select_server",args:["serverId":row["clientIdentifier"]],context:"Change the desktop Plex server to "+row.label+"?") { _ in
                            testing = false; sectionChanged()
                        }
                    }
                }
            } else {
                EntryCard(title:row.label,subtitle:row["type"].text.pretty,tint:.signature) {
                    ForEach(row["roots"].array,id:\.self) { root in Text(root.text).textSelection(.enabled) }
                }
            }
        }
    }
    private func sectionChanged() { section = "Libraries"; query = ""; reload += 1 }
}

struct ArchiveDesk:View {
    @Environment(Remote.self) var remote
    @State private var reload = 0
    @State private var checks:[String:J] = [:]
    @State private var additions = ""
    @State private var query = ""
    @State private var filter = "All"
    @State private var selection = Set<String>()
    @State private var destination = ""
    @State private var keep = true
    @State private var conflict = -1
    @State private var limit = 35
    var body:some View {
        DeskPage(title:"Extractor",group:"Extractor") {
            DeskRead(name:"extractor.state",revision:reload) { data in
                let rows = data["archives"].array
                let running = data["extracting"].yes
                let batch = data["batchOptions"].yes
                let settings = data["settings"]
                let pending = rows.filter { $0["status"].text != "Done" }
                let visible = rows.filter { row in
                    (filter == "All" || (filter == "Failed" ? failed(row) : row["status"].text == filter)) &&
                    row.matches(query,["fileName","filePath","errorMessage","archiveType"])
                }
                let chosen = ChoiceRules.extraction(rows,selection:selection)
                let retry = visible.filter(failed)
                let inspect = chosen.isEmpty ? Array(visible.prefix(limit)).filter { $0["status"].text != "Done" } : chosen
                queueHeader(rows,settings,running,data["savedWatchersDeferred"].yes)
                if !running {
                    addFiles
                    if !pending.isEmpty && remote.tool("extractor.check") != nil {
                        ArchiveInspector(rows:inspect,checks:$checks,selection:$selection)
                    }
                    if !pending.isEmpty && settings != .null {
                        if batch { options(settings) }
                        if !chosen.isEmpty && batch {
                            DisclosureGroup("Review \(chosen.count) selected") {
                                ForEach(chosen,id:\.self) { row in
                                    Button { selection.remove(row["filePath"].text) } label: {
                                        Label(row["filePath"].text,systemImage:"minus.circle").font(.footnote)
                                    }
                                }
                                Button("Clear selection") { selection.removeAll() }
                            }.rowStyle()
                            run("Extract selected",chosen,settings,batch)
                        } else {
                            run("Extract queue",pending,settings,batch)
                        }
                    }
                }
                if !rows.isEmpty {
                    FindBox(text:$query,prompt:"Find an archive, folder or error")
                    Picker("Status",selection:$filter) {
                        ForEach(["All","Queued","Failed","Done"],id:\.self) { Text($0).tag($0) }
                    }.pickerStyle(.segmented)
                    if batch && !running {
                        HStack {
                            Button("Select shown") {
                                selection.formUnion(visible.prefix(limit).filter { $0["status"].text != "Done" }.map { $0["filePath"].text })
                            }.disabled(visible.isEmpty)
                            Spacer()
                            if rows.count > pending.count {
                                ActionButton(title:"Clear done",icon:"checkmark.circle",tool:"extractor.clear",args:["completedOnly":.flag(true)],
                                             context:"Remove all \(rows.count-pending.count) completed rows from the PC queue. Files stay on disk.") { _ in reload += 1 }
                            }
                        }
                        if !retry.isEmpty { run("Retry failed",retry,settings,true) }
                    }
                    Text("\(visible.count) of \(rows.count) archives").font(.footnote).foregroundStyle(Color.dim)
                    ForEach(visible.prefix(limit),id:\.self) { item in
                        archive(item,running,batch)
                    }
                    if visible.count > limit { Button("Show more archives") { limit += 35 } }
                }
                DetailsBlock(data:settings,title:"PC settings and watch folders")
                if remote.tool("cleanup.scan") != nil {
                    NavigationLink { CompanionPage(page:"storage") } label: { Label("Review storage and cleanup",systemImage:"externaldrive") }
                }
                Color.clear.frame(height:0).onAppear { selection = Set(chosen.map { $0["filePath"].text }) }
            }
        }.refreshable { reload += 1 }.onChange(of:reload) { checks = [:] }.onChange(of:remote.connected) { checks = [:] }
    }
    private func failed(_ row:J)->Bool { ["Error","Cancelled"].contains(row["status"].text) }
    private func queueHeader(_ rows:[J],_ settings:J,_ running:Bool,_ deferred:Bool)->some View {
        let done = rows.filter { $0["status"].text == "Done" }.count
        let errors = rows.filter(failed).count
        let folder = ["0":"Beside each archive","1":"Archive subfolders","2":settings["customOutputPath"].text][settings["outputMode"].text] ?? "Check PC"
        let pending = rows.filter { $0["status"].text != "Done" }
        return EntryCard(title:"\(pending.count) remaining · \(done) done",subtitle:running ? "Extracting" : "PC queue",tint:.signature) {
            Text(capacity(pending.reduce(0.0) { $0+$1["size"].double })+" queued · \(errors) failed or cancelled")
            if !rows.isEmpty { ProgressView(value:Double(done)/Double(rows.count)) }
            Text("Default output · "+folder).font(.footnote).textSelection(.enabled)
            if deferred { Text("Watch folders paused until opened on PC.").foregroundStyle(Color.warning) }
            if running {
                ActionButton(title:"Cancel extraction",icon:"stop",tool:"extractor.cancel",args:[:],context:"Stop the active extraction on the PC.",destructive:true) { _ in reload += 1 }
                    .task {
                        do { try await Task.sleep(for:.seconds(4)); try Task.checkCancellation(); reload += 1 } catch {}
                    }
            }
        }
    }
    @ViewBuilder private var addFiles:some View {
        if remote.tool("extractor.add") != nil {
            DisclosureGroup("Add archives or folders") {
                ChoiceButton(kind:"archive",value:$additions,multiple:true,title:"Browse on PC")
                ChoiceSummary(kind:"archive",multiple:true,label:nil,raw:$additions)
                let paths = ChoiceRules.options(additions)
                if !paths.isEmpty {
                    if paths.count > 100 { Text("Select up to 100 paths.").foregroundStyle(Color.warning) }
                    else {
                        ActionButton(title:"Add \(paths.count) to queue",icon:"plus",tool:"extractor.add",args:["paths":.list(paths.map(J.string))],
                                     context:"Add archives from the selected paths. The PC skips duplicates and continuation volumes.") { _ in
                            additions = ""; reload += 1
                        }
                    }
                }
            }.rowStyle()
        }
    }
    @ViewBuilder private func options(_ settings:J)->some View {
        DisclosureGroup("Options for this run") {
            Text("Your saved PC settings stay the same.").font(.footnote)
            ChoiceButton(kind:"folder",value:$destination,title:"Choose output folder")
            if !destination.isEmpty {
                Text(destination).font(.footnote).textSelection(.enabled)
                Text("All archives will extract directly into this folder.").font(.caption).foregroundStyle(Color.warning)
                Button("Use PC output settings") { destination = "" }
            }
            Picker("Existing files",selection:$conflict) {
                Text("PC default").tag(-1)
                Text("Skip").tag(1)
                Text("Rename").tag(2)
                Text("Overwrite").tag(0)
            }
            if settings["deleteAfterExtract"].yes { Toggle("Keep source archives",isOn:$keep) }
        }.rowStyle()
    }
    private func run(_ name:String,_ items:[J],_ settings:J,_ batch:Bool)->some View {
        var args:[String:J] = [:]
        let paths = items.map { $0["filePath"].text }
        if batch {
            args["paths"] = .list(paths.map(J.string))
            args["keepSources"] = .flag(keep)
            if !destination.isEmpty { args["destination"] = .string(destination) }
            if conflict >= 0 { args["conflict"] = .number(Decimal(conflict)) }
        }
        let mode = batch && conflict >= 0 ? String(conflict) : settings["overwriteMode"].text
        let collision = ["0":"Overwrite existing files","1":"Skip existing files","2":"Rename conflicts"][mode] ?? "Check PC settings"
        let saved = ["0":settings["createSubfolder"].yes ? "Archive subfolders" : "Beside archives","1":"Archive subfolders","2":settings["customOutputPath"].text+(settings["createSubfolder"].yes ? " · subfolders" : "")][settings["outputMode"].text] ?? "Check PC output"
        let output = batch && !destination.isEmpty ? destination : saved
        let delete = settings["deleteAfterExtract"].yes && (!batch || !keep)
        let policy = delete ? "Delete source archives after success" : "Keep sources"
        let total = capacity(items.reduce(0.0) { $0+$1["size"].double })
        return VStack(alignment:.leading,spacing:6) {
            Text([output,collision,policy].summaryLine).font(.footnote).foregroundStyle(delete || mode == "0" ? Color.warning : Color.dim)
            if batch && paths.count > 1000 { Text("Select up to 1,000 archives.").foregroundStyle(Color.warning) }
            else {
                ActionButton(title:"\(name) · \(items.count)",icon:"archivebox",tool:"extractor.start",args:args,
                             context:"\(items.count) archives · \(total) compressed\n\(output)\n\(collision)\n\(policy)",destructive:delete || mode == "0") { _ in
                    selection.removeAll(); destination = ""; keep = true; conflict = -1; reload += 1
                }.disabled(batch && paths.contains(""))
            }
        }
    }
    private func archive(_ row:J,_ running:Bool,_ batch:Bool)->some View {
        let path = row["filePath"].text
        let selected = selection.contains(path)
        return EntryCard(title:row["fileName"].text,subtitle:[row["status"].text,row["sizeText"].text,row["archiveType"].text].summaryLine) {
            if !path.isEmpty { Text(path).font(.caption).textSelection(.enabled) }
            if let result = checks[path] {
                Label(result["summary"].text,systemImage:result["passed"].yes ? "checkmark.circle" : "exclamationmark.triangle")
                    .foregroundStyle(result["passed"].yes ? Color.good : Color.warning)
                Text(result["detail"].text).font(.footnote)
            }
            if row["progress"].double > 0 { Meter(fraction:row["progress"].double/100,tint:.live) }
            if !row["errorMessage"].text.isEmpty { Text(row["errorMessage"].text).foregroundStyle(Color.failure) }
            if !running {
                if batch && row["status"].text != "Done" {
                    Button(selected ? "Selected" : "Select archive",systemImage:selected ? "checkmark.circle.fill" : "circle") {
                        if selected { selection.remove(path) } else { selection.insert(path) }
                    }.buttonStyle(.bordered)
                }
                ActionButton(title:"Remove from queue",icon:"minus.circle",tool:"extractor.remove",args:["path":row["filePath"]],context:path+"\nKeep the file on disk.") { _ in selection.remove(path); reload += 1 }
            }
        }
    }
}
