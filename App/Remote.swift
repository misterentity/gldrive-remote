import SwiftUI
import Network
import WidgetKit
import LocalAuthentication

struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ description: String) { errorDescription = description }
}
struct Challenge: Identifiable {
    let id: String
    let message: J
}
@MainActor @Observable
final class Remote {
    @ObservationIgnored let updates = ConnectedUpdates()
    var carSupported = false
    var carReading:CarReading?
    var carError = ""
    @ObservationIgnored private var carTask:Task<Void,Never>?
    @ObservationIgnored private var widgetUpdate = Date.distantPast
    func setDashboard(_ enabled:Bool) {
        UserDefaults.standard.set(enabled,forKey:"carDashboard")
        carTask?.cancel()
        carError = ""
        if !enabled {
            UserDefaults.standard.set(false,forKey:"voiceControls")
            carReading = nil
            CarStore.clear()
            WatchBridge.shared.disable()
            CarRefresh.cancel()
            updates.endTransfers()
            WidgetCenter.shared.reloadAllTimelines()
            if connected && carSupported { Task { _ = try? await request("car",name:"disable") } }
            return
        }
        guard connected,carSupported,let phone = pairing,let session = link else { return }
        carTask = Task {
            var access:CarGrant?
            while !Task.isCancelled && connected && link === session {
                do {
                    if let current = access,current.expires.timeIntervalSinceNow < 120 { access = nil }
                    let reply = try await request("car",name:access == nil ? "enable" : "read")
                    guard !Task.isCancelled,link === session,UserDefaults.standard.bool(forKey:"carDashboard") else { return }
                    if access == nil {
                        let secret = try reply["secret"].data
                        guard secret.count == 32 else { throw RemoteError.wire }
                        let urls = Link.routes(phone.offer.endpoints,cellular:true)
                        let next = CarGrant(id:phone.offer.pairedDeviceId,pin:phone.offer.publicKeyB64,
                                            secret:secret,routes:urls,expires:.now.addingTimeInterval(86300))
                        try CarStore.enable(next)
                        access = next
                        widgetUpdate = .distantPast
                    }
                    let result = CarReading(summary:try CarSummary.decode(reply["data"]),date:.now)
                    if let access { try CarStore.record(result,for:access) }
                    carReading = result
                    if UserDefaults.standard.bool(forKey:"watchSharing") { WatchBridge.shared.publish() }
                    carError = ""
                    updates.dashboard(result.summary)
                    if Date.now.timeIntervalSince(widgetUpdate) > 60 {
                        WidgetCenter.shared.reloadAllTimelines()
                        widgetUpdate = .now
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    carError = "Status unavailable. Reconnect and try again."
                }
                try? await Task.sleep(for:.seconds(8))
            }
        }
    }
    var shortcut = ""
    var pairing: Pairing?
    private var loader = PairingLoader()
    var unread: Bool { loader.unread }
    var connected = false
    var limited = true
    var version = ""
    var status = "Not paired"
    var activeEndpoint = ""
    var pingResult = ""
    var probing = false
    func probe() async {
        guard !probing, connected, let active = link else { return }
        probing = true
        defer { probing = false }
        let start = Date()
        pingResult = "Testing…"
        let deadline = Task {
            try await Task.sleep(for:.seconds(10))
            if self.link === active { active.close() }
        }
        defer { deadline.cancel() }
        do {
            _ = try await run("app.status")
            guard self.link === active else { return }
            pingResult = "\(Int(Date().timeIntervalSince(start)*1000)) ms · signed response"
        } catch { pingResult = "No reply · "+error.localizedDescription }
    }
    var recentSearches:[String] = []
    var freshApprovals = UserDefaults.standard.bool(forKey:"freshApprovals") {
        didSet { UserDefaults.standard.set(freshApprovals,forKey:"freshApprovals") }
    }
    var cellular = false
    var offlineHint:String? {
        guard !connected, let pairing, !locked, status != RemoteError.identity.rawValue else { return nil }
        let tail = pairing.offer.endpoints.contains(where:Offer.tailnet)
        if path?.status == .unsatisfied { return "This iPhone is offline. Check Wi-Fi or cellular service." }
        if cellular && !tail {
            return "On cellular, connect to a VPN that reaches your home network. To use Tailscale, reconnect once on home Wi-Fi or enter the PC’s Tailscale address."
        }
        if tail { return "Away from home, connect Tailscale on both devices. Check the PC is awake and Remote is enabled." }
        return "Use the same home Wi-Fi as the PC or a VPN into that network. Check Settings → Remote on the PC."
    }
    var unlockedUntil = Date.distantPast
    var locked = false
    var challenges: [Challenge] = []
    var catalog = [J]()
    var cache = [String:J]()
    var updated = [String:Date]()
    var revision = [String:Int]()
    var rates = [Double]()
    var samples:[String:[Double]] = [:]
    private(set) var staleFeeds = Set<String>()
    var snapshotEnabled = UserDefaults.standard.object(forKey:"saveOverview") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(snapshotEnabled,forKey:"saveOverview")
            if snapshotEnabled { saveSnapshot() }
            else { DashboardSnapshot.erase() }
        }
    }
    @ObservationIgnored private var lastSaved = Date.distantPast
    @ObservationIgnored private var sample: (Date,[String:Double])?
    var lastProblem: String?
    var lockMinutes = UserDefaults.standard.object(forKey: "lockMinutes") as? Int ?? 5 {
        didSet { UserDefaults.standard.set(lockMinutes, forKey: "lockMinutes") }
    }
    @ObservationIgnored private var background: Date?
    @ObservationIgnored private var connection: Task<Void,Never>?
    @ObservationIgnored private var link: Link?
    @ObservationIgnored private var monitor = NWPathMonitor()
    @ObservationIgnored private var path: NWPath?
    @ObservationIgnored private var pathChange: Task<Void,Never>?
    @ObservationIgnored private var retry = 1
    @ObservationIgnored private var pending: [String:CheckedContinuation<J, Error>] = [:]
    @ObservationIgnored private var running = 0
    @ObservationIgnored private var jobs = [String:String]()
    @ObservationIgnored private var refreshing = Set<String>()
    @ObservationIgnored private var dirty = Set<String>()
    @ObservationIgnored private var authenticating = false
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var authenticatedSession = UUID()
    var voiceSession:UUID? {
        guard connected, !locked, !limited, background == nil, pairing != nil, challenges.isEmpty,
              UserDefaults.standard.bool(forKey:"carDashboard"),
              UserDefaults.standard.bool(forKey:"voiceControls") else { return nil }
        return authenticatedSession
    }
    private static let feeds = ["servers":["servers.list"], "races":["spread.status"],
        "downloads":["downloads.list"], "alerts":["problems.list","alerts.list"], "app":["app.status"]]

    init() {
        #if DEBUG && targetEnvironment(simulator)
        if let fixture = ProcessInfo.processInfo.environment["GLDRIVE_FIXTURE"] {
            do {
                let test = try Offer.read(fixture)
                guard test.endpoints == ["ws://127.0.0.1:18757/remote"] else { throw RemoteError.invalid }
                pairing = try Pairing.make(test, "Simulator")
            } catch { lastProblem = RemoteError.key.rawValue }
        } else { pairing = loader.load(Self.savedPairing) }
        #else
        pairing = loader.load(Self.savedPairing)
        #endif
        locked = pairing != nil && lockMinutes != 0
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["GLDRIVE_FIXTURE"] != nil { locked = false }
        #endif
        if !locked { restoreSnapshot() }
        monitor.pathUpdateHandler = { [weak self] value in
            Task { @MainActor in self?.network(value) }
        }
        monitor.start(queue: DispatchQueue(label: "remote.path"))
    }
    private static func savedPairing() throws -> Pairing? {
        let saved = try Pairing.read()
        #if DEBUG && targetEnvironment(simulator)
        if saved?.offer.endpoints == ["ws://127.0.0.1:18757/remote"] {
            try Pairing.forget()
            return nil
        }
        #endif
        return saved
    }
    private func network(_ next: NWPath) {
        let wasCellular = cellular
        let old = path
        path = next
        cellular = next.usesInterfaceType(.cellular) && !next.usesInterfaceType(.wifi)
        guard let old, old != next, status != RemoteError.identity.rawValue else { return }
        // VPN route updates can arrive in bursts while the device switches networks.
        guard wasCellular != cellular || old.status != next.status || (!connected && status != "Connecting…") else { return }
        pathChange?.cancel()
        pathChange = Task {
            do { try await Task.sleep(for:.milliseconds(650)) } catch { return }
            guard !Task.isCancelled, self.path?.status == .satisfied, background == nil,
                  status != RemoteError.identity.rawValue, !locked else { return }
            let preferLAN = wasCellular && !cellular && Offer.tailnet(activeEndpoint) &&
                pairing?.offer.endpoints.contains(where:{ !Offer.tailnet($0) }) == true
            if !connected || preferLAN || (cellular && !Offer.tailnet(activeEndpoint)) { reconnect() }
        }
    }
    func pair(_ link: String, _ name: String) throws {
        guard pairing == nil, !unread else { throw RemoteError.invalid }
        let clean = name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty, clean.utf16.count <= 48 else { throw Problem("Enter a name up to 48 characters.") }
        let p = try Pairing.make(Offer.read(link),clean)
        try p.save()
        pairing = p
        reconnect()
    }
    func unpair() async {
        if let active = link, connected {
            let deadline = Task { try await Task.sleep(for:.seconds(4)); active.close() }
            _ = try? await request("unpair")
            deadline.cancel()
        }
        setDashboard(false)
        stop()
        do { try Pairing.forget() } catch { lastProblem = RemoteError.key.rawValue; return }
        pairing = nil
        loader = PairingLoader()
        UserDefaults.standard.removeObject(forKey:"preSearches")
        UserDefaults.standard.removeObject(forKey:"glDrivePins")
        locked = false
        status = "Not paired"
        clear()
    }
    private func clear() {
        CarStore.clear()
        WatchBridge.shared.disable()
        carReading = nil
        DashboardSnapshot.erase()
        lastSaved = .distantPast
        shortcut = ""
        recentSearches.removeAll()
        staleFeeds.removeAll()
        cache.removeAll(); updated.removeAll(); catalog.removeAll(); rates.removeAll(); sample = nil
        revision.removeAll(); version = ""; limited = true
    }
    private func restoreSnapshot() {
        guard snapshotEnabled, cache.isEmpty, let pairing,
              let snapshot = DashboardSnapshot.read(for:pairing) else { return }
        applySnapshot(snapshot)
    }
    func applySnapshot(_ snapshot:DashboardSnapshot) {
        cache = snapshot.values
        updated = snapshot.updated
        limited = snapshot.limited
        version = snapshot.version
        staleFeeds = Set(cache.keys)
    }
    private func saveSnapshot() {
        guard snapshotEnabled, connected, !cache.isEmpty, let pairing, pairing.snapshotKey != nil else { return }
        do {
            try DashboardSnapshot(cache,dates:updated,version:version,limited:limited).write(for:pairing)
            lastSaved = Date()
        } catch { lastProblem = "The offline overview could not be saved." }
    }
    private func markStale() {
        carTask?.cancel()
        updates.stop(keepActivity:background != nil && UserDefaults.standard.bool(forKey:"carDashboard"))
        saveSnapshot()
        staleFeeds = Set(cache.keys)
        sample = nil
        rates.removeAll(); samples.removeAll()
    }
    func sleep() {
        background = Date()
        CarRefresh.schedule()
        stop()
    }
    func foreground() {
        if let saved = loader.retry(Self.savedPairing) {
            pairing = saved
            locked = lockMinutes != 0
            if !locked { restoreSnapshot() }
        }
        if let away = background, lockMinutes > 0, Date().timeIntervalSince(away) >= Double(60 * lockMinutes) {
            locked = pairing != nil
        }
        background = nil
        if pairing != nil && !connected && !authenticating && connection == nil {
            if locked { Task { await unlock() } } else { reconnect() }
        }
    }
    func unlock() async {
        guard !authenticating else { return }
        authenticating = true
        defer { authenticating = false }
        let context = LAContext()
        guard (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason:"Unlock GlDrive Remote")) == true,
              background == nil else { return }
        locked = false
        restoreSnapshot()
        reconnect()
    }
    func lock() {
        unlockedUntil = .distantPast
        challenges.removeAll()
        if let link { Task { try? await link.send(["type":.string("lock")]) } }
    }
    private func stop() {
        pathChange?.cancel(); pathChange = nil
        markStale()
        generation = UUID()
        connection?.cancel()
        connection = nil
        link?.close()
        link = nil
        connected = false
        unlockedUntil = .distantPast
        challenges.removeAll()
        refreshing.removeAll(); dirty.removeAll()
        for c in pending.values { c.resume(throwing: RemoteError.lost) }
        pending.removeAll()
        jobs.removeAll()
    }
    func reconnect(through address:String? = nil) {
        if let address {
            guard pairing?.offer.enrolCode == nil, Offer.tailnet(address), Offer.endpoint(address) != nil else { return }
        }
        stop()
        retry = 1
        guard pairing != nil, !locked, background == nil else { return }
        lastProblem = nil
        let id = generation
        connection = Task {
            var authentication = AuthenticationRecovery()
            while !Task.isCancelled, let p = pairing, id == generation {
                status = "Connecting…"
                let candidateEndpoints = address.map { [$0] } ?? p.offer.endpoints
                do {
                    var candidate = p
                    candidate.offer.endpoints = candidateEndpoints
                    let active = try await Link.connect(candidate,cellular:cellular)
                    guard id == generation else { active.close(); return }
                    link = active
                    let timeout = Task { try await Task.sleep(for: .seconds(12)); active.close() }
                    let ready: J
                    do { ready = try await active.authenticate(authentication.proof(for:p)) }
                    catch { timeout.cancel(); throw error }
                    timeout.cancel()
                    authentication = AuthenticationRecovery()
                    guard id == generation else { return }
                    var verified = p
                    verified.offer.enrolCode = nil
                    let endpoints = ready["endpoints"].array.map(\.text)
                    if !endpoints.isEmpty && endpoints.count <= 16 && endpoints.allSatisfy({ Offer.endpoint($0) != nil }) {
                        verified.offer.endpoints = endpoints
                    }
                    if verified.offer.endpoints != ["ws://127.0.0.1:18757/remote"] {
                        if verified.snapshotKey == nil { verified.snapshotKey = DashboardSnapshot.newKey() }
                        try verified.save()
                    }
                    pairing = verified
                    if limited != ready["limited"].yes { clear() }
                    limited = ready["limited"].yes
                    version = ready["version"].text
                    pingResult = ""
                    activeEndpoint = active.endpointAddress
                    authenticatedSession = UUID()
                    connected = true
                    retry = 1
                    status = "Connected"
                    carSupported = ready["carStatus"].yes
                    if carSupported && UserDefaults.standard.bool(forKey:"carDashboard") { setDashboard(true) }
                    Task { await loadTools(active) }
                    let watcher = Task {
                        while !Task.isCancelled {
                            try await Task.sleep(for:.seconds(20))
                            guard self.link === active else { return }
                            if running == 0 && challenges.isEmpty && tool("app.status") != nil { await probe() }
                            if UserDefaults.standard.bool(forKey:"notifyReleases"),tool("notifications.list") != nil,
                               let value = try? await run("notifications.list",["limit":.number(30)]), self.link === active {
                                updates.feed(value.rows)
                            }
                        }
                    }
                    defer { watcher.cancel() }
                    while !Task.isCancelled {
                        let message = try await active.receive()
                        guard self.link === active else { return }
                        handle(message,active)
                    }
                } catch {
                    guard id == generation, !Task.isCancelled else { return }
                    let failure = authentication.failed(error as? RemoteError ?? .offline,
                                                        enrolling:p.offer.enrolCode != nil)
                    markStale()
                    link?.close(); link = nil
                    connected = false
                    refreshing.removeAll(); dirty.removeAll()
                    unlockedUntil = .distantPast
                    challenges.removeAll()
                    for c in pending.values { c.resume(throwing: RemoteError.lost) }
                    pending.removeAll(); jobs.removeAll()
                    status = failure.rawValue
                    if [.identity,.key,.revoked,.expired,.invalid].contains(failure) { clear(); return }
                    if failure == .offline && cellular && !candidateEndpoints.contains(where:Offer.tailnet) {
                        status = "Home Wi-Fi or VPN needed"
                    } else if failure == .offline && candidateEndpoints.contains(where:Offer.tailnet),
                       path?.availableInterfaces.contains(where: { $0.type == .other }) == false {
                        status = "Check Tailscale connection"
                    }
                    try? await Task.sleep(for:.seconds(retry))
                    retry = min(30,retry * 2)
                }
            }
        }
    }
    private func loadTools(_ active: Link) async {
        do {
            let result = try await request("tools")
            guard link === active else { return }
            catalog = result.array
            for name in Array(cache.keys) where tool(name) == nil {
                cache[name] = nil
                updated[name] = nil
                staleFeeds.remove(name)
            }
            reload()
            checkApprovals()
            if UserDefaults.standard.bool(forKey:"notifyReleases"),tool("notifications.list") != nil,
               let value = try? await run("notifications.list",["limit":.number(30)]),self.link === active {
                updates.feed(value.rows)
            }
        } catch { active.close() }
    }
    func reload() {
        for area in Self.feeds.keys { refresh(area) }
    }
    func refresh(_ area: String) {
        revision[area,default:0] += 1
        guard connected, let active = link, let names = Self.feeds[area] else { return }
        if refreshing.contains(area) { dirty.insert(area); return }
        refreshing.insert(area)
        Task {
            defer {
                if link === active {
                    refreshing.remove(area)
                    if dirty.remove(area) != nil { refresh(area) }
                    let elapsed = Date().timeIntervalSince(lastSaved)
                    if elapsed > 15 && (refreshing.isEmpty || lastSaved != .distantPast) { saveSnapshot() }
                }
            }
            for name in names where tool(name) != nil {
                do {
                    let response = try await run(name)
                    guard link === active else { return }
                    if name == "downloads.list" {
                        let now = Date()
                        var counts = [String:Double]()
                        for row in response.rows { counts[row["serverId"].text + "/" + row["id"].text] = row["downloadedBytes"].double }
                        if let (before,old) = sample, now.timeIntervalSince(before) > 0.1 {
                            var individual:[String:[Double]] = [:]
                            for (key,total) in counts {
                                guard let previous = old[key], total >= previous else { continue }
                                let value = (total - previous) / now.timeIntervalSince(before) / 1048576
                                if value > 0 || samples[key] != nil {
                                    individual[key] = Array(((samples[key] ?? []) + [value]).suffix(60))
                                }
                            }
                            samples = individual
                            let bytes = counts.reduce(0.0) { $0 + max(0,$1.value - (old[$1.key] ?? $1.value)) }
                            rates = Array((rates + [bytes / now.timeIntervalSince(before) / 1048576]).suffix(60))
                        }
                        sample = (now,counts)
                        updates.transfers(response.rows,rate:rates.last ?? 0)
                    }
                    updates.indicators(name,response)
                    cache[name] = response
                    updated[name] = Date()
                    staleFeeds.remove(name)
                    if lastProblem?.hasPrefix(name + " · ") == true { lastProblem = nil }
                } catch {
                    if link === active {
                        if cache[name] != nil { staleFeeds.insert(name) }
                        lastProblem = name + " · " + error.localizedDescription
                    }
                }
            }
        }
    }
    func checkApprovals() {
        guard UserDefaults.standard.bool(forKey:"notifyApprovals"),tool("approvals.list") != nil,let active = link else { return }
        Task {
            // Kept out of the cache: approval details never reach the saved overview.
            guard let value = try? await run("approvals.list"),link === active else { return }
            updates.approvals(value.rows)
        }
    }
    func tool(_ name: String) -> J? { catalog.first { $0["name"].text == name } }
    private func handle(_ m: J,_ active: Link) {
        let id = m["id"].text
        switch m["type"].text {
        case "endpoints":
            let list = m["endpoints"].array.map(\.text)
            if var saved = pairing, (1...16).contains(list.count), list.allSatisfy({ Offer.endpoint($0) != nil }) {
                saved.offer.endpoints = list
                do {
                    try saved.save()
                    pairing = saved
                    if carSupported && UserDefaults.standard.bool(forKey:"carDashboard") { setDashboard(true) }
                } catch { lastProblem = RemoteError.key.rawValue }
            }
        case "changed":
            refresh(m["area"].text)
            if m["area"].text == "approvals" { checkApprovals() }
        case "step_up_required":
            guard pending[id] != nil || jobs[id] != nil else { return }
            let challenge = Challenge(id:m["ticket"].text,message:m)
            if m["fresh"].yes || freshApprovals {
                challenges.append(challenge)
                Task {
                    try? await Task.sleep(for:.seconds(60))
                    challenges.removeAll { $0.id == challenge.id }
                }
            }
            else { Task { await decide(challenge,true) } }
        case "unlocked": unlockedUntil = Date().addingTimeInterval(m["seconds"].double)
        default:
            guard let c = pending.removeValue(forKey:id) else { return }
            if m["error"] != .null { c.resume(throwing:Problem(m["error"].text.replacingOccurrences(of:"_",with:" "))) }
            else {
                if m["result"]["status"].text == "awaiting-approval" { jobs[id] = m["result"]["jobId"].text }
                c.resume(returning:m["result"])
            }
        }
    }
    func decide(_ c: Challenge,_ yes: Bool) async {
        guard let p = pairing, let link else { return }
        challenges.removeAll { $0.id == c.id }
        var reply: [String:J] = ["type":.string("proof"), "ticket":.string(c.id)]
        var approved = yes
        if yes && freshApprovals && !c.message["fresh"].yes {
            let context = LAContext()
            approved = (try? await context.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Approve this change in GlDrive")) == true
            context.invalidate()
        }
        if approved, let proof = try? await p.approve(c.message["digest"].data, fresh:c.message["fresh"].yes,
                                                reason:"Approve " + c.message["name"].text + " on your PC") {
            reply["signature"] = .bytes(proof)
        }
        try? await link.send(reply)
    }
    private func request(_ type: String, name: String = "", args: [String:J] = [:]) async throws -> J {
        guard let active = link, connected else { throw RemoteError.offline }
        while running >= 2 { guard active === link else { throw RemoteError.lost }; try await Task.sleep(for:.milliseconds(40)) }
        try Task.checkCancellation()
        guard active === link else { throw RemoteError.lost }
        running += 1
        defer { running -= 1 }
        let id = UUID().uuidString
        let body: [String:J] = ["type":.string(type),"id":.string(id),"name":.string(name),"arguments":.object(args)]
        return try await withCheckedThrowingContinuation { c in
            pending[id] = c
            Task {
                do { try await active.send(body) }
                catch { pending.removeValue(forKey:id)?.resume(throwing:error) }
            }
        }
    }
    func run(_ name: String,_ args: [String:J] = [:], progress: (String)->Void = { _ in }) async throws -> J {
        let original = link
        var value = try await request("call",name:name,args:args)
        guard !name.hasPrefix("app.jobs"), value["jobId"] != .null, value["createdAt"] != .null else { return value }
        let job = value["jobId"]
        defer { jobs = jobs.filter { $0.value != job.text } }
        while true {
            let state = value["status"].text
            if state == "completed" { return value["result"] }
            if ["denied","cancelled","failed"].contains(state) { throw Problem(state + " · " + value["error"].text) }
            progress(state == "awaiting-approval" ? (limited ? "Needs approval at the PC" : "Waiting for approval") : state.capitalized)
            try await Task.sleep(for:.seconds(1))
            guard original === link else { throw RemoteError.lost }
            value = try await request("job",args:["jobId":job])
        }
    }
}
