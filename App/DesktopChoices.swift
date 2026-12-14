import SwiftUI

struct DesktopOption:Hashable {
    let value:String
    let label:String
    var note = ""
    var directory = false
    var available = true
    var icon = "circle"
    var related:String?
    init(_ value:String,_ label:String = "",_ note:String = "",directory:Bool = false,available:Bool = true,icon:String = "circle") {
        self.value = value
        self.label = label.isEmpty ? value : label
        self.note = note
        self.directory = directory
        self.available = available
        self.icon = directory ? "folder" : icon
    }
}

enum DesktopChoices {
    static func kind(_ name:String,_ key:String)->String? {
        switch key {
        case "serverId","sourceServerId","destinationServerId","serverIds","targetServerId": return name.hasPrefix("plex.") ? "plexServers" : "servers"
        case "libraryTitles": return "libraries"
        case "sharedServerId": return "shares"
        case "serverName": return "serverNames"
        case "season": return "seasons"
        case "minimumLevel": return "levels"
        case "component": return "components"
        case "service": return name == "credentials_manage" ? "services" : nil
        case "runId": return "audit"
        case "version": return name == "config_restore" ? "versions" : nil
        case "name":
            if name.hasPrefix("config_snapshot_") { return "snapshots" }
            if name == "diagnostics_read" { return "diagnostics" }
            return nil
        case "channel","target": return name == "agent_audit_action" ? "auditTarget" : name.hasPrefix("irc.") ? "channels" : nil
        case "section": return "sections"
        case "category": return "categories"
        case "root","localPath","movieRoot","tvRoot","stagingRoot","watchFolders","customOutputPath","directory":
            return name == "ftp.upload" ? "file" : "folder"
        case "paths": return name == "extractor.add" ? "archive" : ["extractor.start","extractor.check"].contains(name) ? "extractor" : nil
        case "destination": return name == "extractor.start" ? "folder" : nil
        case "sourcePath": return name.hasPrefix("library.") ? "media" : name == "spread.fxp" ? "siteFile" : "siteFolder"
        case "path","destinationPath","remotePath":
            if name == "extractor.remove" { return "extractor" }
            if ["ftp.download","ftp.read"].contains(name) { return "siteDocument" }
            if name == "companion.browse" { return "folder" }
            if name == "wishlist.match" { return "siteFolder" }
            if name.hasPrefix("ftp.") || name.hasPrefix("downloads.") || name.hasPrefix("spread.") {
                return key == "destinationPath" || name == "ftp.list" || name == "downloads.enqueue" || name == "ftp.mkdir" ? "siteFolder" : "siteFile"
            }
            return nil
        case "files": return name == "cleanup.delete" ? "cleanup" : nil
        case "itemId","wishlistItemId": return "wishes"
        case "historyId": return "history"
        case "jobId": return name.hasPrefix("app.") ? "jobs" : "races"
        case "requestId","requestIds": return name.hasPrefix("spread.") ? "queued" : nil
        case "sessionId": return name.hasPrefix("plex.") ? "sessions" : nil
        case "mediaId": return name == "plex.control" ? "sessionMedia" : nil
        case "movieTmdbId": return "movies"
        case "filmTmdbId": return "films"
        case "releaseName","release": return "releases"
        case "profileId","qualityProfileId": return "profiles"
        case "pointer": return "settings"
        case "id":
            switch name.split(separator:".").first {
            case "downloads": return "downloads"
            case "wishlist": return "wishes"
            case "problems": return "problems"
            case "alerts": return "alerts"
            case "feed": return name == "feed.mark_read" ? "notices" : "views"
            case "config_lease": return "leases"
            case "config_experiment": return "experiments"
            case "spread": return "races"
            default: return nil
            }
        default: return nil
        }
    }
    static func roots(_ config:J)->[DesktopOption] {
        let d = config["downloads"], lib = config["library"]
        var pairs = [("Downloads",d["localPath"].text),("Movies",lib["movieRoot"].text),("TV",lib["tvRoot"].text),("Staging",lib["stagingRoot"].text)]
        pairs += d["categoryPaths"].fields.map { ($0.key,$0.value.text) }
        return Dictionary(grouping:pairs.filter { !$0.1.isEmpty && $0.1 != "[redacted]" },by:{ $0.1 }).map { path,items in
            DesktopOption(path,items.map { $0.0 }.sorted().joined(separator:" · "),path,directory:true)
        }.sorted { $0.label < $1.label }
    }
    static func sections(_ config:J,site:String)->[DesktopOption] {
        var map:[String:[String]] = [:]
        for server in config["servers"].array where site.isEmpty || server["id"].text == site {
            for (key,path) in server["spreadSite"]["sections"].fields {
                map[key,default:[]].append([server["name"].text,path.text].summaryLine)
            }
        }
        return map.keys.sorted().map { DesktopOption($0,$0,map[$0]?.joined(separator:" · ") ?? "",icon:"square.grid.2x2") }
    }
    static func pointers(_ value:J,prefix:String = "",depth:Int = 0)->[DesktopOption] {
        guard depth < 6 else { return [] }
        var result:[DesktopOption] = []
        let fields = value.fields
        let keys = fields.isEmpty ? value.array.indices.map(String.init) : fields.keys.sorted()
        for key in keys {
            if ["controlapi","remoteaccess"].contains(key.lowercased()) || ["password","secret","credential","token"].contains(where:key.lowercased().contains) { continue }
            let child:J
            if let field = fields[key] { child = field }
            else if let index = Int(key),value.array.indices.contains(index) { child = value.array[index] }
            else { continue }
            if child.text == "[redacted]" { continue }
            let pointer = prefix+"/"+key.replacingOccurrences(of:"~",with:"~0").replacingOccurrences(of:"/",with:"~1")
            result.append(DesktopOption(pointer,key.pretty,pointer,icon:"gearshape"))
            result += pointers(child,prefix:pointer,depth:depth+1)
        }
        return result
    }
}

struct ChoiceButton:View {
    let kind:String
    @Binding var value:String
    var site = ""
    var root = ""
    var multiple = false
    var title = "Choose…"
    var picked:((DesktopOption)->Void)?
    @State private var showing = false
    var body:some View {
        Button { showing = true } label: {
            Label(title,systemImage:["folder","media","archive","file","siteFolder","siteFile","siteDocument"].contains(kind) ? "folder" : "list.bullet")
                .font(.subheadline.weight(.semibold)).frame(minHeight:36)
        }.buttonStyle(.bordered).sheet(isPresented:$showing) {
            ChoiceSheet(kind:kind,value:$value,site:site,root:root,multiple:multiple,title:title,picked:picked)
        }
    }
}
private struct ChoiceSheet:View {
    @Environment(Remote.self) var remote
    @Environment(\.dismiss) var dismiss
    let kind:String
    @Binding var value:String
    let site:String
    let root:String
    let multiple:Bool
    let title:String
    let picked:((DesktopOption)->Void)?
    @State private var rows:[DesktopOption] = []
    @State private var stack:[String] = []
    @State private var selection:Set<String> = []
    @State private var query = ""
    @State private var applied = ""
    @State private var issue = ""
    @State private var busy = false
    @State private var total = 0
    @State private var received = 0
    @State private var partial = false
    @State private var ticket = 0
    private var pc:Bool { ["folder","archive","media","file"].contains(kind) }
    private var ftp:Bool { ["siteFolder","siteFile","siteDocument"].contains(kind) }
    private var canBrowse:Bool { ftp || (pc && remote.tool("companion.browse") != nil) }
    private var path:String { stack.last ?? (ftp ? "/" : "") }
    private var shown:[DesktopOption] {
        rows.filter { query.trimmed.isEmpty || ($0.label+" "+$0.note).localizedCaseInsensitiveContains(query.trimmed) }
    }
    var body:some View {
        NavigationStack {
            List {
                if !path.isEmpty && canBrowse && (!ftp || !site.isEmpty) {
                    Section {
                        if !stack.isEmpty {
                            HStack {
                                Button("All folders",systemImage:"house") { stack.removeAll(); reset() }
                                Spacer()
                                Button("Up one level",systemImage:"arrow.up") { stack.removeLast(); reset() }
                            }.buttonStyle(.borderless)
                        }
                        Text(path).font(.caption.monospaced()).textSelection(.enabled)
                        if !busy && issue.isEmpty && kind != "file" && kind != "media" && kind != "siteDocument" && (!ftp || kind != "siteFile" || path != "/") {
                            Button("Use this folder",systemImage:"checkmark.circle") { choose(DesktopOption(path,directory:true)) }
                        }
                    } header: { Text(ftp ? remote.siteName(site) : "On your PC") }
                }
                if multiple && !selection.isEmpty {
                    DisclosureGroup("Review \(selection.count) selected") {
                        ForEach(selection.sorted(),id:\.self) { value in
                            Button {
                                selection.remove(value)
                            } label: {
                                HStack {
                                    Text(rows.first { $0.value == value }?.label ?? value).font(.footnote)
                                    Spacer()
                                    Image(systemName:"minus.circle")
                                }
                            }
                        }
                        Button("Clear selection") { selection.removeAll() }
                    }
                }
                if busy { ProgressView("Loading choices…") }
                if !issue.isEmpty { ErrorNote(message:issue) { ticket += 1 } }
                if partial { Text("The PC reached its folder scan limit.").font(.caption) }
                if !busy && issue.isEmpty && shown.isEmpty {
                    Text(query.isEmpty ? emptyHint : "No matches in the loaded choices.").foregroundStyle(Color.dim)
                }
                if pc && !path.isEmpty && query.trimmed != applied {
                    Button(query.trimmed.isEmpty ? "Clear folder filter" : "Search this folder on PC") { applied = query.trimmed; ticket += 1 }
                }
                ForEach(shown,id:\.value) { option in
                    HStack {
                        Button {
                            if canBrowse && option.directory { stack.append(option.value); reset() }
                            else { choose(option) }
                        } label: {
                            HStack {
                                Image(systemName:option.icon).foregroundStyle(Color.live)
                                VStack(alignment:.leading,spacing:5) {
                                    Text(option.label).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                                    if !option.note.isEmpty { Text(option.note).font(.caption).foregroundStyle(Color.dim).lineLimit(4) }
                                    if !option.available && option.icon != "lock" { Text("Unavailable on PC").font(.caption).foregroundStyle(Color.warning) }
                                }
                                Spacer()
                                if option.directory && canBrowse { Image(systemName:"chevron.right").font(.caption) }
                                else if multiple || value == option.value {
                                    Image(systemName:selection.contains(option.value) || value == option.value ? "checkmark.circle.fill" : "circle")
                                }
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if option.directory && canBrowse && kind != "file" && kind != "media" && kind != "siteDocument" {
                            Button(selection.contains(option.value) ? "Selected" : "Use") { choose(option) }.buttonStyle(.bordered)
                        }
                    }.disabled(!option.available || !remote.connected)
                }
                if !busy && received < total {
                    Button("Load more · \(received) of \(total)") { Task { await load(more:true) } }
                }
            }
            .navigationTitle(title.replacingOccurrences(of:"…",with:"")).navigationBarTitleDisplayMode(.inline)
            .searchable(text:$query,prompt:"Filter choices")
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                if multiple {
                    ToolbarItem(placement:.confirmationAction) { Button("Use \(selection.count)") {
                        value = ChoiceRules.selectedJSON(selection.sorted())
                        dismiss()
                    }.disabled(!remote.connected) }
                } else {
                    ToolbarItem(placement:.confirmationAction) { Button("Refresh",systemImage:"arrow.clockwise") { ticket += 1 } }
                }
            }
            .onAppear {
                if multiple,let selected = try? JSONDecoder().decode([String].self,from:Data(value.utf8)) { selection = Set(selected) }
            }
            .task(id:String(ticket)+String(remote.connected)) { await load(more:false) }
            .refreshable { ticket += 1 }
        }
    }
    private var emptyHint:String {
        if pc { return path.isEmpty ? "No allowed folders. Configure a downloads or library location on the PC." : "No matching files or subfolders. You can go up one level." }
        if kind == "sections" { return "No site sections configured for this selection." }
        if kind == "cleanup" { return "No leftover archives beside media in this folder." }
        return "No available choices from the PC."
    }
    private func reset() { query = ""; applied = ""; rows = []; issue = ""; total = 0; ticket += 1 }
    private func choose(_ option:DesktopOption) {
        if multiple {
            if !selection.insert(option.value).inserted { selection.remove(option.value) }
        } else { value = option.value; picked?(option); dismiss() }
    }
    private func load(more:Bool) async {
        let original = ticket
        guard remote.connected else { issue = "Reconnect to the PC to list available choices."; return }
        if !more { rows = []; total = 0; received = 0; partial = false }
        issue = ""; busy = true
        defer { if original == ticket { busy = false } }
        do {
            var result:[DesktopOption]
            var count = 0,limit = 0
            var truncated = false
            if canBrowse {
                if ftp && site.isEmpty { throw Problem("Choose a server first.") }
                var args:[String:J] = ["path":.string(path),"offset":.number(Decimal(received))]
                if ftp { args["serverId"] = .string(site); args["limit"] = .number(150) }
                else { args["kind"] = .string(kind); args["query"] = .string(applied) }
                let data = try await remote.run(ftp ? "ftp.list" : "companion.browse",args)
                let stagingOnly = kind == "media" && path.isEmpty
                if stagingOnly && !data.rows.contains(where:{ $0["name"].text.split(separator:"·").contains(where:{ String($0).trimmed == "Staging" }) }) {
                    throw Problem("No staging folder is configured. Set Library → Staging root on the PC before importing.")
                }
                count = data.rows.count; limit = Int(data["total"].double); truncated = data["partial"].yes
                result = data.rows.compactMap { row in
                    if stagingOnly && !row["name"].text.split(separator:"·").contains(where:{ String($0).trimmed == "Staging" }) { return nil }
                    let dir = row["directory"].yes || row["type"].text == "Directory"
                    if !dir && (kind == "siteFolder" || (ftp && row["type"].text != "File")) { return nil }
                    return DesktopOption(row["path"].text,row["name"].text,path.isEmpty ? row["path"].text : dir || row["size"] == .null ? "" : row["size"].bytesLabel,
                        directory:dir,available:row["available"] != .flag(false),icon:"doc")
                }
            } else {
                result = try await options()
            }
            guard ticket == original,!Task.isCancelled else { return }
            var seen = Set(rows.map(\.value))
            rows += result.filter { !$0.value.isEmpty && seen.insert($0.value).inserted }
            received += count; total = count == 0 ? received : limit; partial = truncated
        } catch { if ticket == original && !Task.isCancelled { issue = error.localizedDescription } }
    }
    private func options() async throws ->[DesktopOption] {
        let downloads = remote.cache["downloads.list"]?.rows ?? []
        let spread = remote.spreadState
        let siteRows = downloads.filter { site.isEmpty || $0["serverId"].text == site }
        switch kind {
        case "levels": return ["Verbose","Debug","Information","Warning","Error","Fatal"].map { DesktopOption($0) }
        case "components":
            return try await remote.run("logs_tail",["limit":.number(500)])["rows"].array.map { DesktopOption($0["component"].text) }
        case "services": return ["tmdb","omdb","openrouter","plex"].map { DesktopOption($0,$0.uppercased()) }
        case "serverNames": return remote.sites.map { DesktopOption($0["name"].text,"",$0.siteState,icon:"server.rack") }
        case "audit","auditTarget":
            let entries = try await remote.run("agent_audit").rows
            return entries.filter { kind == "audit" || root.isEmpty || $0.first("runId","RunId") == root }.map { row in
                let target = row.first("target","Target")
                return DesktopOption(kind == "audit" ? row.first("runId","RunId") : target,target,row.first("ts","Ts"))
            }
        case "seasons":
            guard !root.isEmpty else { throw Problem("Choose a wishlist series first.") }
            return try await remote.run("wishlist.series",["itemId":.string(root)])["episodes"].array
                .filter { $0["season"].double > 0 }.map { DesktopOption($0["season"].text,"Season "+$0["season"].text) }
        case "notices":
            return try await remote.run("notifications.list",["limit":.number(200)]).rows.map { DesktopOption($0["id"].text,$0.releaseTitle,$0["serverName"].text) }
        case "views": return try await remote.run("feed.views")["views"].array.map { DesktopOption($0["id"].text,$0["name"].text) }
        case "versions":
            return try await remote.run("config_history")["versions"].array.map { DesktopOption($0["number"].text,"Version "+$0["number"].text,$0["atUtc"].text.shortDate) }
        case "leases","experiments":
            let list = try await remote.run(kind == "leases" ? "config_lease" : "config_experiment",["action":.string("list")])
            return list[kind].array.map { DesktopOption($0["id"].text,$0.first("pointer","label"),$0["status"].text) }
        case "snapshots","diagnostics":
            let list = try await remote.run(kind == "diagnostics" ? "diagnostics_files" : "config_snapshots")
            return list[kind == "diagnostics" ? "files" : "snapshots"].array.map { DesktopOption($0["name"].text,"",$0["modifiedUtc"].text.shortDate) }
        case "libraries": return try await remote.run("plex.libraries").rows.map { DesktopOption($0["title"].text,"",$0["type"].text,icon:"books.vertical") }
        case "shares": return try await remote.run("plex.shares").rows.map { DesktopOption($0["sharedServerId"].text,$0.first("username","email"),$0["librariesDisplay"].text) }
        case "plexServers": return try await remote.run("plex.servers").rows.map { DesktopOption($0["clientIdentifier"].text,$0["name"].text,icon:"server.rack") }
        case "servers": return remote.sites.map { DesktopOption($0["id"].text,$0["name"].text,$0.siteState,icon:"server.rack") }
        case "downloads": return siteRows.map { DesktopOption($0["id"].text,$0.releaseTitle,$0["status"].text,icon:"arrow.down.circle") }
        case "races","queued": return spread[kind == "queued" ? "queued" : "jobs"].array.map { DesktopOption($0.first("requestId","id"),$0.releaseTitle,$0["section"].text) }
        case "releases":
            let rows = siteRows+spread["jobs"].array+spread["queued"].array+(remote.cache["notifications.list"]?.rows ?? [])
            return rows.map { DesktopOption($0.releaseTitle,"",[$0["section"].text,$0["serverName"].text].summaryLine) }
        case "movies","wishes":
            let list = try await remote.pages("wishlist.list",limit:40)
            return list.filter { kind != "movies" || ($0["type"].text == "Movie" && $0["tmdbId"].double > 0) }.map { DesktopOption($0[kind == "movies" ? "tmdbId" : "id"].text,$0.wishTitle,$0["type"].text,icon:"star") }
        case "films": return try await remote.run("collections.status")["films"].array.filter { $0["status"].text.lowercased() == "missing" }.map { DesktopOption($0["tmdbId"].text,$0["title"].text,$0["year"].text) }
        case "cleanup":
            guard !root.isEmpty else { throw Problem("Choose a cleanup location first.") }
            let titles = remote.tool("companion.overview") == nil ? [] : try await remote.run("companion.overview")["titles"].array.map { $0.text.wordsKey }
            let scan = try await remote.run("cleanup.scan",["root":.string(root)])
            return scan["folders"].array.flatMap { folder in
                folder["archiveFiles"].array.map { file in
                    let blocked = folder["protectedTitle"].yes || titles.contains { !$0.isEmpty && file.text.wordsKey.contains($0) }
                    return DesktopOption(file.text,ChoiceRules.leaf(file.text) ?? file.text,blocked ? "Protected title" : folder["folderName"].text,available:!blocked,icon:blocked ? "lock" : "archivebox")
                }
            }
        case "extractor": return try await remote.run("extractor.state")["archives"].array.map { DesktopOption($0["filePath"].text,$0["fileName"].text,$0["status"].text) }
        case "profiles": return try await remote.run("wishlist.profiles").upgradeProfiles.map { DesktopOption($0["id"].text,$0.first("name","id")) }
        case "sessions","sessionMedia":
            return try await remote.run("plex.sessions").rows.map { row in
                var result = DesktopOption(row[kind == "sessions" ? "sessionId" : "mediaId"].text,row.first("title","player"),[row["player"].text,row["state"].text].summaryLine)
                result.related = row["mediaId"].text
                return result
            }
        case "jobs","history","problems","alerts":
            let tool = ["jobs":"app.jobs","history":"spread.history","problems":"problems.list","alerts":"alerts.list","views":"feed.views"][kind]!
            return try await remote.run(tool).rows.map { DesktopOption($0.first("jobId","id"),$0.first("releaseName","name","title","message","summary"),$0.first("status","result","severity")) }
        default: break
        }
        var live:[DesktopOption] = []
        if kind == "channels" {
            guard !site.isEmpty else { throw Problem("Choose a server first.") }
            if let data = try? await remote.run("irc.status",["serverId":.string(site)]) {
                live = data["targets"].array.filter { $0.text.hasPrefix("#") }.map { DesktopOption($0.text,"","Joined channel",icon:"number") }
            }
        }
        if remote.tool("config_get") == nil {
            if pc,remote.tool("companion.overview") != nil {
                return try await remote.run("companion.overview")["roots"].array.map { DesktopOption($0.text,directory:true) }
            }
            return live
        }
        let config = try await remote.run("config_get")["value"]
        if pc { return DesktopChoices.roots(config) }
        if kind == "settings" { return DesktopChoices.pointers(config) }
        if kind == "channels" {
            let server = config["servers"].array.first { $0["id"].text == site }
            return live + (server?["irc"]["channels"].array ?? []).map { DesktopOption($0["name"].text,"","Configured channel",icon:"number") }
        }
        if kind == "categories" {
            live = config["downloads"]["categoryPaths"].fields.map { DesktopOption($0.key,"",$0.value.text,icon:"folder") }.sorted { $0.label < $1.label }
        }
        return live + DesktopChoices.sections(config,site:site)
    }
}
