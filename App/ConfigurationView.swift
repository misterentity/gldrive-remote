import SwiftUI

struct ConfigurationView: View {
    @Environment(Remote.self) var remote
    @State private var config:J?
    @State private var schema:J?
    @State private var issue = ""
    @State private var loading = false
    var body: some View {
        Group {
            if let config, let schema {
                ConfigNode(key:"Settings",pointer:"",value:config["value"],schema:schema["schema"],revision:config["revision"].text) { await load() }
                    .id(config["revision"].text)
            } else if loading { ProgressView() }
            else { VStack { Text(issue); Button("Retry") { Task { await load() } } } }
        }.task { await load() }
    }
    private func load() async {
        loading = true
        defer { loading = false }
        do {
            if schema == nil { schema = try await remote.run("config_schema") }
            config = try await remote.run("config_get")
        } catch { issue = error.localizedDescription }
    }
}
struct ConfigNode: View {
    @Environment(Remote.self) var remote
    @Environment(\.dismiss) var dismiss
    let key:String
    let pointer:String
    let value:J
    let schema:J
    let revision:String
    let reload: () async -> Void
    @State private var entry = ""
    @State private var issue = ""
    @State private var preview:J?
    @State private var operation:J?
    @State private var busy = false
    @State private var newName = ""
    var spec:J { schema["anyOf"].array.first ?? schema }
    var editable:Bool { remote.tool("config_patch") != nil && value.text != "[redacted]" }
    var body: some View {
        List {
            if !pointer.isEmpty { Text(pointer).font(.caption.monospaced()).foregroundStyle(Color.dim) }
            switch value {
            case .object(let fields):
                let keys = Set(fields.keys).union(spec["properties"].fields.keys).subtracting(["controlApi","remoteAccess"])
                ForEach(keys.sorted(),id:\.self) { k in
                    let child = spec["properties"][k]
                    link(k,k,value[k],child == .null ? spec["additionalProperties"] : child)
                }
                if spec["additionalProperties"] != .null && editable {
                    if pointer.hasSuffix("/categoryPaths") || pointer.hasSuffix("/sections") {
                        ChoiceButton(kind:"sections",value:$newName,title:"Choose a section")
                    }
                    TextField("New key",text:$newName)
                    if !newName.isEmpty && fields[newName] == nil { link(newName,newName,.null,spec["additionalProperties"]) }
                }
            case .list(let items):
                ForEach(items.indices,id:\.self) { i in
                    link(items[i].label.isEmpty ? "Item \(i+1)" : items[i].label,String(i),items[i],spec["items"])
                }
                if editable { link("Add item","-",.null,spec["items"]) }
            default:
                if editable {
                    let option = pointer.contains("/downloads/categoryPaths/") || pointer.contains("/watchFolders/") ? "folder" : DesktopChoices.kind("settings",key)
                    if let kind = option,["folder","sections","categories","servers"].contains(kind),spec["type"].text == "string" {
                        ChoiceButton(kind:kind,value:$entry,title:"Choose "+key.pretty)
                    }
                    InputField(key:key,schema:spec,required:true,text:$entry)
                    Button("Preview change") { prepare(value == .null ? "add" : "replace") }
                        .disabled(busy || !remote.connected)
                } else { Text(value.text) }
            }
            if editable && !pointer.isEmpty && value != .null {
                Button("Preview removal",role:.destructive) { prepare("remove") }.disabled(busy || !remote.connected)
            }
            if let preview, let operation {
                Section("Review change") {
                    LabeledContent("Before",value:value == .null ? "Absent" : value.text.isEmpty ? value.json : value.text)
                    LabeledContent("After",value:operation["op"].text == "remove" ? "Removed" : operation["value"].json)
                    Tree(value:preview)
                    Button("Confirm and save") {
                        busy = true
                        Task {
                            defer { busy = false }
                            do {
                                _ = try await remote.run("config_patch",["expectedRevision":.string(revision),"operations":.list([operation])])
                                await reload()
                                dismiss()
                            } catch { issue = error.localizedDescription }
                        }
                    }.disabled(busy || !remote.connected)
                }
            }
            if busy { ProgressView() }
            if !issue.isEmpty { Text(issue).foregroundStyle(Color.failure) }
        }.navigationTitle(key.pretty).navigationBarTitleDisplayMode(.inline)
            .onAppear { entry = value == .null ? "" : value.text }
            .onChange(of:entry) { _,_ in preview = nil; operation = nil }
    }
    private func link(_ title:String,_ key:String,_ child:J,_ type:J) -> some View {
        let segment = key.replacingOccurrences(of:"~",with:"~0").replacingOccurrences(of:"/",with:"~1")
        return NavigationLink {
            ConfigNode(key:title,pointer:pointer+"/"+segment,value:child,schema:type,revision:revision,reload:reload)
        } label: {
            HStack {
                Text(title.pretty); Spacer()
                Text(child.text).foregroundStyle(Color.dim).lineLimit(1)
            }
        }
    }
    private func prepare(_ op:String) {
        busy = true
        issue = ""; preview = nil; operation = nil
        let text = entry
        Task {
            defer { busy = false }
            do {
                var patch:[String:J] = ["op":.string(op),"path":.string(pointer)]
                if op != "remove" { patch["value"] = try InputField.parse(text,spec["type"].text) }
                let result = try await remote.run("config_preview",["operations":.list([.object(patch)])])
                guard text == entry else { return }
                operation = .object(patch)
                preview = result
            } catch { issue = error.localizedDescription }
        }
    }
}
