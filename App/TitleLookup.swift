import SwiftUI

struct GroupedResults:View {
    let rows:[J]
    let wishID:String
    var body:some View {
        let groups = Dictionary(grouping:rows,by:{ $0.groupName.lowercased() })
        var seen = Set<String>()
        let keys = rows.map { $0.groupName.lowercased() }.filter { seen.insert($0).inserted }
        ForEach(keys,id:\.self) { key in
            let matches = groups[key] ?? []
            DisclosureGroup {
                ForEach(Array(matches.enumerated()),id:\.offset) { _, row in
                    NavigationLink(value:Route.release(row,wishID)) {
                        VStack(alignment:.leading,spacing:4) {
                            Text(row.releaseTitle).font(.subheadline)
                            Text([row["serverName"].text,row["size"].bytesLabel,row["modified"].text.shortDate].summaryLine).font(.caption).foregroundStyle(Color.dim)
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,8)
                    }
                    Divider()
                }
            } label: {
                Text(matches.first?.groupName ?? key).font(.headline)
                Spacer()
                Text("\(matches.count)").monospacedDigit().foregroundStyle(Color.dim)
            }.padding().background(Color.sheet,in:.rect(cornerRadius:10))
        }
    }
}

struct TitleLookup:View {
    @Environment(Remote.self) var remote
    let query:String
    @State private var data = J.null
    @State private var work = false
    @State private var note = ""
    var body:some View {
        Button {
            work = true; note = ""
            Task {
                defer { work = false }
                do {
                    data = try await remote.run("upcoming.search",["query":.string(query)])
                    if !data["configured"].yes { note = "Set up TMDB in GlDrive on your PC." }
                    else if data["items"].array.isEmpty { note = "No matching movies or TV shows." }
                } catch { note = error.localizedDescription }
            }
        } label: { Label("Look up “\(query)” on TMDB",systemImage:"film").lineLimit(2) }.disabled(work || !remote.connected || query.count > 160)
        if work { ProgressView() }
        if !note.isEmpty { Text(note).font(.caption).foregroundStyle(Color.dim) }
        if !data["items"].array.isEmpty {
            ScrollView(.horizontal) {
                HStack(alignment:.top,spacing:14) {
                    ForEach(data["items"].array,id:\.self) { row in
                        NavigationLink(value:Route.program(row)) {
                            VStack(alignment:.leading,spacing:6) {
                                Poster(row:row,width:110)
                                Text(row["title"].text).font(.subheadline.bold()).lineLimit(2)
                                Text([row["type"].text.mediaTitle,row["year"].text].summaryLine).font(.caption).foregroundStyle(Color.dim)
                            }.frame(width:110)
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct CreditsPanel:View {
    @Environment(Remote.self) var remote
    let row:J
    @State private var imdb = ""
    @State private var metadata = ""
    @State private var cast:[J] = []
    @State private var trailer = ""
    @State private var related:[J] = []
    @State private var collection = J.null
    @State private var note = ""
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            if !metadata.isEmpty { Text(metadata).font(.subheadline).foregroundStyle(Color.dim) }
            if let url = ReleaseLinks.imdb(imdb.isEmpty ? row["imdbId"].text : imdb, title:row["title"].text) {
                SwiftUI.Link(destination:url) {
                    Label(imdb.isEmpty && row["imdbId"].text.isEmpty ? "Search IMDb" : "View on IMDb",systemImage:"film").rowStyle()
                }
            }
            if !trailer.isEmpty,let url = URL(string:"https://www.youtube.com/watch?v="+trailer) {
                SwiftUI.Link(destination:url) { Label("Watch trailer on YouTube",systemImage:"play.circle.fill").rowStyle() }
            }
            if collection.double > 0 && remote.tool("upcoming.collection") != nil {
                NavigationLink { CollectionShelf(id:collection) } label: { Label("View collection",systemImage:"square.stack").rowStyle() }
            }
            if !related.isEmpty { PosterShelf(title:"More like this",rows:related) }
            if !cast.isEmpty {
                Text("Cast").font(.headline)
                ForEach(cast,id:\.self) { actor in
                    HStack { Text(actor["name"].text); Spacer(); Text(actor["role"].text).foregroundStyle(Color.dim) }.font(.subheadline)
                }
            }
            if !note.isEmpty { Text(note).font(.caption).foregroundStyle(Color.dim) }
            if row["tmdbId"].text.isEmpty && remote.tool("upcoming.search") != nil { TitleLookup(query:row["title"].text) }
        }.task(id:row) {
            do {
                if !row["tmdbId"].text.isEmpty && remote.tool("upcoming.details") != nil {
                    let info = try await remote.run("upcoming.details",["kind":.string(row["type"].text == "Movie" ? "movie" : "tv"),"tmdbId":row["tmdbId"]])
                    guard !Task.isCancelled else { return }
                    imdb = info["imdbId"].text
                    let minutes = Int(info["runtime"].double)
                    metadata = [info["genres"].text,minutes > 0 ? "\(minutes) min" : "",info["status"].text].summaryLine
                    related = info["recommendations"].array; collection = info["collectionId"]
                    cast = info["cast"].array; trailer = info["trailer"].text
                } else if let id = Int(row["tvMazeId"].text) { cast = try await PublicCatalog.shared.cast(id) }
            } catch { if !Task.isCancelled { note = "Credits unavailable." } }
        }
    }
}

enum ReleaseLinks {
    static func search(_ title:String, imdb:Bool) -> URL? {
        guard !title.trimmed.isEmpty else { return nil }
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = imdb ? "www.imdb.com" : "www.themoviedb.org"
        parts.path = imdb ? "/find/" : "/search"
        parts.queryItems = [URLQueryItem(name:imdb ? "q" : "query",value:title.trimmed)]
        return parts.url
    }

    static func imdb(_ id:String,title:String) -> URL? {
        if id.range(of:"^tt[0-9]{7,12}$",options:.regularExpression) != nil {
            return URL(string:"https://www.imdb.com/title/\(id)/")
        }
        return search(title,imdb:true)
    }
}

struct ReleaseLookup:View {
    let row:J
    var body:some View {
        NavigationLink {
            ReleaseMatches(row:row)
        } label: {
            HStack(spacing:12) {
                Image(systemName:"film.stack").font(.title2).foregroundStyle(Color.live)
                VStack(alignment:.leading,spacing:3) {
                    Text("IMDb & TMDB").font(.headline).foregroundStyle(Color.ink)
                    Text("Look up posters, ratings and cast").font(.caption).foregroundStyle(Color.dim)
                }
                Spacer()
                Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(Color.dim)
            }.rowStyle()
        }.buttonStyle(.plain)
    }
}

private struct ReleaseMatches:View {
    @Environment(Remote.self) var remote
    let row:J
    @State private var query:String
    @State private var submitted = ""
    @State private var ticket = 0
    @State private var results:[J] = []
    @State private var note = ""
    @State private var busy = false
    @FocusState private var editing:Bool

    init(row:J) {
        self.row = row
        let hint = row.mediaHint["title"].text
        let title = hint.replacingOccurrences(of:#"(?i)\s+(?:WEB(?:Rip|DL)?|BluRay|BDRip|HDTV|DVDRip|REMUX|x26[45]|mkv|mp4|avi)\b.*$"#,with:"",options:.regularExpression)
        _query = State(initialValue:String(title.prefix(160)))
    }

    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                Text(row.releaseTitle).font(.footnote).foregroundStyle(Color.dim).textSelection(.enabled)
                if remote.tool("companion.owned") != nil && !row.releaseTitle.isEmpty {
                    DeskRead(name:"companion.owned",args:["release":.string(row.releaseTitle)]) { result in
                        Label(result["status"].text,systemImage:"externaldrive").font(.subheadline)
                    }
                }
                HStack {
                    TextField("Movie or TV title",text:$query).textFieldStyle(.roundedBorder)
                        .focused($editing).submitLabel(.search).onSubmit(submit)
                    Button("Search",action:submit).buttonStyle(.borderedProminent).tint(Color.liveFill)
                        .disabled(query.trimmed.isEmpty || query.utf16.count > 160)
                }
                HStack(spacing:18) {
                    if let url = ReleaseLinks.search(query,imdb:true) { SwiftUI.Link("Search IMDb",destination:url) }
                    if let url = ReleaseLinks.search(query,imdb:false) { SwiftUI.Link("Search TMDB",destination:url) }
                }.font(.subheadline)
                if query.utf16.count > 160 { Text("Shorten the title to 160 characters.").font(.caption) }
                if busy { ProgressView("Finding posters…") }
                if !note.isEmpty { Text(note).foregroundStyle(Color.dim).font(.subheadline) }
                if !results.isEmpty {
                    Text("Matches for “\(submitted)”").font(.headline)
                    ForEach(results,id:\.self) { item in
                        NavigationLink(value:Route.program(item)) {
                            TitleTile(row:item)
                        }.buttonStyle(.plain)
                    }
                }
            }.insetStack()
        }.workspace("IMDb & TMDB")
        .task(id:ticket) {
            let term = query.trimmed
            guard !term.isEmpty,term.utf16.count <= 160 else { return }
            submitted = term; results = []; note = ""; busy = true
            defer { if !Task.isCancelled { busy = false } }
            guard remote.connected, remote.tool("upcoming.search") != nil else {
                note = "Connect to GlDrive for posters here, or use the search links above."
                return
            }
            do {
                let data = try await remote.run("upcoming.search",["query":.string(term)])
                guard !Task.isCancelled else { return }
                if !data["configured"].yes { note = "Add a TMDB key in GlDrive on the PC to see posters here." }
                else if data["items"].array.isEmpty { note = "No results returned. Try a shorter title or use the links above." }
                else {
                    let hint = row.mediaHint
                    func score(_ r:J) -> Int {
                        let exact = r["title"].text.wordsKey == term.wordsKey
                        let sameYear = hint["year"].double > 0 && hint["year"].text == r["year"].text
                        return (exact ? 4 : 0) + (sameYear ? 2 : 0) + (hint["type"] == r["type"] ? 1 : 0)
                    }
                    results = data["items"].array.sorted { score($0) > score($1) }
                }
            } catch { if !Task.isCancelled { note = "Couldn’t load matches. Try again or use the links above." } }
        }
    }

    private func submit() {
        guard !query.trimmed.isEmpty,query.utf16.count <= 160 else { return }
        editing = false; ticket += 1
    }
}
