import SwiftUI
import CryptoKit

struct PreBrowser:View {
    @Environment(Remote.self) var remote
    @AppStorage("preSearches") private var saved = Data()
    @State private var terms:[String] = []
    @State private var age = "Any age"
    @State private var size = "All sizes"
    @State private var order = "Newest"
    @State private var trending = false
    @State private var text:String
    @State private var submitted:String
    @State private var page = 0
    @State private var more = true
    @State private var rows:[J] = []
    @State private var section = "All"
    @State private var filter = ""
    @State private var state = "Any status"
    @State private var issue = ""
    @State private var busy = false
    @State private var ticket = UUID()
    @State private var request:Task<Void,Never>?
    init(seed:String) {
        _text = State(initialValue:seed)
        _submitted = State(initialValue:seed)
    }
    private var filtered:[J] {
        let cutoff = Date().timeIntervalSince1970 - (age == "1 hour" ? 3600 : age == "24 hours" ? 86400 : 604800)
        let matches = rows.filter { row in
            let mb = row["size"].double
            guard age == "Any age" || row["pretime"].double >= cutoff else { return false }
            guard size == "All sizes" || (size == "Under 1 GB" && mb > 0 && mb < 1024) ||
                    (size == "1–10 GB" && (1024...10240).contains(mb)) || (size == "Over 10 GB" && mb > 10240) else { return false }
            return (section == "All" || section == row.preCategory) && (state == "Any status" || row.isNuked == (state == "Nuked")) &&
            row.matches(filter,["release","group","genre","section","reason"])
        }
        if order == "Largest" { return matches.sorted { $0["size"].double > $1["size"].double } }
        if order == "Most files" { return matches.sorted { $0["files"].double > $1["files"].double } }
        return matches.sorted { $0["pretime"].double > $1["pretime"].double }
    }
    var body:some View {
        let found = filtered
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                HStack {
                    FindBox(text:$text,prompt:"Search PreDB").submitLabel(.search).onSubmit { search(text) }
                    Button("Search") { search(text) }.buttonStyle(.borderedProminent).tint(Color.liveFill).foregroundStyle(.white).controlSize(.large)
                }
                HStack {
                    Button("Latest releases") { text = ""; search("") }
                    Spacer()
                    Picker("Status",selection:$state) { ForEach(["Any status","Hide nuked","Nuked"],id:\.self) { Text($0) } }
                }.font(.footnote.bold())
                HStack {
                    if !text.trimmed.isEmpty {
                        Button(terms.contains(text.trimmed) ? "Unsave" : "Save search") { save(text.trimmed) }
                            .disabled(remote.pairing?.snapshotKey == nil || text.trimmed.count > 160)
                    }
                    if !terms.isEmpty {
                        Menu {
                            ForEach(terms,id:\.self) { term in Button(term) { text = term; search(term) } }
                            Button("Clear saved searches",role:.destructive) { terms = []; saved = Data() }
                        } label: { Label("Saved",systemImage:"bookmark") }
                    }
                    Spacer()
                    Button("Trending") { trending.toggle() }
                }.font(.footnote.bold())
                if trending { PreTrends(rows:rows) { term in section = "All"; age = "Any age"; size = "All sizes"; state = "Any status"; filter = term } }
                Text("Searches go to api.predb.net.").font(.caption).foregroundStyle(Color.dim)
                if !rows.isEmpty {
                    let counts = Dictionary(grouping:rows,by:\.preCategory).mapValues(\.count)
                    Facets(labels:["All"]+Set(counts.keys).union([section]).subtracting(["All"]).sorted(),choice:$section,counts:counts)
                    FindBox(text:$filter,prompt:"Filter loaded releases, group or section")
                    HStack {
                        Picker("Age",selection:$age) { ForEach(["Any age","1 hour","24 hours","7 days"],id:\.self) { Text($0) } }
                        Spacer()
                        Picker("Size",selection:$size) { ForEach(["All sizes","Under 1 GB","1–10 GB","Over 10 GB"],id:\.self) { Text($0) } }
                        Spacer()
                        Picker("Order",selection:$order) { ForEach(["Newest","Largest","Most files"],id:\.self) { Text($0) } }
                    }.font(.footnote).pickerStyle(.menu)
                    Text("\(submitted.isEmpty ? "Latest" : submitted) · \(found.count) of \(rows.count) loaded").font(.caption.bold()).foregroundStyle(Color.dim)
                }
                ForEach(found,id:\.self) { item in
                    NavigationLink(value:Route.preDetail(item)) { PreCard(row:item) }.buttonStyle(.plain)
                }
                if !issue.isEmpty { ErrorNote(message:issue) { run(reset:page == 0) } }
                else if busy {
                    HStack { ProgressView("Loading releases…"); Spacer(); Button("Cancel") { cancel() } }.rowStyle()
                } else {
                    if found.isEmpty { EmptyNote(title:"No matches",icon:"magnifyingglass",note:"Try another query or change the filters.") }
                    if more { Button(page == 0 ? "Load releases" : "Load more releases") { run(reset:false) }.rowStyle() }
                }
            }.insetStack()
        }.workspace("PreDB")
            .onAppear { restore(); if page == 0 && !busy { run(reset:true) } }
            .onDisappear { cancel() }
            .refreshable { run(reset:true); await request?.value }
    }
    private func restore() {
        guard let key = remote.pairing?.snapshotKey, !saved.isEmpty,
              let box = try? AES.GCM.SealedBox(combined:saved),
              let bytes = try? AES.GCM.open(box,using:SymmetricKey(data:key),authenticating:Data("pre-search-v1".utf8)) else { return }
        terms = (try? JSONDecoder().decode([String].self,from:bytes)) ?? []
    }
    private func save(_ term:String) {
        guard let key = remote.pairing?.snapshotKey else { return }
        let updated = terms.contains(term) ? terms.filter { $0 != term } : Array(([term]+terms).prefix(25))
        do {
            let bytes = try JSONEncoder().encode(updated)
            guard let sealed = try AES.GCM.seal(bytes,using:SymmetricKey(data:key),authenticating:Data("pre-search-v1".utf8)).combined else { return }
            saved = sealed; terms = updated
        } catch { issue = "Could not save this search." }
    }
    private func cancel() { request?.cancel(); ticket = UUID(); busy = false }
    private func search(_ name:String) {
        submitted = name.trimmed; section = "All"; state = "Any status"; filter = ""; run(reset:true)
    }
    private func run(reset:Bool) {
        cancel()
        if reset { rows = []; page = 0; more = true }
        let id = ticket, number = page+1, term = submitted
        busy = true; issue = ""
        request = Task {
            defer { if id == ticket { busy = false } }
            do {
                let result = try await PublicCatalog.shared.pre(term,page:number)
                guard !Task.isCancelled, ticket == id else { return }
                var known = Set(rows.map { $0.first("id","release") })
                rows += result.filter { known.insert($0.first("id","release")).inserted }
                page = number; more = number < 100 && result.count >= 100
            } catch { if id == ticket && !Task.isCancelled { issue = error.localizedDescription } }
        }
    }
}

struct PreCard:View {
    let row:J
    var body:some View {
        EntryCard(title:row.releaseTitle,subtitle:[row["section"].text,row["group"].text,row.isNuked ? "NUKED" : ""].summaryLine,tint:row.isNuked ? .failure : .signature) {
            HStack {
                Text([row.preSize,row["files"].double > 0 ? row["files"].text+(row["files"].double == 1 ? " file" : " files") : "",row["genre"].text].summaryLine)
                Spacer()
                if row["pretime"].double > 0 { Text(Date(timeIntervalSince1970:row["pretime"].double),style:.relative) }
            }
            if !row["reason"].text.isEmpty { Text(row["reason"].text).foregroundStyle(Color.failure) }
        }.multilineTextAlignment(.leading)
    }
}

struct PreDetail:View {
    @Environment(Remote.self) var remote
    let row:J
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                PreCard(row:row).textSelection(.enabled)
                if !row["group"].text.isEmpty {
                    JumpLink(title:"More from "+row["group"].text,icon:"person.2",route:.pre(row["group"].text))
                }
                ReleaseLookup(row:row)
                if row["pretime"].double > 0 {
                    Text(Date(timeIntervalSince1970:row["pretime"].double).formatted(date:.abbreviated,time:.standard)).font(.footnote).foregroundStyle(Color.dim)
                }
                if remote.tool("search.query") != nil {
                    JumpLink(title:"Find on sites",icon:"magnifyingglass",route:.find(row.releaseTitle,"",""))
                }
                if remote.tool("spread.start") != nil {
                    JumpLink(title:"Set up race",icon:"arrow.left.arrow.right",route:.raceSetup(row.raceSeed))
                }
                if remote.tool("wishlist.upsert") != nil {
                    JumpLink(title:"Add to wishlist",icon:"star",route:.wishlist(row.mediaHint))
                }
                if remote.tool("release.trace") != nil {
                    JumpLink(title:"Release timeline",icon:"clock",route:.action("release.trace",["release":.string(row.releaseTitle)]))
                }
                Button { UIPasteboard.general.string = row.releaseTitle } label: { Label("Copy release name",systemImage:"doc.on.doc").rowStyle() }
            }.insetStack()
        }.workspace("PreDB release")
    }
}
