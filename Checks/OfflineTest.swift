#if DEBUG && targetEnvironment(simulator)
import SwiftUI

// Separate simulator target. Run twice to exercise writing and reading in separate processes.
@main
struct OfflineTest: App {
    @State private var remote = Remote()
    @State private var loaded = false
    @State private var failure = ""
    var body: some Scene {
        WindowGroup {
            Group {
                if loaded && ProcessInfo.processInfo.arguments.contains("--stats") {
                    ScrollView {
                        DesktopReport(name:"stats.summary",data:Self.statistics)
                            .padding(12).environment(remote)
                    }.background(Color.canvas)
                } else if loaded && ProcessInfo.processInfo.arguments.contains("--inbox") {
                    NavigationStack {
                        ScrollView { Inbox().padding(12) }
                            .background(Color.canvas).navigationTitle("Alerts & problems").navigationBarTitleDisplayMode(.inline)
                    }.environment(remote)
                } else if loaded { Home().environment(remote) }
                else if !failure.isEmpty { Text(failure) }
                else { ProgressView() }
            }.preferredColorScheme(.light).task {
                do {
                    guard Bundle.main.bundleIdentifier == "org.gldrive.remote.offlinecheck" else { throw RemoteError.invalid }
                    let offer = Offer(v:1,endpoints:[],enrolCode:nil,publicKeyB64:Data(),pairedDeviceId:"fixture",scope:"limited")
                    let pairing = Pairing(offer:offer,name:"Simulator",login:Data(),unlock:Data(),loginPoint:Data(),
                                          unlockPoint:Data(),snapshotKey:Data(repeating:0x32,count:32))
                    if ProcessInfo.processInfo.arguments.contains("--save") {
                        let fields:[String:J] = [
                            "app.status":.object(["version":.string("3.20.54"),"freeBytes":.number(312000000000)]),
                            "problems.list":.list([]), "alerts.list":.list([]),
                            "servers.list":.list([.object(["name":.string("Site A"),"state":.string("Connected"),
                                "ircState":.string("Connected"),"pool":.object(["activeCount":.number(2),"maxSize":.number(5)])])]),
                            "spread.status":.object(["jobs":.list([.object(["releaseName":.string("Sample transfer"),"state":.string("Racing")])])]),
                            "downloads.list":.object(["items":.list([.object(["releaseName":.string("Sample download"),"status":.string("Downloading"),
                               "serverName":.string("Site A"),"totalBytes":.number(100),"downloadedBytes":.number(78)])])])]
                        let dates = Dictionary(uniqueKeysWithValues:fields.keys.map { ($0,Date().addingTimeInterval(-240)) })
                        try DashboardSnapshot(fields,dates:dates,version:"3.20.54",limited:true).write(for:pairing)
                        failure = "Saved"
                    } else {
                        guard let snapshot = DashboardSnapshot.read(for:pairing) else { throw RemoteError.key }
                        remote.pairing = pairing
                        remote.status = "PC unreachable"
                        remote.applySnapshot(snapshot)
                        if ProcessInfo.processInfo.arguments.contains("--inbox") {
                            remote.catalog = [.object(["name":.string("alerts.update")])]
                            remote.cache["alerts.list"] = .object(["entries":.list([
                                .object(["id":.string("test1"),"alert":.object(["title":.string("Queue paused"),"severity":.string("Warning"),"message":.string("Waiting for free space on the download volume.")]),
                                         "lastUtc":.string("2026-12-12T08:25:00.3257921+00:00")]),
                                .object(["id":.string("test2"),"alert":.object(["title":.string("Hidden snoozed alert")]),"snoozedUntilUtc":.string("2099-12-12T08:25:00.1250000+00:00")]),
                                .object(["id":.string("test3"),"alert":.object(["title":.string("Hidden acknowledged alert")]),"acknowledged":.flag(true)])
                            ])])
                        }
                        loaded = true
                    }
                } catch { failure = error.localizedDescription }
            }
        }
    }
    static var statistics:J {
        let traffic = (1...7).map { day -> J in
            .object(["dayUtc":.string("2026-12-0\(day)"),
                     "receivedBytes":.number(Decimal(day*2_000_000_000)),
                     "sentBytes":.number(Decimal((day%3+1)*3_000_000_000)),
                     "downloadBytes":.number(Decimal((day%4)*900_000_000))])
        }
        return .object(["traffic":.list(traffic),
                        "downloads":.object(["successRate":.number(0.98)]),
                        "races":.object(["completed":.number(32),"cleanRate":.number(0.875),"queueWaitMedianSeconds":.null])])
    }
}
#endif
