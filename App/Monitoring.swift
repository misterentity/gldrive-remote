import SwiftUI

struct DashboardChoices:View {
    @AppStorage("dashboard.hidden") private var hidden = ""
    private let names = ["Summary","Shortcuts","Bandwidth","Transfers","Races","Sites","Reports","Recent activity"]
    var body:some View {
        Form {
            Section("Cards") {
                ForEach(names,id:\.self) { name in
                    Toggle(name,isOn:Binding(get:{ !hidden.split(separator:",").contains(Substring(name)) },set:{ enabled in
                        var off = Set(hidden.split(separator:",").map(String.init))
                        if enabled { off.remove(name) } else { off.insert(name) }
                        hidden = off.sorted().joined(separator:",")
                    }))
                }
            }
            Button("Show all cards") { hidden = "" }
        }.navigationTitle("Customize overview")
    }
}

struct RecentActivity:View {
    @Environment(Remote.self) var remote
    var body:some View {
        let entries = (remote.cache["downloads.list"]?.rows ?? []).sorted {
            $0.first("completedAt","startedAt","queuedAt") > $1.first("completedAt","startedAt","queuedAt")
        }
        if !entries.isEmpty {
            VStack(alignment:.leading,spacing:10) {
                ForEach(Array(entries.prefix(3)),id:\.self) { row in
                    NavigationLink(value:Route.detail("downloads",row)) {
                        HStack {
                            Image(systemName:row["status"].text == "Failed" ? "exclamationmark.triangle" : "arrow.down.circle")
                            VStack(alignment:.leading) {
                                Text(row.releaseTitle).lineLimit(1).font(.subheadline.bold()).foregroundStyle(Color.ink)
                                Text([row["status"].text,row["serverName"].text,row.first("completedAt","startedAt","queuedAt").shortDate].summaryLine)
                                    .foregroundStyle(Color.dim).font(.caption)
                            }
                            Spacer()
                            Image(systemName:"chevron.right")
                        }
                    }
                }
            }.padding(12).panel("Recent activity")
        }
    }
}

struct TransferRate:View {
    @Environment(Remote.self) var remote
    let row:J
    let chart:Bool
    var body:some View {
        let key = row["serverId"].text+"/"+row["id"].text
        let points = remote.samples[key] ?? []
        if row["status"].text == "Downloading",!points.isEmpty {
            let rate = points.suffix(5).reduce(0,+)/Double(min(points.count,5))
            let remaining = row["totalBytes"].double-row["downloadedBytes"].double
            VStack(alignment:.leading) {
                HStack {
                    Text(String(format:"%.1f MiB/s",rate))
                    Spacer()
                    if rate > 0.001 && remaining > 0 {
                        Text("About "+Duration.seconds(remaining/1048576/rate).formatted(.units(allowed:[.hours,.minutes,.seconds],width:.abbreviated,maximumUnitCount:2))+" left")
                    } else { Text("Estimating…") }
                }.font(.caption.bold().monospacedDigit()).foregroundStyle(Color.live)
                if chart && points.count > 1 { SpeedGraph(points:points,caption:"This download · recent samples") }
            }.padding(.horizontal,12).padding(.bottom,10)
        } else if row["status"].text == "Extracting" {
            Label("Extracting on PC",systemImage:"archivebox").font(.footnote).foregroundStyle(Color.signature).padding(10)
        }
    }
}

struct RaceHealth:View {
    let sites:[J]
    var body:some View {
        let targets = sites.filter { !$0["isSource"].yes }
        let unfinished = targets.filter { !$0["isComplete"].yes }
        let active = unfinished.filter { !$0["droppedForRace"].yes && !$0["creditDenied"].yes }
        let lag = active.filter { $0["filesTotal"].double > $0["filesOwned"].double }
            .max { ($0["filesTotal"].double-$0["filesOwned"].double) < ($1["filesTotal"].double-$1["filesOwned"].double) }
        if !targets.isEmpty {
            Text("\(targets.count-unfinished.count) of \(targets.count) destinations complete").font(.headline)
            if let lag {
                let gap = Int(lag["filesTotal"].double-lag["filesOwned"].double)
                Label("\(lag["name"].text) · \(gap) files remaining",systemImage:"hourglass").font(.subheadline)
                if lag["speedBps"].double <= 0 {
                    Text("No movement in the latest sample. Check available sources and site slots.").foregroundStyle(Color.warning).font(.caption)
                }
            }
            if active.count < unfinished.count {
                Text("\(unfinished.count-active.count) dropped or blocked by credit limits").foregroundStyle(Color.warning).font(.caption)
            }
        }
    }
}

struct DownloadWindow:View {
    @Environment(Remote.self) var remote
    @State private var value = J.null
    @State private var enabled = false
    @State private var start = 0
    @State private var end = 6
    @State private var issue = ""
    private func hour(_ h:Int)->String { String(format:"%02d:00",h) }
    var body:some View {
        Form {
            if !issue.isEmpty { ErrorNote(message:issue) { Task { await load() } } }
            if value != .null {
                Section("PC download schedule") {
                    Toggle("Use a daily window",isOn:$enabled)
                    if enabled {
                        Picker("Start",selection:$start) { ForEach(0..<24,id:\.self) { Text(hour($0)) } }
                        Picker("End",selection:$end) { ForEach(0..<24,id:\.self) { Text(hour($0)) } }
                        Text(start == end ? "Choose different hours." : start > end ? "Ends the next day." : "Ends the same day.").foregroundStyle(Color.dim)
                    }
                    Text("The PC’s local time controls when queued downloads can start. Active work can finish. This setting applies to all sites.").font(.footnote)
                }
                let changes:[J] = [patch("scheduleEnabled",.flag(enabled)),patch("scheduleStartHour",.number(Decimal(start))),patch("scheduleEndHour",.number(Decimal(end)))]
                ActionButton(title:"Save schedule",icon:"clock",tool:"config_patch",
                             args:["expectedRevision":value["revision"],"operations":.list(changes)],
                             context:enabled ? "All sites · \(hour(start)) to \(hour(end)) PC time" : "Allow downloads at any hour") { _ in
                    Task { await load() }
                }.disabled(enabled && start == end)
            } else if issue.isEmpty { ProgressView() }
        }.navigationTitle("Schedule").task { await load() }
    }
    private func patch(_ name:String,_ setting:J)->J {
        .object(["op":.string("replace"),"path":.string("/downloads/"+name),"value":setting])
    }
    private func load() async {
        do {
            let config = try await remote.run("config_get",["pointer":.string("/downloads")])
            guard let first = Int(config["value"]["scheduleStartHour"].text),let last = Int(config["value"]["scheduleEndHour"].text),
                  !config["revision"].text.isEmpty else { throw Problem("This PC does not expose a download schedule.") }
            start = first; end = last; enabled = config["value"]["scheduleEnabled"].yes; value = config; issue = ""
        } catch { issue = error.localizedDescription }
    }
}
