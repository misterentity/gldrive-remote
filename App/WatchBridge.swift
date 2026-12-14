import WatchConnectivity
import SwiftUI
import WidgetKit

private struct WatchReply:@unchecked Sendable {
    let send:(Data)->Void
}

@MainActor @Observable final class WatchBridge:NSObject,WCSessionDelegate {
    static let shared = WatchBridge()
    private(set) var status = "Checking Apple Watch…"
    @ObservationIgnored private var update:Task<CarReading?,Never>?
    private var enabled:Bool {
        UserDefaults.standard.bool(forKey:"carDashboard") && UserDefaults.standard.bool(forKey:"watchSharing")
    }
    func activate() {
        guard WCSession.isSupported() else { status = "Watch pairing unavailable"; return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }
    private func snapshot(unreachable:Bool = false)->WatchReading {
        guard enabled else { return .blank(.disabled) }
        guard let grant = CarStore.grant,grant.expires > .now,let reading = CarStore.saved else { return .blank(.reconnect) }
        let s = reading.summary
        return WatchReading(state:unreachable ? .unreachable : .available,sent:.now,measured:reading.date,expires:grant.expires,
            stats:.init(active:s.active,waiting:s.waiting,finished:s.finished,failed:s.failed,progress:s.progress,rate:s.rate,
                        races:s.races,queued:s.queued,remaining:s.remaining,direct:s.direct,free:s.free))
    }
    func publish() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        guard session.isPaired else { status = "No paired Apple Watch"; return }
        guard session.isWatchAppInstalled else { status = "Install GlDrive in the Watch app"; return }
        do {
            try session.updateApplicationContext(["status":snapshot().packed()])
            status = enabled ? "Sharing with paired watch" : "Sharing off"
        } catch { status = "Sync unavailable. Try again." }
    }
    func disable() {
        UserDefaults.standard.set(false,forKey:"watchSharing")
        update?.cancel()
        update = nil
        publish()
    }
    private func respond() async -> Data {
        guard enabled else { return WatchReading.blank(.disabled).packed() }
        if let reading = CarStore.saved,Date.now.timeIntervalSince(reading.date) < 8 { return snapshot().packed() }
        if let update { return snapshot(unreachable:await update.value == nil).packed() }
        let job = Task { await CarStore.refresh() }
        update = job
        let found = await job.value
        update = nil
        if found != nil { publish(); WidgetCenter.shared.reloadAllTimelines() }
        return snapshot(unreachable:found == nil).packed()
    }
    nonisolated func session(_ session:WCSession,activationDidCompleteWith activationState:WCSessionActivationState,error:Error?) {
        Task { @MainActor in
            if activationState == .activated { self.publish() } else { self.status = "Watch connection unavailable" }
        }
    }
    nonisolated func sessionWatchStateDidChange(_ session:WCSession) { Task { @MainActor in self.publish() } }
    nonisolated func sessionDidBecomeInactive(_ session:WCSession) {}
    nonisolated func sessionDidDeactivate(_ session:WCSession) { session.activate() }
    nonisolated func session(_ session:WCSession,didReceiveMessageData messageData:Data,replyHandler:@escaping(Data)->Void) {
        guard messageData == Data("status-v1".utf8) else { replyHandler(Data()); return }
        let reply = WatchReply(send:replyHandler)
        Task { @MainActor in reply.send(await self.respond()) }
    }
}

struct WatchOptions:View {
    @AppStorage("watchSharing") private var sharing = false
    @AppStorage("carDashboard") private var enabled = false
    var body:some View {
        Section {
            Toggle(isOn:Binding(get:{ sharing },set:{ on in
                sharing = on
                if on { WatchBridge.shared.publish() } else { WatchBridge.shared.disable() }
            })) { Label("Share with Apple Watch",systemImage:"applewatch") }.disabled(!enabled && !sharing)
            Text(WatchBridge.shared.status).font(.footnote).foregroundStyle(Color.dim)
            if sharing { Button("Sync watch") { WatchBridge.shared.publish() } }
        } header: { Text("Apple Watch") } footer: {
            Text("Enable CarPlay & Siri above for status access. The watch receives counts, progress, speeds and storage through your iPhone. It cannot change files. Turn off sharing to send a clear request when connected.")
        }
    }
}
