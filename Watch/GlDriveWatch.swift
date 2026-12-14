import SwiftUI
import WatchConnectivity

@MainActor @Observable final class WristSession:NSObject,WCSessionDelegate {
    var reading:WatchReading?
    var working = false
    var issue = ""
    @ObservationIgnored private var request:UUID?
    @ObservationIgnored private var timeout:Task<Void,Never>?
    func start() {
        guard WCSession.isSupported() else { issue = "iPhone link unavailable"; return }
        let session = WCSession.default
        if session.activationState != .activated {
            session.delegate = self
            session.activate()
        } else { refresh() }
    }
    private func apply(_ data:Data) {
        guard let packet = WatchReading.decode(data),packet.sent >= (reading?.sent ?? .distantPast) else { return }
        reading = packet
        issue = ""
    }
    private func finish(_ id:UUID,_ result:Data?) {
        guard request == id else { return }
        request = nil
        working = false
        timeout?.cancel()
        if let result,WatchReading.decode(result) != nil { apply(result) }
        else { issue = "iPhone unavailable" }
    }
    func refresh() {
        guard !working else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { start(); return }
        if let data = session.receivedApplicationContext["status"] as? Data { apply(data) }
        let id = UUID()
        request = id
        working = true
        timeout = Task {
            try? await Task.sleep(for:.seconds(12))
            if !Task.isCancelled { self.finish(id,nil) }
        }
        Self.send(session,id:id,to:self)
    }
    nonisolated private static func send(_ session:WCSession,id:UUID,to receiver:WristSession) {
        session.sendMessageData(Data("status-v1".utf8)) { data in
            Task { @MainActor in receiver.finish(id,data) }
        } errorHandler: { _ in
            Task { @MainActor in receiver.finish(id,nil) }
        }
    }
    nonisolated func session(_ session:WCSession,activationDidCompleteWith state:WCSessionActivationState,error:Error?) {
        Task { @MainActor in
            if state == .activated { self.refresh() }
            else { self.issue = "Check paired iPhone" }
        }
    }
    nonisolated func session(_ session:WCSession,didReceiveApplicationContext context:[String:Any]) {
        guard let data = context["status"] as? Data else { return }
        Task { @MainActor in self.apply(data) }
    }
}

@main struct GlDriveWatch:App {
    var body:some Scene { WindowGroup { WristHome() } }
}

struct WristHome:View {
    @AppStorage("transferWarnings") private var warnings = true
    @State private var link = WristSession()
    @Environment(\.scenePhase) private var phase
    var body:some View {
        NavigationStack {
            TimelineView(.periodic(from:.now,by:15)) { timeline in
                let now = max(timeline.date, Date.now)
                ScrollView {
                    VStack(alignment:.leading,spacing:6) {
                        if let reading = link.reading,let stats = reading.visible(now) {
                            let current = reading.fresh(now) && link.issue.isEmpty
                            HStack(spacing:5) {
                                Image(systemName:current ? "checkmark.circle.fill" : "clock")
                                    .foregroundStyle(current ? Color.green : .orange)
                                Text(current ? "Updated" : "Last seen")
                                if let date = reading.measured { Text(date,style:.time) }
                            }.font(.caption2).foregroundStyle(.secondary)
                            if current && warnings && (stats.low || stats.failed > 0) {
                                if stats.failed > 0 { Label("\(stats.failed) failed",systemImage:"exclamationmark.triangle.fill").foregroundStyle(.orange) }
                                if stats.low { Label("Low space · "+stats.space,systemImage:"externaldrive").foregroundStyle(.red) }
                            }
                            WristMetrics(s:stats)
                                .sensoryFeedback(.warning,trigger:current && warnings ? stats.failed : 0) { old,new in new > old }
                                .sensoryFeedback(.warning,trigger:current && warnings && stats.low) { _,new in new }
                            if reading.state == .unreachable { Text("PC unreachable").font(.caption).foregroundStyle(.orange) }
                        } else {
                            Image(systemName:"iphone.and.arrow.forward").font(.title2).foregroundStyle(.cyan)
                            Text("Connect iPhone").font(.headline)
                            Text(link.reading?.state == .reconnect ? "Reconnect to your PC in GlDrive Remote." : "In GlDrive Remote, open This iPhone. Enable CarPlay & Siri and Share with Apple Watch.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if !link.issue.isEmpty { Text(link.issue).font(.caption).foregroundStyle(.orange) }
                        Button { link.refresh() } label: {
                            Label(link.working ? "Checking…" : "Refresh",systemImage:"arrow.clockwise")
                        }.disabled(link.working).tint(.blue)
                        Toggle("Transfer alerts",isOn:$warnings).font(.caption)
                        Text("Alerts while open for failures or under 10 GiB free.").font(.caption2).foregroundStyle(.secondary)
                    }.padding(.horizontal,2)
                }.privacySensitive()
            }.navigationTitle("GlDrive")
        }
        .task { if phase == .active { link.start() } }
        .onChange(of:phase) { _,state in if state == .active { link.start() } }
    }
}

struct WristMetrics:View {
    let s:WatchReading.Stats
    var body:some View {
        VStack(alignment:.leading,spacing:7) {
            block("Downloads","arrow.down.circle.fill",.cyan) {
                HStack {
                    Text("\(s.active) active").bold()
                    Spacer()
                    if s.progress != nil { Text(s.percent).foregroundStyle(.cyan).bold() }
                }
                if let progress = s.progress { ProgressView(value:max(0,min(1,progress))).tint(.cyan) }
                detail("\(s.waiting) queued",s.rate == nil ? "" : s.speed)
            }
            block("Races","arrow.left.arrow.right",.green) {
                HStack {
                    Text("\(s.races) running").bold()
                    Spacer()
                    Text("\(s.direct) FXP").foregroundStyle(.green)
                }
                detail("\(s.queued) queued",s.remaining.map { "\($0) left" } ?? "")
            }
            block("Storage","externaldrive.fill",s.low ? .orange : .blue) {
                Text(s.free == nil ? "Unavailable" : s.space+" free").bold()
                if s.low { Text("Below 10 GiB").font(.caption).foregroundStyle(.orange) }
            }
            block("Downloads list","bell.fill",s.failed>0 ? .orange : .purple) {
                detail("\(s.finished) done","\(s.failed) failed")
            }
        }.monospacedDigit()
    }
    private func block<C:View>(_ title:String,_ icon:String,_ tint:Color,@ViewBuilder content:()->C)->some View {
        VStack(alignment:.leading,spacing:4) {
            Label(title,systemImage:icon).font(.caption.bold()).foregroundStyle(tint)
            content().font(.footnote)
        }.frame(maxWidth:.infinity,alignment:.leading).padding(9).background(Color.white.opacity(0.105),in:.rect(cornerRadius:14))
            .lineLimit(1).minimumScaleFactor(0.7).accessibilityElement(children:.combine)
    }
    private func detail(_ a:String,_ b:String)->some View {
        HStack { Text(a); Spacer(minLength:2); Text(b) }.font(.caption2).foregroundStyle(.secondary)
    }
}
