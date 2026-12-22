import ActivityKit
import SwiftUI
import UserNotifications

extension Notification.Name { static let openGlDriveAlert = Notification.Name("glDriveOpenAlert") }

final class BannerDelegate:NSObject,UNUserNotificationCenterDelegate,Sendable {
    static let shared = BannerDelegate()
    func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse) async {
        let category = response.notification.request.content.categoryIdentifier
        guard ["releases","downloads","storage","races","alerts","approvals"].contains(category) else { return }
        let allowed = ["releases":"/feed","downloads":"/downloads","storage":"/storage","races":"/races","alerts":"/alerts","approvals":"/approvals"]
        let route:String
        switch response.actionIdentifier {
        case UNNotificationDefaultActionIdentifier,"open": route = allowed[category] ?? "/briefing"
        case "wish": route = "/wishlist"
        case "discover": route = "/discover"
        case "recover": route = "/recovery"
        default: return
        }
        await MainActor.run { PendingRoute.open(route) }
    }
    func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification) async -> UNNotificationPresentationOptions {
        [.banner,.sound]
    }
}

@MainActor final class ConnectedUpdates {
    private var last:[String:String] = [:]
    private var releases:Set<String>?
    private var current:String?
    private var previous = Date.distantPast
    private var sampled = false
    private let settings = UserDefaults.standard
    init() {
        let center = UNUserNotificationCenter.current()
        center.delegate = BannerDelegate.shared
        let categories = ["releases","downloads","storage","races","alerts","approvals"].map { name in
            let open = UNNotificationAction(identifier:"open",title:"View "+name,options:[.foreground])
            let recover = UNNotificationAction(identifier:"recover",title:"Open Recovery",options:[.foreground])
            let wish = UNNotificationAction(identifier:"wish",title:"Review wishlist",options:[.foreground])
            let discover = UNNotificationAction(identifier:"discover",title:"Discover",options:[.foreground])
            return UNNotificationCategory(identifier:name,actions:name == "releases" ? [open,wish,discover] : name == "approvals" ? [open] : [open,recover],intentIdentifiers:[],options:[])
        }
        center.setNotificationCategories(Set(categories))
        stop(keepActivity:settings.bool(forKey:"carDashboard"))
    }
    func stop(keepActivity:Bool = false) {
        last.removeAll(); releases = nil; sampled = false; low = nil; racing = nil
        alertIDs.reset(); problemIDs.reset(); approvalIDs.reset()
        if !keepActivity { endTransfers() }
    }
    func endTransfers() {
        let old = Activity<TransferActivity>.activities.map(\.id)
        current = nil; previous = .distantPast
        for id in old { Task { await Self.change(id,nil) } }
    }
    nonisolated private static func change(_ id:String,_ content:ActivityContent<TransferActivity.ContentState>?) async {
        guard let item = Activity<TransferActivity>.activities.first(where:{ $0.id == id }) else { return }
        if let content { await item.update(content) }
        else { await item.end(nil,dismissalPolicy:.immediate) }
    }
    private func banner(_ message:String,category:String = "downloads") {
        let hour = Calendar.current.component(.hour,from:Date())
        let start = settings.object(forKey:"quietStart") as? Int ?? 22
        let end = settings.object(forKey:"quietEnd") as? Int ?? 7
        if settings.bool(forKey:"quietOn") && QuietHours.contains(hour,start:start,end:end) { return }
        let content = UNMutableNotificationContent()
        content.categoryIdentifier = category
        content.title = "GlDrive"
        content.body = message
        content.sound = .default
        let request = UNNotificationRequest(identifier:UUID().uuidString,content:content,trigger:nil)
        Task { try? await UNUserNotificationCenter.current().add(request) }
    }
    private var low:Bool?
    private var racing:Set<String>?
    private var alertIDs = ArrivalTracker()
    private var problemIDs = ArrivalTracker()
    private var approvalIDs = ArrivalTracker()
    func approvals(_ rows:[J]) {
        let count = approvalIDs.arrivals(Set(rows.map { $0["id"].text }),announceFirst:true)
        if count > 0 { banner(count == 1 ? "An action on your PC needs approval" : "\(count) actions on your PC need approval",category:"approvals") }
    }
    func indicators(_ name:String,_ value:J) {
        if name == "app.status",case .number = value["freeBytes"] {
            let warning = value["freeBytes"].double < 10_737_418_240
            if warning && low != true && settings.bool(forKey:"notifySpace") { banner("PC storage below 10 GiB",category:"storage") }
            low = warning
        }
        if name == "alerts.list" || name == "problems.list" {
            let problems = name == "problems.list"
            // Routine information, such as a finished race, stays in the inbox.
            let rows = problems ? value.rows : value.rows.filter { $0.activeAlert(at:.now) && $0["alert"]["severity"].text != "Information" }
            let ids = Set(rows.map { $0["id"].text }.filter { !$0.isEmpty })
            let count = problems ? problemIDs.arrivals(ids) : alertIDs.arrivals(ids)
            if count > 0 && settings.bool(forKey:"notifyAlerts") {
                let noun = problems ? "problem" : "alert"
                banner(count == 1 ? "New \(noun) on your PC" : "\(count) new \(noun)s on your PC",category:"alerts")
            }
        }
        if name == "spread.status",case .list(let rows) = value["jobs"] {
            let ids = Set(rows.map { $0.first("id","jobId","releaseName") }.filter { !$0.isEmpty })
            if let racing,!racing.subtracting(ids).isEmpty,settings.bool(forKey:"notifyRaces") {
                banner("Race activity changed. Check results in Races.",category:"races")
            }
            racing = ids
        }
    }
    func dashboard(_ summary:CarSummary) {
        guard settings.bool(forKey:"showLive"),ActivityAuthorizationInfo().areActivitiesEnabled,summary.moving else {
            if !Activity<TransferActivity>.activities.isEmpty { endTransfers() }
            return
        }
        let state = TransferActivity.ContentState(count:summary.active,rate:summary.rate ?? 0,summary:summary)
        let content = ActivityContent(state:state,staleDate:Date.now.addingTimeInterval(45))
        if let item = Activity<TransferActivity>.activities.first {
            let id = item.id
            current = id
            Task { await Self.change(id,content) }
        } else { current = try? Activity.request(attributes:TransferActivity(),content:content,pushType:nil).id }
    }
    func feed(_ rows:[J]) {
        let ids = Set(rows.map { $0["id"].text }.filter { !$0.isEmpty })
        if let releases {
            let count = ids.subtracting(releases).count
            if count > 0 && settings.bool(forKey:"notifyReleases") {
                banner(count == 1 ? "New release in Notifications" : "\(count) new releases in Notifications",category:"releases")
            }
        }
        releases = ids
    }
    func transfers(_ rows:[J],rate:Double) {
        var next:[String:String] = [:]
        var active = 0, finished = 0, failed = 0
        for row in rows {
            let id = row["serverId"].text+"/"+row["id"].text
            let state = row["status"].text
            next[id] = state
            if ["Downloading","Extracting","Verifying"].contains(state) { active += 1 }
            if sampled, let old = last[id], old != state {
                if state == "Completed" { finished += 1 }
                if state == "Failed" { failed += 1 }
            }
        }
        last = next; sampled = true
        if finished > 0 && settings.bool(forKey:"notifyDone") { banner("Downloads completed · \(finished)") }
        if failed > 0 && settings.bool(forKey:"notifyFailed") { banner("Downloads failed · \(failed)") }
        if settings.bool(forKey:"carDashboard"),CarStore.saved != nil { return }
        guard active > 0,settings.bool(forKey:"showLive"),ActivityAuthorizationInfo().areActivitiesEnabled else {
            if current != nil { endTransfers() }
            return
        }
        if Date().timeIntervalSince(previous) < 4 { return }
        previous = Date()
        let content = ActivityContent(state:TransferActivity.ContentState(count:active,rate:rate),staleDate:Date().addingTimeInterval(35))
        if let current { Task { await Self.change(current,content) } }
        else { current = try? Activity.request(attributes:TransferActivity(),content:content,pushType:nil).id }
    }
}

struct UpdateChoices:View {
    @Environment(Remote.self) private var remote
    @AppStorage("quietOn") private var quiet = false
    @AppStorage("quietStart") private var start = 22
    @AppStorage("quietEnd") private var end = 7
    @AppStorage("notifyAlerts") private var alerts = false
    @AppStorage("notifyApprovals") private var approvals = false
    @AppStorage("notifyRaces") private var races = false
    @AppStorage("notifySpace") private var space = false
    @AppStorage("notifyReleases") private var releases = false
    @AppStorage("notifyDone") private var done = false
    @AppStorage("notifyFailed") private var failed = false
    @AppStorage("showLive") private var live = false
    @State private var denied = false
    var body:some View {
        if !remote.limited && remote.tool("config_patch") != nil && remote.tool("credentials_manage") != nil {
            Section {
                NavigationLink { ClosedAppAlerts() } label: { Label("Alerts when GlDrive is closed",systemImage:"bell.and.waves.left.and.right") }
            }
        }
        CarOptions()
        WatchOptions()
        Section {
            if !remote.limited { Toggle("Approval requests",isOn:$approvals) }
            Toggle("Alerts and problems",isOn:$alerts)
            Toggle("Release notices",isOn:$releases)
            Toggle("Download completed",isOn:$done)
            Toggle("Download failed",isOn:$failed)
            Toggle("Race activity",isOn:$races)
            Toggle("PC storage below 10 GiB",isOn:$space)
            Toggle("Quiet hours",isOn:$quiet)
            if quiet {
                Picker("From",selection:$start) { ForEach(0..<24,id:\.self) { Text(String(format:"%02d:00",$0)) } }
                Picker("Until",selection:$end) { ForEach(0..<24,id:\.self) { Text(String(format:"%02d:00",$0)) } }
                Text(start == end ? "Matching hours silence alerts all day." : "Silence banners using iPhone local time.").font(.caption).foregroundStyle(Color.dim)
            }
            if denied { Text("Allow GlDrive notifications in iPhone Settings.").foregroundStyle(Color.warning) }
            Toggle("Transfer Live Activity",isOn:$live)
                .onChange(of:live) { if live { remote.refresh("downloads") } else { remote.updates.endTransfers() } }
        } header:{ Text("While connected") } footer:{
            Text("The live connection ends when you leave GlDrive. With CarPlay & Siri enabled, iOS can also request occasional status updates. No filenames appear in alerts.")
        }.task(id:[releases,done,failed,races,space,alerts,approvals]) {
            guard alerts || approvals || releases || done || failed || races || space else { denied = false; return }
            let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound])) == true
            if !Task.isCancelled {
                denied = !allowed
                if allowed && approvals { remote.checkApprovals() }
                if allowed && releases,let value = try? await remote.run("notifications.list",["limit":.number(30)]),remote.connected {
                    remote.updates.feed(value.rows)
                }
            }
        }
    }
}
