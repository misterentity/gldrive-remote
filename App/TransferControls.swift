import SwiftUI

struct TransferControls: View {
    @Environment(Remote.self) var remote
    let family:String
    let row:J
    let finished:(J,Bool)->Void
    @State private var selected:TransferCommand?
    @State private var progress = ""
    @State private var issue = ""
    var body: some View {
        let commands = TransferCommand.available(family:family,row:row).filter { remote.tool($0.name) != nil }
        VStack(alignment:.leading,spacing:10) {
            if !commands.isEmpty {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:145))],spacing:8) {
                    ForEach(commands) { item in
                        Button { selected = item } label: {
                            Label(item.title,systemImage:item.icon).font(.footnote.bold())
                                .frame(maxWidth:.infinity,minHeight:46)
                                .foregroundStyle(item.destructive ? Color.warning : .live)
                                .background(Color.sheet,in:.rect(cornerRadius:6))
                                .overlay(RoundedRectangle(cornerRadius:6).strokeBorder(Color.edge))
                        }.disabled(!remote.connected || !progress.isEmpty)
                    }
                }
            }
            if !progress.isEmpty { ProgressView(progress) }
            if !issue.isEmpty { Text(issue).font(.footnote).foregroundStyle(Color.failure) }
        }
        .alert(item:$selected) { item in
            let action:()->Void = { Task { await send(item) } }
            return Alert(title:Text(item.title + "?"),message:Text(row.label + "\n" + row.first("serverName","section")),
                         primaryButton:item.destructive ? .destructive(Text(item.title),action:action) : .default(Text(item.title),action:action),
                         secondaryButton:.cancel())
        }
    }
    private func send(_ item:TransferCommand) async {
        guard progress.isEmpty, remote.connected, remote.tool(item.name) != nil,
              TransferCommand.available(family:family,row:row).contains(item) else { return }
        issue = ""; progress = "Sending…"
        defer { progress = "" }
        do {
            let value = try await remote.run(item.name,item.args) { progress = $0 }
            if value["status"].text == "denied" { throw Problem("This action was denied.") }
            remote.refresh(family == "spread" ? "races" : "downloads")
            finished(value,["downloads.remove","spread.stop","spread.queue_remove","spread.rerace"].contains(item.name))
        } catch { issue = error.localizedDescription }
    }
}

struct RaceDestinations: View {
    let race:J
    var body: some View {
        let sites = race["sites"].array
        VStack(alignment:.leading,spacing:10) {
            if !race["stopReason"].text.isEmpty && race["stopReason"].text != "None" {
                LabeledContent("Stopped",value:race["stopReason"].text).font(.callout)
            }
            if !race["lastError"].text.isEmpty {
                Text(race["lastError"].text).foregroundStyle(Color.failure).font(.footnote)
            }
            if !sites.isEmpty {
                VStack(alignment:.leading,spacing:12) {
                    RaceHealth(sites:sites)
                    ForEach(sites.indices,id:\.self) { index in
                        let site = sites[index]
                        let status = site["droppedForRace"].yes ? "Dropped" : site["isSource"].yes ? "Source" :
                            site["isComplete"].yes ? "Complete" : site["creditDenied"].yes ? "Credit denied" : site["state"].text
                        VStack(alignment:.leading,spacing:5) {
                            HStack {
                                Text(site["name"].text).font(.subheadline.bold())
                                Spacer()
                                Text(status).micro().foregroundStyle(site["isComplete"].yes ? Color.good : .signature)
                            }
                            if site["filesTotal"].double > 0 {
                                Meter(fraction:site["filesOwned"].double/site["filesTotal"].double,tint:.signature)
                            }
                            HStack {
                                Text("\(site["filesOwned"].text) / \(site["filesTotal"].text) files")
                                Spacer()
                                Text(String(format:"%.2f MiB/s",site["speedBps"].double/1048576))
                            }.font(.caption.monospacedDigit()).foregroundStyle(Color.dim)
                        }.accessibilityElement(children:.combine)
                    }
                }.padding(12).panel("Race progress")
            }
        }
    }
}
