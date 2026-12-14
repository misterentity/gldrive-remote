// R0 interoperability check only. SSH authenticates the test peers and carries the
// public test keys. No GlDrive API, pairing records or production secrets are used.
using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

if (args.Length != 2 || !Regex.IsMatch(args[0], @"^[A-Za-z0-9_][A-Za-z0-9_.@-]*$") ||
    !Regex.IsMatch(args[1], @"^/[A-Za-z0-9._/-]+$"))
    throw new ArgumentException("Usage: Interop user@mac /absolute/path/to/Peer.swift");

var start = new ProcessStartInfo("ssh") {
    RedirectStandardInput = true, RedirectStandardOutput = true, UseShellExecute = false,
    StandardInputEncoding = new UTF8Encoding(false)
};
foreach (var arg in new[] { "-T", "-o", "StrictHostKeyChecking=yes", "-o", "ConnectTimeout=10",
                            args[0], "swift " + args[1] })
    start.ArgumentList.Add(arg);
using var peer = Process.Start(start)!;
using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(90));
try {
    using var signing = ECDsa.Create(ECCurve.NamedCurves.nistP256);
    using var exchange = ECDiffieHellman.Create(ECCurve.NamedCurves.nistP256);
    var desktop = Point(exchange.ExportParameters(false));
    Send(Point(signing.ExportParameters(false)));
    var device = await Receive();
    var phone = await Receive();
    using var verifier = ECDsa.Create(Import(device));
    using var remote = ECDiffieHellman.Create(Import(phone));
    byte[] transcript = [.. "GlDrive R0 v1"u8, .. phone, .. desktop];
    var hash = SHA256.HashData(transcript);
    Send(desktop);
    Send(signing.SignHash(hash, DSASignatureFormat.IeeeP1363FixedFieldConcatenation));
    var secret = exchange.DeriveRawSecretAgreement(remote.PublicKey);
    byte[] Key(string label) => HKDF.DeriveKey(HashAlgorithmName.SHA256, secret, 32, hash, Encoding.UTF8.GetBytes(label));
    using var inbound = new AesGcm(Key("phone-to-pc"), 16);
    using var outbound = new AesGcm(Key("pc-to-phone"), 16);
    CryptographicOperations.ZeroMemory(secret);

    // Both fresh directional keys are used for exactly one frame at counter zero.
    var packet = await Receive();
    Require(packet.Length == 80, "Unexpected auth packet");
    byte[] auth = new byte[64], nonce = new byte[12];
    inbound.Decrypt(nonce, packet[..64], packet[64..], auth, hash);
    Require(verifier.VerifyHash(hash, auth), "Device signature");
    var changed = (byte[])hash.Clone();
    changed[0] ^= 1;
    Require(!verifier.VerifyHash(changed, auth), "Changed transcript accepted");
    nonce[11] = 1;
    try {
        inbound.Decrypt(nonce, packet[..64], packet[64..], auth, hash);
        throw new InvalidDataException("Replay accepted at counter 1");
    } catch (AuthenticationTagMismatchException) { }
    byte[] ready = "ready"u8.ToArray(), cipher = new byte[ready.Length], tag = new byte[16];
    outbound.Encrypt(new byte[12], ready, cipher, tag, hash);
    Send([..cipher, ..tag]);
    Require((await Receive()).SequenceEqual("ok"u8.ToArray()), "Missing peer confirmation");
    await peer.WaitForExitAsync(timeout.Token);
    Require(peer.ExitCode == 0, "Peer exited abnormally");
    Console.WriteLine("PASS: .NET and CryptoKit exchanged signed P-256 keys, auth and ready. Altered signatures, frames and wrong counters rejected.");
} finally {
    if (!peer.HasExited) peer.Kill();
}

void Send(byte[] bytes) {
    peer.StandardInput.WriteLine(Convert.ToBase64String(bytes));
    peer.StandardInput.Flush();
}
async Task<byte[]> Receive() {
    var line = await peer.StandardOutput.ReadLineAsync(timeout.Token);
    return Convert.FromBase64String(line ?? throw new EndOfStreamException("No response from Swift peer"));
}
static void Require(bool ok, string check) {
    if (!ok) throw new InvalidDataException(check);
}
static byte[] Point(ECParameters key) => [4, ..key.Q.X!, ..key.Q.Y!];
static ECParameters Import(byte[] point) {
    Require(point.Length == 65 && point[0] == 4, "Expected uncompressed P-256");
    return new() { Curve = ECCurve.NamedCurves.nistP256, Q = new() { X = point[1..33], Y = point[33..] } };
}
