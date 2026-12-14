import SwiftUI

struct CleanupDesk:View {
    @Environment(Remote.self) private var remote
    let root:String
    let titles:[String]
    let savedChanged:()->Void
    let refreshed:()->Void
    @State private var kind:String
    @State private var query:String
    @State private var age:Int
    @State private var minimum:Int
    init(root:String,titles:[String],preset:J = .null,savedChanged:@escaping ()->Void = {},refreshed:@escaping ()->Void) {
        self.root = root
        self.titles = titles
        self.savedChanged = savedChanged
        self.refreshed = refreshed
        _kind = State(initialValue:preset["kind"].text.isEmpty ? "archives" : preset["kind"].text)
        _query = State(initialValue:preset["query"].text)
        _age = State(initialValue:Int(preset["days"].double))
        _minimum = State(initialValue:Int(preset["minimum"].double))
    }
    @State private var revision = 0
    private var extended:Bool {
        remote.tool("cleanup.scan")?["inputSchema"]["properties"]["kind"]["enum"].array.contains(.string("empty")) == true
    }
    var body:some View {
        if extended {
            Picker("Cleanup category",selection:$kind) {
                Text("Archives").tag("archives")
                Text("Caches").tag("cache")
                Text("Empty folders").tag("empty")
            }.pickerStyle(.segmented).onChange(of:kind) { minimum = 0; query = ""; age = 0 }
        }
        let parameters:[String:J] = kind == "archives" ? ["root":.string(root)] : ["root":.string(root),"kind":.string(kind)]
        DeskRead(name:"cleanup.scan",args:parameters,revision:revision) { result in
            CleanupReview(data:result,params:parameters,titles:titles,kind:kind,extended:extended,
                          rescan:{ revision += 1 },refreshed:refreshed,savedChanged:savedChanged,query:$query,age:$age,minimum:$minimum)
        }.id("\(root)-\(kind)-\(revision)")
    }
}

private struct CleanupReview:View {
    let data:J
    let params:[String:J]
    let titles:[String]
    let kind:String
    let extended:Bool
    let rescan:()->Void
    let refreshed:()->Void
    @State private var selected = Set<String>()
    let savedChanged:()->Void
    @Binding var query:String
    @Binding var age:Int
    @Binding var minimum:Int
    @Environment(Remote.self) private var remote
    @State private var name = ""
    @State private var order = "Size"
    @State private var count = 30
    @State private var reviewing = false
    private var rows:[J] { data["folders"].array }
    private var visible:[J] {
        let cutoff = Date.now.addingTimeInterval(-Double(age)*86400)
        let list = rows.filter { row in
            (age == 0 || (row["newestUtc"].instant ?? .distantFuture) <= cutoff) &&
            row["archiveSize"].double >= Double(minimum)*1048576 &&
            (row.matches(query,["folderPath","folderName"]) || row["archiveFiles"].array.contains { $0.text.localizedCaseInsensitiveContains(query.trimmed) })
        }
        if order == "Name" { return list.sorted { $0["folderName"].text.localizedStandardCompare($1["folderName"].text) == .orderedAscending } }
        if order == "Oldest" { return list.sorted { $0["newestUtc"].text < $1["newestUtc"].text } }
        return list
    }
    private var note:String {
        switch kind {
        case "empty": return "Only empty subfolders qualify. The chosen location stays in place. Rescan to find newly empty parents."
        case "cache": return "Only Thumbs.db and .DS_Store. Windows and macOS can rebuild these files."
        default: return "Verify playback first. Media beside archives and checksums doesn’t prove extraction succeeded."
        }
    }
    var body:some View {
        let filtered = visible
        let eligible = filtered.filter { ChoiceRules.cleanable($0,titles:titles) }
        let batch = rows.filter { selected.contains($0["folderPath"].text) && ChoiceRules.cleanable($0,titles:titles) }
        let files = batch.flatMap { $0["archiveFiles"].array }
        let bytes = batch.reduce(0.0) { $0 + $1["archiveSize"].double }
        EntryCard(title:"\(eligible.count) eligible folders · "+capacity(eligible.reduce(0.0) { $0 + $1["archiveSize"].double }),
                  subtitle:"\(filtered.count) of \(data["total"].text) candidates"+(data["truncated"].yes ? " · partial scan" : "")) {
            Text(note).font(.footnote).foregroundStyle(Color.warning)
            Button("Scan again",systemImage:"arrow.clockwise",action:rescan).buttonStyle(.bordered)
        }
        FindBox(text:$query,prompt:"Filter folders and files")
        HStack {
            if extended {
                Picker("Age",selection:$age) {
                    Text("Any age").tag(0)
                    ForEach([1,7,30,90,180,365],id:\.self) { Text("\($0)d+").tag($0) }
                }
            }
            if kind != "empty" {
                Picker("Size",selection:$minimum) {
                    Text("Any size").tag(0)
                    Text("100 MiB+").tag(100)
                    Text("1 GiB+").tag(1024)
                    Text("5 GiB+").tag(5120)
                }
            }
            Picker("Sort",selection:$order) {
                Text("Size").tag("Size")
                Text("Name").tag("Name")
                if extended { Text("Oldest").tag("Oldest") }
            }
        }.font(.footnote)
        if remote.tool("companion.save_scan") != nil {
            DisclosureGroup("Save these filters") {
                Text("Save this location and filters on the PC. Every scan starts with nothing selected.").font(.caption)
                TextField("Name this scan",text:$name).textFieldStyle(.roundedBorder)
                ActionButton(title:"Save scan",icon:"bookmark",tool:"companion.save_scan",
                             args:["name":.string(name.trimmed),"root":params["root"] ?? .null,"kind":.string(kind),
                                   "days":.number(Decimal(age)),"minimum":.number(Decimal(minimum)),"query":.string(query.trimmed)],
                             context:[name.trimmed,params["root"]?.text ?? "",kind.pretty,query.trimmed].summaryLine) { _ in
                    name = ""; savedChanged()
                }.disabled(name.trimmed.isEmpty || name.trimmed.count > 60 || query.trimmed.count > 160)
            }.rowStyle()
        }
        if !eligible.isEmpty {
            HStack {
                Button("Add shown") { selected.formUnion(filtered.prefix(count).filter { ChoiceRules.cleanable($0,titles:titles) }.map { $0["folderPath"].text }) }
                Spacer()
                Button("Clear") { selected.removeAll() }.disabled(selected.isEmpty)
            }.buttonStyle(.bordered)
        }
        if !files.isEmpty {
            Button("Clear all selections") { selected.removeAll() }.font(.footnote)
            Text("Review includes selections hidden by filters.").font(.caption)
            DisclosureGroup("Review \(files.count) items · "+capacity(bytes),isExpanded:$reviewing) {
                ForEach(batch,id:\.self) { row in
                    VStack(alignment:.leading) {
                        HStack {
                            Text(row["folderPath"].text).font(.caption)
                            Spacer()
                            Button("Uncheck") { selected.remove(row["folderPath"].text) }.buttonStyle(.bordered)
                        }
                        if kind != "empty" {
                            ForEach(row["archiveFiles"].array,id:\.self) { file in
                                Text(ChoiceRules.leaf(file.text) ?? file.text).font(.caption).foregroundStyle(Color.dim)
                            }
                        }
                    }
                }
                if files.count > 1000 { Text("Choose up to 1,000 items per batch.").foregroundStyle(Color.warning) }
                else if reviewing {
                    ActionButton(title:"Remove \(files.count) items",icon:"trash",tool:"cleanup.delete",
                        args:ChoiceRules.cleanupRequest(params,batch:batch),
                        context:"Permanently remove \(files.count) items in \(batch.count) reviewed folders · "+capacity(bytes)+"\n"+note,destructive:true) { _ in refreshed() }
                }
            }.rowStyle()
        }
        if filtered.isEmpty { Text("No matching items.").font(.footnote) }
        ForEach(filtered.prefix(count),id:\.self) { row in
            CleanupFolder(row:row,kind:kind,allowed:ChoiceRules.cleanable(row,titles:titles),selected:$selected)
        }
        if filtered.count > count { Button("Show more folders") { count += 30 } }
        Color.clear.frame(height:0).onChange(of:query) { clear() }.onChange(of:age) { clear() }.onChange(of:minimum) { clear() }
            .onChange(of:selected) { reviewing = false }
    }
    private func clear() { reviewing = false; count = 30 }
}

private struct CleanupFolder:View {
    let row:J
    let kind:String
    let allowed:Bool
    @Binding var selected:Set<String>
    var body:some View {
        let path = row["folderPath"].text
        let files = row["archiveFiles"].array
        let picked = selected.contains(path)
        VStack(alignment:.leading,spacing:8) {
            Button {
                if picked { selected.remove(path) } else { selected.insert(path) }
            } label: {
                HStack {
                    Image(systemName:!allowed ? "lock" : picked ? "checkmark.circle.fill" : "circle")
                    Text(row["folderName"].text).font(.subheadline.bold()).foregroundStyle(Color.ink).multilineTextAlignment(.leading)
                    Spacer()
                    if kind != "empty" { Text(row["archiveSize"].bytesLabel).font(.footnote.bold()) }
                }.frame(minHeight:38).contentShape(Rectangle())
            }.disabled(!allowed)
            if !allowed { Text(files.count > 1000 ? "More than 1,000 items" : "Protected title").foregroundStyle(Color.warning) }
            DisclosureGroup([kind == "empty" ? "Location" : "\(files.count) items",kind == "archives" ? row["mediaCount"].text+" media" : "",row["newestUtc"].text.shortDate].summaryLine) {
                Text(path).textSelection(.enabled)
                if kind != "empty" {
                    ForEach(files,id:\.self) { file in Text(ChoiceRules.leaf(file.text) ?? file.text).textSelection(.enabled) }
                }
            }.font(.caption)
        }.rowStyle()
    }
}
