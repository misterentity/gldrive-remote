import SwiftUI

struct PosterShelf:View {
    let title:String
    let rows:[J]
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Text(title).font(.headline)
            ScrollView(.horizontal) {
                LazyHStack(alignment:.top,spacing:14) {
                    ForEach(rows,id:\.listingID) { row in
                        NavigationLink(value:Route.program(row)) {
                            VStack(alignment:.leading,spacing:6) {
                                Poster(row:row,width:128)
                                Text(row["title"].text).font(.subheadline.bold()).lineLimit(2)
                                Text([row["year"].text,row.scoreLabel.isEmpty ? "" : "★ "+row.scoreLabel].summaryLine)
                                    .foregroundStyle(Color.dim).font(.caption)
                            }.frame(width:128,alignment:.leading)
                        }.buttonStyle(.plain)
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }
}

struct DiscoveryShelf:View {
    @Environment(Remote.self) var remote
    @State private var rows:[J] = []
    var body:some View {
        VStack(alignment:.leading,spacing:15) {
            if !rows.isEmpty {
                PosterShelf(title:"Coming soon",rows:Array(rows.prefix(14)))
                let rated = rows.filter { $0["rating"].double > 0 }.sorted { $0["rating"].double > $1["rating"].double }
                if rated.count > 2 { PosterShelf(title:"Highest rated upcoming",rows:Array(rated.prefix(10))) }
                Text("Movie information from TMDB").font(.caption).foregroundStyle(Color.dim)
            }
        }.task {
            if rows.isEmpty,let value = try? await remote.run("upcoming.movies") { rows = value.rows }
        }
    }
}

struct CollectionShelf:View {
    @Environment(Remote.self) var remote
    @Environment(WishStore.self) var store
    let id:J
    @State private var movies:[J] = []
    @State private var busy = true
    @State private var issue = ""
    @State private var missing = false
    private func tracked(_ row:J)->J? { store.items.first { $0.sameTitle(row) } }
    var body:some View {
        let included = movies.filter { tracked($0) != nil }.count
        ScrollView {
            LazyVStack(alignment:.leading,spacing:14) {
                if busy { ProgressView() }
                else if !issue.isEmpty { ErrorNote(message:issue) { Task { await load() } } }
                else {
                    Text("\(included) of \(movies.count) on wishlist").font(.headline)
                    Meter(fraction:Double(included)/Double(max(1,movies.count)),tint:.good)
                    Toggle("Only show untracked titles",isOn:$missing)
                    ForEach(movies.filter { !missing || tracked($0) == nil },id:\.listingID) { row in
                        let match = tracked(row)
                        NavigationLink(value:Route.program(row)) {
                            TitleTile(row:row,badge:match?["status"].text ?? "Not tracked",detail:row["releaseDate"].text,tint:match == nil ? .dim : .good)
                        }.buttonStyle(.plain)
                        if match == nil && remote.tool("wishlist.upsert") != nil {
                            ActionButton(title:"Monitor "+row["title"].text,icon:"star",tool:"wishlist.upsert",
                                         args:["item":.object(WishDraft(row).patch(row))],context:"Use the PC’s default quality profile.") { store.update($0) }
                        }
                    }
                }
            }.insetStack()
        }.workspace("Collection").task { await load() }
    }
    private func load() async {
        busy = true; issue = ""
        defer { busy = false }
        await store.load(remote)
        guard store.loaded && store.issue.isEmpty else { issue = "Refresh your wishlist to check collection membership."; return }
        do {
            let response = try await remote.run("upcoming.collection",["collectionId":id])
            movies = response.rows.sorted { $0["releaseDate"].text < $1["releaseDate"].text }
        } catch { issue = error.localizedDescription }
    }
}

struct UpgradePolicy:View {
    @Environment(Remote.self) private var remote
    @Environment(WishStore.self) private var store
    let row:J
    @State private var data = J.null
    @State private var selected = ""
    @State private var open = false
    @State private var config = J.null
    @State private var note = ""
    private var choices:[J] {
        data.upgradeProfiles
    }
    var body:some View {
        DisclosureGroup("Automatic upgrades",isExpanded:$open) {
            VStack(alignment:.leading,spacing:10) {
                if !note.isEmpty { Text(note).foregroundStyle(Color.warning) }
                if data != .null {
                    if !data["enabled"].yes {
                        Text("Scored quality is off. Enabling it changes how the PC evaluates every monitored title.")
                        if config != .null {
                            ActionButton(title:"Enable scored quality on PC",icon:"slider.horizontal.3",tool:"config_patch",
                                args:["expectedRevision":config["revision"],"operations":.list([.object(["op":.string("replace"),"path":.string("/downloads/scoredQualityEnabled"),"value":.flag(true)])])],
                                context:"Applies to the entire wishlist. Better matches may be queued automatically.") { _ in Task { await load() } }
                        }
                    } else if choices.isEmpty {
                        Text("Create a profile that allows upgrades on the PC.")
                    } else {
                        Picker("Profile",selection:$selected) {
                            ForEach(choices,id:\.self) { Text($0["name"].text).tag($0["id"].text) }
                        }
                        let profile = choices.first { $0["id"].text == selected }
                        Text("Watch for higher scoring releases up to the profile cutoff of "+(profile?["cutoffScore"].text ?? "—")+".")
                        if config["value"]["autoDownloadWishlist"] == .flag(false) {
                            Text("Automatic wishlist downloads are disabled on the PC.").foregroundStyle(Color.warning)
                        }
                        ActionButton(title:"Watch for upgrades",icon:"arrow.up.circle",tool:"wishlist.upsert",
                            args:["item":.object(["id":row["id"],"profileId":.string(selected),"status":.string("Watching")])],
                            context:row["title"].text+" · "+(profile?["name"].text ?? "")+"\nResume monitoring and use this profile.") { store.update($0) }
                            .disabled(selected.isEmpty || row["dead"].yes)
                    }
                }
            }.font(.subheadline).task { await load() }
        }.padding(12).background(Color.sheet,in:.rect(cornerRadius:10))
    }
    private func load() async {
        do {
            data = try await remote.run("wishlist.profiles")
            selected = data.suggestedProfile(for:row)
            if remote.tool("config_get") != nil { config = try await remote.run("config_get",["pointer":.string("/downloads")]) }
            note = ""
        } catch { note = error.localizedDescription }
    }
}

struct PlexActivity:View {
    @Environment(Remote.self) var remote
    @State private var section = "health"
    @State private var data = J.null
    @State private var issue = ""
    @State private var query = ""
    @State private var attempt = UUID()
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                Picker("Plex",selection:$section) {
                    Text("Health").tag("health"); Text("Added").tag("recent"); Text("Played").tag("history")
                }.pickerStyle(.segmented).onChange(of:section) { query = ""; data = .null; attempt = UUID() }
                if !issue.isEmpty { ErrorNote(message:issue) { attempt = UUID() } }
                else if data == .null { ProgressView() }
                else if !data["configured"].yes { Text("Choose a Plex server on the PC.") }
                else {
                    if section == "health" {
                        Label("Plex responded in \(data["latencyMs"].text) ms",systemImage:"checkmark.circle.fill").foregroundStyle(Color.good)
                        if remote.tool("plex.sessions") != nil {
                            NavigationLink { StreamList() } label: { Label("Now playing and bandwidth",systemImage:"play.tv").rowStyle() }
                        }
                        Text("\(data.rows.count) libraries").font(.headline)
                    } else {
                        FindBox(text:$query,prompt:"Filter recent activity")
                        if data.rows.isEmpty { Text("No activity reported by Plex.") }
                    }
                    ForEach(Array(data.rows.filter { $0.matches(query,["series","title","type","year"]) }.enumerated()),id:\.offset) { _,row in
                        let field = section == "health" ? "scannedAt" : section == "recent" ? "addedAt" : "viewedAt"
                        let date = row[field].double
                        EntryCard(title:[row["series"].text,row["title"].text].summaryLine,subtitle:[row["type"].text.capitalized,row["year"].text].summaryLine) {
                            if date > 0 {
                                Text((section == "health" ? "Scanned " : "")+Date(timeIntervalSince1970:date).formatted(date:.abbreviated,time:.shortened))
                            }
                        }
                    }
                }
            }.insetStack()
        }.workspace("Plex activity").refreshable { attempt = UUID() }.task(id:attempt) {
            issue = ""
            do {
                let result = try await remote.run("plex.activity",["view":.string(section)])
                try Task.checkCancellation()
                data = result
            } catch { if !Task.isCancelled { issue = error.localizedDescription+" Check server access for this view." } }
        }
    }
}
