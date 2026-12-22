import SwiftUI

struct Upcoming:View {
    @Environment(Remote.self) private var remote
    @Environment(WishStore.self) private var store
    @State private var tab = "TV"
    @State private var date = Date.now
    @State private var showCalendar = false
    @State private var day = 0
    @State private var kind = "All"
    @State private var query = ""
    @State private var shows = ""
    @State private var listings:[J] = []
    @State private var loading = false
    @State private var error = ""
    @State private var token = UUID()
    @State private var refresh = 0
    private var source:String { tab+"|"+String(day)+"|"+shows+"|"+String(refresh) }
    private var dates:[Date] { (0...30).map(ScheduleDay.offset) }
    private var calendar:[J] {
        ScheduleDay.followed(store.items,from:ScheduleDay.key(.now),to:ScheduleDay.key(ScheduleDay.offset(30)))
    }
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:11) {
                Picker("Upcoming",selection:$tab) {
                    Text("TV").tag("TV"); Text("Movies").tag("Movies"); Text("Following").tag("Following")
                }.pickerStyle(.segmented).onChange(of:tab) { query = ""; shows = ""; kind = "All" }
                DisclosureGroup("Calendar",isExpanded:$showCalendar) {
                    DatePicker("Date",selection:$date,in:Calendar.current.startOfDay(for:.now)...ScheduleDay.offset(30),displayedComponents:.date)
                        .datePickerStyle(.graphical).tint(.live)
                        .onChange(of:date) {
                            day = dates.firstIndex { Calendar.current.isDate($0,inSameDayAs:date) } ?? 0
                            shows = ""; query = ""
                        }
                    if tab != "TV" { Text("Close the calendar to see all 30 days.").font(.caption) }
                }.padding(12).background(Color.sheet,in:.rect(cornerRadius:10))
                if tab == "TV" {
                    HStack {
                        FindBox(text:$query,prompt:"Show, genre or network").submitLabel(.search).onSubmit { shows = query.trimmed }
                        Button("Search TVMaze") { shows = query.trimmed }.font(.footnote.bold()).disabled(query.trimmed.isEmpty)
                    }
                    if shows.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing:7) {
                                ForEach(Array(dates.enumerated()),id:\.offset) { index,date in
                                    Button { day = index; self.date = dates[index] } label: {
                                        VStack(spacing:5) {
                                            Text(index == 0 ? "Today" : date.formatted(.dateTime.weekday(.abbreviated))).font(.caption.bold())
                                            Text(date.formatted(.dateTime.day())).font(.headline.monospacedDigit())
                                        }.frame(width:60,height:58).foregroundStyle(day == index ? Color.white : .ink)
                                            .background(day == index ? Color.liveFill : Color.sheet,in:.rect(cornerRadius:9))
                                    }
                                }
                            }
                        }.scrollIndicators(.hidden)
                        Facets(labels:["All","Scripted","Reality","Documentary","Animation","Talk Show","Sports"],choice:$kind)
                    } else { Button("Back to TV schedule") { query = ""; shows = "" } }
                } else {
                    FindBox(text:$query,prompt:"Filter title or genre")
                }
                if loading { ProgressView("Loading…").frame(maxWidth:.infinity) }
                if !error.isEmpty { ErrorNote(message:error) { refresh += 1 } }
                if tab == "Following" && !store.issue.isEmpty { ErrorNote(message:store.issue) { remote.refresh("wishlist") } }
                if !loading { results }
            }.insetStack()
        }.workspace("Upcoming")
            .task(id:source) { await load(fresh:false) }
            .task(id:remote.revision["wishlist"]) { if !store.busy { await store.load(remote) } }
            .refreshable { await load(fresh:true); await store.load(remote) }
            .onChange(of:query) { if query.isEmpty { shows = "" } }
    }
    @ViewBuilder private var results:some View {
        let values = tab == "Following" ? calendar : (tab == "Movies" && listings.isEmpty ? calendar.filter { $0["type"].text == "Movie" } : listings)
        let rows = values.filter { row in
            (tab == "TV" || !showCalendar || row["releaseDate"].text.hasPrefix(ScheduleDay.key(date))) &&
            (!shows.isEmpty || row.matches(query,["title","genres","network","episodeName","year"])) &&
            (tab != "TV" || !shows.isEmpty || kind == "All" || row["showType"].text == kind)
        }
        let header = tab == "TV" ? (shows.isEmpty ? "TVMaze · US & streaming" : "TVMaze · "+shows) : tab == "Movies" ? "Movie releases · 30 days" : "Wishlist calendar · 30 days"
        Text(header+" · \(rows.count)").font(.caption.bold()).foregroundStyle(Color.dim)
        if rows.isEmpty && error.isEmpty && !store.busy {
            EmptyNote(title:"No matching titles",icon:"calendar",note:tab == "Following" ? "This calendar uses release dates and episodes saved on your PC." : "Try a different search or change the filters.")
        }
        CardGrid {
            ForEach(rows,id:\.listingID) { row in
                let match = store.items.first { $0.sameTitle(row) }
                let badge = [row["releaseDate"].text,row["airtime"].text,row["network"].text].summaryLine
                NavigationLink(value:Route.program(row)) {
                    TitleTile(row:row,badge:badge.isEmpty ? row["showStatus"].text : badge,
                              detail:match != nil ? "On wishlist" : row["showType"].text,tint:match == nil ? .live : .good)
                }.buttonStyle(.plain)
            }
        }
        if tab == "TV" { SwiftUI.Link("Schedule and show data by TVMaze",destination:URL(string:"https://www.tvmaze.com/")!).font(.caption) }
        if tab == "Movies" { Text("This product uses the TMDB API but is not endorsed or certified by TMDB.").font(.caption).foregroundStyle(Color.dim) }
    }
    private func load(fresh:Bool) async {
        let id = UUID()
        token = id; loading = true; listings = []; error = ""
        defer { if token == id { loading = false } }
        do {
            var rows:[J] = []
            var note = ""
            if tab == "TV" {
                if !shows.isEmpty {
                    rows = try await PublicCatalog.shared.search(shows)
                } else {
                    let date = ScheduleDay.key(dates[day])
                    for web in [false,true] {
                        try Task.checkCancellation()
                        do { rows += try await PublicCatalog.shared.tv(day:date,web:web,fresh:fresh) }
                        catch { note += (web ? "Streaming" : "Broadcast")+" unavailable. " }
                    }
                    rows.sort { $0["airtime"].text < $1["airtime"].text }
                }
            } else if tab == "Movies" {
                if remote.tool("upcoming.movies") != nil {
                    let result = try await remote.run("upcoming.movies")
                    rows = result.rows.sorted { $0["releaseDate"].text < $1["releaseDate"].text }
                    if rows.isEmpty {
                        note = result["configured"].yes ? "TMDB returned no listings. Showing saved movie dates." : "Set a TMDB key on the PC for discovery. Showing saved movie dates."
                    }
                } else { note = "Update the PC companion for TMDB discovery. Showing saved movie dates." }
            }
            guard id == token, !Task.isCancelled else { return }
            var seen = Set<String>()
            listings = rows.filter { seen.insert($0.listingID).inserted }
            error = note
        } catch { if id == token && !Task.isCancelled { self.error = error.localizedDescription } }
    }
}

struct ProgramInfo:View {
    @Environment(Remote.self) private var remote
    @Environment(WishStore.self) private var store
    let row:J
    @State private var extra:J?
    @State private var note = ""
    var body:some View {
        let item = extra ?? row
        let match = store.items.first { $0.sameTitle(item) }
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                TitleTile(row:item,badge:[item["releaseDate"].text,item["airtime"].text].summaryLine,
                          detail:[item["network"].text,item["showStatus"].text,item["runtime"].text.isEmpty ? "" : item["runtime"].text+" min"].summaryLine,expanded:true)
                if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Color.dim) }
                if let match { JumpLink(title:"View on wishlist",icon:"star.fill",route:.wishInfo(match["id"].text)) }
                else if remote.tool("wishlist.upsert") != nil {
                    ActionButton(title:"Monitor with default quality",icon:"star.fill",tool:"wishlist.upsert",
                        args:["item":.object(WishDraft(item).patch(item))],context:item["title"].text) { store.update($0) }
                        .disabled(WishDraft(item).problem != nil)
                    JumpLink(title:"Choose quality and monitoring",icon:"slider.horizontal.3",route:.wishlist(item))
                }
                if remote.tool("search.query") != nil {
                    JumpLink(title:"Search sites",icon:"magnifyingglass",route:.find(item["title"].text,"",match?["id"].text ?? ""))
                }
                JumpLink(title:"Search PreDB",icon:"clock.arrow.circlepath",route:.pre(item["title"].text))
                CreditsPanel(row:item)
                if let id = Int(item["tvMazeId"].text), let url = URL(string:"https://www.tvmaze.com/shows/\(id)") {
                    SwiftUI.Link("View on TVMaze",destination:url).rowStyle()
                }
                if let id = Int(item["tmdbId"].text), let url = URL(string:"https://www.themoviedb.org/\(item["type"].text == "Movie" ? "movie" : "tv")/\(id)") {
                    SwiftUI.Link("View on TMDB",destination:url).rowStyle()
                }
            }.insetStack()
        }.workspace("Title details")
            .task {
                guard row["releaseDate"].text.isEmpty, let id = Int(row["tvMazeId"].text),extra == nil else { return }
                do {
                    extra = try await PublicCatalog.shared.next(id)
                    if extra?["releaseDate"].text.isEmpty == true { note = "No next episode announced." }
                } catch { note = "Next episode unavailable." }
            }
    }
}
