import SwiftUI

struct FilesHome:View {
    @Environment(Remote.self) var remote
    @State private var query = ""
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:10) {
                FindBox(text:$query,prompt:"Filter sites")
                ForEach(remote.sites.filter { $0["ftpEnabled"] != .flag(false) && $0.matches(query,["name","state"]) },id:\.self) { site in
                    NavigationLink(value:Route.files(site["id"].text,"/")) {
                        EntryCard(title:site.label,subtitle:site["state"].text) {
                            HStack { Label("Browse files",systemImage:"folder"); Spacer(); Image(systemName:"chevron.right") }
                        }
                    }.buttonStyle(.plain)
                }
                JumpLink(title:"More file tools",icon:"ellipsis.circle",route:.tools("Remote files"))
            }.insetStack()
        }.workspace("Files")
    }
}
struct FileBrowser:View {
    @Environment(Remote.self) var remote
    let site:String
    let directory:String
    @State private var query = ""
    @State private var filter = "All"
    @State private var sort = "Folders first"
    @State private var items = [J]()
    @State private var total = 0
    @State private var error = ""
    @State private var busy = false
    private var rows:[J] {
        let matches = items.filter { row in
            let folder = row["type"].text == "Directory"
            return (filter == "All" || (filter == "Folders") == folder) && row.matches(query,["name"])
        }
        return matches.sorted { a,b in
            if sort == "Newest" { return a["modified"].text > b["modified"].text }
            if sort == "Largest" { return a["size"].double > b["size"].double }
            if sort == "Folders first" && (a["type"].text == "Directory") != (b["type"].text == "Directory") { return a["type"].text == "Directory" }
            return a.label.localizedStandardCompare(b.label) == .orderedAscending
        }
    }
    var body:some View {
        let shown = rows
        ScrollView {
            LazyVStack(alignment:.leading,spacing:9) {
                Text(directory).font(.footnote.monospaced()).textSelection(.enabled).foregroundStyle(Color.dim)
                if let folder = directory.split(separator:"/").last {
                    ReleaseLookup(row:.object(["releaseName":.string(String(folder))]))
                }
                FindBox(text:$query,prompt:total > items.count ? "Filter loaded entries" : "Find in this folder")
                Facets(labels:["All","Folders","Files"],choice:$filter)
                HStack {
                    Text("\(shown.count) visible · \(items.count) of \(total)").font(.caption)
                    Spacer()
                    Picker("Sort",selection:$sort) { ForEach(["Folders first","Name","Newest","Largest"],id:\.self) { Text($0) } }
                }
                if !error.isEmpty { ErrorNote(message:error) { Task { await fetch(items.isEmpty) } } }
                ForEach(shown,id:\.self) { row in
                    let folder = row["type"].text == "Directory"
                    let info = J.object(row.fields.merging(["serverId":.string(site)]) { _,new in new })
                    HStack(spacing:4) {
                        NavigationLink(value:folder ? Route.files(site,row["path"].text) : Route.release(info,"")) {
                            HStack(spacing:12) {
                                Image(systemName:folder ? "folder.fill" : "doc").foregroundStyle(Color.live)
                                VStack(alignment:.leading,spacing:5) {
                                    Text(row.label).font(.subheadline.weight(.medium)).foregroundStyle(Color.ink)
                                    Text([row["size"].bytesLabel,row["modified"].text.shortDate].summaryLine).font(.caption).foregroundStyle(Color.dim)
                                }.multilineTextAlignment(.leading)
                                Spacer()
                            }.padding(12).contentShape(Rectangle())
                        }
                        if folder {
                            NavigationLink(value:Route.release(info,"")) {
                                Image(systemName:"ellipsis.circle").frame(width:46,height:50)
                            }.accessibilityLabel("Actions for "+row.label)
                        }
                    }.background(Color.sheet,in:.rect(cornerRadius:8))
                }
                if busy { ProgressView("Loading directory…") }
                else if items.count < total {
                    Button("Load more · \(total-items.count) remaining") { Task { await fetch(false) } }.buttonStyle(.bordered)
                } else if shown.isEmpty && error.isEmpty {
                    EmptyNote(title:items.isEmpty ? "Empty folder" : "No matches",icon:"folder",note:"Pull to refresh the listing.")
                }
            }.insetStack()
        }.workspace(remote.siteName(site)).task { if items.isEmpty { await fetch(true) } }.refreshable { await fetch(true) }
        .toolbar {
            if !shown.isEmpty && remote.tool("ftp.stat") != nil {
                NavigationLink { FileSelection(site:site,folder:directory,rows:shown) { await fetch(true) } } label: { Text("Select") }
            }
            PinButton(pin:Bookmark(kind:"folder",title:remote.siteName(site)+" · "+directory,site:site,term:directory))
            Menu {
                if directory != "/" { NavigationLink("Site root",value:Route.files(site,"/")) }
                if remote.tool("search.query") != nil { NavigationLink("Search this site",value:Route.find(query,site,"")) }
                if remote.tool("ftp.mkdir") != nil { NavigationLink("New folder",value:Route.action("ftp.mkdir",["serverId":.string(site),"path":.string(directory == "/" ? "/" : directory+"/")])) }
            } label: { Label("File tools",systemImage:"ellipsis.circle") }
        }
    }
    private func fetch(_ reset:Bool) async {
        guard !busy,remote.connected else { return }
        busy = true; error = ""
        defer { busy = false }
        do {
            let response = try await remote.run("ftp.list",["serverId":.string(site),"path":.string(directory),
                "offset":.number(Decimal(reset ? 0 : items.count)),"limit":.number(200)])
            try Task.checkCancellation()
            items = (reset ? [] : items) + response.rows
            total = response.rows.isEmpty ? items.count : Int(response["total"].text) ?? items.count
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
