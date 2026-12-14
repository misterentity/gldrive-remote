import AppIntents
import Foundation
import WidgetKit

enum DriveQuestion:String,AppEnum {
    case downloads,races,storage,alerts,connection,overview
    static var typeDisplayRepresentation:TypeDisplayRepresentation { "GlDrive status" }
    static var caseDisplayRepresentations:[Self:DisplayRepresentation] {
        [.downloads:"Downloads",.races:"Races",.storage:"Storage",.alerts:"Alerts",.connection:"PC connection",.overview:"Overview"]
    }
}

struct AskGlDrive:AppIntent {
    static var title:LocalizedStringResource { "Check GlDrive" }
    static let description = IntentDescription("Ask your paired PC for a read-only status summary.")
    static var authenticationPolicy:IntentAuthenticationPolicy { .alwaysAllowed }
    @Parameter(title:"Status",default:.overview) var question:DriveQuestion
    init() {}
    init(_ question:DriveQuestion) { self.question = question }
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let answer = await VoiceAnswer.read(VoiceTopic(rawValue:question.rawValue) ?? .overview)
        return .result(dialog:"\(answer)")
    }
}

enum VoiceAnswer {
    static func read(_ question:VoiceTopic) async -> String {
        guard let grant = CarStore.grant,grant.expires > .now else {
            return "Open GlDrive Remote and enable CarPlay and Siri under This iPhone, or reconnect to renew access."
        }
        let live = await CarStore.refresh()
        guard let reading = live ?? CarStore.saved else {
            return "I couldn't reach GlDrive. Check the private connection and reopen GlDrive Remote on your iPhone."
        }
        if live != nil { WidgetCenter.shared.reloadAllTimelines() }
        let prefix = live == nil ? "PC unreachable. Last update at \(reading.date.formatted(date:.abbreviated,time:.shortened)). " : ""
        let s = reading.summary
        let answer:String
        switch question {
        case .overview: answer = "\(s.active) active downloads, \(s.races) races running and \(s.failed) failed downloads. "+(s.low ? "The download drive is low on space." : "")
        case .connection: answer = live != nil ? "Your GlDrive PC is reachable." : "Open GlDrive Remote to reconnect."
        case .downloads:
            answer = "\(s.active) active, \(s.waiting) queued. "+(s.percent.map { "\($0) complete. " } ?? "")+(s.rate.map { String(format:"%.1f mebibytes per second.",$0) } ?? "")
        case .races:
            answer = "\(s.races) running and \(s.queued) queued. "+(s.remaining.map { "\($0) files remaining. " } ?? "")+(s.direct > 0 ? "\(s.direct) direct FXP transfers." : "")
        case .alerts: answer = "The download list shows \(s.finished) completed and \(s.failed) failed."+(s.low ? " Storage is low." : "")
        case .storage: answer = s.free.map { (s.low ? "Low storage. " : "")+String(format:"%.1f gibibytes free on the download drive.",Double($0)/1073741824) } ?? "The PC couldn't report free space."
        }
        return prefix + answer
    }
}
