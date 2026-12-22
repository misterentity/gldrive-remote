import SwiftUI

struct RaceScreen:View {
    @Environment(Remote.self) private var remote
    @Environment(\.dismiss) private var dismiss
    let row:J
    @State private var speeds:[Double] = []
    @State private var detail = J.null
    @State private var issue = ""
    @State private var reload = UUID()
    @State private var page = "Sites"
    @State private var query = ""
    @State private var status = "All"
    @State private var receipt = J.null
    private var history:Bool { row["result"] != .null }
    var body:some View {
        let race = J.object(row.fields.merging(detail.fields) { _,new in new })
        let files = race["files"].array
        let active = race["activeTransfers"].array
        ScrollView {
            LazyVStack(alignment:.leading,spacing:11) {
                RaceCard(row:race)
                ReleaseLookup(row:race)
                if speeds.count > 1 && speeds.contains(where:{ $0 > 0 }) { SpeedGraph(points:speeds,caption:"Estimated transfer speed · 2 second samples") }
                if race["filesTotal"].double > 0 {
                    let count = race.first("filesComplete","filesDelivered")
                    VStack(alignment:.leading,spacing:10) {
                        Text("\(count) / \(race["filesTotal"].text) files").font(.headline.monospacedDigit())
                        Meter(fraction:(Double(count) ?? 0)/race["filesTotal"].double,tint:.signature)
                        if !active.isEmpty {
                            RaceTransportLine(active:active)
                        }
                    }.padding().panel(history ? "Delivered" : "Progress")
                }
                if !issue.isEmpty {
                    ErrorNote(message:issue) { reload = UUID() }
                    if remote.tool("spread.history") != nil { JumpLink(title:"Check race history",icon:"clock",route:.history) }
                } else if history {
                    if remote.tool("spread.start") != nil {
                        JumpLink(title:"Change sites and race again",icon:"slider.horizontal.3",route:.raceSetup(race.raceSeed))
                    }
                    ActionButton(title:"Race again",icon:"arrow.clockwise",tool:"spread.rerace",args:["historyId":row["id"]],context:row.releaseTitle) { receipt = $0 }
                    if receipt != .null { Text([receipt["state"].text.pretty,receipt["reason"].text].summaryLine).font(.footnote) }
                    RaceDestinations(race:race)
                } else if detail != .null || remote.tool("spread.detail") == nil {
                    TransferControls(family:"spread",row:race) { _,close in if close { dismiss() } else { reload = UUID() } }
                    Facets(labels:["Sites","Files","Moving"],choice:$page,counts:["Sites":race["sites"].array.count,"Files":files.count,"Moving":active.count])
                    switch page {
                    case "Files": fileRows(files)
                    case "Moving": movingRows(active)
                    default:
                        RaceDestinations(race:race)
                        ForEach(race["sites"].array,id:\.self) { site in
                            let failures = site["failureCount"].double
                            if failures > 0 || site["creditDenied"].yes || site["droppedForRace"].yes {
                                EntryCard(title:site["name"].text,subtitle:"Needs attention",tint:.warning) {
                                    Text([site["state"].text,site["backoffUntil"].text,site["creditDenied"].yes ? "Credit denied" : "",
                                          failures > 0 ? site["failureCount"].text+" failures" : ""].summaryLine)
                                }
                            }
                        }
                    }
                    ActionButton(title:"Reset retry counters",icon:"arrow.counterclockwise",tool:"spread.reset",args:["id":row["id"]],
                        context:row.releaseTitle+"\nTransfers and existing files stay in place.",success:"Reset requested")
                } else { ProgressView("Loading race…") }
                if remote.tool("release.trace") != nil {
                    JumpLink(title:"Release timeline",icon:"clock",route:.action("release.trace",["release":.string(row.releaseTitle)]))
                }
                if remote.tool("spread.sitebot_facts") != nil {
                    JumpLink(title:"Site reports",icon:"network",route:.action("spread.sitebot_facts",["releaseName":.string(row.releaseTitle)]))
                }
                if remote.tool("search.query") != nil {
                    JumpLink(title:"Find this release",icon:"magnifyingglass",route:.find(row.releaseTitle,"",""))
                }
                DisclosureGroup("Full race details") { Tree(value:race) }.padding(12).background(Color.sheet)
            }.insetStack()
        }.workspace(history ? "Race result" : "Live race").refreshable { reload = UUID() }
        .task(id:reload) {
            guard !history, remote.tool("spread.detail") != nil else { return }
            while !Task.isCancelled && remote.connected {
                do {
                    let result = try await remote.run("spread.detail",["id":row["id"]])
                    try Task.checkCancellation()
                    issue = ""; detail = result
                    let rate = result["activeTransfers"].array.reduce(0.0) { $0 + $1["speedBps"].double }
                    speeds = Array((speeds + [rate / 1048576]).suffix(60))
                    try await Task.sleep(for:.seconds(2))
                } catch {
                    if !Task.isCancelled { issue = error.localizedDescription; remote.refresh("races") }
                    return
                }
            }
        }
    }
    @ViewBuilder private func fileRows(_ files:[J]) -> some View {
        let states = Set(files.map { $0["status"].text }.filter { !$0.isEmpty }).sorted()
        let shown = files.filter { (status == "All" || $0["status"].text == status) && $0.matches(query,["name","status"]) }
        FindBox(text:$query,prompt:"Filter files")
        Facets(labels:["All"]+states,choice:$status)
        if shown.isEmpty { Text("No matching files.").foregroundStyle(Color.dim) }
        ForEach(shown,id:\.self) { file in
            EntryCard(title:file["name"].text,subtitle:[file["status"].text,file["size"].bytesLabel].summaryLine,
                      tint:file["failures"].double > 0 ? .warning : .signature) {
                ForEach(["inFlightTo","ownedBy","missingFrom","failedRoutes"],id:\.self) { key in
                    if !file[key].array.isEmpty { Text(key.pretty+" · "+file[key].array.map(\.text).joined(separator:", ")) }
                }
                if !file["skiplistAction"].text.isEmpty { Text(file["skiplistAction"].text) }
            }
        }
    }
    @ViewBuilder private func movingRows(_ rows:[J]) -> some View {
        if rows.isEmpty { Text("No transfers in flight.").foregroundStyle(Color.dim) }
        ForEach(rows,id:\.self) { item in
            EntryCard(title:item["fileName"].text,subtitle:item["sourceName"].text+" → "+item["destName"].text,tint:.signature) {
                if item["transport"].text == "Direct FXP" {
                    Label("Direct FXP",systemImage:"arrow.left.arrow.right").foregroundStyle(Color.good)
                }
                if item["transport"].text == "Direct FXP" && item["bytesTransferred"].double == 0 {
                    Text("Waiting for destination size · "+item["fileSize"].bytesLabel)
                } else {
                    Meter(fraction:item["progressPercent"].double/100,tint:.signature)
                Text(String(format:"%.1f%% · %.2f MiB/s",item["progressPercent"].double,item["speedBps"].double/1048576))
                }
            }
        }
    }
}
