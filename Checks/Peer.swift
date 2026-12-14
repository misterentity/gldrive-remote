// Disposable CryptoKit peer for the R0 desktop test. No persistent identities.
import Foundation
import CryptoKit

enum CheckError: Error { case invalidInput, signature, alteredDataAccepted, missingReady }

func receive() throws -> Data {
    guard let line = readLine(), let bytes = Data(base64Encoded: line.trimmingCharacters(in: .whitespacesAndNewlines)) else {
        throw CheckError.invalidInput
    }
    return bytes
}

func send(_ bytes: Data) {
    FileHandle.standardOutput.write(Data((bytes.base64EncodedString() + "\n").utf8))
}

let signing = P256.Signing.PrivateKey()
let ephemeral = P256.KeyAgreement.PrivateKey()
let pin = try P256.Signing.PublicKey(x963Representation: receive())
let phone = ephemeral.publicKey.x963Representation
send(signing.publicKey.x963Representation)
send(phone)
let desktop = try receive()
let signed = try P256.Signing.ECDSASignature(rawRepresentation: receive())
let transcript = Data("GlDrive R0 v1".utf8) + phone + desktop
let digest = SHA256.hash(data: transcript)
guard pin.isValidSignature(signed, for: digest),
      !pin.isValidSignature(signed, for: SHA256.hash(data: transcript + Data([1]))),
      !signing.publicKey.isValidSignature(signed, for: digest) else { throw CheckError.signature }

let remote = try P256.KeyAgreement.PublicKey(x963Representation: desktop)
let secret = try ephemeral.sharedSecretFromKeyAgreement(with: remote)
let hash = Data(digest)
func key(_ direction: String) -> SymmetricKey {
    secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: hash,
        sharedInfo: Data(direction.utf8), outputByteCount: 32)
}
let nonce = try AES.GCM.Nonce(data: Data(repeating: 0, count: 12))
let auth = try signing.signature(for: digest).rawRepresentation
let sealed = try AES.GCM.seal(auth, using: key("phone-to-pc"), nonce: nonce, authenticating: hash)
send(sealed.ciphertext + sealed.tag)
let packet = try receive()
guard packet.count == 21 else { throw CheckError.invalidInput }
func open(_ bytes: Data) throws -> Data {
    let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: bytes.dropLast(16), tag: bytes.suffix(16))
    return try AES.GCM.open(box, using: key("pc-to-phone"), authenticating: hash)
}
guard try open(packet) == Data("ready".utf8) else { throw CheckError.missingReady }
var changed = packet
changed[0] ^= 1
guard (try? open(changed)) == nil else { throw CheckError.alteredDataAccepted }
send(Data("ok".utf8))
