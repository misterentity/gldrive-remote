import SwiftUI

struct SeasonScreen:View {
    @Environment(Remote.self) var remote
    let id:String
    let title:String
    @State private var episodes:[J] = []
    @State private var selected = ""
    @State private var filter = "All"
    @State private var error = ""
    @State private var working = false
    @State private var plan = J.null
    @State private var planError = ""
    @State private var planning = false
    @State private var receipt = ""
    private var options:[String] {
        Set(episodes.map { $0["season"].text }).sorted { (Int($0) ?? 0) > (Int($1) ?? 0) }
    }
    private var args:[String:J] { ["itemId":.string(id),"season":.number(Decimal(Int(selected) ?? 0))] }
    var body:some View {
        let season = episodes.filter { $0["season"].text == selected }
        let rows = season.filter { filter == "All" || $0["state"].text.pretty == filter }
        ScrollView {
            LazyVStack(alignment:.leading,spacing:10) {
                Text(title).font(.headline)
                if working { ProgressView("Loading episodes…") }
                if !error.isEmpty { ErrorNote(message:error) { remote.refresh("wishlist") } }
                if episodes.isEmpty && !working && error.isEmpty {
                    EmptyNote(title:"No episode inventory",icon:"tv",note:"Check the TVMaze ID and episode monitoring settings for this show.")
                } else if !episodes.isEmpty {
                    HStack {
                        Picker("Season",selection:$selected) {
                            ForEach(options,id:\.self) { Text("Season "+$0).tag($0) }
                        }
                        Spacer()
                        Text("\(season.filter { $0["state"].text == "Owned" }.count) of \(season.count) owned").font(.footnote)
                    }
                    let owned = season.filter { $0["state"].text == "Owned" }.count
                    let missing = season.filter { $0["state"].text == "Missing" }.count
                    Meter(fraction:Double(owned)/Double(max(1,season.count)),tint:.good)
                    if missing > 0 {
                        Button("Show \(missing) missing in season \(selected)") { filter = "Missing" }.font(.subheadline.bold())
                    }
                    DisclosureGroup("All seasons") {
                        ForEach(options,id:\.self) { number in
                            let entries = episodes.filter { $0["season"].text == number }
                            let count = entries.filter { $0["state"].text == "Missing" }.count
                            Button { selected = number } label: {
                                HStack {
                                    Text("Season "+number)
                                    Spacer()
                                    Text("\(count) missing · \(entries.count) total").foregroundStyle(Color.dim)
                                    Image(systemName:"chevron.right")
                                }.frame(minHeight:42)
                            }
                        }
                    }.font(.subheadline).padding(12).background(Color.sheet,in:.rect(cornerRadius:10))
                    Facets(labels:["All","Missing","On Site","Downloading","Owned","Not Aired"],choice:$filter)
                    if remote.tool("wishlist.season_plan") != nil && (Int(selected) ?? 0) > 0 {
                        if planning { ProgressView("Checking cached releases…") }
                        if !planError.isEmpty { Text(planError).foregroundStyle(Color.failure) }
                        if !receipt.isEmpty { Text(receipt).font(.footnote.bold()) }
                        if plan != .null && plan["season"].text == selected {
                            VStack(alignment:.leading,spacing:10) {
                                Text(plan["reason"].text).font(.footnote)
                                ForEach(plan["releases"].array,id:\.self) { hit in
                                    Text(hit.releaseTitle+" · "+remote.siteName(hit["serverId"].text)).font(.caption)
                                }
                                if plan["ready"].yes {
                                    ActionButton(title:"Queue missing episodes",icon:"arrow.down.circle",tool:"wishlist.season_pull",
                                        args:args,context:"\(title) · Season \(selected)\nThe PC will recheck gaps before adding downloads.",
                                        success:"Season checked") { result in
                                        receipt = "\(result["admitted"].text) releases queued. "+result["plan"]["reason"].text
                                        plan = .null
                                    }
                                }
                            }.padding(12).panel("Season plan")
                        }
                    }
                    ForEach(rows,id:\.self) { row in
                        let code = String(format:"S%02dE%02d",Int(selected) ?? 0,Int(row["number"].text) ?? 0)
                        EntryCard(title:code+"  "+row["name"].text,subtitle:[row["airDate"].text,row["monitored"].yes ? "Monitored" : ""].summaryLine) {
                            HStack {
                                StatusTag(text:row["state"].text.pretty,tint:row["state"].text == "Owned" ? .good : .live)
                                Spacer()
                                if remote.tool("search.query") != nil {
                                    NavigationLink(value:Route.find(title+" "+code,"",id)) { Label("Find",systemImage:"magnifyingglass").foregroundStyle(Color.live) }
                                }
                            }
                            if !row["siteIds"].array.isEmpty { Text(row["siteIds"].array.map { remote.siteName($0.text) }.summaryLine) }
                        }
                    }
                    if rows.isEmpty { Text("No matching episodes in this season.").foregroundStyle(Color.dim) }
                }
            }.insetStack()
        }.workspace("Episodes").task(id:remote.revision["wishlist"]) { await load() }
            .refreshable { await load() }
            .onChange(of:selected) { _,_ in receipt = ""; filter = "All" }
            .task(id:selected+"-"+String(remote.revision["wishlist"] ?? 0)) { await loadPlan() }
    }
    private func load() async {
        working = true; error = ""
        defer { working = false }
        do {
            let result = try await remote.run("wishlist.series",["itemId":.string(id)])
            try Task.checkCancellation()
            episodes = result["episodes"].array
            if !options.contains(selected) { selected = options.first ?? "" }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    private func loadPlan() async {
        plan = .null; planError = ""
        guard (Int(selected) ?? 0) > 0,remote.tool("wishlist.season_plan") != nil else { return }
        planning = true
        defer { if !Task.isCancelled { planning = false } }
        do {
            let result = try await remote.run("wishlist.season_plan",args)
            try Task.checkCancellation()
            plan = result
        } catch { if !Task.isCancelled { planError = error.localizedDescription } }
    }
}
