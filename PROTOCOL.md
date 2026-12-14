# GlDrive Remote v1

A native WebSocket listener uses GET /remote with binary messages on selected private interface addresses. The loopback control API is separate. Browser-originated upgrades, wildcard binds, public addresses, public source networks, unexpected endpoints and bearer-token authentication are excluded. The app uses literal private IPs, an ephemeral URL session, a pinned desktop key and a redirect veto.

## Enrollment

The gldrive pairing URL carries unpadded URL-safe base64 JSON with protocol version, endpoint URLs, a random 32-byte enrollment secret, a public desktop signing point, a device ID and scope. Binary JSON fields use standard base64. The desktop stores the offer in memory until cancellation, consumption, replacement or ten-minute expiry. The private desktop signing key and paired public keys are protected with Windows DPAPI. The phone stores the desktop identity, endpoints and device key references in a device-only Keychain item.

## Channel

1. The phone sends hello v1 with a fresh P-256 ECDH public point. The desktop responds with hello_ack v1, its own ephemeral point and a P-256 ECDSA signature on the transcript hash. Points use the 65-byte uncompressed X9.63 format. Signatures use the 64-byte raw r and s format.
2. The transcript hash is SHA-256 of UTF-8 GlDrive Remote v1 followed by the phone and desktop ephemeral points in that order. The phone checks the signature against the paired public key before sending authentication material.
3. Both peers derive two 32-byte keys with HKDF-SHA256 over the shared secret and the transcript hash as salt. The info strings are phone-to-pc and pc-to-phone. Each direction has a separate 96-bit AES-GCM nonce, four zero bytes followed by an unsigned 64-bit big-endian message counter starting at zero. The transcript hash is authenticated data. The wire frame contains ciphertext followed by the 16-byte authentication tag.
4. The encrypted auth message identifies the phone and proves its login key with a signature on the transcript hash. Initial enrollment also supplies the one-use secret, device name, and distinct public keys for login and fresh user presence. A ready message contains current endpoints, scope, version and unlock duration.
5. Requests carry UUIDs. The tools, call, job and unpair messages receive matching responses. Changed events coalesce and carry an area only. Endpoint updates use a separate authenticated frame. The phone never retries a write automatically.

## Optional dashboard status

A desktop advertising `ready.carStatus` supports the authenticated `car` request. The `enable` operation issues a random 32-byte read-only secret and a summary. The phone renews access on reconnection, polls with `read` while active and can send `disable` to invalidate the grant. The PC holds grants in memory for up to 24 hours and invalidates them on pairing changes or restart.

For a background reading, establish a new encrypted channel and verify the pinned desktop key. Send `car_status` with the paired device ID and an HMAC-SHA256 proof over the fresh handshake hash keyed by the dashboard secret. A successful response contains only the aggregate summary. The channel closes without starting an interactive session. Optional progress, rate in MiB/s, remaining file count and free bytes may be unavailable. Completed and failed counts describe entries currently in the download list.

The app and widget share a device-only Keychain group accessible after first unlock. It holds the short-lived access secret, PC identity, private routes and latest aggregate reading. The normal pairing stays in the app's private group. Switching off dashboard access removes the shared items locally even when the PC cannot be reached.

### Voice commands

The voice assistant uses the same dashboard channel for spoken summaries. Optional pause and resume commands on the foreground iPhone use the existing authenticated tool channel. They require full access, an explicit local opt-in, one eligible item, spoken confirmation and a second live lookup within 30 seconds on the same connection. No extra authority is granted to widgets, Siri status shortcuts or the optional CarPlay scene. A submitted change is never replayed on reconnect.

## Apple Watch

WatchConnectivity carries a single versioned status request and an aggregate JSON response. Only an exact status-v1 message can request an update. The paired iPhone checks the opt-in and the dashboard grant. The phone also publishes the last reading through application context. Only aggregate metrics, timestamps and availability are serialized. The watch has no GlDrive signing, enrollment, dashboard or PC credentials. Replies over 4 KiB, expired readings and out-of-order updates are ignored for display. The watch marks updates as old after 60 seconds and hides them when their grant expires or they reach 24 hours.

## Reviewed media cleanup

GlDrive 3.20.55 advertises `suggested`, `versions`, `duplicates`, `old`, `largest` and `samples` in the cleanup.scan schema. The phone requests 250 rows per page with offset and limit. The existing folders response carries one path per media row, a reason, a revision and either a proposed retained duplicate (keepPath) or an edition for manual comparison (comparePath and compareSize). Only keepPath indicates a candidate for byte comparison.

A media cleanup.delete request must include one exact reviewed revision per selected path in the same root and kind. The PC rescans before deletion, checks protection and paths, opens the selected files exclusively, holds the comparison files open and verifies all duplicate bytes before committing the batch. The final deletion phase is not transactional. Rescan after a failure. Saved scans and dashboard grants never authorize deletion.

## Approval

The server creates a one-use ticket and hashes a serialized binding containing the request ID, name, arguments, target description, ticket and session transcript. Revision-bound desktop operations include the revision in the approval description. The phone signs the digest as message bytes with ECDSA-SHA256. Fresh approval uses the user-presence key. Subsequent signatures use the login key during the short unlock interval. A missing signature denies the request. The server rejects expired, replayed and invalid responses. The unlock window belongs to the active session and ends on Lock or disconnect.

## Recovery and local data

When a signed hello succeeds but the ready frame is lost, the client tries to confirm enrollment using a fresh session and the login signature alone. The server may already have consumed the code. The client never retries a desktop action during this check. Repeated sign-in failures are reported as a possible expired pairing or revocation. A timeout alone cannot prove revocation.

The iPhone encrypts an allowlisted summary of the dashboard with a separate random AES-256-GCM key stored in its device-only pairing record. Authenticated data binds the snapshot to the paired device ID and cache format. The file uses complete data protection in the app cache directory. Deleting the pairing removes the decryption key. Changes in scope, revocation, unpairing and disabling offline storage clear the snapshot. A saved overview is for reading only.

This is an application-specific protocol using CryptoKit and .NET cryptographic primitives. Interoperability tests are not a cryptographic audit. Independent protocol and threat-model review are still advisable before wider distribution.
