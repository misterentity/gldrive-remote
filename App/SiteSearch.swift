import SwiftUI

struct SiteSearch:View {
    @Environment(Remote.self) var remote
    let wishID:String
    @State private var query:String
    @State private var site:String
    @State private var request:SearchRequest?
    @State private var result = J.null
    @State private var issue = ""
    @State private var busy = false
    @State private var status = ""
    @State private var sort = "Relevance"
    @State private var category = "All"
    @State private var resultSite = ""
    @State private var quality = "All"
    @State private var refine = ""
    @State private var expanded = false
    @State private var size = "Any size"
    @State private var grouped = false
    private var recent:[String] { remote.recentSearches }
    @State private var visibleCount = 40
    @FocusState private var focused:Bool
    private struct SearchRequest:Equatable {
        var id = UUID()
        let query:String
        let site:String
        let limit:Int
    }
    init(query:String = "",site:String = "",wishID:String = "") {
        self.wishID = wishID
        _query = State(initialValue:query); _site = State(initialValue:site)
    }
    private var hits:[J] { result["results"].array }
    private var categories:[String] { ["All"] + Set(hits.map { $0["category"].text }.filter { !$0.isEmpty && $0 != "All" }).sorted() }
    private var filtered:[J] {
        let matches = hits.filter { row in
            (size == "Any size" || (size == "Under 4 GB" && row["size"].double > 0 && row["size"].double < 4e9) ||
             (size == "4–20 GB" && (4e9...20e9).contains(row["size"].double)) ||
             (size == "Over 20 GB" && row["size"].double > 20e9)) &&
            (resultSite.isEmpty || row["serverId"].text == resultSite) &&
            (category == "All" || row["category"].text == category) &&
            (quality == "All" || row.releaseTitle.localizedCaseInsensitiveContains(quality)) &&
            row.matches(refine,["releaseName","category","serverName","remotePath"])
        }
        switch sort {
        case "Largest": return matches.sorted { $0["size"].double > $1["size"].double }
        case "Newest": return matches.sorted { $0["modified"].text > $1["modified"].text }
        case "Name": return matches.sorted { $0.releaseTitle.localizedStandardCompare($1.releaseTitle) == .orderedAscending }
        case "Site": return matches.sorted { $0["serverName"].text < $1["serverName"].text }
        default: return matches
        }
    }
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:11) {
                HStack {
                    FindBox(text:$query,prompt:"Title, release or episode").focused($focused)
                        .submitLabel(.search).onSubmit { search() }
                    Button("Search") { search() }.buttonStyle(.borderedProminent).tint(Color.liveFill).foregroundStyle(.white).controlSize(.large)
                        .disabled(query.trimmed.isEmpty || !remote.connected || busy)
                }
                HStack {
                    SiteMenu(selection:$site)
                    Spacer()
                    if !site.isEmpty, remote.tool("search.refresh") != nil {
                        Menu {
                            NavigationLink(value:Route.advanced("search.refresh",["serverId":.string(site)])) { Text("Rebuild site index") }
                        } label: { Image(systemName:"ellipsis.circle").frame(width:42,height:42) }
                    }
                }
                if !wishID.isEmpty { Label("Searching for a wishlist title",systemImage:"star.fill").font(.footnote).foregroundStyle(Color.signature) }
                if busy {
                    ProgressView(status.isEmpty ? "Searching sites…" : status).frame(maxWidth:.infinity).padding()
                } else if !issue.isEmpty {
                    ErrorNote(message:issue) { search(limit:40) }
                } else if result != .null, let request {
                    results(request)
                } else {
                    if remote.tool("upcoming.movies") != nil { DiscoveryShelf() }
                    if recent.isEmpty {
                        EmptyNote(title:"Find a release",icon:"magnifyingglass",note:"Search all mounted sites or choose one above. Select a result to browse its files, download or start a race.")
                    } else {
                        ForEach(recent,id:\.self) { term in
                            Button { query = term; search() } label: { Label(term,systemImage:"clock").rowStyle() }
                        }
                    }
                    if remote.tool("wishlist.list") != nil { JumpLink(title:"Search from wishlist",icon:"star",route:.wishes) }
                }
            }.insetStack()
        }.workspace("Search sites")
            .onAppear {
                if request == nil {
                    if query.isEmpty { focused = true } else { search() }
                }
            }
            .task(id:request?.id) { if let request { await fetch(request) } }
            .toolbar {
                if !query.trimmed.isEmpty { PinButton(pin:Bookmark(kind:"search",title:query.trimmed,site:site,term:query.trimmed)) }
                if !recent.isEmpty {
                    Menu { ForEach(recent,id:\.self) { term in Button(term) { query = term; search() } }
                        Button("Clear recent searches",role:.destructive) { remote.recentSearches = [] }
                    } label: { Label("Recent searches",systemImage:"clock") }.disabled(busy)
                }
            }
    }
    @ViewBuilder private func results(_ r:SearchRequest) -> some View {
        let rows = filtered
        let total = max(hits.count,Int(result["total"].text) ?? 0)
        HStack {
            Text("\(rows.count) of \(total) · “\(r.query)”").font(.subheadline.bold()).lineLimit(2)
            Spacer()
            Menu {
                Picker("Sort by",selection:$sort) {
                    ForEach(["Relevance","Newest","Largest","Name","Site"],id:\.self) { Text($0) }
                }
            } label: { Label(sort,systemImage:"arrow.up.arrow.down").font(.footnote.bold()) }
        }
        if remote.tool("upcoming.search") != nil { TitleLookup(query:r.query).id(r.query) }
        DisclosureGroup(isExpanded:$expanded) {
            ForEach(result["servers"].array,id:\.self) { server in
                let id = server["serverId"].text
                let warning = server["unavailable"].yes || server["isPartial"].yes || server["timedOut"].yes
                HStack {
                    VStack(alignment:.leading) {
                        Text(server["serverName"].text).fontWeight(.medium)
                        Text([server["method"].text,server["resultCount"].text+" found",server["indexBuiltAtUtc"].text.shortDate].summaryLine).foregroundStyle(Color.dim)
                        if let e = result["errors"].array.first(where:{ $0["serverId"].text == id }) {
                            Text(e["message"].text).foregroundStyle(Color.failure)
                        }
                    }
                    Spacer()
                    if warning { Button("Retry site") { site = id; query = r.query; search() } }
                }.font(.footnote).padding(.vertical,6)
            }
        } label: {
            let partial = result["isPartial"].yes || !result["errors"].array.isEmpty
            Label(partial ? "Partial results · check sites" : "\(result["servers"].array.count) sites checked",
                  systemImage:partial ? "exclamationmark.triangle" : "checkmark.circle")
                .font(.footnote.weight(.semibold)).foregroundStyle(partial ? Color.warning : .good)
        }.padding(12).background(Color.sheet,in:.rect(cornerRadius:8))
        if !hits.isEmpty {
            FindBox(text:$refine,prompt:"Filter these results")
            HStack {
                Toggle("Group by title",isOn:$grouped).fixedSize()
                Spacer()
                Picker("Size",selection:$size) {
                    ForEach(["Any size","Under 4 GB","4–20 GB","Over 20 GB"],id:\.self) { Text($0) }
                }
            }.font(.footnote)
            HStack {
                Menu {
                    Picker("Site",selection:$resultSite) {
                        Text("All results").tag("")
                        ForEach(result["servers"].array,id:\.self) { Text($0["serverName"].text).tag($0["serverId"].text) }
                    }
                } label: { Text(resultSite.isEmpty ? "All results" : remote.siteName(resultSite)) }
                Spacer()
                Picker("Section",selection:$category) { ForEach(categories,id:\.self) { Text($0 == "All" ? "All sections" : $0).tag($0) } }
                Picker("Quality",selection:$quality) { ForEach(["All","2160p","1080p","720p"],id:\.self) { Text($0 == "All" ? "Quality" : $0).tag($0) } }
            }.font(.footnote).pickerStyle(.menu)
        }
        if rows.isEmpty {
            EmptyNote(title:"No matches",icon:"magnifyingglass",note:hits.isEmpty ? "Try fewer words or a different site." : "Clear some filters to see more results.")
            if !hits.isEmpty { Button("Reset filters") { reset() } }
            if remote.tool("wishlist.upsert") != nil && wishID.isEmpty {
                JumpLink(title:"Add “\(r.query)” to wishlist",icon:"star",route:.wishlist(.object(["title":.string(r.query)])))
            }
        }
        if grouped {
            GroupedResults(rows:Array(rows.prefix(visibleCount)),wishID:wishID)
        } else {
            CardGrid {
                ForEach(Array(rows.prefix(visibleCount).enumerated()),id:\.offset) { _,row in
                    NavigationLink(value:Route.release(row,wishID)) {
                        EntryCard(title:row.releaseTitle,subtitle:[row["serverName"].text,row["category"].text].summaryLine) {
                            HStack {
                                Text([row["size"].bytesLabel,row["modified"].text.shortDate].summaryLine)
                                Spacer(); Text("Open").foregroundStyle(Color.live); Image(systemName:"chevron.right")
                            }
                        }
                    }.buttonStyle(.plain)
                }
            }
        }
        if rows.count > visibleCount {
            Button("Show more · \(rows.count-visibleCount) remaining") { visibleCount += 50 }.buttonStyle(.bordered)
        }
        if result["truncated"].yes || hits.count < total {
            if r.limit < 2000 {
                Button("Fetch more matches from sites") {
                    query = r.query; site = r.site; search(limit:min(2000,r.limit*2),keepFilters:true)
                }.buttonStyle(.bordered)
            } else { Text("Narrow the search to see matches beyond the site limit.").font(.footnote) }
        }
    }
    private func reset() { size = "Any size"; refine = ""; quality = "All"; category = "All"; resultSite = ""; visibleCount = 40 }
    private func search(limit:Int = 200,keepFilters:Bool = false) {
        guard !busy,!query.trimmed.isEmpty,remote.connected else { return }
        focused = false
        if !keepFilters { reset() }
        remote.recentSearches = Array(([query.trimmed] + recent.filter { $0 != query.trimmed }).prefix(8))
        request = SearchRequest(query:query.trimmed,site:site,limit:limit)
    }
    private func fetch(_ r:SearchRequest) async {
        if result != .null && !busy && issue.isEmpty && lastResponse == r.id { return }
        busy = true; issue = ""; status = ""; result = .null
        defer { if request?.id == r.id { busy = false } }
        var args:[String:J] = ["query":.string(r.query),"limit":.number(Decimal(r.limit))]
        if !r.site.isEmpty { args["serverId"] = .string(r.site) }
        do {
            let response = try await remote.run("search.query",args) { status = $0 }
            try Task.checkCancellation()
            result = response; lastResponse = r.id
        } catch { if !Task.isCancelled { issue = error.localizedDescription } }
    }
    @State private var lastResponse:UUID?
}

struct ReleaseScreen:View {
    @Environment(Remote.self) var remote
    let row:J
    let wishID:String
    @State private var linked = false
    @State private var destination = ""
    var body:some View {
        let id = row["serverId"].text
        let site = remote.siteName(id)
        let folder = row["type"].text != "File" && row["type"].text != "Link"
        let section = row.first("category","section")
        ScrollView {
            LazyVStack(alignment:.leading,spacing:11) {
                EntryCard(title:row.releaseTitle,subtitle:[site,section].summaryLine) {
                    Text(row.entryPath).textSelection(.enabled)
                    Text([row["size"].bytesLabel,row["modified"].text.shortDate].summaryLine)
                }
                ReleaseLookup(row:row)
                if folder {
                    JumpLink(title:"Search PreDB",icon:"clock.arrow.circlepath",route:.pre(row.releaseTitle))
                    if remote.tool("search.query") != nil { JumpLink(title:"Find on other sites",icon:"magnifyingglass",route:.find(row.releaseTitle,"",wishID)) }
                }
                if row["timestamp"] != .null && !id.isEmpty && !section.isEmpty {
                    ActionButton(title:"Mute "+section+" on "+site,icon:"bell.slash",tool:"feed.mute",
                                 args:["serverId":.string(id),"category":.string(section),"muted":.flag(true)],
                                 context:"Hide this category on "+site+" in all notification views. This leaves downloads, races and alerts unchanged.") { _ in remote.refresh("feed") }
                }
                if folder && remote.tool("ftp.list") != nil && !row.entryPath.isEmpty {
                    JumpLink(title:"Browse files",icon:"folder",route:.files(id,row.entryPath))
                }
                if folder, let original = row.downloadArguments(wishID:linked ? wishID : ""), remote.tool("downloads.enqueue") != nil {
                    let destinationPath = destination.isEmpty ? "" : destination+(destination.hasSuffix("\\") ? "" : "\\")+row.releaseTitle
                    let args = destinationPath.isEmpty ? original : original.merging(["localPath":J.string(destinationPath)]) { _,new in new }
                    ChoiceButton(kind:"folder",value:$destination,title:"Choose PC download folder")
                    if destinationPath.isEmpty { Text("Using the PC’s automatic download location").font(.caption) }
                    else {
                        Text(destinationPath).font(.caption).textSelection(.enabled)
                        Button("Use automatic location") { destination = "" }
                    }
                    if !wishID.isEmpty { Toggle("Associate with wishlist title",isOn:$linked).font(.subheadline) }
                    if remote.tool("downloads.schedule") != nil { StartLater(tool:"downloads.enqueue",args:args,current:"") }
                    ActionButton(title:"Queue download",icon:"arrow.down.circle",tool:"downloads.enqueue",args:args,
                        context:"\(row.releaseTitle)\nFrom \(site) to \(destinationPath.isEmpty ? "the automatic PC folder" : destinationPath)." + (linked ? "\nLink to the selected wishlist title." : ""),success:"Queued on your PC")
                }
                if folder && remote.tool("spread.start") != nil {
                    JumpLink(title:"Set up race",icon:"arrow.left.arrow.right",route:.raceSetup(row.raceSeed))
                }
                if remote.tool("wishlist.upsert") != nil && wishID.isEmpty && folder {
                    JumpLink(title:"Add to wishlist",icon:"star",route:.wishlist(row.mediaHint))
                }
                if remote.tool("wishlist.score") != nil && !wishID.isEmpty {
                    JumpLink(title:"Check quality against wishlist",icon:"checkmark.seal",
                        route:.action("wishlist.score",["itemId":.string(wishID),"releaseName":.string(row.releaseTitle)]))
                }
                if remote.tool("release.trace") != nil && folder {
                    JumpLink(title:"Release timeline",icon:"clock",route:.action("release.trace",["release":.string(row.releaseTitle)]))
                }
                if row["type"].text == "File" && remote.tool("ftp.download") != nil {
                    JumpLink(title:"Download file to PC",icon:"arrow.down.doc",route:.advanced("ftp.download",["serverId":row["serverId"],"path":.string(row.entryPath)]))
                }
                if row["type"] != .null {
                    JumpLink(title:"More file actions",icon:"ellipsis.circle",route:.advancedFile(row))
                }
                if !row["files"].array.isEmpty {
                    Text("Files · \(row["files"].array.count)").micro()
                    ForEach(row["files"].array,id:\.self) { Text($0.text).font(.footnote.monospaced()).textSelection(.enabled) }
                }
            }.insetStack()
        }.workspace(folder ? "Release" : "File")
    }
}
