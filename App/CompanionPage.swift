import SwiftUI
import CryptoKit
import AppIntents

private let destinations = [
    ("discover","Discover","magnifyingglass","search.query"),
    ("briefing","Daily briefing","sun.horizon","alerts.digest"),
    ("collections","Collections","square.stack","collections.status"),
    ("watchlist","Plex watchlist","play.rectangle","plex.watchlist_status"),
    ("recovery","Recovery centre","wrench.and.screwdriver","app.status"),
    ("storage","Storage","externaldrive","companion.overview"),
    ("performance","Network performance","waveform.path.ecg","companion.overview"),
    ("tasks","Remote jobs","checklist","app.jobs"),
    ("console","Live console","terminal","logs_tail"),
    ("rules","Automation rules","switch.2","config_get"),
    ("pins","Favourites","star","app.status")
]
struct CompanionPage:View {
    let page:String
    @State private var version = 0
    var body:some View {
        let meta = destinations.first { $0.0 == page }
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                switch page {
                case "discover": DiscoveryHub()
                case "collections": CollectionCentre()
                case "watchlist": WatchlistSetup()
                case "storage": StorageCentre()
                case "performance": PerformanceCentre()
                case "console": LiveConsole()
                case "rules": RuleSetup()
                case "pins": PinnedBar(full:true)
                default: OperationsCentre(page:page)
                }
            }.insetStack().id(version)
        }.workspace(meta?.1 ?? "Companion")
            .refreshable { version += 1 }
            .toolbar {
                if let meta,page != "pins" {
                    PinButton(pin:Bookmark(kind:"action",title:meta.1,site:"",term:page))
                }
            }
    }
}
struct StationLinks:View {
    @Environment(Remote.self) var remote
    let query:String
    var body:some View {
        ForEach(destinations,id:\.0) { entry in
            if remote.tool(entry.3) != nil && (query.trimmed.isEmpty || entry.1.localizedCaseInsensitiveContains(query.trimmed) || (entry.0 == "storage" && "cleanup archives folders disks drives".localizedCaseInsensitiveContains(query.trimmed))) {
                JumpLink(title:entry.1,icon:entry.2,route:.station(entry.0))
            }
        }
    }
}
struct Bookmark:Codable,Hashable {
    let kind,title,site,term:String
    var icon:String {
        switch kind {
        case "folder": "folder"
        case "site": "server.rack"
        case "search": "magnifyingglass"
        default: destinations.first { $0.0 == term }?.2 ?? "star"
        }
    }
    @MainActor func route(_ remote:Remote)->Route? {
        switch kind {
        case "folder": return .files(site,term)
        case "site": return remote.sites.first { $0["id"].text == site }.map { .detail("servers",$0) }
        case "search": return .find(term,site,"")
        default: return .station(term)
        }
    }
    static let scope = Data("gldrive-favourites-v1".utf8)
    static func all(_ data:Data,_ key:Data?)->[Self] {
        guard let key, let box = try? AES.GCM.SealedBox(combined:data),
              let bytes = try? AES.GCM.open(box,using:SymmetricKey(data:key),authenticating:scope)
        else { return [] }
        return (try? JSONDecoder().decode([Self].self,from:bytes)) ?? []
    }
}
struct PinButton:View {
    @Environment(Remote.self) var remote
    @AppStorage("glDrivePins") private var saved = Data()
    let pin:Bookmark
    @State private var failed = false
    var body:some View {
        let pins = Bookmark.all(saved,remote.pairing?.snapshotKey)
        let on = pins.contains(pin)
        Button {
            guard let key = remote.pairing?.snapshotKey else { return }
            let new = on ? pins.filter { $0 != pin } : [pin]+pins
            if let bytes = try? JSONEncoder().encode(new),
               let data = try? AES.GCM.seal(bytes,using:SymmetricKey(data:key),authenticating:Bookmark.scope).combined {
                saved = data
            } else { failed = true }
        } label: {
            Label(on ? "Remove favourite" : "Save favourite",systemImage:on ? "star.fill" : "star").labelStyle(.iconOnly)
                .frame(minWidth:35,minHeight:38)
        }.disabled(remote.pairing?.snapshotKey == nil)
            .alert("Could not save favourites",isPresented:$failed) {}
    }
}
struct PinnedBar:View {
    @Environment(Remote.self) var remote
    @AppStorage("glDrivePins") private var saved = Data()
    var full = false
    var body:some View {
        let pins = Bookmark.all(saved,remote.pairing?.snapshotKey)
        if full {
            Text("Tap the star on a site, folder, site search or companion screen to keep it on Overview.").font(.footnote).foregroundStyle(Color.dim)
            ForEach(pins,id:\.self) { pin in
                HStack {
                    if let route = pin.route(remote) { JumpLink(title:pin.title,icon:pin.icon,route:route) }
                    else { Text(pin.title+" · unavailable"); Spacer() }
                    PinButton(pin:pin)
                }
            }
        } else if !pins.isEmpty {
            ScrollView(.horizontal) {
                HStack {
                    ForEach(pins,id:\.self) { pin in
                        if let route = pin.route(remote) {
                            NavigationLink(value:route) { Label(pin.title,systemImage:pin.icon).lineLimit(1).frame(maxWidth:210) }
                                .buttonStyle(.bordered)
                        }
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }
}
extension Notification.Name {
    static let glDriveShortcut = Notification.Name("glDriveShortcut")
}
@MainActor enum PendingRoute {
    private static var next:String?
    static func take()->String? { defer { next = nil }; return next }
    static func open(_ route:String) {
        next = route
        NotificationCenter.default.post(name:.glDriveShortcut,object:nil)
    }
}

struct OpenBriefingIntent:AppIntent {
    static let title:LocalizedStringResource = "Open Briefing in GlDrive"
    static var openAppWhenRun:Bool { true }
    @MainActor func perform() async throws -> some IntentResult {
        PendingRoute.open("/briefing")
        return .result()
    }
}

struct OpenRecoveryIntent:AppIntent {
    static let title:LocalizedStringResource = "Open Recovery in GlDrive"
    static var openAppWhenRun:Bool { true }
    @MainActor func perform() async throws -> some IntentResult {
        PendingRoute.open("/recovery")
        return .result()
    }
}

struct OpenDiscoverIntent:AppIntent {
    static let title:LocalizedStringResource = "Open Discover in GlDrive"
    static var openAppWhenRun:Bool { true }
    @MainActor func perform() async throws -> some IntentResult {
        PendingRoute.open("/discover")
        return .result()
    }
}

struct OpenDownloadsIntent:AppIntent {
    static let title:LocalizedStringResource = "Open Downloads in GlDrive"
    static var openAppWhenRun:Bool { true }
    @MainActor func perform() async throws -> some IntentResult {
        PendingRoute.open("/downloads")
        return .result()
    }
}

struct OpenStorageIntent:AppIntent {
    static let title:LocalizedStringResource = "Open Storage in GlDrive"
    static var openAppWhenRun:Bool { true }
    @MainActor func perform() async throws -> some IntentResult {
        PendingRoute.open("/storage")
        return .result()
    }
}
struct OpenVoiceIntent:AppIntent {
    static let title:LocalizedStringResource = "Open GlDrive voice assistant"
    static var openAppWhenRun:Bool { true }
    @MainActor func perform() async throws -> some IntentResult {
        PendingRoute.open("/voice")
        return .result()
    }
}
struct GlDriveShortcuts:AppShortcutsProvider {
    static var appShortcuts:[AppShortcut] {
        AppShortcut(intent:OpenVoiceIntent(),phrases:["Open voice assistant in \(.applicationName)"],shortTitle:"Voice assistant",systemImageName:"waveform")
        AppShortcut(intent:AskGlDrive(),phrases:["Check \(.applicationName)","Check \(\.$question) in \(.applicationName)","How are my \(\.$question) in \(.applicationName)"],shortTitle:"Check GlDrive",systemImageName:"desktopcomputer")
        AppShortcut(intent:OpenBriefingIntent(),phrases:["Open Briefing in \(.applicationName)"],shortTitle:"Briefing",systemImageName:"sun.horizon")
        AppShortcut(intent:OpenRecoveryIntent(),phrases:["Open Recovery in \(.applicationName)"],shortTitle:"Recovery",systemImageName:"wrench.and.screwdriver")
        AppShortcut(intent:OpenDiscoverIntent(),phrases:["Open Discover in \(.applicationName)"],shortTitle:"Discover",systemImageName:"magnifyingglass")
        AppShortcut(intent:OpenDownloadsIntent(),phrases:["Open Downloads in \(.applicationName)"],shortTitle:"Downloads",systemImageName:"arrow.down.circle")
        AppShortcut(intent:OpenStorageIntent(),phrases:["Open Storage in \(.applicationName)"],shortTitle:"Storage",systemImageName:"externaldrive")
    }
}
