@main struct PairingLoadChecks {
    struct Locked: Error {}
    static func main() {
        var reads = 0
        func locked() throws -> String? { reads += 1; throw Locked() }
        func saved() throws -> String? { reads += 1; return "PC" }

        // iOS can start the app while the phone is locked. The keychain then refuses the read.
        var loader = PairingLoader()
        precondition(loader.load(locked) == nil && loader.unread)
        // Still locked: it stays unread, so the app must not offer a new pairing.
        precondition(loader.retry(locked) == nil && loader.unread)
        precondition(loader.retry(saved) == "PC" && !loader.unread)
        // Later returns to the app must not read again, because that would lock it each time.
        reads = 0
        precondition(loader.retry(saved) == nil && reads == 0)

        // A phone that was never paired is not unread.
        var fresh = PairingLoader()
        precondition(fresh.load { () -> String? in nil } == nil && !fresh.unread)
        print("Pairing load checks passed")
    }
}
