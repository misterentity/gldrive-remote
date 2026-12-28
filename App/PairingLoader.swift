// iOS can start the app in the background while the phone is locked. The keychain
// refuses to read the pairing then, which is not the same as having no pairing.
struct PairingLoader {
    private(set) var unread = false

    mutating func load<Saved>(_ read:() throws -> Saved?) -> Saved? {
        do {
            let saved = try read()
            unread = false
            return saved
        } catch {
            unread = true
            return nil
        }
    }
    mutating func retry<Saved>(_ read:() throws -> Saved?) -> Saved? { unread ? load(read) : nil }
}
