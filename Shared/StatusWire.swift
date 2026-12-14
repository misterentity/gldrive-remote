import Foundation
import CryptoKit

enum RemoteError: String, Error, LocalizedError {
    case invalid = "Use the one-time code shown in Settings → Remote."
    case identity = "The PC’s identity changed. Verify the PC, then pair again."
    case unconfirmed = "Sign-in interrupted. Checking the pairing again…"
    case revoked = "Device unrecognized or revoked. Check paired devices on the PC."
    case expired = "Pairing refused. Generate a new code on your PC."
    case key = "Device key unavailable. Check your device passcode."
    case wire = "Incompatible or damaged message."
    case offline = "PC unreachable. Check the private network."
    case refused = "GlDrive is closed or remote access is off."
    case lost = "Connection lost. Check the current state before repeating an action."
    case size = "Request exceeds 64 KiB."
    var errorDescription: String? { rawValue }
}

struct Offer: Codable, Sendable {
    let v: Int
    var endpoints: [String]
    var enrolCode: Data?
    let publicKeyB64: Data
    let pairedDeviceId: String
    let scope: String

    static func manualTailnet(_ input:String,port:Int) -> String? {
        let ip = input.trimmingCharacters(in:.whitespacesAndNewlines)
        var v4 = in_addr()
        guard inet_pton(AF_INET,ip,&v4) == 1 else { return nil }
        let address = "ws://\(ip):\(port)/remote"
        return endpoint(address) != nil && tailnet(address) ? address : nil
    }
    static func tailnet(_ address:String) -> Bool {
        guard let host = URLComponents(string:address)?.host else { return false }
        let ip = host.trimmingCharacters(in:CharacterSet(charactersIn:"[]"))
        var v4 = in_addr()
        if inet_pton(AF_INET,ip,&v4) == 1 { return UInt32(bigEndian:v4.s_addr) >> 22 == 0x191 }
        var v6 = in6_addr()
        guard inet_pton(AF_INET6,ip,&v6) == 1 else { return false }
        return withUnsafeBytes(of:&v6) { $0.starts(with:[0xfd,0x7a,0x11,0x5c,0xa1,0xe0]) }
    }

    static func endpoint(_ text: String) -> URL? {
        guard let c = URLComponents(string: text), c.scheme == "ws", c.path == "/remote",
              c.user == nil, c.password == nil, c.query == nil, c.fragment == nil,
              let port = c.port, (1...65535).contains(port), let host = c.host,
              !host.contains("%") else { return nil }
        let ip = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        var raw = in_addr()
        var ipv6 = in6_addr()
        if inet_pton(AF_INET, ip, &raw) == 1 {
            let v = UInt32(bigEndian: raw.s_addr)
            #if (targetEnvironment(simulator) && DEBUG) || (os(macOS) && REMOTE_PROTOCOL_TESTS)
            if ip == "127.0.0.1", ProcessInfo.processInfo.environment["GLDRIVE_FIXTURE"] != nil { return c.url }
            #endif
            if v >> 24 == 10 || v >> 20 == 0xac1 || v >> 16 == 0xc0a8 ||
                v >> 16 == 0xa9fe || v >> 22 == 0x191 { return c.url }
        } else if inet_pton(AF_INET6, ip, &ipv6) == 1,
                  withUnsafeBytes(of: &ipv6, { $0[0] & 0xfe == 0xfc }) { return c.url }
        return nil
    }

    static func read(_ link: String) throws -> Self {
        guard link.utf8.count < 8192, let c = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              c.scheme == "gldrive", c.host == "pair",
              var text = c.queryItems?.first(where: { $0.name == "offer" })?.value else { throw RemoteError.invalid }
        text = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        text += String(repeating: "=", count: (4 - text.count % 4) % 4)
        guard let bytes = Data(base64Encoded: text), let o = try? JSONDecoder().decode(Self.self, from: bytes),
              o.v == 1, o.enrolCode?.count == 32, o.pairedDeviceId.utf8.count == 32,
              o.pairedDeviceId.allSatisfy(\.isHexDigit), ["full","limited"].contains(o.scope),
              (1...16).contains(o.endpoints.count), o.endpoints.allSatisfy({ endpoint($0) != nil }),
              (try? P256.Signing.PublicKey(x963Representation: o.publicKeyB64)) != nil else { throw RemoteError.invalid }
        return o
    }
}

enum J: Codable, Hashable, Sendable {
    case null, flag(Bool), number(Decimal), string(String), list([J]), object([String: J])
    init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer()
        if box.decodeNil() { self = .null }
        else if let b = try? box.decode(Bool.self) { self = .flag(b) }
        else if let s = try? box.decode(String.self) { self = .string(s) }
        else if let n = try? box.decode(Decimal.self) { self = .number(n) }
        else if let a = try? box.decode([J].self) { self = .list(a) }
        else { self = .object(try box.decode([String: J].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var box = encoder.singleValueContainer()
        switch self {
        case .null: try box.encodeNil()
        case .flag(let v): try box.encode(v)
        case .number(let v): try box.encode(v)
        case .string(let v): try box.encode(v)
        case .list(let v): try box.encode(v)
        case .object(let v): try box.encode(v)
        }
    }
    var text: String {
        switch self {
        case .string(let s): s
        case .flag(let b): b ? "true" : "false"
        case .number(let n): n.description
        default: ""
        }
    }
    var double: Double { Double(text) ?? 0 }
    var yes: Bool { self == .flag(true) }
    var fields: [String: J] { if case .object(let v) = self { return v }; return [:] }
    var array: [J] { if case .list(let a) = self { return a }; return [] }
    subscript(_ key: String) -> J { fields[key] ?? .null }
    var data: Data { get throws { guard let d = Data(base64Encoded: text) else { throw RemoteError.wire }; return d } }
    static func bytes(_ data: Data) -> Self { .string(data.base64EncodedString()) }
    var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        return (try? String(decoding: encoder.encode(self), as: UTF8.self)) ?? ""
    }
}

private final class DirectOnly: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

actor Link {
    nonisolated let endpointAddress:String
    private let session: URLSession
    private let socket: URLSessionWebSocketTask
    private var reader: SymmetricKey?
    private var writer: SymmetricKey?
    private var aad = Data()
    private var rx: UInt64 = 0, tx: UInt64 = 0
    var proof = Data()
    private var sendTail: Task<Void, Error>?
    init(_ url: URL) {
        endpointAddress = url.absoluteString
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForRequest = 9
        session = URLSession(configuration: config, delegate: DirectOnly(), delegateQueue: nil)
        socket = session.webSocketTask(with: url)
        socket.maximumMessageSize = 4194304 + 1040
    }
    nonisolated func close() { socket.cancel(); session.invalidateAndCancel() }
    private func read() async throws -> Data {
        guard case let .data(data) = try await socket.receive() else { throw RemoteError.wire }
        return data
    }
    func hello(pin identity:Data) async throws -> SHA256.Digest {
        socket.resume()
        let own = P256.KeyAgreement.PrivateKey()
        let point = own.publicKey.x963Representation
        let request = J.object(["type": .string("hello"), "v": .number(1), "key": .bytes(point)])
        try await socket.send(.data(JSONEncoder().encode(request)))
        let frame = try await read()
        guard frame.count < 2048 else { throw RemoteError.wire }
        let ack = try JSONDecoder().decode(J.self, from: frame)
        guard ack["type"].text == "hello_ack", ack["v"].text == "1" else { throw RemoteError.wire }
        let other = try ack["key"].data
        let hash = SHA256.hash(data: Data("GlDrive Remote v1".utf8) + point + other)
        let pin = try P256.Signing.PublicKey(x963Representation: identity)
        let sig = try P256.Signing.ECDSASignature(rawRepresentation: ack["signature"].data)
        guard pin.isValidSignature(sig, for: hash) else { throw RemoteError.identity }
        let shared = try own.sharedSecretFromKeyAgreement(with: P256.KeyAgreement.PublicKey(x963Representation: other))
        aad = Data(hash)
        func derive(_ name: String) -> SymmetricKey {
            shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(hash), sharedInfo: Data(name.utf8), outputByteCount: 32)
        }
        reader = derive("pc-to-phone")
        writer = derive("phone-to-pc")
        return hash
    }
    private func nonce(_ n: UInt64) throws -> AES.GCM.Nonce {
        try AES.GCM.Nonce(data: Data(repeating: 0, count: 4) + withUnsafeBytes(of: n.bigEndian) { Data($0) })
    }
    func send(_ message: [String: J]) async throws {
        let data = try JSONEncoder().encode(message)
        guard data.count <= 65536 else { throw RemoteError.size }
        guard let writer else { throw RemoteError.offline }
        let box = try AES.GCM.seal(data, using: writer, nonce: nonce(tx), authenticating: aad)
        tx += 1
        let packet = box.ciphertext + box.tag
        let prior = sendTail
        let next = Task {
            try await prior?.value
            try await socket.send(.data(packet))
        }
        sendTail = next
        try await next.value
    }
    func receive() async throws -> J {
        let data = try await read()
        guard let reader, data.count >= 16 else { throw RemoteError.wire }
        let box = try AES.GCM.SealedBox(nonce: nonce(rx), ciphertext: data.dropLast(16), tag: data.suffix(16))
        rx += 1
        return try JSONDecoder().decode(J.self, from: AES.GCM.open(box, using: reader, authenticating: aad))
    }
    static func routes(_ addresses:[String],cellular:Bool)->[String] {
        var seen = Set<String>()
        let values = addresses.filter { seen.insert($0).inserted }
        let privateRoutes = values.filter { !Offer.tailnet($0) }
        let tail = values.filter(Offer.tailnet)
        let vpn = tail.filter { !$0.contains("[") } + tail.filter { $0.contains("[") }
        return cellular ? vpn + privateRoutes : privateRoutes + vpn
    }
}
