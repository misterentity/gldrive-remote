import SwiftUI

struct StartLater:View {
    let tool:String
    let args:[String:J]
    let current:String
    @State private var date = Date.now.addingTimeInterval(3600)
    private var create:Bool { tool == "downloads.enqueue" }
    var body:some View {
        DisclosureGroup(create ? "Queue for later" : "Start time") {
            VStack(alignment:.leading,spacing:10) {
                if let time = J.string(current).instant, time > .now {
                    Text("Earliest start \(time.formatted())")
                }
                Text(tool == "spread.schedule" ? "Waiting races only. Existing holds and expiry still apply." : "The PC will start when eligible and a slot is free.").font(.footnote).foregroundStyle(Color.dim)
                DatePicker("Start after",selection:$date,in:Date.now...Date.now.addingTimeInterval(2591900)).labelsHidden()
                ActionButton(title:create ? "Schedule download" : "Set start time",icon:"calendar.badge.clock",tool:tool,
                    args:args.merging([create ? "notBeforeUtc" : "when":.string(date.ISO8601Format())]) { _,new in new },
                    context:[args["releaseName"]?.text ?? "",args["path"]?.text ?? "",date.formatted()].summaryLine)
                if !create && !current.isEmpty {
                    ActionButton(title:"Clear start time",icon:"clock.arrow.circlepath",tool:tool,args:args.merging(["when":.string("")]) { _,new in new },context:"Allow the PC to process this item as soon as it is eligible.")
                }
            }.padding(.vertical,6)
        }.rowStyle()
    }
}

struct DownloadJourney:View {
    @Environment(Remote.self) var remote
    let item:J
    @State private var inspect = false
    var body:some View {
        if item["status"].text == "Queued" && remote.tool("downloads.schedule") != nil {
            StartLater(tool:"downloads.schedule",args:["serverId":item["serverId"],"id":item["id"]],current:item["notBeforeUtc"].text)
        }
        EntryCard(title:"Transfer history",subtitle:item["status"].text) {
            ForEach(["queuedAt","notBeforeUtc","startedAt","transferFinishedUtc","verificationFinishedUtc","extractionStartedUtc","extractionFinishedUtc","completedAt"],id:\.self) { key in
                if let when = item[key].instant {
                    HStack {
                        Label(stage(key),systemImage:when > .now ? "clock" : "checkmark.circle")
                        Spacer()
                        Text(when.formatted(date:.abbreviated,time:.shortened)).monospacedDigit()
                    }
                }
            }
            if !item.releaseTitle.isEmpty {
                Toggle("Check library and Plex",isOn:$inspect)
                if inspect {
                    if remote.tool("library.lookup") != nil {
                        DeskRead(name:"library.lookup",args:["releaseName":.string(item.releaseTitle)]) { info in
                            Text("Indexed matches · \(info["comparison"]["matches"].array.count)")
                            if let date = info["refreshedAtUtc"].instant { Text("Index updated \(date.formatted())") }
                        }
                    }
                    if remote.tool("plex.find_titles") != nil {
                        DeskRead(name:"plex.find_titles",args:["query":item.mediaHint["title"]]) { info in
                            Text(info["configured"].yes ? "Plex title matches · \(info["items"].array.count)" : "Plex not configured")
                            ForEach(info["items"].array.prefix(4),id:\.self) { row in Text([row["title"].text,row["year"].text].summaryLine) }
                        }
                    }
                    JumpLink(title:"Library and import tools",icon:"books.vertical",route:.group("Library"))
                }
            }
        }
    }
    private func stage(_ key:String)->String {
        ["queuedAt":"Queued","notBeforeUtc":"Earliest start","startedAt":"Started","transferFinishedUtc":"Transferred","verificationFinishedUtc":"Verification finished","extractionStartedUtc":"Extraction started","extractionFinishedUtc":"Extraction finished","completedAt":"Ended"][key] ?? key
    }
}
struct OperationsCentre:View {
    @Environment(Remote.self) var remote
    let page:String
    @State private var revision = 0
    @State private var selected = ""
    private var downloads:[J] { remote.cache["downloads.list"]?.rows ?? [] }
    var body:some View {
        if page == "tasks" {
            Text("Recent jobs for this pairing. Submitted PC work can continue after disconnect. Job records expire after 30 minutes or when GlDrive exits.").font(.footnote)
            Button("Refresh jobs",systemImage:"arrow.clockwise") { revision += 1 }
            DeskRead(name:"app.jobs",revision:revision) { value in
                let jobs = value["jobs"].array
                if jobs.isEmpty { EmptyNote(title:"No recent jobs",icon:"checklist",note:"Transfers and races have separate queues.") }
                ForEach(jobs,id:\.self) { job in
                    EntryCard(title:job["name"].text,subtitle:[job["status"].text,job["createdAt"].text.shortDate].summaryLine) {
                        let id = job["jobId"].text
                        Button(selected == id ? "Hide details" : "Check latest status") { selected = selected == id ? "" : id }
                        if selected == id {
                            DeskRead(name:"app.jobs_get",args:["jobId":job["jobId"]],revision:revision) { current in
                                Text(current["status"].text)
                                if ["running","pending","queued"].contains(current["status"].text.lowercased()) {
                                    ActionButton(title:"Request cancellation",icon:"stop.circle",tool:"app.jobs_cancel",args:["jobId":job["jobId"]],context:job["name"].text,destructive:true) { _ in revision += 1 }
                                }
                            }
                        }
                    }
                }
            }
            JumpLink(title:"Download queue",icon:"arrow.down.circle",route:.group("Downloads"))
            JumpLink(title:"Race history",icon:"arrow.left.arrow.right",route:.history)
        } else if page == "briefing" {
            Text(Date.now.formatted(date:.complete,time:.omitted)).font(.headline)
            DeskRead(name:"alerts.digest") { result in
                EntryCard(title:"Last 24 hours",subtitle:"PC alert digest") {
                    Text(result["text"].text.isEmpty ? "No alerts reported." : result["text"].text).textSelection(.enabled)
                }
            }
            let recent = downloads.filter { ($0["completedAt"].instant ?? .distantPast) > Date.now.addingTimeInterval(-86400) }
            EntryCard(title:"Recent transfers",subtitle:"Last 24 hours in the current list") {
                Text("\(recent.filter { $0["status"].text == "Completed" }.count) completed · \(recent.filter { $0["status"].text == "Failed" }.count) failed")
                ForEach(recent.prefix(6),id:\.self) { row in JumpLink(title:row.releaseTitle,icon:"arrow.down.circle",route:.detail("downloads",row)) }
            }
            if let free = remote.cache["app.status"]?["freeBytes"],free.double > 0 {
                JumpLink(title:free.bytesLabel+" free on PC",icon:"externaldrive",route:.station("storage"))
            }
            JumpLink(title:"Review issues",icon:"wrench.and.screwdriver",route:.station("recovery"))
            JumpLink(title:"Release notifications",icon:"bell",route:.feed)
            JumpLink(title:"Coming up",icon:"calendar",route:.upcoming)
        } else {
            let failed = downloads.filter { ["Failed","Incomplete","Stalled"].contains($0["status"].text) || $0["requiresContentApproval"].yes }
            let offline = remote.sites.filter { ["Offline","Held"].contains($0.siteState) }
            JumpLink(title:"Alerts and problems",icon:"exclamationmark.triangle",route:.group("Alerts & problems"))
            Text("Transfers needing review · \(failed.count)").font(.headline)
            ForEach(failed,id:\.self) { row in
                JumpLink(title:row.releaseTitle+" · "+row["status"].text,icon:"arrow.clockwise",route:.detail("downloads",row))
            }
            Text("Servers · \(offline.count) offline or held").font(.headline)
            ForEach(offline,id:\.self) { row in
                EntryCard(title:row["name"].text,subtitle:row.siteState,tint:.warning) {
                    JumpLink(title:"Diagnose server",icon:"server.rack",route:.detail("servers",row))
                    ActionButton(title:"Remount",icon:"arrow.triangle.2.circlepath",tool:"servers.remount",args:["serverId":row["id"]],context:"Restart live services on \(row["name"].text). Active transfers may be interrupted.",destructive:true)
                }
            }
            if remote.tool("spread.history") != nil {
                DeskRead(name:"spread.history",args:["limit":.number(60)]) { data in
                    let rows = data.rows.filter { row in
                        let state = row.first("result","state","status").lowercased()
                        return ["fail","partial","incomplete","error","timeout","abort"].contains { state.contains($0) }
                    }
                    Text("Recent race issues · \(rows.count)").font(.headline)
                    ForEach(rows,id:\.self) { row in
                        JumpLink(title:row.releaseTitle+" · "+row.first("result","state"),icon:"arrow.left.arrow.right",route:.detail("spread",row))
                    }
                }
                JumpLink(title:"All race results",icon:"clock",route:.history)
            }
            if remote.tool("logs_tail") != nil { JumpLink(title:"Open live console",icon:"terminal",route:.station("console")) }
        }
    }
}

struct LiveConsole:View {
    @Environment(Remote.self) var remote
    @State private var query = ""
    @State private var level = "Warning"
    @State private var live = true
    @State private var rows:[J] = []
    @State private var note = ""
    @State private var time:Date?
    var body:some View {
        FindBox(text:$query,prompt:"Search recent redacted entries")
        Picker("Minimum severity",selection:$level) {
            ForEach(["Information","Warning","Error","Fatal"],id:\.self) { Text($0).tag($0) }
        }.pickerStyle(.segmented)
        Toggle("Live · every 5 seconds",isOn:$live)
            .task(id:level+String(live)+String(remote.connected)) {
                while remote.connected && !Task.isCancelled {
                    do {
                        let data = try await remote.run("logs_tail",["minimumLevel":.string(level),"limit":.number(120)])
                        guard !Task.isCancelled else { return }
                        guard data["redacted"].yes else { throw Problem("Log redaction unavailable.") }
                        rows = data["rows"].array; note = ""; time = .now
                    } catch { if !Task.isCancelled { note = error.localizedDescription }; return }
                    guard live else { return }
                    try? await Task.sleep(for:.seconds(5))
                }
            }
        if let time { Text("Updated "+time.formatted(date:.omitted,time:.standard)).font(.caption) }
        if !note.isEmpty { Text(note).foregroundStyle(Color.warning) }
        let matches = rows.filter { $0.matches(query,["text","component","template","correlation"]) }.sorted { $0["time"].text > $1["time"].text }
        if matches.isEmpty && time != nil { Text("No matching entries.") }
        ForEach(Array(matches.enumerated()),id:\.offset) { _,row in
            EntryCard(title:row["component"].text,subtitle:[row["level"].text,row["time"].text.shortDate].summaryLine,tint:row["level"].text == "Warning" ? .warning : row["level"].text == "Information" ? .live : .failure) {
                Text(row.first("text","template")).font(.system(.caption,design:.monospaced)).textSelection(.enabled)
                if !row["correlation"].text.isEmpty { Button("Trace related entries") { query = row["correlation"].text } }
            }
        }
    }
}
