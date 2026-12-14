import SwiftUI

extension J {
    var instant: Date? {
        guard !text.isEmpty else { return nil }
        return (try? Date(text,strategy:.iso8601.time(includingFractionalSeconds:true)))
            ?? (try? Date(text,strategy:.iso8601))
    }
    func activeAlert(at time:Date) -> Bool {
        !self["acknowledged"].yes && (self["snoozedUntilUtc"].instant ?? .distantPast) <= time
    }
}

struct Inbox: View {
    @Environment(Remote.self) var remote
    @State private var tab = "Open"
    @State private var busy = false
    @State private var issue = ""
    @State private var change: AlertChange?
    private struct AlertChange: Identifiable {
        let id: String
        let title: String
        let action: String
        let args: [String:J]
    }
    var body: some View {
        let alerts = remote.cache["alerts.list"]?.rows ?? []
        let problems = remote.cache["problems.list"]?.rows ?? []
        let now = Date()
        let rows = alerts.filter { $0.activeAlert(at:now) == (tab == "Open") }
        VStack(alignment:.leading,spacing:12) {
            if remote.tool("notifications.list") != nil { JumpLink(title:"Release notifications",icon:"bell.badge",route:.feed) }
            Picker("Inbox",selection:$tab) {
                Text("Open").tag("Open")
                Text("Problems · \(problems.count)").tag("Problems")
                Text("History").tag("History")
            }.pickerStyle(.segmented)
            if !issue.isEmpty { Text(issue).foregroundStyle(Color.failure).font(.footnote) }
            if busy { ProgressView().frame(maxWidth:.infinity) }
            if tab == "Problems" {
                if problems.isEmpty { empty("No standing problems") }
                ForEach(problems,id:\.self) { p in
                    VStack(alignment:.leading,spacing:9) {
                        Text(p["evidence"].text).font(.subheadline)
                        Text(p["remedy"].text).font(.footnote).foregroundStyle(Color.dim)
                        if p["fixAvailable"].yes && remote.tool("problems.preview") != nil {
                            NavigationLink(value:Route.action("problems.preview",["id":p["id"]])) {
                                Label("Preview fix",systemImage:"wrench.and.screwdriver")
                            }.buttonStyle(.bordered)
                        }
                    }.padding(12).frame(maxWidth:.infinity,alignment:.leading).panel(p["title"].text)
                }
            } else {
                if rows.isEmpty { empty(tab == "Open" ? "No open alerts" : "No snoozed or acknowledged alerts") }
                ForEach(rows,id:\.self) { entry in
                    let alert = entry["alert"]
                    VStack(alignment:.leading,spacing:9) {
                        HStack {
                            Text(alert["severity"].text).micro().foregroundStyle(Color.warning)
                            Spacer()
                            if let when = entry["lastUtc"].instant {
                                Text(when,style:.relative).font(.caption).foregroundStyle(Color.dim)
                            }
                        }
                        Text(alert["message"].text).font(.subheadline)
                        if let until = entry["snoozedUntilUtc"].instant, until > now {
                            Text("Snoozed until \(until.formatted(date:.abbreviated,time:.shortened))").font(.footnote)
                        }
                        if entry["acknowledged"].yes { Text("Acknowledged").micro().foregroundStyle(Color.good) }
                        if remote.tool("alerts.update") != nil {
                            HStack {
                                if tab == "Open" {
                                    Button("Acknowledge") { review(entry,"Acknowledge",["acknowledged":.flag(true)]) }
                                    Menu("Snooze") {
                                        ForEach([15,60,240,1440],id:\.self) { minutes in
                                            let span = minutes < 60 ? "15 minutes" : minutes == 60 ? "1 hour" : "\(minutes/60) hours"
                                            Button(span) { review(entry,"Snooze for " + span,["snoozeMinutes":.number(Decimal(minutes))]) }
                                        }
                                    }
                                } else {
                                    Button("Reopen") { review(entry,"Reopen",["acknowledged":.flag(false),"snoozeMinutes":.number(0)]) }
                                }
                            }.buttonStyle(.bordered).disabled(busy || !remote.connected)
                        }
                        if !alert["release"].text.isEmpty && remote.tool("release.trace") != nil {
                            NavigationLink("View release history",value:Route.action("release.trace",["release":alert["release"]]))
                        }
                    }.padding(12).panel(entry.label)
                }
            }
        }.onAppear {
            if (remote.cache["alerts.list"]?.rows ?? []).allSatisfy({ !$0.activeAlert(at:Date()) }) &&
                !problems.isEmpty { tab = "Problems" }
        }.alert(item:$change) { item in
            Alert(title:Text(item.action + "?"),message:Text(item.title),
                  primaryButton:.default(Text("Confirm")) { Task { await update(item) } },
                  secondaryButton:.cancel())
        }
    }
    private func empty(_ text:String) -> some View {
        Label(text,systemImage:"checkmark.circle").foregroundStyle(Color.dim).rowStyle()
    }
    private func review(_ entry:J,_ action:String,_ args:[String:J]) {
        change = AlertChange(id:entry["id"].text,title:entry.label,action:action,args:args)
    }
    private func update(_ item:AlertChange) async {
        guard remote.connected, !busy else { return }
        busy = true; issue = ""
        defer { busy = false; remote.refresh("alerts") }
        do {
            var args = item.args
            args["id"] = .string(item.id)
            let result = try await remote.run("alerts.update",args)
            if !result["updated"].yes { issue = "This alert is no longer available." }
        } catch { issue = error.localizedDescription }
    }
}

struct PendingRequests: View {
    @Environment(Remote.self) var remote
    @State private var pending: [J] = []
    @State private var picked: J?
    @State private var approval = false
    @State private var issue = ""
    @State private var busy = false
    @State private var loading = true
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            if busy || loading { ProgressView().frame(maxWidth:.infinity) }
            if !issue.isEmpty { Text(issue).font(.footnote).foregroundStyle(Color.failure) }
            if !loading && pending.isEmpty && issue.isEmpty {
                Label("No pending requests",systemImage:"checkmark.shield").rowStyle()
            }
            ForEach(pending,id:\.self) { request in
                VStack(alignment:.leading,spacing:10) {
                    Text(request["clientName"].text).font(.subheadline.bold())
                    Text(request["reason"].text).font(.callout).fixedSize(horizontal:false,vertical:true)
                    if let until = request["expiresUtc"].instant {
                        TimelineView(.periodic(from:.now,by:1)) { context in
                            let seconds = max(0,Int(until.timeIntervalSince(context.date)))
                            HStack {
                                Text(seconds == 0 ? "Expired" : "\(seconds)s left").font(.caption.monospacedDigit())
                                Spacer()
                                Button("Deny",role:.destructive) { approval = false; picked = request }
                                Button("Approve") { approval = true; picked = request }
                            }.buttonStyle(.bordered).disabled(seconds == 0 || busy || !remote.connected)
                        }
                    }
                }.padding(12).panel(request["tool"].text)
            }
        }.task(id:remote.revision["approvals"] ?? 0) { await load() }
            .alert(approval ? "Approve this request?" : "Deny this request?",
                   isPresented:Binding(get:{picked != nil},set:{ if !$0 { picked = nil } }),
                   presenting:picked) { request in
                Button("Confirm") { let accept = approval; Task { await decide(request,accept) } }
                Button("Cancel",role:.cancel) {}
            } message: { request in Text(request["clientName"].text + " · " + request["tool"].text + "\n" + request["reason"].text) }
    }
    private func load() async {
        guard remote.connected else { return }
        defer { loading = false }
        do {
            let response = try await remote.run("approvals.list")
            if !Task.isCancelled { pending = response.rows }
        } catch { if !Task.isCancelled { issue = error.localizedDescription } }
    }
    private func decide(_ request:J,_ approved:Bool) async {
        guard !busy, remote.connected, pending.contains(request),
              let until = request["expiresUtc"].instant, until > Date() else { return }
        issue = ""; busy = true
        defer { busy = false }
        do {
            _ = try await remote.run("approvals.decide",["id":request["id"],"approved":.flag(approved)])
        } catch { issue = error.localizedDescription }
        await load()
    }
}
