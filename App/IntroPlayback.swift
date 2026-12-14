import Foundation

extension Notification.Name {
    static let replayGlDriveEye = Notification.Name("org.gldrive.remote.replayEye")
}

enum IntroFrequency:String, CaseIterable {
    case unlock = "Launch & unlock"
    case always = "Every open"
    case off = "Off"
}

// Inactive is transient during device authentication. Never consume an
// automatic presentation until it can actually play on the unlocked screen.
enum IntroPlayback {
    case waiting, background, replay, done

    mutating func activate(locked:Bool, frequency:IntroFrequency, reduceMotion:Bool) {
        if self == .background {
            self = frequency == .always || (frequency == .unlock && locked) ? .waiting : .done
        }
        if self == .waiting && (reduceMotion || frequency == .off) { self = .done }
    }

    func visible(active:Bool, locked:Bool, frequency:IntroFrequency, reduceMotion:Bool) -> Bool {
        guard active && !locked else { return false }
        return self == .replay || (self == .waiting && frequency != .off && !reduceMotion)
    }
}