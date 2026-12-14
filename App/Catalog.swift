import Foundation

extension J {
    var rows: [J] {
        if case .list(let a) = self { return a }
        for key in ["items","results","problems","alerts","entries","servers","messages","history","rows","jobs","channels","requests"] {
            if case .list(let a) = self[key] { return a }
        }
        return []
    }
    func first(_ keys: String...) -> String {
        for k in keys where !self[k].text.isEmpty { return self[k].text }
        return ""
    }
    var label: String {
        if !self["alert"]["title"].text.isEmpty { return self["alert"]["title"].text }
        let title = first("releaseName","release","title","name","summary","message","text","fileName","channel","tool","target","path","id")
        return title.isEmpty ? text : title
    }
    var readOnly: Bool { self["annotations"]["readOnlyHint"].yes }
    var operation: String { self["name"].text }
    var family: String { String(operation.prefix { $0 != "." && $0 != "_" }) }
    var action: String {
        switch operation {
        case "search.query": "Search across sites"
        case "wishlist.list": "Wishlist"
        case "stats.summary": "Transfer statistics"
        case "ops.timeline": "Activity timeline"
        case "servers.list": "Server connections"
        case "spread.status": "Active races"
        case "spread.start": "Start a race"
        case "spread.history": "Race history"
        case "spread.report": "Race statistics"
        case "downloads.list": "Transfer queue"
        case "problems.list": "Standing problems"
        case "alerts.list": "Alert inbox"
        case "notifications.list": "Release feed"
        case "credentials_manage": "Manage credentials"
        case "approvals.list": "Pending approvals"
        case "approvals.decide": "Review decision"
        case "app.status": "Desktop status"
        default: String(operation.dropFirst(family.count+1)).pretty
        }
    }
}
extension String {
    var pretty: String {
        replacingOccurrences(of:"_",with:" ").replacingOccurrences(of:"([a-z])([A-Z])",with:"$1 $2",options:.regularExpression).capitalized
    }
}
enum Route: Hashable {
    case station(String)
    case group(String), tools(String), advanced(String,[String:J]), advancedFile(J)
    case matches, channels(String), pre(String), preDetail(J), upcoming, program(J), feed
    case find(String,String,String), release(J,String), wishes, wishInfo(String), episodes(String,String)
    case raceSetup([String:J]), raceQueue(J), history, racesLive(J)
    static func screen(_ name:String,_ args:[String:J] = [:]) -> Self {
        switch name {
        case "notifications.list","feed.views": return .feed
        case "upcoming.movies": return .upcoming
        case "wishlist.list": return .wishes
        case "wishlist.wanted": return .matches
        case "wishlist.upsert" where args["item"] == nil: return .wishlist(.null)
        case "search.query": return .find(args["query"]?.text ?? "",args["serverId"]?.text ?? "","")
        case "spread.start": return .raceSetup(args)
        case "spread.history": return .history
        default: return .action(name,args)
        }
    }
    case action(String,[String:J] = [:])
    case detail(String,J)
    case device, settings, newServer, wishlist(J), chat(String,String), files(String,String)
}
struct SectionInfo {
    static let groups: [([String],String,String)] = [
        (["search"],"Search","magnifyingglass"),(["wishlist"],"Wishlist","star"),
        (["notifications","feed"],"Notifications","bell.badge"),(["upcoming"],"Upcoming","calendar"),(["alerts","problems"],"Alerts & problems","bell"),(["irc"],"IRC","bubble.left.and.bubble.right"),
        (["ftp"],"Remote files","folder"),(["stats"],"Statistics","chart.bar"),(["release"],"Release dossier","clock.arrow.circlepath"),
        (["ops","logs","automation"],"Activity","list.bullet.rectangle"),(["agent"],"Tuning agent","slider.horizontal.3"),
        (["extractor"],"Extractor","archivebox"),(["library"],"Library","books.vertical"),(["plex"],"Plex","play.rectangle"),
        (["config"],"Settings","gearshape"),(["credentials"],"Credentials","key"),(["approvals"],"Approvals","checkmark.shield"),
        (["app"],"Desktop app","desktopcomputer"),(["servers"],"Servers","server.rack"),
        (["spread"],"Races","arrow.left.arrow.right"),(["downloads"],"Downloads","arrow.down.circle")]
    static func name(_ family:String) -> String {
        let fallback = family.pretty
        return groups.first { $0.0.contains(family) }?.1 ?? (fallback.isEmpty ? "Other tools" : fallback)
    }
    static func screens(for catalog:[J]) -> [String:[J]] {
        Dictionary(grouping:catalog) { name($0.family) }
    }
    static func icon(_ group:String) -> String { groups.first { $0.1 == group }?.2 ?? "square.grid.2x2" }
}

struct TransferCommand: Identifiable, Equatable {
    let title: String
    let icon: String
    let name: String
    let args: [String:J]
    var id:String { title }
    var destructive:Bool { ["downloads.cancel","downloads.remove","spread.stop","spread.queue_remove"].contains(name) }

    static func available(family:String, row:J) -> [Self] {
        var items = [Self]()
        func add(_ label:String,_ icon:String,_ action:String,_ args:[String:J]) {
            items.append(.init(title:label,icon:icon,name:family+"."+action,args:args))
        }
        let id = row["id"]
        if family == "downloads", !id.text.isEmpty, !row["serverId"].text.isEmpty {
            let target = ["serverId":row["serverId"],"id":id]
            switch row["status"].text {
            case "Queued","Downloading":
                add("Pause","pause","pause",target)
                if row["status"].text == "Queued" {
                    add("Move up","arrow.up","reorder",target.merging(["direction":.string("up")]) { a,_ in a })
                    add("Move down","arrow.down","reorder",target.merging(["direction":.string("down")]) { a,_ in a })
                }
            case "Paused": add("Resume","play","resume",target)
            case "Failed","Cancelled":
                if !row["requiresContentApproval"].yes { add("Retry","arrow.clockwise","retry",target) }
            default: break
            }
            if ["Completed","Failed","Cancelled"].contains(row["status"].text) {
                add("Remove history","trash","remove",target)
            } else if ["Queued","Downloading","Extracting","Paused"].contains(row["status"].text) {
                add("Cancel transfer","xmark.circle","cancel",target)
            }
        } else if family == "spread" {
            if row["result"] != .null, !id.text.isEmpty {
                add("Race again","arrow.clockwise","rerace",["historyId":id])
            } else if !id.text.isEmpty && row["state"] != .null {
                if row["isPaused"].yes || row["state"].text == "Paused" {
                    add("Resume","play","resume",["id":id])
                } else { add("Pause","pause","pause",["id":id]) }
                add("Stop race","stop","stop",["id":id])
            } else if !row["releaseName"].text.isEmpty && !row["section"].text.isEmpty {
                add("Remove from queue","minus.circle","queue_remove",["section":row["section"],"releaseName":row["releaseName"]])
            }
        }
        return items
    }
}
