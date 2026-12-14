import Foundation
import CryptoKit
import Security
import LocalAuthentication

struct Pairing: Codable, Sendable {
    var offer: Offer
    let name: String
    let login, unlock, loginPoint, unlockPoint: Data
    var snapshotKey: Data?

    static func make(_ offer: Offer, _ name: String) throws -> Self {
        func create(_ presence: Bool) throws -> (Data, Data) {
            #if (targetEnvironment(simulator) && DEBUG) || (os(macOS) && REMOTE_PROTOCOL_TESTS)
            let key = P256.Signing.PrivateKey()
            return (key.rawRepresentation, key.publicKey.x963Representation)
            #else
            let flags: SecAccessControlCreateFlags = presence ? [.privateKeyUsage, .userPresence] : [.privateKeyUsage]
            guard SecureEnclave.isAvailable, let acl = SecAccessControlCreateWithFlags(nil,
                kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, flags, nil) else { throw RemoteError.key }
            let key = try SecureEnclave.P256.Signing.PrivateKey(accessControl: acl)
            return (key.dataRepresentation, key.publicKey.x963Representation)
            #endif
        }
        let (a, ap) = try create(false), (b, bp) = try create(true)
        return Self(offer: offer, name: name, login: a, unlock: b, loginPoint: ap, unlockPoint: bp)
    }

    func sign(_ digest: SHA256.Digest) throws -> Data {
        #if (targetEnvironment(simulator) && DEBUG) || (os(macOS) && REMOTE_PROTOCOL_TESTS)
        return try P256.Signing.PrivateKey(rawRepresentation: login).signature(for: digest).rawRepresentation
        #else
        return try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: login).signature(for: digest).rawRepresentation
        #endif
    }
    func approve(_ message: Data, fresh: Bool, reason: String) async throws -> Data {
        #if (targetEnvironment(simulator) && DEBUG) || (os(macOS) && REMOTE_PROTOCOL_TESTS)
        return try P256.Signing.PrivateKey(rawRepresentation: fresh ? unlock : login).signature(for: message).rawRepresentation
        #else
        let context = LAContext()
        context.localizedReason = reason
        defer { context.invalidate() }
        let key = try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: fresh ? unlock : login,
                                                            authenticationContext: context)
        return try key.signature(for: message).rawRepresentation
        #endif
    }

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "org.gldrive.remote",
         kSecAttrAccount as String: "paired-pc", kSecAttrSynchronizable as String: false]
    }
    func save() throws {
        var values: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(self),
                                    kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(Self.query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            values.merge(Self.query) { a, _ in a }
            status = SecItemAdd(values as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw RemoteError.key }
    }
    static func read() throws -> Pairing? {
        var q = query
        q[kSecReturnData as String] = true
        var value: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data else { throw RemoteError.key }
        return try JSONDecoder().decode(Self.self, from: data)
    }
    static func forget() throws {
        let result = SecItemDelete(query as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw RemoteError.key }
    }
}
