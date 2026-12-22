import SwiftUI

struct DownloadBoard:View {
    @Environment(Remote.self) var remote
    let initial:QueueFilter
    let readOnly:Bool
    @State private var status:String
    @State private var query = ""
    @State private var site = ""
    @State private var sort = "Newest"
    @State private var extended:[J] = []
    @State private var error = ""
    @State private var busy = false
    init(initial:QueueFilter,readOnly:Bool) {
        self.initial = initial; self.readOnly = readOnly
        _status = State(initialValue:initial.rawValue)
    }
    private var data:[J] {
        let live = remote.cache["downloads.list"]?.rows ?? []
        if extended.isEmpty || readOnly { return live }
        let keys = Set(live.map(\.transferKey))
        return live + extended.filter { !keys.contains($0.transferKey) }
    }
    private var rows:[J] {
        let filtered = data.filter { item in
            (site.isEmpty || item["serverId"].text == site) &&
            (status == "All" || item.transferGroup == status) &&
            item.matches(query,["releaseName","serverName","status","category","errorMessage"])
        }
        switch sort {
        case "Oldest": return filtered.sorted { $0["queuedAt"].text < $1["queuedAt"].text }
        case "Largest": return filtered.sorted { $0["totalBytes"].double > $1["totalBytes"].double }
        case "Name": return filtered.sorted { $0.releaseTitle.localizedStandardCompare($1.releaseTitle) == .orderedAscending }
        default: return filtered
        }
    }
    var body:some View {
        let counts = Dictionary(grouping:data,by:\.transferGroup).mapValues(\.count)
        let shown = rows
        let names = Dictionary(grouping:data,by:{ $0["serverId"].text }).compactMapValues { $0.first?["serverName"].text }
        let total = Int(remote.cache["downloads.list"]?["total"].text ?? "") ?? data.count
        VStack(alignment:.leading,spacing:10) {
            if !readOnly {
                ScrollView(.horizontal) {
                    HStack {
                        if remote.tool("downloads.order") != nil {
                            NavigationLink { QueueOrder() } label: { Label("Reorder",systemImage:"arrow.up.arrow.down") }
                        }
                        if !shown.isEmpty { NavigationLink { DownloadBatch(rows:shown) } label: { Label("Select",systemImage:"checkmark.circle") } }
                        if remote.tool("config_get") != nil {
                            NavigationLink { DownloadWindow() } label: { Image(systemName:"clock").accessibilityLabel("Schedule downloads") }
                        }
                        if remote.tool("extractor.state") != nil { NavigationLink { ArchiveDesk() } label: { Label("Extract",systemImage:"archivebox") } }
                    }.font(.subheadline).buttonStyle(.bordered).padding(.vertical,2)
                }.scrollIndicators(.hidden)
            }
            if !readOnly && remote.tool("search.query") != nil {
                JumpLink(title:"Find a download",icon:"magnifyingglass",route:.find("","",""))
            }
            FindBox(text:$query,prompt:"Filter transfers")
            Facets(labels:["All","Active","Queued","Paused","Failed","Completed","Cancelled"],choice:$status,
                   counts:counts.merging(["All":data.count]) { _,v in v })
            HStack {
                Picker("Site",selection:$site) {
                    Text("All sites").tag("")
                    ForEach(names.keys.sorted(),id:\.self) { id in Text(names[id] ?? id).tag(id) }
                }
                Spacer()
                Picker("Order",selection:$sort) {
                    ForEach(["Newest","Oldest","Largest","Name"],id:\.self) { Text($0) }
                }
            }.pickerStyle(.menu)
            if !remote.rates.isEmpty && (counts["Active"] ?? 0) > 0 { SpeedGraph(points:remote.rates) }
            if !readOnly && total > data.count {
                Button(busy ? "Loading…" : "Load all \(total) transfers") { Task { await load() } }.disabled(busy)
            }
            if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(Color.failure) }
            if shown.isEmpty { EmptyNote(title:"No matching transfers",icon:"arrow.down.circle",note:"Try another status or site.") }
            CardGrid {
                ForEach(shown,id:\.transferKey) { row in
                    NavigationLink(value:Route.detail("downloads",row)) {
                        VStack(alignment:.leading,spacing:0) {
                            LiveRow(family:"downloads",row:row)
                            TransferRate(row:row,chart:false)
                            if !row.transferNote.isEmpty {
                                Text(row.transferNote).font(.caption).multilineTextAlignment(.leading)
                                    .foregroundStyle(row["status"].text == "Failed" ? Color.failure : .dim)
                                    .lineLimit(3).padding(.horizontal,13).padding(.bottom,12)
                            }
                        }.background(Color.sheet,in:.rect(cornerRadius:8))
                    }.buttonStyle(.plain)
                }
            }
            if !readOnly && !site.isEmpty && ["Completed","Failed","Cancelled"].contains(status) && !shown.isEmpty && query.isEmpty {
                ActionButton(title:"Clear "+status.lowercased()+" history",icon:"trash",tool:"downloads.clear_finished",
                    args:["serverId":.string(site),"status":.string(status)],
                    context:"Clear all \(status.lowercased()) entries at \(names[site] ?? site), including older pages. Files stay on the PC.",destructive:true) { _ in extended = [] }
            }
        }
        .onChange(of:initial) { _,new in status = new.rawValue }
        .onChange(of:remote.revision["downloads"]) { _,_ in
            if !extended.isEmpty && !busy { extended = [] }
        }
    }
    private func load() async {
        busy = true; error = ""
        defer { busy = false }
        do { extended = try await remote.pages("downloads.list",limit:200) }
        catch { self.error = error.localizedDescription }
    }
}
extension J {
    var transferKey:String { self["serverId"].text+"/"+self["id"].text }
    var transferGroup:String {
        let state = self["status"].text
        return ["Downloading","Extracting","Verifying"].contains(state) ? "Active" : state
    }
    var transferNote:String {
        first("errorMessage","statusDetail").isEmpty ? self["waiting"]["description"].text : first("errorMessage","statusDetail")
    }
}
struct DownloadSummary:View {
    let row:J
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            LabeledContent("Source",value:row["serverName"].text)
            if !row["category"].text.isEmpty { LabeledContent("Section",value:row["category"].text) }
            if !row["totalBytes"].bytesLabel.isEmpty {
                LabeledContent("Progress",value:(row["downloadedBytes"].bytesLabel.isEmpty ? "0 B" : row["downloadedBytes"].bytesLabel)+" / "+row["totalBytes"].bytesLabel)
            }
            if !row.transferNote.isEmpty { Text(row.transferNote).foregroundStyle(Color.warning).textSelection(.enabled) }
            if !row["localPath"].text.isEmpty {
                Text("Destination on PC").micro().foregroundStyle(Color.dim)
                Text(row["localPath"].text).font(.footnote.monospaced()).textSelection(.enabled)
            }
            if !row["queuedAt"].text.isEmpty { LabeledContent("Queued",value:row["queuedAt"].text.shortDate) }
            if row["retryCount"].double > 0 { LabeledContent("Retries",value:row["retryCount"].text) }
        }.font(.subheadline).padding(12).panel("Transfer details")
    }
}
