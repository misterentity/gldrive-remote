import SwiftUI

struct RaceBoard:View {
    @Environment(Remote.self) private var remote
    let readOnly:Bool
    @State private var mode = "All"
    @State private var text = ""
    @State private var site = ""
    var body:some View {
        let spread = remote.spreadState
        let jobs = spread["jobs"].array
        let waits = spread["queued"].array.map { $0.withWait(spread) }
        let matching = jobs.filter { $0.matches(text,["releaseName","state","section"]) }
        let queued = waits.filter { row in
            (site.isEmpty || row["serverIds"].array.contains(.string(site))) &&
            (row.matches(text,["releaseName","section","waitReason"]) ||
             (!text.isEmpty && row.waitSummary.localizedCaseInsensitiveContains(text)))
        }
        VStack(alignment:.leading,spacing:10) {
            if !readOnly {
                HStack {
                    if remote.tool("spread.start") != nil {
                        NavigationLink(value:Route.raceSetup([:])) { Label("New race",systemImage:"plus") }.buttonStyle(.borderedProminent).tint(Color.liveFill).foregroundStyle(.white)
                    }
                    Spacer()
                    if remote.tool("spread.history") != nil {
                        NavigationLink(value:Route.history) { Label("History",systemImage:"clock") }.buttonStyle(.bordered)
                    }
                }
            }
            FindBox(text:$text,prompt:"Release, section or wait reason")
            Facets(labels:["All","Active","Queue"],choice:$mode,
                   counts:["All":jobs.count+waits.count,"Active":jobs.count,"Queue":waits.count])
            if mode != "Queue" && !matching.isEmpty {
                Text("Active races").micro().foregroundStyle(Color.dim)
                CardGrid {
                    ForEach(matching,id:\.self) { row in
                        NavigationLink(value:Route.detail("spread",row)) { RaceCard(row:row) }.buttonStyle(.plain)
                    }
                }
            }
            if mode != "Active" && (!waits.isEmpty || !site.isEmpty) {
                HStack {
                    if !readOnly && remote.tool("spread.queue_batch") != nil && !queued.isEmpty {
                        NavigationLink { RaceBatch(rows:queued) } label: { Label("Select",systemImage:"checkmark.circle") }
                    }
                    Text("Waiting · \(queued.count)").micro().foregroundStyle(Color.dim)
                    Spacer()
                    SiteMenu(selection:$site)
                }
                CardGrid {
                    ForEach(queued,id:\.self) { row in
                        NavigationLink(value:Route.detail("spread",row)) { RaceCard(row:row) }.buttonStyle(.plain)
                    }
                }
            }
            if (mode == "Queue" || matching.isEmpty) && (mode == "Active" || queued.isEmpty) {
                EmptyNote(title:jobs.isEmpty && waits.isEmpty ? "No races running" : "Nothing here",
                          icon:"arrow.left.arrow.right",note:readOnly ? "Showing saved activity." : "Check history, change filters or start a race from a search result.")
            }
            if !readOnly && remote.tool("spread.report") != nil {
                JumpLink(title:"Race statistics",icon:"chart.bar",route:.action("spread.report"))
            }
        }.task {
            while !Task.isCancelled && remote.connected {
                do { try await Task.sleep(for:.seconds(8)) } catch { return }
                remote.refresh("races")
            }
        }
    }
}
struct RaceCard:View {
    @Environment(Remote.self) var remote
    let row:J
    var body:some View {
        let queued = row["requestId"] != .null || (row["state"] == .null && row["result"] == .null)
        let tint:Color = queued ? .warning : row["cleanComplete"].yes ? .good : .signature
        EntryCard(title:row.releaseTitle,subtitle:[row["section"].text,queued ? (row["cleanupOnly"].yes ? "Cleanup only" : "Waiting") : row.first("result","state"),
                row.first("queuedAtUtc","startedAt").shortDate].summaryLine,tint:tint) {
            if queued {
                if !row.waitSummary.isEmpty { Text(row.waitSummary).foregroundStyle(Color.warning) }
                Text(row["serverIds"].array.map { remote.siteName($0.text) }.summaryLine)
            } else {
                HStack {
                    Text([row["siteNames"].text,row["bytesTransferred"].bytesLabel,
                          row["score"].text.isEmpty ? "" : "Score "+row["score"].text].summaryLine)
                    Spacer(); Image(systemName:"chevron.right")
                }
            }
        }
    }
}
struct RaceHistory:View {
    @Environment(Remote.self) var remote
    @State private var rows:[J] = []
    @State private var total = 0
    @State private var query = ""
    @State private var filter = "All"
    @State private var loading = false
    @State private var error = ""
    var body:some View {
        let selected = rows.filter { (filter == "All" || (filter == "Clean" ? $0["cleanComplete"].yes : !$0["cleanComplete"].yes)) && $0.matches(query,["releaseName","section","result","siteNames","stopReason"]) }
        ScrollView {
            LazyVStack(alignment:.leading,spacing:10) {
                FindBox(text:$query,prompt:"Find in loaded races")
                Facets(labels:["All","Clean","Other outcomes"],choice:$filter)
                Text("\(selected.count) matching · \(rows.count) of \(total) loaded").font(.caption).foregroundStyle(Color.dim)
                ForEach(selected,id:\.self) { item in
                    NavigationLink(value:Route.racesLive(item)) { RaceCard(row:item) }.buttonStyle(.plain)
                }
                if !error.isEmpty { ErrorNote(message:error) { Task { await load(rows.isEmpty) } } }
                if loading { ProgressView("Loading history…") }
                else if rows.count < total { Button("Load older races") { Task { await load(false) } }.buttonStyle(.bordered) }
                else if selected.isEmpty { EmptyNote(title:"No races found",icon:"clock",note:"Check the filters or pull to refresh.") }
            }.insetStack()
        }.workspace("Race history").task { if rows.isEmpty { await load(true) } }.refreshable { await load(true) }
    }
    private func load(_ reset:Bool) async {
        guard !loading else { return }
        loading = true; error = ""
        defer { loading = false }
        do {
            let page = try await remote.run("spread.history",["offset":.number(Decimal(reset ? 0 : rows.count)),"limit":.number(60)])
            var seen = Set<String>()
            rows = ((reset ? [] : rows) + page.rows).filter { seen.insert($0["id"].text).inserted }
            total = page.rows.isEmpty ? rows.count : Int(page["total"].text) ?? rows.count
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
struct QueuedRace:View {
    @Environment(Remote.self) var remote
    @Environment(\.dismiss) var dismiss
    let row:J
    @State private var edit = false
    var body:some View {
        let spread = remote.spreadState
        let queued = spread["queued"].array.first { $0["requestId"] == row["requestId"] }
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                if let queued {
                    let current = queued.withWait(spread)
                    let members = current["serverIds"].array.map(\.text)
                    let source = current["knownSourceServerId"].text
                    RaceCard(row:current)
                    VStack(alignment:.leading,spacing:9) {
                        if !source.isEmpty { LabeledContent("Source",value:remote.siteName(source)) }
                        if !current["knownSourcePath"].text.isEmpty { Text(current["knownSourcePath"].text).textSelection(.enabled) }
                        if current["expectedBytes"].double > 0 { LabeledContent("Size",value:current["expectedBytes"].bytesLabel) }
                        if current["predictedSeconds"].double > 0 { LabeledContent("Predicted time",value:Duration.seconds(current["predictedSeconds"].double).formatted(.time(pattern:.minuteSecond))) }
                        if !current["waiting"]["nextCheckAtUtc"].text.isEmpty { LabeledContent("Next check",value:current["waiting"]["nextCheckAtUtc"].text.shortDate) }
                        Text(current["waiting"]["description"].text.isEmpty ? "The PC schedules this race automatically." : current["waiting"]["description"].text).foregroundStyle(Color.dim)
                    }.font(.subheadline).padding(12).panel("Queue details")
                    if !remote.staleFeeds.contains("spread.status") {
                        if remote.tool("spread.schedule") != nil && !current["cleanupOnly"].yes {
                            StartLater(tool:"spread.schedule",args:["requestId":current["requestId"]],current:current["nextProbeAtUtc"].text)
                        }
                        if remote.tool("spread.queue_site") != nil {
                            DisclosureGroup("Edit participating sites",isExpanded:$edit) {
                                ForEach(Array(Set(members + remote.raceIDs)).sorted(),id:\.self) { id in
                                    let member = members.contains(id)
                                    let label = remote.siteName(id)
                                    if id == source {
                                        Label(label+" · source",systemImage:"lock").frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,10)
                                    } else {
                                        ActionButton(title:(member ? "Remove " : "Add ")+label,
                                            icon:member ? "minus.circle" : "plus.circle",tool:"spread.queue_site",
                                            args:["section":current["section"],"releaseName":current["releaseName"],"serverId":.string(id),"add":.flag(!member)],
                                            context:current.releaseTitle+"\n"+label,destructive:member)
                                            .disabled(member && members.count <= 2)
                                    }
                                }
                                Text("Keep at least two sites. The source and sites with partial files must stay in the race.").font(.footnote).foregroundStyle(Color.dim)
                            }.padding(12).background(Color.sheet,in:.rect(cornerRadius:8))
                        }
                        TransferControls(family:"spread",row:current) { _,close in if close { dismiss() } }
                    }
                    ReleaseLookup(row:current)
                    if remote.tool("release.trace") != nil { JumpLink(title:"Release timeline",icon:"clock",route:.action("release.trace",["release":current["releaseName"]])) }
                } else if let live = spread["jobs"].array.first(where:{ $0["releaseName"] == row["releaseName"] && $0["section"] == row["section"] }) {
                    JumpLink(title:"Race started · view progress",icon:"play.circle",route:.racesLive(live))
                } else {
                    EmptyNote(title:"No longer queued",icon:"checkmark.circle",note:row.releaseTitle)
                    if remote.tool("spread.history") != nil { JumpLink(title:"Race history",icon:"clock",route:.history) }
                }
            }.insetStack()
        }.workspace("Queued race").refreshable { remote.refresh("races") }
        .task {
            while remote.connected && !Task.isCancelled {
                remote.refresh("races")
                do { try await Task.sleep(for:.seconds(6)) } catch { return }
            }
        }
    }
}
struct RaceSetup:View {
    @Environment(Remote.self) var remote
    @State private var draft:RaceDraft
    @State private var receipt = J.null
    init(seed:[String:J]) { _draft = State(initialValue:RaceDraft(seed)) }
    var body:some View {
        let ids = remote.raceIDs
        let warning = draft.problem(connected:Set(ids))
        let sites = draft.automatic ? "Eligible connected sites" : draft.participants.sorted().map { remote.siteName($0) }.summaryLine
        Form {
            if receipt != .null {
                Section("PC response") {
                    Text(receipt["state"].text.pretty).font(.headline)
                    if let place = Int(receipt["queuePosition"].text) { Text("Queue position \(place)") }
                    if !receipt["reason"].text.isEmpty { Text(receipt["reason"].text) }
                    if receipt["retryAfterSeconds"] != .null { Text("Try again in \(receipt["retryAfterSeconds"].text) seconds.") }
                    if let job = remote.spreadState["jobs"].array.first(where:{ $0["id"] == receipt["id"] }) {
                        NavigationLink("View live race",value:Route.racesLive(job))
                    } else if let queued = remote.spreadState["queued"].array.first(where:{ $0["releaseName"] == receipt["releaseName"] && $0["section"] == receipt["section"] }) {
                        NavigationLink("View in queue",value:Route.raceQueue(queued))
                    }
                    Button("Edit request") { receipt = .null }
                }
            } else {
                Section("Release") {
                    VStack(alignment:.leading) {
                        Text("Release folder").font(.caption).foregroundStyle(Color.dim)
                        TextField("Release folder",text:$draft.name,axis:.vertical).autocorrectionDisabled().textInputAutocapitalization(.never)
                    }
                    ChoiceButton(kind:"sections",value:$draft.section,site:draft.source,title:"Choose a section")
                    ChoiceButton(kind:"releases",value:$draft.name,site:draft.source,title:"Choose a recent release")
                    LabeledContent("Section") { TextField("TV, MOVIES…",text:$draft.section).autocorrectionDisabled().textInputAutocapitalization(.characters).multilineTextAlignment(.trailing) }
                    if remote.tool("search.query") != nil && draft.source.isEmpty {
                        NavigationLink("Choose from site search",value:Route.find(draft.name,"",""))
                    }
                }
                Section("Source") {
                    Picker("Source site",selection:$draft.source) {
                        Text("Discover automatically").tag("")
                        ForEach(Array(Set(ids+[draft.source])).filter { !$0.isEmpty }.sorted(),id:\.self) { Text(remote.siteName($0)).tag($0) }
                    }.onChange(of:draft.source) { _,value in
                        draft.path = ""
                        if !value.isEmpty { draft.participants.insert(value) }
                    }
                    if !draft.source.isEmpty {
                        VStack(alignment:.leading) {
                            Text("Source folder").font(.caption).foregroundStyle(Color.dim)
                            ChoiceButton(kind:"siteFolder",value:$draft.path,site:draft.source,title:"Browse source folders") { picked in
                                if let name = ChoiceRules.leaf(picked.value) { draft.name = name }
                                let site = draft.source, previous = draft.section
                                Task {
                                    guard remote.tool("config_get") != nil,
                                          let config = try? await remote.run("config_get")["value"],
                                          draft.path == picked.value, draft.source == site, draft.section == previous,
                                          let section = ChoiceRules.suggestedSection(picked.value,config:config,site:site) else { return }
                                    draft.section = section
                                }
                            }
                            TextField("Optional /path/to/release",text:$draft.path,axis:.vertical).textInputAutocapitalization(.never).autocorrectionDisabled()
                        }
                    }
                }
                Section("Participants · \(ids.count) connected") {
                    Toggle("Use eligible sites automatically",isOn:$draft.automatic)
                    if !draft.automatic {
                        ForEach(ids,id:\.self) { id in
                            Toggle(remote.siteName(id),isOn:Binding(get:{ draft.participants.contains(id) },set:{ on in
                                if on { draft.participants.insert(id) } else { draft.participants.remove(id) }
                            })).disabled(id == draft.source)
                        }
                    }
                }
                Section {
                    if let warning { Text(warning).font(.footnote).foregroundStyle(Color.warning) }
                    ActionButton(title:"Start race",icon:"play.fill",tool:"spread.start",args:draft.arguments,
                        context:[draft.name,draft.section,sites].joined(separator:"\n")) { receipt = $0 }
                        .disabled(warning != nil || remote.staleFeeds.contains("spread.status"))
                }
            }
        }.navigationTitle("Set up race").navigationBarTitleDisplayMode(.inline)
            .task { remote.refresh("races") }
            .onChange(of:ids) { _,ids in draft.participants.formIntersection(ids); if !draft.source.isEmpty { draft.participants.insert(draft.source) } }
    }
}
