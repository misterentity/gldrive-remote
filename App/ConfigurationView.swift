import SwiftUI

@MainActor @Observable final class ConfigStore {
    var value:J = .null
    var schema:J = .null
    var revision = ""
    var issue = ""
    var ready:Bool { value != .null && schema != .null }
    func load(_ remote:Remote) async {
        issue = ""
        do {
            if schema == .null { schema = try await remote.run("config_schema")["schema"] }
            let config = try await remote.run("config_get")
            value = config["value"]; revision = config["revision"].text
        } catch { issue = error.localizedDescription }
    }
    func save(_ operations:[J],_ remote:Remote) async throws {
        _ = try await remote.run("config_patch",["expectedRevision":.string(revision),"operations":.list(operations)])
        remote.refresh("servers")
    }
}

struct ConfigurationView: View {
    @Environment(Remote.self) var remote
    @State private var store = ConfigStore()
    var body: some View {
        ConfigLoader(store:store) {
            ConfigNode(store:store,title:"Settings",pointer:"")
        }.toolbar {
            if remote.tool("config_history") != nil {
                NavigationLink { SettingsHistory() } label: { Image(systemName:"clock.arrow.circlepath").accessibilityLabel("Settings history") }
            }
        }
    }
}
struct ConfigLoader<Content:View>:View {
    @Environment(Remote.self) private var remote
    let store:ConfigStore
    @ViewBuilder var content:()->Content
    var body:some View {
        Group {
            if store.ready { content() }
            else if store.issue.isEmpty { ProgressView("Loading settings…") }
            else { ErrorNote(message:store.issue) { Task { await store.load(remote) } }.padding() }
        }.task { if !store.ready { await store.load(remote) } }
    }
}

// Common destinations for one site, above its complete settings form.
struct ServerSettings:View {
    @Environment(Remote.self) private var remote
    let site:String
    @State private var store = ConfigStore()
    private let places = [("Section folders","folder","/spreadSite/sections"),("Section mappings","arrow.triangle.branch","/spreadSite/sectionMappings"),
        ("Skiplist rules","line.3.horizontal.decrease","/spreadSite/skiplist"),("IRC channels","number","/irc/channels"),
        ("Announce rules","megaphone","/irc/announceRules"),("Connection","network","/connection"),("Login limits","person.2","/pool")]
    var body:some View {
        ConfigLoader(store:store) {
            if let index = store.value["servers"].array.firstIndex(where:{ $0["id"].text == site }) {
                let base = "/servers/\(index)"
                List {
                    Section("Common settings") {
                        ForEach(places,id:\.2) { title,icon,path in
                            NavigationLink { ConfigNode(store:store,title:title,pointer:base+path) } label: {
                                HStack {
                                    Label(title,systemImage:icon)
                                    Spacer()
                                    let value = store.value.at(base+path)
                                    let count = path.hasSuffix("sections") ? value.fields.count : value.array.count
                                    if count > 0 { Text("\(count)").foregroundStyle(Color.dim) }
                                }
                            }
                        }
                    }
                    Section {
                        NavigationLink { ConfigNode(store:store,title:remote.siteName(site),pointer:base) } label: { Label("All settings for this site",systemImage:"slider.horizontal.3") }
                        if remote.tool("credentials_manage") != nil {
                            NavigationLink(value:Route.advanced("credentials_manage",["action":.string("set"),"kind":.string("ftp"),"serverId":.string(site)])) {
                                Label("Replace FTP password",systemImage:"key")
                            }
                        }
                    } footer: { Text("Changes to the connection, sections or limits can reconnect the site. You’ll see the effect before saving.") }
                }
            } else { EmptyNote(title:"Site not found",icon:"server.rack",note:"It may have been removed on the PC.") }
        }.navigationTitle(remote.siteName(site)).navigationBarTitleDisplayMode(.inline)
    }
}

struct ConfigNode: View {
    @Environment(Remote.self) var remote
    @Environment(\.dismiss) var dismiss
    let store:ConfigStore
    let title:String
    let pointer:String
    @State private var draft = [String:String]()
    @State private var issue = ""
    @State private var busy = false
    @State private var newKey = ""
    @State private var review:Review?
    private struct Review:Identifiable {
        let id = UUID()
        let operations:[J]
        let lines:[String]
        let leave:Bool
    }
    private var schema:J { ConfigForm.schema(store.schema,at:pointer) }
    private var value:J { store.value.at(pointer) }
    private var spec:J { ConfigForm.spec(schema) }
    private var writable:Bool { remote.tool("config_patch") != nil }
    private var isItem:Bool {
        guard let slash = pointer.lastIndex(of:"/") else { return false }
        return ConfigForm.spec(ConfigForm.schema(store.schema,at:String(pointer[..<slash])))["type"].text == "array"
    }
    var body: some View {
        Form {
            if spec["type"].text == "array" { list }
            else if spec["additionalProperties"]["type"] != .null || spec["additionalProperties"]["anyOf"] != .null { dictionary }
            else if ConfigForm.inline(schema) { Text(ConfigForm.display(value)) }
            else { object }
            if isItem && writable { itemActions }
            if !issue.isEmpty { Section { Label(issue,systemImage:"exclamationmark.triangle").foregroundStyle(Color.failure) } }
            if !store.issue.isEmpty { Section { ErrorNote(message:store.issue) { Task { await store.load(remote) } } } }
        }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .disabled(busy)
            .toolbar {
                if writable && !draft.isEmpty {
                    ToolbarItem(placement:.confirmationAction) {
                        Button("Review") { check() }.disabled(busy || !remote.connected)
                    }
                }
            }
            .alert("Save on PC?",isPresented:Binding(get:{ review != nil },set:{ if !$0 { review = nil } }),presenting:review) { item in
                Button("Save") { Task { await save(item) } }
                Button("Cancel",role:.cancel) {}
            } message: { Text($0.lines.joined(separator:"\n")) }
    }
    @ViewBuilder private var object:some View {
        let names = Set(value.fields.keys).union(spec["properties"].fields.keys).subtracting(ConfigForm.hidden).sorted()
        let simple = names.filter { ConfigForm.inline(spec["properties"][$0]) }
        let nested = names.filter { !ConfigForm.inline(spec["properties"][$0]) }
        if !simple.isEmpty {
            Section { ForEach(simple,id:\.self) { row($0,spec["properties"][$0]) } }
        }
        if !nested.isEmpty {
            Section(simple.isEmpty ? "" : "More") { ForEach(nested,id:\.self) { link($0.settingLabel,$0,value[$0]) } }
        }
    }
    @ViewBuilder private var dictionary:some View {
        let child = spec["additionalProperties"]
        let keys = value.fields.keys.sorted()
        if keys.isEmpty { Text("No entries").foregroundStyle(Color.dim) }
        Section {
            ForEach(keys,id:\.self) { key in
                if ConfigForm.inline(child) {
                    row(key,child,label:key)
                        .swipeActions {
                            if writable { Button("Delete",role:.destructive) { propose([ConfigForm.patch("remove",pointer+"/"+ConfigForm.escape(key))],["Delete "+key]) } }
                        }
                } else { link(key,key,value[key]) }
            }
        } footer: { if writable && !keys.isEmpty && ConfigForm.inline(child) { Text("Swipe an entry to delete it.") } }
        if writable && ConfigForm.inline(child) {
            Section("Add an entry") {
                if pointer.hasSuffix("/categoryPaths") || pointer.hasSuffix("/sections") {
                    ChoiceButton(kind:"sections",value:$newKey,title:"Choose a section")
                }
                TextField("Name",text:$newKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                if !newKey.trimmed.isEmpty && value.fields[newKey.trimmed] == nil { row(newKey.trimmed,child,label:newKey.trimmed) }
            }.onChange(of:newKey) { old,_ in
                if value.fields[old.trimmed] == nil { draft[old.trimmed] = nil }
            }
        }
    }
    @ViewBuilder private var list:some View {
        let items = value.array
        Section {
            if items.isEmpty { Text("No items").foregroundStyle(Color.dim) }
            ForEach(items.indices,id:\.self) { i in link(ConfigForm.title(items[i],i),String(i),items[i]) }
        } footer: { if items.count > 1 { Text("Listed in the order the PC uses them.") } }
        if writable && ConfigForm.spec(spec["items"])["type"].text == "object" {
            NavigationLink { ConfigNewItem(store:store,pointer:pointer) } label: { Label("Add item",systemImage:"plus") }
        }
    }
    @ViewBuilder private var itemActions:some View {
        if let slash = pointer.lastIndex(of:"/"),let index = Int(pointer[pointer.index(after:slash)...]) {
            let parent = String(pointer[..<slash])
            let items = store.value.at(parent).array
            Section {
                if let up = ConfigForm.move(parent,items,from:index,to:index-1) {
                    Button("Move up",systemImage:"arrow.up") { propose(up,["Move “\(title)” up"],leave:true) }
                }
                if let down = ConfigForm.move(parent,items,from:index,to:index+1) {
                    Button("Move down",systemImage:"arrow.down") { propose(down,["Move “\(title)” down"],leave:true) }
                }
                Button("Delete item",systemImage:"trash",role:.destructive) {
                    propose([ConfigForm.patch("remove",pointer)],["Delete “\(title)”"],leave:true)
                }.foregroundStyle(Color.failure)
            }.disabled(!draft.isEmpty)
        }
    }
    private func text(_ key:String)->Binding<String> {
        let saved = ConfigForm.display(value[key])
        return Binding(get:{ draft[key] ?? saved },set:{ draft[key] = $0 == saved && value[key] != .null ? nil : $0 })
    }
    @ViewBuilder private func row(_ key:String,_ schema:J,label:String? = nil)->some View {
        if ConfigForm.redacted(value[key]) {
            LabeledContent(label ?? key.settingLabel) { Label("Hidden",systemImage:"lock") }
        } else if writable {
            ConfigField(name:key,label:label ?? key.settingLabel,pointer:pointer+"/"+key,schema:schema,text:text(key),unset:value[key] == .null)
        } else { LabeledContent(label ?? key.settingLabel,value:ConfigForm.display(value[key])) }
    }
    private func link(_ label:String,_ key:String,_ child:J)->some View {
        NavigationLink { ConfigNode(store:store,title:label,pointer:pointer+"/"+ConfigForm.escape(key)) } label: {
            HStack {
                Text(label).lineLimit(2)
                Spacer()
                if case .list(let items) = child { Text("\(items.count)").foregroundStyle(Color.dim) }
                if child["enabled"] == .flag(false) { Text("Off").foregroundStyle(Color.dim) }
            }
        }
    }
    private func check() {
        do {
            let operations = try ConfigForm.changes(pointer,value,schema,draft)
            guard !operations.isEmpty else { draft = [:]; return }
            propose(operations,operations.map { op in
                let path = op["path"].text
                let old = ConfigForm.display(store.value.at(path)).replacingOccurrences(of:"\n",with:", ")
                let new = ConfigForm.display(op["value"]).replacingOccurrences(of:"\n",with:", ")
                return (ConfigForm.parts(path).last ?? "").settingLabel+": "+(old.isEmpty ? "empty" : old)+" → "+(new.isEmpty ? "empty" : new)
            })
        } catch { issue = error.localizedDescription }
    }
    private func propose(_ operations:[J],_ lines:[String],leave:Bool = false) {
        issue = ""; busy = true
        Task {
            defer { busy = false }
            do {
                let preview = try await remote.run("config_preview",["operations":.list(operations)])
                review = Review(operations:operations,lines:lines+effects(preview,remote),leave:leave)
            } catch { issue = error.localizedDescription }
        }
    }
    private func save(_ item:Review) async {
        busy = true; issue = ""
        defer { busy = false }
        do {
            try await store.save(item.operations,remote)
            draft = [:]; newKey = ""
            // Leave before reloading: this position may now belong to another item.
            if item.leave { dismiss() }
            await store.load(remote)
        } catch {
            let shown = value
            await store.load(remote)
            if value == shown { issue = error.localizedDescription }
            else { draft = [:]; issue = "These settings changed on the PC. Check them and make your edit again." }
        }
    }
}

@MainActor private func effects(_ preview:J,_ remote:Remote)->[String] {
    ConfigForm.impact(preview).map { line in
        let pair = line.split(separator:"|",maxSplits:1).map(String.init)
        return remote.siteName(pair[0])+" "+(pair.last ?? "")+"."
    }
}

struct ConfigField:View {
    let name:String
    let label:String
    let pointer:String
    let schema:J
    @Binding var text:String
    var unset = false
    var body:some View {
        let spec = ConfigForm.spec(schema)
        let type = spec["type"].text
        let values = spec["enum"].array.map(\.text)
        let names = spec["x-enumNames"].array.map(\.text)
        if type == "boolean" && !unset {
            Toggle(label,isOn:Binding(get:{ text == "true" },set:{ text = $0 ? "true" : "false" }))
        } else if type == "boolean" || !values.isEmpty {
            let options = values.isEmpty ? ["true","false"] : values
            Picker(label,selection:$text) {
                if unset { Text("Default").tag("") }
                ForEach(options.indices,id:\.self) { i in
                    Text(values.isEmpty ? (options[i] == "true" ? "On" : "Off") : i < names.count ? names[i].pretty : options[i]).tag(options[i])
                }
            }
        } else {
            VStack(alignment:.leading,spacing:5) {
                Text(label).font(.caption).foregroundStyle(Color.dim)
                TextField(type == "array" ? "One per line" : unset ? "Default" : label,text:$text,axis:type == "string" || type == "array" ? .vertical : .horizontal)
                    .lineLimit(1...10).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .keyboardType(type == "integer" || type == "number" ? .numbersAndPunctuation : .default)
                    .accessibilityLabel(label)
                if let kind = chooser(type) { ChoiceButton(kind:kind,value:$text,title:"Choose "+label.lowercased()) }
                if !spec["description"].text.isEmpty { Text(spec["description"].text).font(.caption).foregroundStyle(Color.dim) }
            }
        }
    }
    private func chooser(_ type:String)->String? {
        guard type == "string" else { return nil }
        let kind = pointer.contains("/downloads/categoryPaths/") ? "folder" : DesktopChoices.kind("settings",name)
        guard let kind,["folder","sections","categories","servers"].contains(kind) else { return nil }
        return kind
    }
}

struct ConfigNewItem:View {
    @Environment(Remote.self) private var remote
    @Environment(\.dismiss) private var dismiss
    let store:ConfigStore
    let pointer:String
    @State private var draft = [String:String]()
    @State private var issue = ""
    @State private var busy = false
    @State private var item:J?
    @State private var impact = [String]()
    var body:some View {
        let schema = ConfigForm.schema(store.schema,at:pointer+"/0")
        let fields = ConfigForm.spec(schema)["properties"].fields
        let keys = fields.keys.filter { $0 != "id" && ConfigForm.inline(fields[$0] ?? .null) }.sorted()
        Form {
            Section {
                ForEach(keys,id:\.self) { key in
                    ConfigField(name:key,label:key.settingLabel,pointer:pointer+"/-/"+key,schema:fields[key] ?? .null,
                                text:Binding(get:{ draft[key] ?? "" },set:{ draft[key] = $0 }),unset:true)
                }
            } footer: { Text("Blank fields use the PC’s defaults. The item is added at the end of the list; open it afterwards to move it or edit nested settings.") }
            if !issue.isEmpty { Label(issue,systemImage:"exclamationmark.triangle").foregroundStyle(Color.failure) }
        }.navigationTitle("Add item").navigationBarTitleDisplayMode(.inline).disabled(busy)
            .toolbar {
                ToolbarItem(placement:.confirmationAction) {
                    Button("Review") {
                        issue = ""
                        do {
                            let next = try ConfigForm.newItem(schema,draft,id:String(UUID().uuidString.prefix(8)).lowercased())
                            busy = true
                            Task {
                                defer { busy = false }
                                do {
                                    let preview = try await remote.run("config_preview",["operations":.list([ConfigForm.patch("add",pointer+"/-",next)])])
                                    impact = effects(preview,remote); item = next
                                } catch { issue = error.localizedDescription }
                            }
                        } catch { issue = error.localizedDescription }
                    }.disabled(!remote.connected)
                }
            }
            .alert("Add this item?",isPresented:Binding(get:{ item != nil },set:{ if !$0 { item = nil } }),presenting:item) { value in
                Button("Add") {
                    busy = true
                    Task {
                        defer { busy = false }
                        do { try await store.save([ConfigForm.patch("add",pointer+"/-",value)],remote); await store.load(remote); dismiss() }
                        catch { let text = error.localizedDescription; await store.load(remote); issue = text }
                    }
                }
                Button("Cancel",role:.cancel) {}
            } message: { value in
                Text((value.fields.keys.sorted().map { $0.settingLabel+": "+ConfigForm.display(value[$0]).replacingOccurrences(of:"\n",with:", ") }+impact).joined(separator:"\n"))
            }
    }
}

struct SettingsHistory:View {
    @Environment(Remote.self) private var remote
    @State private var reload = 0
    var body:some View {
        DeskPage(title:"Settings history",group:"Settings") {
            DeskRead(name:"config_history",args:["limit":.number(50)],revision:reload) { data in
                let versions = data["versions"].array
                if versions.isEmpty {
                    EmptyNote(title:"No saved versions",icon:"clock.arrow.circlepath",note:"Turn on Config History in desktop settings to record changes from now on.")
                }
                ForEach(versions,id:\.self) { version in
                    let diff = version["diff"].array
                    DisclosureGroup {
                        ForEach(diff,id:\.self) { change in
                            VStack(alignment:.leading,spacing:3) {
                                Text(change["pointer"].text).font(.caption.monospaced())
                                Text((change["before"].text.isEmpty ? "empty" : change["before"].text)+" → "+(change["after"].text.isEmpty ? "empty" : change["after"].text))
                                    .font(.footnote).foregroundStyle(Color.dim)
                            }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,4)
                        }
                        ActionButton(title:"Restore this version",icon:"arrow.uturn.backward",tool:"config_restore",
                            args:["version":version["number"],"requireIdle":.flag(true)],
                            context:"Restore all desktop settings to version \(version["number"].text). Later changes are undone and sites may reconnect. Refused while races are active.",destructive:true) { _ in
                            reload += 1; remote.reload()
                        }
                    } label: {
                        VStack(alignment:.leading,spacing:4) {
                            Text("Version \(version["number"].text) · \(diff.count) change\(diff.count == 1 ? "" : "s")")
                            Text([version["atUtc"].text.shortDate,version["actor"].text].summaryLine).font(.caption).foregroundStyle(Color.dim)
                        }
                    }.rowStyle()
                }
            }
        }.refreshable { reload += 1 }
    }
}
