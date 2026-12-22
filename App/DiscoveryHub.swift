import SwiftUI

struct DiscoveryHub:View {
    @Environment(Remote.self) var remote
    @Environment(WishStore.self) var store
    @State private var query = ""
    @State private var term = ""
    @State private var external = false
    @State private var hits:[String:[J]] = [:]
    @State private var errors:[String:String] = [:]
    @State private var busy = false
    @State private var trending:J = .null
    @State private var ticket = UUID()
    @State private var task:Task<Void,Never>?
    private let sources = ["Sites","Wishlist","Downloads","Plex","IRC","PreDB"]
    var body:some View {
        FindBox(text:$query,prompt:"Title, release or chat message").onSubmit { search() }
        Toggle("Include public PreDB search",isOn:$external).font(.footnote)
        Button { search() } label: {
            Label("Search everywhere",systemImage:"magnifyingglass").frame(maxWidth:.infinity,minHeight:34)
        }.buttonStyle(.borderedProminent).tint(Color.liveFill).disabled(query.trimmed.count < 2 || !remote.connected)
        if busy { ProgressView("Searching for \(term)…") }
        if term.isEmpty {
            JumpLink(title:"Advanced site search",icon:"slider.horizontal.3",route:.find("","",""))
            JumpLink(title:"Explore PreDB",icon:"clock.arrow.circlepath",route:.pre(""))
            if remote.tool("collections.status") != nil { JumpLink(title:"Find missing films",icon:"square.stack",route:.station("collections")) }
            shelves
        } else {
            HStack {
                Text("Results for “\(term)”").font(.headline)
                Spacer()
                Button("Clear") { reset(); query = "" }
            }
            ForEach(sources,id:\.self) { source in
                if let issue = errors[source] {
                    Text(source+" · "+issue).font(.footnote).foregroundStyle(Color.warning)
                }
                if let rows = hits[source] {
                    DisclosureGroup(isExpanded:expanded(source)) {
                        ForEach(Array(rows.enumerated()),id:\.offset) { _,row in
                            NavigationLink(value:destination(source,row)) {
                                VStack(alignment:.leading,spacing:5) {
                                    Text(source == "IRC" ? row["text"].text : row.first("releaseName","release","title","name","path")).font(.subheadline.bold()).lineLimit(3)
                                    Text(["serverName","channel","nick","year","type","status","section"].map { row[$0].text }.summaryLine).font(.caption).foregroundStyle(Color.dim)
                                }.frame(maxWidth:.infinity,alignment:.leading).rowStyle()
                            }.buttonStyle(.plain)
                        }
                    } label: { Text("\(source) · \(rows.count)").font(.headline) }
                }
            }
            JumpLink(title:"Filter site results",icon:"line.3.horizontal.decrease",route:.find(term,"",""))
            if remote.tool("upcoming.search") != nil { TitleLookup(query:term).id(term) }
        }
        if !store.issue.isEmpty { Text(store.issue).font(.footnote).foregroundStyle(Color.warning) }
        Color.clear.frame(height:0).task { if !store.loaded { await store.load(remote) } }
            .onDisappear { task?.cancel() }
    }
    @State private var collapsed:Set<String> = []
    private func expanded(_ name:String)->Binding<Bool> {
        Binding(get:{ !collapsed.contains(name) },set:{ if $0 { collapsed.remove(name) } else { collapsed.insert(name) } })
    }
    @ViewBuilder private var shelves:some View {
        let soon = ScheduleDay.followed(store.items,from:ScheduleDay.key(.now),to:ScheduleDay.key(ScheduleDay.offset(7)))
        if !soon.isEmpty { PosterShelf(title:"Coming this week",rows:soon) }
        if !store.items.isEmpty { PosterShelf(title:"On your wishlist",rows:Array(store.items.prefix(30))) }
        if remote.tool("upcoming.trending") != nil {
            if trending == .null {
                Button("Load this week’s TMDB picks") { Task {
                    do { trending = try await remote.run("upcoming.trending") }
                    catch { errors["TMDB"] = error.localizedDescription }
                } }.buttonStyle(.bordered)
                if let issue = errors["TMDB"] { Text(issue).foregroundStyle(Color.warning) }
            } else {
                ForEach(["movies","shows"],id:\.self) { key in
                    let rows = trending[key].array
                    if !rows.isEmpty { PosterShelf(title:"Trending "+key,rows:rows) }
                }
                if trending["movies"].array.isEmpty && trending["shows"].array.isEmpty { Text("No picks returned. Check TMDB on the PC.") }
            }
        }
    }
    private func destination(_ source:String,_ row:J)->Route {
        switch source {
        case "Sites": .release(row,"")
        case "PreDB": .preDetail(row)
        case "Plex": .find(row["title"].text,"","")
        case "Downloads": .detail("downloads",row)
        case "IRC": .chat(row["serverId"].text,row["channel"].text)
        default: .wishInfo(row.wishID)
        }
    }
    private func reset() {
        task?.cancel(); ticket = UUID(); hits = [:]; errors = [:]; term = ""; busy = false; collapsed = []
    }
    private func search() {
        let q = query.trimmed
        guard q.count >= 2,remote.connected else { return }
        reset(); term = q; busy = true
        let id = ticket, includePre = external
        task = Task {
            defer { if ticket == id { busy = false } }
            hits["Downloads"] = remote.cache["downloads.list"]?.rows.filter { $0.matches(q,["name","releaseName","release","path","serverName"]) } ?? []
            if !store.loaded { await store.load(remote) }
            guard ticket == id else { return }
            hits["Wishlist"] = store.items.filter { $0.matches(q,["title","year","type"]) }
            for (source,name) in [("IRC","companion.chat"),("Plex","plex.find_titles"),("PreDB",""),("Sites","search.query")] {
                guard ticket == id,!Task.isCancelled else { return }
                guard name.isEmpty ? includePre : remote.tool(name) != nil else { continue }
                do {
                    let rows:[J]
                    if name.isEmpty { rows = try await PublicCatalog.shared.pre(q,page:1) }
                    else {
                        var args:[String:J] = ["query":.string(q)]
                        if source == "Sites" { args["limit"] = .number(40) }
                        let value = try await remote.run(name,args)
                        if value["configured"] == .flag(false) { throw Problem("Connect Plex on the PC.") }
                        rows = value[source == "Sites" ? "results" : "items"].array
                    }
                    if ticket == id { hits[source] = rows }
                } catch { if ticket == id { errors[source] = error.localizedDescription } }
            }
        }
    }
}

struct CollectionCentre:View {
    @Environment(Remote.self) var remote
    @Environment(WishStore.self) var store
    @State private var result:J = .null
    @State private var query = ""
    @State private var selected = ""
    @State private var issue = ""
    @State private var busy = false
    var body:some View {
        Text("Choose a movie to check its collection against the PC’s library index, queue and wishlist. Unknown means ownership needs checking.").font(.footnote).foregroundStyle(Color.dim)
            .task { await check(.null); if !store.loaded { await store.load(remote) } }
        FindBox(text:$query,prompt:"Movie on wishlist or TMDB ID")
        if let id = Int(query.trimmed),id > 0 {
            Button("Look up movie #\(id)") { Task { await check(.number(Decimal(id))) } }.disabled(busy)
        }
        let movies = store.items.filter { $0["tmdbId"].double > 0 && $0["type"].text == "Movie" && $0.matches(query,["title","year"]) }
        ScrollView(.horizontal) {
            LazyHStack(alignment:.top) {
                ForEach(movies,id:\.wishID) { movie in
                    Button { Task { await check(movie["tmdbId"]) } } label: {
                        VStack { Poster(row:movie,width:88); Text(movie.wishTitle).lineLimit(2).font(.caption) }.frame(width:102)
                    }.disabled(busy)
                }
            }
        }
        if busy { ProgressView("Checking collection…") }
        if !issue.isEmpty { Text(issue).foregroundStyle(Color.warning) }
        if result != .null {
            Text([result.first("collectionName","name"),result["status"].text,result["message"].text].summaryLine).font(.headline)
            ForEach(result["films"].array,id:\.self) { film in
                let status = film["status"].text.lowercased()
                EntryCard(title:film["title"].text,subtitle:[status.capitalized,film["year"].text].summaryLine,tint:status == "owned" ? .good : status == "missing" ? .warning : .live) {
                    if status == "missing" && film["year"].double > 0 {
                        ActionButton(title:"Add missing film",icon:"star",tool:"collections.add",
                            args:["movieTmdbId":result["movieTmdbId"],"filmTmdbId":film["tmdbId"]],
                            context:"Add \(film["title"].text) to the PC wishlist using its normal automation settings.") { _ in
                                let id = result["movieTmdbId"]
                                Task { await store.load(remote); await check(id) }
                            }
                    }
                    JumpLink(title:"Find on sites",icon:"magnifyingglass",route:.find(film["title"].text,"",""))
                }
            }
        }
        if remote.tool("library.index_refresh") != nil {
            JumpLink(title:"Review library refresh",icon:"arrow.clockwise",route:.action("library.index_refresh"))
        }
    }
    private func check(_ id:J) async {
        guard !busy else { return }
        issue = ""; busy = true; result = .null
        defer { busy = false }
        do { result = try await remote.run(id == .null ? "collections.status" : "collections.refresh",id == .null ? [:] : ["movieTmdbId":id]) }
        catch { issue = error.localizedDescription }
    }
}

struct CompareReleases:View {
    @Environment(Remote.self) var remote
    let item:J
    @State private var scores:[J:J] = [:]
    @State private var busy = true
    @State private var note = ""
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                Text(item.wishTitle).font(.title3.bold())
                Text("Up to eight site matches ranked by the PC’s wishlist profile. Open a result to inspect it before queuing.").font(.footnote)
                if busy { ProgressView("Checking matches…") }
                if !note.isEmpty { Text(note).foregroundStyle(Color.warning) }
                if !busy && scores.isEmpty && note.isEmpty { Text("No site matches.") }
                ForEach(scores.keys.sorted { rank($0) > rank($1) },id:\.self) { row in
                    let score = scores[row] ?? .null
                    let verdict = !score["accepted"].yes ? "Rejected" : score["meetsCutoff"].yes ? "Meets cutoff" : "Below cutoff"
                    NavigationLink(value:Route.release(row,item.wishID)) {
                        EntryCard(title:row.releaseTitle,subtitle:[verdict,score["score"].text+" points",row["serverName"].text].summaryLine,tint:score["accepted"].yes ? .good : .warning) {
                            Text([score["reason"].text,score["profileId"].text,row["sizeBytes"].bytesLabel].summaryLine)
                        }
                    }.buttonStyle(.plain)
                }
                JumpLink(title:"All site results",icon:"magnifyingglass",route:.find(item["title"].text,"",item.wishID))
            }.insetStack()
        }.workspace("Compare releases").task {
            defer { busy = false }
            do {
                let rows = try await remote.run("search.query",["query":item["title"],"limit":.number(8)])["results"].array
                for row in rows.prefix(8) {
                    if Task.isCancelled { return }
                    var args = ["itemId":J.string(item.wishID),"releaseName":J.string(row.releaseTitle)]
                    if row["sizeBytes"].double > 0 { args["sizeBytes"] = row["sizeBytes"] }
                    do { scores[row] = try await remote.run("wishlist.score",args) }
                    catch { note = error.localizedDescription }
                }
            } catch { note = error.localizedDescription }
        }
    }
    private func rank(_ row:J)->Double {
        guard let value = scores[row] else { return 0 }
        return (value["accepted"].yes ? 1e9 : 0) + value["score"].double
    }
}
