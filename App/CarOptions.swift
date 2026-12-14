import SwiftUI
import BackgroundTasks
import ActivityKit
import UserNotifications
import WidgetKit

enum CarRefresh {
    static let identifier = "org.gldrive.remote.status"
    static func cancel() { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier:identifier) }
    static func schedule() {
        guard UserDefaults.standard.bool(forKey:"carDashboard"),
              let access = CarStore.grant,access.expires > .now else { return }
        let request = BGAppRefreshTaskRequest(identifier:identifier)
        request.earliestBeginDate = Date.now.addingTimeInterval(900)
        try? BGTaskScheduler.shared.submit(request)
    }
    static func run() async {
        let settings = UserDefaults.standard
        guard settings.bool(forKey:"carDashboard") else { return }
        schedule()
        let old = CarStore.saved
        guard let update = await CarStore.refresh(),!Task.isCancelled,settings.bool(forKey:"carDashboard") else { return }
        let s = update.summary
        if settings.bool(forKey:"watchSharing") { await WatchBridge.shared.publish() }
        WidgetCenter.shared.reloadAllTimelines()
        for item in Activity<TransferActivity>.activities {
            if s.moving && settings.bool(forKey:"showLive") {
                let state = TransferActivity.ContentState(count:s.active,rate:s.rate ?? 0,summary:s)
                await item.update(ActivityContent(state:state,staleDate:Date.now.addingTimeInterval(45)))
            } else { await item.end(nil,dismissalPolicy:.immediate) }
        }
        guard let prior = old?.summary else { return }
        let start = settings.object(forKey:"quietStart") as? Int ?? 22
        let end = settings.object(forKey:"quietEnd") as? Int ?? 7
        if settings.bool(forKey:"quietOn") && QuietHours.contains(Calendar.current.component(.hour,from:.now),start:start,end:end) { return }
        var notes:[String] = []
        if s.finished > prior.finished && settings.bool(forKey:"notifyDone") { notes.append("\(s.finished-prior.finished) downloads completed") }
        if s.failed > prior.failed && settings.bool(forKey:"notifyFailed") { notes.append("\(s.failed-prior.failed) downloads failed") }
        if s.low && !prior.low && settings.bool(forKey:"notifySpace") { notes.append("Download drive below 10 GiB") }
        guard !notes.isEmpty else { return }
        let message = UNMutableNotificationContent()
        message.title = "GlDrive"
        message.body = notes.joined(separator:" · ")
        message.categoryIdentifier = s.low ? "storage" : "downloads"
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:UUID().uuidString,content:message,trigger:nil))
    }
}

struct CarOptions:View {
    @Environment(Remote.self) private var remote
    @AppStorage("carDashboard") private var enabled = false
    @AppStorage("showLive") private var live = false
    var body:some View {
        Section {
            Toggle("CarPlay & Siri",isOn:Binding(get:{ enabled },set:{ value in
                enabled = value
                remote.setDashboard(value)
            })).disabled(!enabled && (!remote.connected || !remote.carSupported))
            if !remote.carSupported && remote.connected {
                Text("Install desktop Build 14 or newer to enable dashboard access.").foregroundStyle(Color.warning)
            }
            if enabled {
                if let reading = remote.carReading ?? CarStore.saved {
                    let s = reading.summary
                    LabeledContent("PC update") { Text(reading.date,style:.time) }
                    LabeledContent("Downloads",value:"\(s.active) active · \(s.waiting) queued")
                    LabeledContent("Races",value:s.direct > 0 ? "Direct FXP · \(s.direct)" : "\(s.races) running")
                    LabeledContent("Space available",value:s.storage).foregroundStyle(s.low ? Color.warning : Color.ink)
                }
                if !remote.carError.isEmpty { Text(remote.carError).foregroundStyle(Color.warning) }
                Button("Refresh dashboard",systemImage:"arrow.clockwise") { remote.setDashboard(true) }
                    .disabled(!remote.connected || !remote.carSupported)
                if !live { Text("Enable Transfer Live Activity below for the CarPlay dashboard.").font(.footnote) }
            }
            NavigationLink { VoiceDesk() } label: { Label("Voice assistant",systemImage:"waveform") }
            DisclosureGroup("Set up in your car") {
                Text("On iPhone, open Settings → General → CarPlay. Select your car, then Widgets. Add GlDrive status or choose Downloads, Races, Storage or Alerts. Stack your favorites and swipe between them.")
                Text("Ask Siri using the name GlDrive Remote.").font(.headline)
                ForEach(["Check GlDrive Remote","Check downloads in GlDrive Remote","Check races in GlDrive Remote","Check storage in GlDrive Remote","Check alerts in GlDrive Remote","Check PC connection in GlDrive Remote"],id:\.self) { phrase in
                    Text("“"+phrase+"”").font(.subheadline)
                }
                Text("Away from home, keep Tailscale connected. For hands-free responses, allow Siri while locked in iPhone Settings.").font(.footnote)
            }
        } header: { Text("CarPlay & Siri") } footer: {
            Text("Allows spoken and visible summaries while locked, including on shared displays. Only counts, rates, progress and free space are shared. Background refresh is scheduled by iOS. Reopen GlDrive after 24 hours or when the PC app restarts.")
        }
    }
}
