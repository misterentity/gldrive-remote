import SwiftUI

struct QueueOrder:View {
    @Environment(Remote.self) var remote
    @State private var queues:[J] = []
    @State private var busy = false
    @State private var note = ""
    var body:some View {
        List {
            Text("Drag the handles to change which pending transfer starts next. Each site has its own queue.").font(.footnote)
            if busy { ProgressView() }
            if !note.isEmpty { Text(note).foregroundStyle(Color.warning) }
            if !busy && queues.isEmpty && note.isEmpty { Text("No pending transfers.") }
            ForEach(queues,id:\.self) { group in
                Section(group["name"].text) {
                    if group["items"].array.count > 850 {
                        Text("Use the PC to reorder a queue larger than 850 items.").font(.footnote)
                    }
                    if remote.tool("downloads.schedule") != nil && (2...850).contains(group["items"].array.count) {
                        SuggestedQueue(group:group) { await load($0) }
                    }
                    ForEach(group["items"].array,id:\.self) { row in
                        VStack(alignment:.leading) {
                            Text(row.releaseTitle).font(.subheadline)
                            if let when = row["notBeforeUtc"].instant { Text("Start after "+when.formatted()).font(.caption) }
                        }
                    }
                        .onMove { from,to in
                            let expected = group["items"].array.map { $0["id"] }
                            var order = expected
                            order.move(fromOffsets:from,toOffset:to)
                            guard !busy,order != expected else { return }
                            busy = true
                            Task {
                                await load(["serverId":group["serverId"],"expected":.list(expected),"order":.list(order)])
                            }
                        }.moveDisabled(busy || group["items"].array.count > 850)
                }
            }
        }.environment(\.editMode,.constant(.active)).navigationTitle("Queue order")
            .task { await load() }.refreshable { if !busy { await load() } }
    }
    private func load(_ change:[String:J]? = nil) async {
        busy = true; note = ""
        defer { busy = false }
        do {
            if let change {
                let result = try await remote.run("downloads.reorder_queue",change)
                if !result["applied"].yes { note = "Queue changed on PC. Check the refreshed order and try again." }
            }
            queues = try await remote.run("downloads.order")["queues"].array
        } catch { note = error.localizedDescription }
    }
}

private struct SuggestedQueue:View {
    let group:J
    let apply:([String:J]) async ->Void
    @State private var now = Date.now
    @State private var asking = false
    var body:some View {
        let rows = group["items"].array
        let sorted = QueueAdvice.ordered(rows,now:now)
        DisclosureGroup("Suggested order") {
            Text("Older transfers get priority. Small transfers with fewer retries move up. Waiting sources and scheduled transfers stay last.").font(.footnote)
            ForEach(sorted,id:\.self) { row in
                Text([row.releaseTitle,row["totalBytes"].bytesLabel,row["sourceCompletionPending"].yes ? "Waiting" : ""].summaryLine).font(.caption)
            }
            if sorted == rows { Text("Already in suggested order.") }
            else {
                Button("Apply order") { asking = true }
                    .alert("Reorder \(rows.count) transfers?",isPresented:$asking) {
                        Button("Apply") {
                            Task { await apply(["serverId":group["serverId"],"expected":.list(rows.map { $0["id"] }),"order":.list(sorted.map { $0["id"] })]) }
                        }
                        Button("Cancel",role:.cancel) {}
                    }
            }
        }
    }
}

private struct TickRow:View {
    let row:J
    let key:String
    @Binding var keys:Set<String>
    var body:some View {
        Button {
            if !keys.insert(key).inserted { keys.remove(key) }
        } label: {
            HStack {
                Image(systemName:keys.contains(key) ? "checkmark.circle.fill" : "circle").foregroundStyle(Color.live)
                VStack(alignment:.leading) {
                    Text(row.releaseTitle).font(.subheadline)
                    Text([row["serverName"].text,row["status"].text,row["section"].text].summaryLine).font(.caption).foregroundStyle(Color.dim)
                }
            }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!keys.contains(key) && keys.count >= 100)
    }
}
struct RaceBatch:View {
    @Environment(Remote.self) var remote
    let rows:[J]
    @State private var selected = Set<String>()
    @State private var note = ""
    var body:some View {
        let available = rows.filter { !$0["requestId"].text.isEmpty && !$0["cleanupOnly"].yes && !$0["cleanupAbandoned"].yes && !$0["hasOwnedPartial"].yes }
        List {
            Text("Select up to 100 waiting races. Active jobs and protected partial transfers stay in place.").font(.footnote)
            if !note.isEmpty { Text(note) }
            if !selected.isEmpty {
                ActionButton(title:"Remove \(selected.count) from queue",icon:"minus.circle",tool:"spread.queue_batch",
                             args:["requestIds":.list(selected.sorted().map(J.string))],
                             context:"Remove the selected waiting races. No files will be deleted.",destructive:true) { result in
                    note = "\(result["removed"].text) removed · \(result["skipped"].text) skipped"
                    selected.removeAll(); remote.refresh("races")
                }
            }
            let waiting = Set(remote.spreadState["queued"].array.map { $0["requestId"].text })
            ForEach(available.filter { waiting.contains($0["requestId"].text) },id:\.self) { row in
                TickRow(row:row,key:row["requestId"].text,keys:$selected)
            }
        }.navigationTitle("Waiting races")
    }
}

struct DownloadBatch:View {
    @Environment(Remote.self) var remote
    let rows:[J]
    @State private var keys = Set<String>()
    @State private var action = "pause"
    @State private var applied = Set<String>()
    @State private var confirm = false
    @State private var busy = false
    @State private var note = ""
    private func key(_ row:J)->String { row["serverId"].text+"/"+row["id"].text }
    private var eligible:[J] {
        let statuses = action == "pause" ? ["Queued","Downloading"] : action == "resume" ? ["Paused"] : ["Failed","Cancelled"]
        return rows.filter { !applied.contains(key($0)) && statuses.contains($0["status"].text) && !$0["requiresContentApproval"].yes }
    }
    var body:some View {
        List {
            Picker("Action",selection:$action) {
                ForEach(["pause","resume","retry"],id:\.self) { name in
                    if remote.tool("downloads."+name) != nil { Text(name.capitalized).tag(name) }
                }
            }.pickerStyle(.segmented).onChange(of:action) { keys.removeAll(); note = "" }
            if !note.isEmpty { Text(note).font(.footnote) }
            if eligible.isEmpty { Text("No eligible downloads in this selection.") }
            else {
                Button(keys.isEmpty ? "Select first \(min(100,eligible.count))" : "Deselect all") {
                    keys = keys.isEmpty ? Set(eligible.prefix(100).map(key)) : []
                }
                Button(action.capitalized+" \(keys.count) selected") { confirm = true }.disabled(keys.isEmpty)
                ForEach(eligible,id:\.self) { row in TickRow(row:row,key:key(row),keys:$keys) }
            }
        }.disabled(busy).navigationTitle("Manage downloads")
            .confirmationDialog(action.capitalized+" \(keys.count) downloads?",isPresented:$confirm,titleVisibility:.visible) {
                Button(action.capitalized) { Task { await submit() } }
            }
    }
    private func submit() async {
        busy = true
        defer { busy = false; remote.refresh("downloads") }
        let batch = eligible.filter { keys.contains(key($0)) }
        var failures:[String] = []
        for (index,row) in batch.enumerated() {
            note = "\(index+1) of \(batch.count)"
            guard remote.connected else { failures.append("Disconnected. Remaining items skipped."); break }
            do {
                _ = try await remote.run("downloads."+action,["id":row["id"],"serverId":row["serverId"]])
                keys.remove(key(row)); applied.insert(key(row))
            } catch { failures.append(row.releaseTitle+" · "+error.localizedDescription) }
        }
        note = "\(batch.count-keys.count) of \(batch.count) updated. "+failures.prefix(3).joined(separator:"\n")
    }
}

private extension J {
    var streamKey:String { [self["id"].text,self["mediaId"].text,self["player"].text].joined(separator:"/") }
}

struct StreamList:View {
    @Environment(Remote.self) var remote
    @State private var sessions = J.null
    @State private var issue = ""
    @State private var revision = 0
    var body:some View {
        let streams = sessions["items"].array
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                if !issue.isEmpty { ErrorNote(message:issue) { revision += 1 } }
                else if sessions == .null { ProgressView() }
                else if !sessions["configured"].yes { Text("Sign in and choose a Plex server on your PC.") }
                else {
                    let rate = streams.reduce(0.0) { $0+$1["kbps"].double }/1000
                    Text(String(format:streams.count == 1 ? "%d stream · %.1f Mbps" : "%d streams · %.1f Mbps",streams.count,rate)).font(.title2.bold())
                    Text("Bandwidth reserved by Plex · refreshes every 8 seconds").font(.caption).foregroundStyle(Color.dim)
                    ForEach(streams,id:\.streamKey) { row in StreamCard(row:row) { revision += 1 } }
                }
            }.insetStack()
        }.workspace("Now playing").refreshable { revision += 1 }
            .task(id:revision) {
                while !Task.isCancelled && remote.connected {
                    do {
                        let result = try await remote.run("plex.sessions")
                        try Task.checkCancellation()
                        sessions = result; issue = ""
                        try await Task.sleep(for:.seconds(8))
                    } catch { if !Task.isCancelled { issue = error.localizedDescription }; return }
                }
            }
    }
}

private struct StreamCard:View {
    let row:J
    let refresh:()->Void
    var body:some View {
        EntryCard(title:row["title"].text,subtitle:[row["user"].text,row["player"].text].summaryLine) {
            Text([row["state"].text.capitalized,row["mode"].text,row["kbps"].text+" kbps"].summaryLine)
            if row["duration"].double > 0 { Meter(fraction:row["position"].double/row["duration"].double,tint:.live) }
            if !row["id"].text.isEmpty && !row["mediaId"].text.isEmpty {
                HStack {
                    ForEach([row["state"].text == "paused" ? "play" : "pause","stop"],id:\.self) { command in
                        ActionButton(title:command.capitalized,icon:command,tool:"plex.control",
                            args:["sessionId":row["id"],"mediaId":row["mediaId"],"action":.string(command)],
                            context:row["title"].text+" · "+row["player"].text,destructive:command == "stop",success:"Sent") { _ in refresh() }
                    }
                }
            }
        }
    }
}
