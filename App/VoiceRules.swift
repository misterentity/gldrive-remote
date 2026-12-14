import Foundation

enum VoiceTopic:String,CaseIterable,Sendable {
    case downloads,races,storage,alerts,connection,overview
}

struct VoiceChange:Equatable,Sendable {
    let race:Bool
    let pause:Bool
    var action:String { pause ? "pause" : "resume" }
    var noun:String { race ? "race" : "download" }
    var tool:String { (race ? "spread." : "downloads.") + action }
    var status:String { pause ? (race ? "Running" : "Downloading") : "Paused" }
    var query:String { race ? "spread.status" : "downloads.list" }
    var filter:[String:J] { race ? [:] : ["status":.string(status),"limit":.number(2)] }

    // Refuse a partial result, an ambiguous queue, or an unaddressable row.
    func uniqueTarget(_ result:J)->[String:J]? {
        let rows = result[race ? "jobs" : "items"].array
        guard race || (result["total"] == .number(1) && rows.count == 1) else { return nil }
        let eligible = rows.filter { $0[race ? "state" : "status"].text == status }
        guard eligible.count == 1,let item = eligible.first,!item["id"].text.isEmpty else { return nil }
        if race { return ["id":item["id"]] }
        guard !item["serverId"].text.isEmpty else { return nil }
        return ["serverId":item["serverId"],"id":item["id"]]
    }
}

enum VoiceRequest:Equatable,Sendable {
    case check(VoiceTopic), change(VoiceChange), help, confirm, stop, unknown
    static func parse(_ speech:String)->Self {
        var words = speech.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        if words.first == "please" { words.removeFirst() }
        if words.last == "please" { words.removeLast() }
        let phrase = words.joined(separator:" ")
        switch phrase {
        case "stop","cancel","never mind","no","goodbye": return .stop
        case "confirm": return .confirm
        case "help","what can i ask","what can you do": return .help
        default: break
        }
        if let verb = words.first,["pause","resume"].contains(verb) {
            let rest = words.dropFirst().joined(separator:" ")
            if ["download","the download","my download","race","the race","my race"].contains(rest) {
                return .change(VoiceChange(race:words.last == "race",pause:verb == "pause"))
            }
            return .unknown
        }
        let tokens = Set(words)
        guard tokens.isDisjoint(with:["delete","remove","cancel","restart","stop","start","clear","pause","resume","retry","confirm"]) else { return .unknown }
        if !tokens.isDisjoint(with:["space","storage","disk","drive","free"]) { return .check(.storage) }
        if !tokens.isDisjoint(with:["alerts","notifications","errors","failed","failures","completed","warnings"]) { return .check(.alerts) }
        if !tokens.isDisjoint(with:["connection","connected","pc","computer","online","reachable","offline"]) { return .check(.connection) }
        if !tokens.isDisjoint(with:["races","race","racing","fxp","remaining"]) || phrase.contains("f x p") { return .check(.races) }
        if !tokens.isDisjoint(with:["downloads","download","downloading","progress","speed","fast","queue"]) { return .check(.downloads) }
        if !tokens.isDisjoint(with:["summary","overview","status","transfers","update"]) { return .check(.overview) }
        return .unknown
    }
}

struct PendingVoiceChange:Sendable {
    let change:VoiceChange
    let target:[String:J]
    let session:UUID
    let created:Date
    func permits(_ result:J,session current:UUID,now:Date)->Bool {
        session == current && (0..<30).contains(now.timeIntervalSince(created)) && change.uniqueTarget(result) == target
    }
}
