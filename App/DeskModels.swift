import Foundation

extension J {
    var mounted:Bool { ["Mounted","Connected"].contains(self["state"].text) || self["pool"]["isConnected"].yes }
    var siteState:String {
        if self["authenticationHeld"].yes { return "Held" }
        if self["enabled"] == .flag(false) { return "Disabled" }
        if self["ftpEnabled"] == .flag(false) { return "IRC only" }
        return mounted ? "Online" : "Offline"
    }
    var inventoryTitle:String {
        let identity = self["identity"]
        let episode = identity["season"] == .null ? "" : "S\(identity["season"].text) E\(identity["episode"].text)"
        return [identity["title"].text,identity["year"].text,episode].summaryLine
    }
    var inventoryDetail:String {
        [self["identity"]["quality"].text.qualityTitle,self["source"].text,
         self["verifiedOnDisk"].yes ? "Verified on disk" : "Unverified path"].summaryLine
    }
    var conversations:[ChatTarget] {
        var seen = Set<String>(), items = [ChatTarget]()
        let channels = self["channels"].array
        let unread = self["unreadTargets"].array
        let names = channels.map { $0["name"].text } + self["targets"].array.map(\.text) + unread.map { $0["target"].text } + ["*"]
        for name in names {
            let key = name.lowercased()
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            let channel = channels.first { $0["name"].text.lowercased() == key }
            let counts = unread.first { $0["target"].text.lowercased() == key } ?? .null
            items.append(ChatTarget(id:name,channel:channel,counts:counts))
        }
        return items.sorted {
            if $0.unread != $1.unread { return $0.unread > $1.unread }
            return $0.id.localizedStandardCompare($1.id) == .orderedAscending
        }
    }
}
struct ChatTarget:Identifiable {
    let id:String
    let channel:J?
    let counts:J
    var kind:String { id == "*" ? "System" : channel != nil || id.hasPrefix("#") || id.hasPrefix("&") ? "Channels" : "Private" }
    var title:String { id == "*" ? "System messages" : id }
    var unread:Int { Int(counts["messages"].text) ?? 0 }
    var summary:String {
        guard let channel else { return kind == "Channels" ? "History" : kind == "Private" ? "Direct message" : "" }
        return ["\(channel["nicks"].array.count) members",channel["topic"].text].summaryLine
    }
    static func valid(_ name:String) -> Bool {
        !name.isEmpty && name != "*" && !name.contains { $0.isWhitespace || $0 == "," || $0 == ":" || $0.isNewline }
    }
}
