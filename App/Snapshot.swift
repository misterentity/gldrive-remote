import CryptoKit
import Foundation

// Persist only a small, explicitly allowlisted overview. Never serialize tool responses wholesale.
struct DashboardSnapshot: Codable, Sendable {
    let limited: Bool
    let version: String
    let updated: [String:Date]
    let values: [String:J]

    init(_ dashboard: [String:J], dates: [String:Date], version: String, limited: Bool) {
        self.version = version
        self.limited = limited
        var out: [String:J] = [:]
        func only(_ input: J, _ keys: Set<String>) -> J {
            .object(input.fields.filter { key, value in
                guard keys.contains(key) else { return false }
                switch value {
                case .flag,.number: return true
                case .string(let text): return text.utf8.count < 512
                default: return false
                }
            })
        }
        if let app = dashboard["app.status"] {
            out["app.status"] = only(app, ["version","startedAt","freeBytes"])
        }
        if let sites = dashboard["servers.list"] {
            out["servers.list"] = .list(sites.rows.prefix(200).map { site in
                var fields = only(site, ["name","state","ircState","enabled","ftpEnabled","authenticationHeld"]).fields
                if site["pool"] != .null { fields["pool"] = only(site["pool"], ["activeCount","maxSize","isConnected"]) }
                return .object(fields)
            })
        }
        if let spread = dashboard["spread.status"] {
            out["spread.status"] = .object(Dictionary(uniqueKeysWithValues: ["jobs","queued"].map { key in
                (key,J.list(spread[key].array.prefix(200).map { only($0, ["releaseName","state","section","startedAt","stopReason"]) }))
            }))
        }
        if let downloads = dashboard["downloads.list"] {
            out["downloads.list"] = .object(["items":.list(downloads.rows.prefix(200).map {
                only($0, ["releaseName","status","serverName","totalBytes","downloadedBytes","queuedAt"])
            }), "total":only(downloads,["total"])["total"]])
        }
        for key in ["alerts.list","problems.list"] {
            if let source = dashboard[key] {
                out[key] = .list(source.rows.prefix(500).map { item in
                    only(item, ["acknowledged","snoozedUntilUtc","severity"])
                })
            }
        }
        values = out
        updated = dates.filter { out[$0.key] != nil }
    }

    static func newKey() -> Data {
        SymmetricKey(size:.bits256).withUnsafeBytes { Data($0) }
    }
    private static let url = URL.cachesDirectory.appending(path:"overview-v1.sealed")
    private static func context(_ device:String) -> Data {
        Data(("GlDrive Remote overview v1/" + device).utf8)
    }
    func encrypted(key:Data,device:String) throws -> Data {
        guard key.count == 32 else { throw RemoteError.key }
        let data = try JSONEncoder().encode(self)
        guard data.count < 1024 * 1024,
              let packet = try AES.GCM.seal(data, using:SymmetricKey(data:key),
                                              authenticating:Self.context(device)).combined else { throw RemoteError.size }
        return packet
    }
    static func decrypt(_ data:Data,key:Data,device:String) throws -> Self {
        guard key.count == 32, data.count <= 1024 * 1024 + 28 else { throw RemoteError.size }
        let plain = try AES.GCM.open(.init(combined:data),using:SymmetricKey(data:key),authenticating:context(device))
        return try JSONDecoder().decode(Self.self,from:plain)
    }
    static func read(for pairing:Pairing) -> Self? {
        guard let key = pairing.snapshotKey, pairing.offer.enrolCode == nil,
              let data = try? Data(contentsOf:url, options:.mappedIfSafe) else { return nil }
        return try? decrypt(data,key:key,device:pairing.offer.pairedDeviceId)
    }
    func write(for pairing:Pairing) throws {
        guard let key = pairing.snapshotKey, pairing.offer.enrolCode == nil, !updated.isEmpty else { return }
        let packet = try encrypted(key:key,device:pairing.offer.pairedDeviceId)
        #if os(iOS)
        try packet.write(to:Self.url, options:[.atomic,.completeFileProtection])
        #else
        try packet.write(to:Self.url, options:.atomic)
        #endif
    }
    static func erase() { try? FileManager.default.removeItem(at:url) }
}
