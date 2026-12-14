import Foundation
import CryptoKit
import Security

struct CarSummary:Codable,Hashable,Sendable {
    let active,waiting,finished,failed:Int
    let progress,rate:Double?
    let races,queued:Int
    let remaining:Int?
    let direct:Int
    let free:Int64?

    var low:Bool { free.map { $0 < 10_737_418_240 } ?? false }
    var storage:String { free.map { String(format:"%.1f GiB",Double($0)/1073741824) } ?? "Unknown" }
    var percent:String? { progress.map { "\(Int((max(0,min(1,$0))*100).rounded(.down)))%" } }
    var speed:String? { rate.map { String(format:"%.1f MiB/s",$0) } }
    var moving:Bool { active > 0 || races > 0 }
    static func decode(_ data:J) throws -> Self {
        try JSONDecoder().decode(Self.self,from:JSONEncoder().encode(data))
    }
}

struct CarReading:Codable,Hashable,Sendable {
    let summary:CarSummary
    let date:Date
    func current(_ now:Date)->Bool { (0..<60).contains(now.timeIntervalSince(date)) }
}

struct CarGrant:Codable,Sendable {
    let id:String
    let pin:Data
    let secret:Data
    let routes:[String]
    let expires:Date
}

enum CarStore {
    // The primary pairing and session signing keys stay in the app-only access group.
    private static func query(_ name:String) throws -> [String:Any] {
        guard let group = Bundle.main.object(forInfoDictionaryKey:"CarAccessGroup") as? String,
              group.hasSuffix(".carstatus"),!group.contains("$") else { throw RemoteError.key }
        return [kSecClass as String:kSecClassGenericPassword,kSecAttrAccessGroup as String:group,
                kSecAttrService as String:"GlDrive dashboard v1",kSecAttrAccount as String:name,
                kSecAttrSynchronizable as String:false]
    }
    private static func put<T:Encodable>(_ name:String,_ value:T) throws {
        let key = try query(name)
        let data = [kSecValueData as String:try JSONEncoder().encode(value)]
        var status = SecItemUpdate(key as CFDictionary,data as CFDictionary)
        if status == errSecItemNotFound {
            var new = key
            new[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            new[kSecValueData as String] = data[kSecValueData as String]
            status = SecItemAdd(new as CFDictionary,nil)
        }
        guard status == errSecSuccess else { throw RemoteError.key }
    }
    private static func read<T:Decodable>(_ name:String)->T? {
        guard var key = try? query(name) else { return nil }
        key[kSecReturnData as String] = true
        var result:CFTypeRef?
        guard SecItemCopyMatching(key as CFDictionary,&result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(T.self,from:data)
    }
    static var grant:CarGrant? { read("access") }
    static var saved:CarReading? {
        guard let access = grant,access.expires > .now,let found:CarReading = read("last-"+access.id),
              Date.now.timeIntervalSince(found.date) < 86400 else { return nil }
        return found
    }
    static func enable(_ access:CarGrant) throws { try put("access",access) }
    static func record(_ reading:CarReading,for access:CarGrant) throws {
        guard let latest = grant,latest.secret == access.secret,latest.expires > .now else { throw RemoteError.revoked }
        try put("last-"+access.id,reading)
    }
    static func clear() {
        let names = ["access"] + (grant.map { ["last-"+$0.id] } ?? [])
        for name in names {
            if let key = try? query(name) { SecItemDelete(key as CFDictionary) }
        }
    }

    static func refresh() async -> CarReading? {
        guard let access = grant,access.expires > .now else { return nil }
        let deadline = Date.now.addingTimeInterval(7)
        for route in access.routes.prefix(4) {
            guard Date.now < deadline,!Task.isCancelled else { break }
            guard let url = Offer.endpoint(route) else { continue }
            let link = Link(url)
            let seconds = min(3.25,max(0.2,deadline.timeIntervalSinceNow))
            let timeout = Task { try await Task.sleep(for:.seconds(seconds)); link.close() }
            defer { timeout.cancel(); link.close() }
            do {
                let summary = try await withTaskCancellationHandler {
                    let hash = try await link.hello(pin:access.pin)
                    let proof = HMAC<SHA256>.authenticationCode(for:Data(hash),using:SymmetricKey(data:access.secret))
                    try await link.send(["type":.string("car_status"),"id":.string(access.id),"proof":.bytes(Data(proof))])
                    let response = try await link.receive()
                    guard response["type"].text == "car_status" else { throw RemoteError.wire }
                    return try CarSummary.decode(response["data"])
                } onCancel: { link.close() }
                let result = CarReading(summary:summary,date:.now)
                try record(result,for:access)
                return result
            } catch RemoteError.revoked { return nil }
            catch { continue }
        }
        return nil
    }
}
