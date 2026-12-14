import Foundation
import CryptoKit

extension Link {
    private func hello(_ pairing:Pairing) async throws {
        let hash = try await hello(pin:pairing.offer.publicKeyB64)
        proof = try pairing.sign(hash)
    }
    func authenticate(_ p: Pairing) async throws -> J {
        var auth: [String:J] = ["type":.string("auth"), "id":.string(p.offer.pairedDeviceId),
            "name":.string(p.name), "signature":.bytes(proof), "key":.bytes(p.loginPoint), "unlockKey":.bytes(p.unlockPoint)]
        if let code = p.offer.enrolCode { auth["enrolCode"] = .bytes(code) }
        try await send(auth)
        let result: J
        do { result = try await receive() }
        catch let e as URLError where [.timedOut,.cancelled,.notConnectedToInternet].contains(e.code) {
            throw RemoteError.offline
        } catch { throw RemoteError.unconfirmed }
        guard result["type"].text == "ready", result["v"].text == "1" else { throw RemoteError.wire }
        return result
    }

    // A discarded signed hello counts toward the PC's failed-login limit.
    // Try one route at a time, preserving the original order within each family.
    static func connect(_ p:Pairing,cellular:Bool = false) async throws -> Link {
        let candidates = routes(p.offer.endpoints,cellular:cellular)
        var failure = RemoteError.offline
        for address in candidates {
            try Task.checkCancellation()
            guard let url = Offer.endpoint(address) else { throw RemoteError.invalid }
            let link = Link(url)
            do {
                try await withTaskCancellationHandler {
                    let timeout = Task {
                        try await Task.sleep(for:.seconds(candidates.count > 1 ? 5 : 9))
                        link.close()
                    }
                    defer { timeout.cancel() }
                    try await link.hello(p)
                    try Task.checkCancellation()
                } onCancel: { link.close() }
                return link
            } catch {
                link.close()
                try Task.checkCancellation()
                let reason = error as? RemoteError ?? ((error as? URLError)?.code == .cannotConnectToHost ? .refused : .offline)
                if reason == .identity || failure == .offline { failure = reason }
            }
        }
        throw failure
    }
}

// The server intentionally closes failed authentication without an explanatory frame.
// A single lost ready frame must not erase a valid pairing or replay an enrolment secret.
struct AuthenticationRecovery {
    private(set) var interrupted = false
    mutating func failed(_ failure:RemoteError, enrolling:Bool) -> RemoteError {
        guard failure == .unconfirmed else { return failure }
        if interrupted { return enrolling ? .expired : .revoked }
        interrupted = true
        return .unconfirmed
    }
    func proof(for pairing:Pairing) -> Pairing {
        var copy = pairing
        if interrupted { copy.offer.enrolCode = nil }
        return copy
    }
}
