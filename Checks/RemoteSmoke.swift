// Run only against the disposable Windows RemoteAccessTests simulator fixture.
import CryptoKit
import Foundation

@main struct RemoteSmoke {
    static func check(_ ok:Bool) throws { guard ok else { throw RemoteError.wire } }
    static func next(_ link:Link) async throws -> J {
        while true {
            let v = try await link.receive()
            if v["type"].text != "changed" { return v }
        }
    }
    static func main() async throws {
        for bad in ["ws://127.0.0.2:8757/remote","ws://example.com:8757/remote","ws://0.0.0.0:8757/remote",
                    "ws://1.1.1.1:8757/remote","ws://[::1]:8757/remote","ws://guest@10.0.0.1:8757/remote",
                    "ws://10.0.0.2:8757/remote?token=x","ws://10.0.0.2:8757/other"] {
            try check(Offer.endpoint(bad) == nil)
        }
        for good in ["ws://10.8.0.1:8757/remote","ws://[fd7a:115c:a1e0::1]:8757/remote",
                     "ws://100.64.0.1:8757/remote","ws://192.168.1.1:8757/remote"] {
            try check(Offer.endpoint(good) != nil)
        }
        let catalog = SectionInfo.groups.flatMap { $0.0 }.flatMap { family in
            ["read","edit"].map { action in J.object(["name":.string(family + "." + action)]) }
        } + [.object(["name":.string("extension_future")])]
        let pages = SectionInfo.screens(for:catalog)
        try check(pages.values.flatMap { $0 }.count == catalog.count)
        try check(pages["Extension"]?.first?.action == "Future")
        for tool in catalog {
            try check(pages[SectionInfo.name(tool.family)]?.contains(tool) == true)
        }
        let numbers = try JSONDecoder().decode(J.self,from:Data("{\"bytes\":9007199254740993}".utf8))
        try check(numbers["bytes"].text == "9007199254740993")
        let sensitive = "DO-NOT-STORE"
        let snapshot = DashboardSnapshot([
            "app.status":.object(["version":.string("3.20.54"),"extra":.string(sensitive)]),
            "servers.list":.list([.object(["name":.string("sitea"),"host":.string(sensitive),
                "pool":.object(["maxSize":.number(4),"secret":.string(sensitive)])])]),
            "downloads.list":.object(["items":.list([.object(["releaseName":.string("Test"),"localPath":.string(sensitive)])])]),
            "alerts.list":.object(["entries":.list([.object(["alert":.string(sensitive)])])]),
            "irc.history":.list([.string(sensitive)]),"credentials_manage":.string(sensitive),
            "approvals.list":.list([.string(sensitive)])],
            dates:["app.status":Date()],version:"3.20.54",limited:true)
        let encoded = try JSONEncoder().encode(snapshot)
        try check(!String(decoding:encoded,as:UTF8.self).contains(sensitive))
        let key = DashboardSnapshot.newKey()
        let sealed = try snapshot.encrypted(key:key,device:"one")
        let restored = try DashboardSnapshot.decrypt(sealed,key:key,device:"one")
        try check(restored.values == snapshot.values && restored.limited)
        try check((try? DashboardSnapshot.decrypt(sealed,key:key,device:"two")) == nil)
        try check((try? DashboardSnapshot.decrypt(sealed,key:DashboardSnapshot.newKey(),device:"one")) == nil)
        var modified = sealed
        modified[13] ^= 1
        try check((try? DashboardSnapshot.decrypt(modified,key:key,device:"one")) == nil)
        func actions(_ status:String,held:Bool = false) -> [String] {
            let row:J = .object(["id":.string("entry"),"serverId":.string("sitea"),"status":.string(status),"requiresContentApproval":.flag(held)])
            return TransferCommand.available(family:"downloads",row:row).map(\.name)
        }
        try check(actions("Paused") == ["downloads.resume","downloads.cancel"])
        try check(actions("Completed") == ["downloads.remove"])
        try check(actions("Failed") == ["downloads.retry","downloads.remove"])
        try check(actions("Failed",held:true) == ["downloads.remove"])
        try check(actions("Queued") == ["downloads.pause","downloads.reorder","downloads.reorder","downloads.cancel"])
        try check(actions("Downloading") == ["downloads.pause","downloads.cancel"])
        try check(actions("Extracting") == ["downloads.cancel"])
        let race:J = .object(["id":.string("sample"),"state":.string("Racing"),"isPaused":.flag(true)])
        try check(TransferCommand.available(family:"spread",row:race).map(\.name) == ["spread.resume","spread.stop"])
        let history:J = .object(["id":.string("finished"),"result":.string("Completed")])
        try check(TransferCommand.available(family:"spread",row:history).map(\.name) == ["spread.rerace"])
        let queued:J = .object(["section":.string("TEST"),"releaseName":.string("Sample")])
        try check(TransferCommand.available(family:"spread",row:queued).map(\.name) == ["spread.queue_remove"])
        try check(TransferCommand.available(family:"downloads",row:.object([:])).isEmpty)
        print("Endpoint, precision, catalog, transfer control and encrypted offline overview checks passed")
        try check(Offer.tailnet("ws://[fd7a:115c:a1e0::2]:8757/remote"))
        try check(Offer.tailnet("ws://100.65.0.1:8757/remote"))
        try check(!Offer.tailnet("ws://192.168.1.3:8757/remote"))
        var recovery = AuthenticationRecovery()
        try check(recovery.failed(.unconfirmed,enrolling:false) == .unconfirmed)
        try check(recovery.failed(.offline,enrolling:false) == .offline)
        try check(recovery.failed(.unconfirmed,enrolling:false) == .revoked)
        var enrollment = AuthenticationRecovery()
        try check(enrollment.failed(.unconfirmed,enrolling:true) == .unconfirmed)
        try check(enrollment.failed(.unconfirmed,enrolling:true) == .expired)
        guard let text = readLine() else { return }
        let offer = try Offer.read(text)
        try check(offer.endpoints == ["ws://127.0.0.1:18757/remote"])
        var p = try Pairing.make(offer,"Protocol test")
        let first = try await Link.connect(p)
        let ready = try await first.authenticate(p)
        try check(!ready["limited"].yes)
        p.offer.enrolCode = nil
        first.close()
        let active = try await Link.connect(p)
        defer { active.close() }
        _ = try await active.authenticate(p)
        try await active.send(["type":.string("tools"),"id":.string(UUID().uuidString)])
        let tools = try await next(active)["result"].array
        let screens = SectionInfo.screens(for:tools)
        try check(tools.allSatisfy { screens[SectionInfo.name($0.family)]?.contains($0) == true })
        try check(tools.contains { $0["name"].text == "servers.list" })
        try check(!tools.contains { $0["name"].text == "irc.key_get" })
        try await active.send(["type":.string("call"),"id":.string(UUID().uuidString),
                               "name":.string("servers.list"),"arguments":.object([:])])
        let list = try await next(active)["result"].array
        try check(list.count == 1 && list[0]["name"].text == "Integration fixture")
        print("Enrolment, reconnect, authenticated reads and catalog passed")
        for fresh in [true,false,true] {
            let id = UUID().uuidString
            try await active.send(["type":.string("call"),"id":.string(id),"name":.string("spread.stop"),
                                   "arguments":.object(["id":.string("demo")])])
            let prompt = try await next(active)
            try check(prompt["type"].text == "step_up_required" && prompt["id"].text == id && prompt["fresh"].yes == fresh)
            let signed = try await p.approve(prompt["digest"].data, fresh:fresh, reason:"Test")
            try await active.send(["type":.string("proof"),"ticket":prompt["ticket"],"signature":.bytes(signed)])
            let unlock = try await next(active)
            try check(unlock["type"].text == "unlocked")
            let reply = try await next(active)
            try check(reply["result"]["ok"].yes)
            if !fresh { try await active.send(["type":.string("lock")]) }
        }
        print("Step-up, window, lock and fresh approval passed")
        try await active.send(["type":.string("unpair"),"id":.string(UUID().uuidString)])
        _ = try? await active.receive()
        let second = try await Link.connect(p)
        defer { second.close() }
        do {
            _ = try await second.authenticate(p)
            throw RemoteError.wire
        } catch RemoteError.unconfirmed { print("Device revocation passed") }
    }
}
