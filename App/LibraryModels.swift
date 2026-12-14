import Foundation

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var qualityTitle: String { hasPrefix("Q") && hasSuffix("p") ? String(dropFirst()) : self }
    var mediaTitle: String { self == "TvShow" ? "TV show" : self }
    var shortDate: String {
        guard !isEmpty, !hasPrefix("0001") else { return "" }
        if let date = try? Date(self, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds:true)),
           date.timeIntervalSince1970 > 0 { return date.formatted(date:.abbreviated,time:.shortened) }
        return String(prefix(16)).replacingOccurrences(of:"T",with:" ")
    }
    var wordsKey: String {
        folding(options:[.caseInsensitive,.diacriticInsensitive],locale:.current)
            .split { !$0.isLetter && !$0.isNumber }.joined(separator:" ")
    }
}
extension Array where Element == String {
    var summaryLine: String { filter { !$0.isEmpty }.joined(separator:" · ") }
}
extension J {
    var bytesLabel:String {
        guard let n = Int64(text), n > 0 else { return "" }
        return ByteCountFormatter.string(fromByteCount:n,countStyle:.file)
    }
    func matches(_ input:String,_ keys:[String]) -> Bool {
        if input.trimmed.isEmpty { return true }
        let haystack = keys.map { self[$0].text }.joined(separator:" ").wordsKey
        return input.wordsKey.split(separator:" ").allSatisfy { haystack.contains($0) }
    }
    var releaseTitle:String { first("releaseName","release","name") }
    var entryPath:String { first("remotePath","path") }
    var groupName:String {
        let hint = mediaHint
        let code = releaseTitle.range(of:"(?i)\\bS\\d{1,3}(E\\d{1,4})?\\b",options:.regularExpression)
            .map { String(releaseTitle[$0]).uppercased() } ?? ""
        return [hint["title"].text,hint["year"].text,code].filter { !$0.isEmpty }.joined(separator:" · ")
    }
    var upgradeCount:Int {
        let target = Int(self["quality"].text.filter(\.isNumber)) ?? 0
        guard target > 0 else { return 0 }
        return self["bestOwned"].array.filter { copy in
            guard let n = [2160,1080,720,480].first(where:{ copy["releaseName"].text.lowercased().contains("\($0)p") }) else { return false }
            return n < target
        }.count
    }
    var mediaHint:J {
        let parts = releaseTitle.split(whereSeparator:{ ". _-".contains($0) }).map(String.init)
        var title = [String](), year:Int?, tv = false, q = ""
        var stopped = false
        for part in parts {
            let lower = part.lowercased()
            if lower.range(of:"^s[0-9]{1,3}(e[0-9]+)?$",options:.regularExpression) != nil {
                tv = true; stopped = true
            } else if ["720p","1080p","2160p"].contains(lower) {
                q = "Q"+lower; stopped = true
            } else if let n = Int(part), (1888...2100).contains(n), !title.isEmpty {
                if year == nil { year = n }; stopped = true
            }
            if !stopped { title.append(part) }
        }
        var hint:[String:J] = ["title":.string(title.isEmpty ? releaseTitle : title.joined(separator:" ")),
                               "type":.string(tv ? "TvShow" : "Movie"),"status":.string("Watching")]
        if let year { hint["year"] = .number(Decimal(year)) }
        if !q.isEmpty { hint["quality"] = .string(q) }
        return .object(hint)
    }
    func downloadArguments(wishID:String = "") -> [String:J]? {
        guard !self["serverId"].text.isEmpty, entryPath.hasPrefix("/"), entryPath != "/",
              !releaseTitle.isEmpty, self["type"].text != "File" else { return nil }
        var args:[String:J] = ["serverId":self["serverId"],"path":.string(entryPath),"releaseName":.string(releaseTitle)]
        if !self["category"].text.isEmpty { args["category"] = self["category"] }
        if !wishID.isEmpty { args["wishlistItemId"] = .string(wishID) }
        return args
    }
    var raceSeed:[String:J] {
        var args:[String:J] = ["section":.string(first("section","category")),"releaseName":.string(releaseTitle)]
        if !self["serverId"].text.isEmpty && !entryPath.isEmpty {
            args["sourceServerId"] = self["serverId"]; args["sourcePath"] = .string(entryPath)
        }
        return args
    }
    func withWait(_ spread:J) -> J {
        let wait = spread["queuedWaiting"][self["requestId"].text]
        return .object(fields.merging(["waiting":wait]) { _,v in v })
    }
    var waitSummary:String {
        let wait = self["waiting"]
        let pos = wait["queuePosition"].text
        let eta = wait["estimatedReadyAtUtc"].text.shortDate
        let next = wait["nextCheckAtUtc"].text.shortDate
        return [pos.isEmpty ? "" : "#"+pos, wait.first("limitingConstraint","reasonCode").isEmpty ?
            self["waitReason"].text : wait.first("limitingConstraint","reasonCode"),
            !eta.isEmpty ? "Est. "+eta : next.isEmpty ? "" : "Check "+next].summaryLine
    }
}

struct RaceDraft {
    var section = ""
    var name = ""
    var source = ""
    var path = ""
    var automatic = true
    var participants = Set<String>()
    init(_ seed:[String:J]) {
        section = seed["section"]?.text ?? ""
        name = seed["releaseName"]?.text ?? ""
        source = seed["sourceServerId"]?.text ?? ""
        path = seed["sourcePath"]?.text ?? ""
        if !source.isEmpty { participants.insert(source) }
    }
    func problem(connected:Set<String>) -> String? {
        if name.trimmed.isEmpty || section.trimmed.isEmpty { return "Enter a release and section." }
        if name.trimmed.count > 512 || section.trimmed.count > 128 ||
            [".",".."].contains(name.trimmed) || name.contains("/") || name.contains("\\") {
            return "Use a single release folder name and a valid section."
        }
        if connected.count < 2 { return "Connect at least two race sites on the PC." }
        if !source.isEmpty && !connected.contains(source) { return "The source site is not connected for racing." }
        if !path.trimmed.isEmpty && (source.isEmpty || !path.trimmed.hasPrefix("/") || path.trimmed == "/") {
            return "Choose a source and an absolute folder path."
        }
        if !automatic && (participants.count < 2 || !participants.isSubset(of:connected) ||
                           (!source.isEmpty && !participants.contains(source))) {
            return "Choose at least two connected sites, including the source."
        }
        return nil
    }
    var arguments:[String:J] {
        var result:[String:J] = ["section":.string(section.trimmed),"releaseName":.string(name.trimmed)]
        if !automatic { result["serverIds"] = .list(participants.sorted().map(J.string)) }
        if !source.isEmpty { result["sourceServerId"] = .string(source) }
        if !path.trimmed.isEmpty { result["sourcePath"] = .string(path.trimmed) }
        return result
    }
}

struct WishDraft {
    var title:String, type:String, status:String, quality:String, year:String, profile:String, low:String
    var imdb:String, maze:String, monitor:String, autoPull:Bool
    init(_ row:J) {
        title = row["title"].text; type = row["type"].text == "TvShow" ? "TvShow" : "Movie"
        status = row["status"] == .null ? "Watching" : row["status"].text
        quality = row["quality"] == .null ? "Default" : row["quality"].text
        year = row["year"].text; profile = row["profileId"].text
        low = row["allowLowQualitySources"].text
        imdb = row["imdbId"].text; maze = row["tvMazeId"].text
        monitor = row["monitorMode"] == .null ? "Legacy" : row["monitorMode"].text
        autoPull = row["autoPullCompletedRaces"].yes
    }
    var problem:String? {
        if title.trimmed.isEmpty || title.trimmed.count > 512 { return "Enter a title up to 512 characters." }
        if !year.isEmpty && !(1888...2200).contains(Int(year) ?? 0) { return "Enter a four-digit year or leave it blank." }
        if type == "TvShow" && (!maze.isEmpty || monitor != "Legacy") && (Int32(maze) ?? 0) <= 0 {
            return "A positive TVMaze ID is required for episode monitoring."
        }
        return nil
    }
    func patch(_ original:J) -> [String:J] {
        let editing = !original["id"].text.isEmpty
        var args:[String:J] = [:]
        if editing { args["id"] = original["id"] }
        else if title.trimmed == original["title"].text && type == original["type"].text &&
                    year == original["year"].text && maze == original["tvMazeId"].text {
            for key in ["tmdbId","plot","rating","genres"] where !original[key].text.isEmpty { args[key] = original[key] }
            if let poster = original.artwork { args["posterUrl"] = .string(poster.absoluteString) }
        }
        func field(_ name:String,_ value:J) {
            if editing ? original[name] != value : value != .null { args[name] = value }
        }
        field("title",.string(title.trimmed)); field("type",.string(type)); field("status",.string(status))
        if quality != "Default" { field("quality",.string(quality)) }
        field("year",Int(year).map { .number(Decimal($0)) } ?? .null)
        field("imdbId",imdb.trimmed.isEmpty ? .null : .string(imdb.trimmed))
        field("profileId",profile.isEmpty ? .null : .string(profile))
        field("allowLowQualitySources",low.isEmpty ? .null : .flag(low == "true"))
        let tv = type == "TvShow"
        if tv || original["type"].text == "TvShow" {
            field("tvMazeId",tv ? (Int(maze).map { .number(Decimal($0)) } ?? .null) : .null)
            field("monitorMode",.string(tv ? monitor : "Legacy"))
            field("autoPullCompletedRaces",.flag(tv && monitor != "Legacy" && autoPull))
        }
        return args
    }
}
