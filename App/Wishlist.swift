import SwiftUI

@MainActor @Observable final class WishStore {
    var items:[J] = []
    var busy = false
    var issue = ""
    var loaded = false
    private var ticket = UUID()
    func load(_ remote:Remote) async {
        guard remote.connected, remote.tool("wishlist.list") != nil else { return }
        let id = UUID()
        ticket = id; busy = true; issue = ""
        defer { if ticket == id { busy = false } }
        do {
            let rows = try await remote.pages("wishlist.list",limit:40)
            guard id == ticket, !Task.isCancelled else { return }
            var ids = Set<String>()
            items = rows.filter { ids.insert($0["id"].text).inserted }
            loaded = true
        } catch { if id == ticket && !Task.isCancelled { issue = error.localizedDescription } }
    }
    func update(_ item:J) {
        guard !item["id"].text.isEmpty else { return }
        if let i = items.firstIndex(where:{ $0["id"] == item["id"] }) { items[i] = item }
        else { items.insert(item,at:0) }
    }
}
extension J {
    var wishTitle:String { self["title"].text + (self["year"].text.isEmpty ? "" : " (\(self["year"].text))") }
    var wishStatus:String { self["dead"].yes ? "Inactive" : self["status"].text }
    var wishColor:Color {
        switch wishStatus { case "Watching": .live; case "Completed": .good; case "Paused": .warning; default: .dim }
    }
    var ownedLabel:String {
        let copies = self["bestOwned"].array
        if copies.isEmpty { return self["pendingGrabs"].array.isEmpty ? "" : "Download pending" }
        let releases = copies.map { $0["releaseName"].text.lowercased() }
        let quality = ["2160p","1080p","720p","480p"].first { q in releases.contains { $0.contains(q) } } ?? ""
        return [copies.count == 1 ? "1 owned" : "\(copies.count) owned",quality].summaryLine
    }
}
struct WishlistScreen:View {
    @Environment(Remote.self) private var remote
    @Environment(WishStore.self) private var store
    @State private var query = ""
    @State private var status = "All"
    @State private var kind = "All"
    @State private var quality = "All"
    @AppStorage("wishGrid") private var grid = false
    @State private var upgrades = false
    @State private var sort = "Recently added"
    private var filtered:[J] {
        let rows = store.items.filter { row in
            (!upgrades || row.upgradeCount > 0) &&
            (kind == "All" || row["type"].text == kind) &&
            (quality == "All" || row["quality"].text == quality) &&
            row.matches(query,["title","year","genres","imdbId","source","quality","profileId"])
        }
        switch sort {
        case "Title": return rows.sorted { $0["title"].text.localizedStandardCompare($1["title"].text) == .orderedAscending }
        case "Year": return rows.sorted { $0["year"].double > $1["year"].double }
        case "Owned": return rows.sorted { $0["bestOwned"].array.count > $1["bestOwned"].array.count }
        default: return rows.sorted { $0["addedAt"].text > $1["addedAt"].text }
        }
    }
    var body:some View {
        let all = filtered
        let rows = status == "All" ? all : all.filter { $0.wishStatus == status }
        let counts = Dictionary(grouping:all,by:\.wishStatus).mapValues(\.count)
        ScrollView {
            LazyVStack(alignment:.leading,spacing:10) {
                if remote.tool("collections.status") != nil { JumpLink(title:"Collection manager",icon:"square.stack",route:.station("collections")) }
                HStack {
                    FindBox(text:$query,prompt:"Find a title, year or genre")
                    Button { grid.toggle() } label: {
                        Image(systemName:grid ? "list.bullet" : "square.grid.2x2").frame(width:44,height:44)
                    }.accessibilityLabel(grid ? "Show list" : "Show posters")
                }
                Toggle("Owned below target resolution",isOn:$upgrades).font(.footnote)
                Facets(labels:["All","Watching","Paused","Completed","Inactive"],choice:$status,
                       counts:counts.merging(["All":all.count]) { _,v in v })
                HStack {
                    Picker("Format",selection:$kind) {
                        Text("All formats").tag("All"); Text("Movies").tag("Movie"); Text("TV").tag("TvShow")
                    }
                    Picker("Quality",selection:$quality) {
                        ForEach(["All","Any","SD","Q720p","Q1080p","Q2160p"],id:\.self) { Text($0 == "All" ? "Quality" : $0.qualityTitle).tag($0) }
                    }
                    Spacer()
                    Menu {
                        Picker("Sort",selection:$sort) { ForEach(["Recently added","Title","Year","Owned"],id:\.self) { Text($0) } }
                    } label: { Image(systemName:"arrow.up.arrow.down").frame(width:42,height:42) }.accessibilityLabel("Sort by "+sort)
                }.pickerStyle(.menu)
                if store.busy { ProgressView("Refreshing wishlist…") }
                if !store.issue.isEmpty { ErrorNote(message:store.issue) { remote.refresh("wishlist") } }
                if rows.isEmpty && !store.busy && store.issue.isEmpty {
                    EmptyNote(title:store.items.isEmpty ? "Start your wishlist" : "No matching titles",icon:"star",
                              note:store.items.isEmpty ? "Use + to follow a movie or show." : "Try a different title or reset the filters.")
                    if !store.items.isEmpty {
                        Button("Reset filters") { query = ""; status = "All"; quality = "All"; kind = "All" }
                    }
                }
                if grid {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:145),spacing:12)],spacing:12) {
                        ForEach(rows,id:\.wishID) { row in
                            NavigationLink(value:Route.wishInfo(row.wishID)) {
                                VStack(alignment:.leading,spacing:6) {
                                    Poster(row:row,width:129).frame(maxWidth:.infinity)
                                    Text(row.wishTitle).font(.subheadline.bold()).lineLimit(2,reservesSpace:true)
                                    Text([row.wishStatus,row["quality"].text.qualityTitle].summaryLine).foregroundStyle(row.wishColor)
                                    Text(row.ownedLabel.isEmpty ? "No copies recorded" : row.ownedLabel).foregroundStyle(Color.dim)
                                }.font(.caption).padding(8).background(Color.sheet,in:.rect(cornerRadius:12))
                            }.buttonStyle(.plain)
                        }
                    }
                } else {
                    CardGrid {
                        ForEach(rows,id:\.wishID) { row in
                            NavigationLink(value:Route.wishInfo(row.wishID)) {
                                TitleTile(row:row,badge:row.wishStatus,detail:[row["quality"].text.qualityTitle,row.ownedLabel].summaryLine,tint:row.wishColor)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.insetStack()
        }.workspace("Wishlist").refreshable { await store.load(remote) }
        .task(id:remote.revision["wishlist"]) { await store.load(remote) }
        .toolbar {
            NavigationLink(value:Route.upcoming) { Label("Upcoming",systemImage:"calendar") }
            if remote.tool("wishlist.wanted") != nil {
                NavigationLink(value:Route.matches) { Label("Wishlist matches",systemImage:"sparkle.magnifyingglass") }
            }
            NavigationLink(value:Route.tools("Wishlist")) { Label("Wishlist tools",systemImage:"ellipsis.circle") }
            if remote.tool("wishlist.upsert") != nil {
                NavigationLink(value:Route.wishlist(.null)) { Label("Add title",systemImage:"plus") }
            }
        }
    }
}
extension J { var wishID:String { self["id"].text } }
struct WishInfo:View {
    @Environment(Remote.self) private var remote
    @Environment(WishStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id:String
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                if let row = store.items.first(where:{ $0.wishID == id }) {
                    TitleTile(row:row,badge:row.wishStatus,detail:[row["quality"].text.qualityTitle,row.ownedLabel,row["profileId"].text].summaryLine,tint:row.wishColor,expanded:true)
                    if remote.tool("wishlist.score") != nil {
                        NavigationLink { CompareReleases(item:row) } label: { Label("Compare available releases",systemImage:"list.number").rowStyle() }
                    }
                    if row["tmdbId"].double > 0 {
                        NavigationLink(value:Route.program(row)) { Label("Cast, related titles and collections",systemImage:"square.stack").rowStyle() }
                    }
                    if remote.tool("wishlist.profiles") != nil { UpgradePolicy(row:row) }
                    if row.upgradeCount > 0 {
                        Label("\(row.upgradeCount) below target · \(row["quality"].text.qualityTitle)",systemImage:"arrow.up.circle").foregroundStyle(Color.warning)
                    }
                    JumpLink(title:"Search PreDB",icon:"clock.arrow.circlepath",route:.pre(row["title"].text))
                    if remote.tool("search.query") != nil {
                        JumpLink(title:"Find on sites",icon:"magnifyingglass",route:.find(row["title"].text,"",id))
                    }
                    if remote.tool("wishlist.upsert") != nil {
                        JumpLink(title:"Edit title and quality",icon:"pencil",route:.wishlist(row))
                        if !row["dead"].yes {
                            let watching = row.wishStatus == "Watching"
                            let next = watching ? "Paused" : "Watching"
                            ActionButton(title:watching ? "Pause monitoring" : "Resume monitoring",icon:watching ? "pause" : "play",
                                         tool:"wishlist.upsert",args:["item":.object(["id":.string(id),"status":.string(next)])],
                                         context:row.wishTitle,success:next) { store.update($0) }
                        }
                    }
                    if row["type"].text == "TvShow",remote.tool("wishlist.series") != nil {
                        JumpLink(title:"Seasons and missing episodes",icon:"tv",route:.episodes(id,row["title"].text))
                    } else if row["type"].text == "Movie" {
                        if !row["releaseDates"].fields.isEmpty {
                            Tree(value:row["releaseDates"]).padding(12).panel("Release dates")
                        }
                        ActionButton(title:"Refresh release dates",icon:"calendar",tool:"wishlist.calendar_refresh",
                                     args:["itemId":.string(id)],context:row.wishTitle+"\nCheck TMDB using the PC’s configured account.")
                    }
                    ForEach(["bestOwned","pendingGrabs","grabbedReleases"],id:\.self) { key in
                        let copies = row[key].array
                        if !copies.isEmpty {
                            DisclosureGroup("\(key.pretty) · \(copies.count)") {
                                ForEach(copies.indices,id:\.self) { i in
                                    let copy = copies[i]
                                    VStack(alignment:.leading) {
                                        Text(copy.label).font(.footnote.weight(.medium)).textSelection(.enabled)
                                        Text([copy["sizeBytes"].bytesLabel,copy["completedAt"].text.shortDate].summaryLine).font(.caption).foregroundStyle(Color.dim)
                                    }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,6)
                                }
                            }.padding(12).background(Color.sheet,in:.rect(cornerRadius:8))
                        }
                    }
                    ActionButton(title:"Remove from wishlist",icon:"trash",tool:"wishlist.remove",args:["id":.string(id)],
                        context:row.wishTitle+"\nYour files stay on the PC. Plex imports will be excluded from future sync.",destructive:true) { _ in
                        store.items.removeAll { $0.wishID == id }; dismiss()
                    }
                } else { EmptyNote(title:"Title unavailable",icon:"star",note:"Return to Wishlist to refresh.") }
                if !store.issue.isEmpty { ErrorNote(message:store.issue) { remote.refresh("wishlist") } }
            }.insetStack()
        }.workspace("Wishlist title")
            .task(id:remote.revision["wishlist"]) { await store.load(remote) }
    }
}

struct WishlistEditor:View {
    @Environment(Remote.self) var remote
    @Environment(WishStore.self) var store
    @Environment(\.dismiss) var dismiss
    let item:J
    @State private var draft:WishDraft
    @State private var profiles:[J] = []
    @State private var profileNote = ""
    init(item:J) { self.item = item; _draft = State(initialValue:WishDraft(item)) }
    var body:some View {
        let new = item["id"].text.isEmpty
        let patch = draft.patch(item)
        Form {
            if item.artwork != nil { TitleTile(row:item) }
            Section("Title") {
                LabeledContent("Title") { TextField("Movie or show",text:$draft.title,axis:.vertical).multilineTextAlignment(.trailing) }
                LabeledContent("Year") { TextField("Optional",text:$draft.year).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                Picker("Format",selection:$draft.type) { Text("Movie").tag("Movie"); Text("TV show").tag("TvShow") }.pickerStyle(.segmented)
                Picker("Status",selection:$draft.status) {
                    ForEach(["Watching","Completed","Paused"],id:\.self) { Text($0) }
                }
                if new && store.items.contains(where:{ $0["title"].text.wordsKey == draft.title.wordsKey && $0["type"].text == draft.type }) {
                    Label("A title with this name is already on the wishlist.",systemImage:"exclamationmark.triangle").foregroundStyle(Color.warning)
                }
            }
            Section("Quality") {
                Picker("Resolution",selection:$draft.quality) {
                    ForEach((new ? ["Default"] : []) + ["Any","SD","Q720p","Q1080p","Q2160p"],id:\.self) {
                        Text($0.qualityTitle).tag($0)
                    }
                }
                Picker("Profile",selection:$draft.profile) {
                    Text("PC default").tag("")
                    if !draft.profile.isEmpty && !profiles.contains(where:{ $0["id"].text == draft.profile }) {
                        Text(draft.profile).tag(draft.profile)
                    }
                    ForEach(profiles,id:\.self) { profile in Text(profile.label).tag(profile["id"].text) }
                }
                Picker("CAM / TS / TC",selection:$draft.low) {
                    Text("Follow profile").tag(""); Text("Block").tag("false"); Text("Allow").tag("true")
                }
                if !profileNote.isEmpty { Text(profileNote).font(.footnote).foregroundStyle(Color.dim) }
            }
            Section("Matching") {
                LabeledContent("IMDb ID") { TextField("Optional",text:$draft.imdb).textInputAutocapitalization(.never).multilineTextAlignment(.trailing) }
                if draft.type == "TvShow" {
                    LabeledContent("TVMaze ID") { TextField("Optional",text:$draft.maze).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                    Picker("Episodes",selection:$draft.monitor) {
                        ForEach(["Legacy","Future","Missing","All","LatestSeason"],id:\.self) {
                            Text($0 == "Legacy" ? "Title matching only" : $0.pretty).tag($0)
                        }
                    }
                    if draft.monitor != "Legacy" { Toggle("Auto-download from completed races",isOn:$draft.autoPull) }
                }
                if !new && (item["title"].text != draft.title.trimmed || item["tvMazeId"].text != draft.maze) {
                    Text("Changing the title or TVMaze ID resets the cached episode inventory.").font(.footnote).foregroundStyle(Color.warning)
                }
            }
            Section {
                if let issue = draft.problem { Text(issue).font(.footnote).foregroundStyle(Color.warning) }
                ActionButton(title:new ? "Add to wishlist" : "Save changes",icon:"checkmark",tool:"wishlist.upsert",
                    args:["item":.object(patch)],context:draft.title.trimmed+"\n"+[draft.type.mediaTitle,draft.quality.qualityTitle,draft.status].summaryLine) {
                    store.update($0); dismiss()
                }.disabled(draft.problem != nil || (!new && patch.count <= 1))
            }
        }.navigationTitle(new ? "Add title" : "Edit title").navigationBarTitleDisplayMode(.inline)
        .task {
            guard remote.tool("wishlist.profiles") != nil else { return }
            do {
                let data = try await remote.run("wishlist.profiles")
                profiles = data["configured"].array + data["builtIn"].array
                if !data["enabled"].yes { profileNote = "Scored quality is disabled on the PC. Resolution rules still apply." }
            } catch { profileNote = error.localizedDescription }
        }
    }
}
