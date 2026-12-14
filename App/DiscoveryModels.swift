import Foundation


enum QueueAdvice {
    static func date(_ value:J)->Date? {
        (try? Date(value.text,strategy:.iso8601.time(includingFractionalSeconds:true))) ?? (try? Date(value.text,strategy:.iso8601))
    }
    static func ordered(_ rows:[J],now:Date)->[J] {
        let ranked = rows.enumerated().map { index,row -> (Int,Double,Int,J) in
            let held = (date(row["notBeforeUtc"]) ?? .distantPast) > now
            let wait = max(0,now.timeIntervalSince(date(row["queuedAt"]) ?? now))
            let bytes = max(0,row["totalBytes"].double-row["downloadedBytes"].double)
            let scale = row["totalBytes"].double > 0 ? log2(1+bytes/1e9) : 4
            let penalty = min(6,row["retryCount"].double)
            let rank = held ? 3 : row["sourceCompletionPending"].yes ? 2 : wait >= 86400 ? 0 : 1
            return (rank,scale+penalty-wait/3600,index,row)
        }
        return ranked.sorted { a,b in (a.0,a.1,a.2) < (b.0,b.1,b.2) }.map { $0.3 }
    }
}

enum QuietHours {
    static func contains(_ hour:Int,start:Int,end:Int)->Bool {
        start < end ? (start..<end).contains(hour) : hour >= start || hour < end
    }
}

extension J {
    var upgradeProfiles:[J] {
        (self["configured"].array+self["builtIn"].array).filter { $0["allowUpgrades"].yes && $0["cutoffScore"].double > 0 }
    }
    func suggestedProfile(for title:J)->String {
        let choices = upgradeProfiles.map { $0["id"].text }
        let target = "scored-"+title["quality"].text.lowercased()
        return [title["profileId"].text,target,"scored-any"].first { choices.contains($0) } ?? choices.first ?? ""
    }
    var artwork:URL? {
        guard let u = URLComponents(string:self["posterUrl"].text), u.scheme == "https",
              let host = u.host?.lowercased(), ["image.tmdb.org","static.tvmaze.com","m.media-amazon.com","images-na.ssl-images-amazon.com"].contains(host),
              u.user == nil, u.password == nil, u.port == nil, u.query == nil, u.fragment == nil else { return nil }
        return u.url
    }
    var scoreLabel:String {
        let score = self["rating"]
        return score.double > 0 && score.double <= 10 ? String(format:"%.1f",score.double) : ""
    }
    var discoveryName:String {
        let year = self["year"].text
        return self["title"].text + (year.isEmpty ? "" : " (\(year))")
    }
    var episodeLabel:String {
        let number = self["number"].text
        let season = self["season"].text
        let code = season.isEmpty ? "" : String(format:"S%02d",Int(season) ?? 0) + (number.isEmpty ? "" : String(format:"E%02d",Int(number) ?? 0))
        return [code,self["episodeName"].text].summaryLine
    }
    func sameTitle(_ other:J)->Bool {
        guard self["type"] == other["type"] else { return false }
        let key = self["type"].text == "Movie" ? "tmdbId" : "tvMazeId"
        if self[key].double > 0 && other[key].double > 0 { return self[key].text == other[key].text }
        let differentYear = self["year"].double > 0 && other["year"].double > 0 && self["year"].text != other["year"].text
        return !differentYear && !self["title"].text.isEmpty && self["title"].text.wordsKey == other["title"].text.wordsKey
    }
    static func tvListing(_ show:J,episode:J = .null)->J {
        let html = show["summary"].text
        let text = html.replacingOccurrences(of:"<[^>]*>",with:" ",options:.regularExpression)
            .replacingOccurrences(of:"&amp;",with:"&").replacingOccurrences(of:"&quot;",with:"\"")
            .replacingOccurrences(of:"&#39;",with:"'").replacingOccurrences(of:"\\s+",with:" ",options:.regularExpression).trimmed
        var item:[String:J] = ["type":.string("TvShow"),"title":show["name"],"tvMazeId":show["id"],"showType":show["type"],
            "genres":.string(show["genres"].array.map(\.text).joined(separator:", ")),"plot":.string(String(text.prefix(3800))),
            "rating":.string(show["rating"]["average"].text),"posterUrl":show["image"]["medium"],
            "network":show["network"]["name"] == .null ? show["webChannel"]["name"] : show["network"]["name"],
            "releaseDate":episode["airdate"],"airtime":episode["airtime"],"season":episode["season"],
            "number":episode["number"],"episodeName":episode["name"],"runtime":episode["runtime"],"showStatus":show["status"]]
        if let year = Int(show["premiered"].text.prefix(4)) { item["year"] = .number(Decimal(year)) }
        if !show["externals"]["imdb"].text.isEmpty { item["imdbId"] = show["externals"]["imdb"] }
        return .object(item)
    }
    var listingID:String { [self["type"].text,first("tvMazeId","tmdbId","title"),self["releaseDate"].text,episodeLabel].summaryLine }
    var isNuked:Bool { self["status"].text == "3" }
    var preSize:String {
        let mb = self["size"].double
        return mb <= 0 ? "" : mb < 1024 ? String(format:"%.1f MB",mb) : String(format:"%.2f GB",mb/1024)
    }
    var preCategory:String {
        let s = self["section"].text.uppercased()
        if s.hasPrefix("TV") { return "TV" }
        if ["X264","X265","XVID","DVDR","BLURAY"].contains(where:s.contains) { return "Movies" }
        if ["MP3","FLAC","MUSIC"].contains(where:s.hasPrefix) || s == "AUDIOBOOK" { return "Music" }
        if s.contains("GAME") || ["NSW","PS4","PS5","XBOX360","XBOXONE"].contains(s) { return "Games" }
        if s.hasPrefix("XXX") { return "XXX" }
        if s == "0DAY" || s.hasPrefix("APP") || s == "PDA" { return "Apps" }
        if s == "SPORTS" { return "Sports" }
        if s.hasPrefix("EBOOK") || s.hasPrefix("BOOK") { return "Books" }
        if s.hasPrefix("ANIME") { return "Anime" }
        if s.hasPrefix("DOC") || s.hasPrefix("DOX") { return "Docs" }
        if s.hasPrefix("MVID") { return "Music video" }
        return "Other"
    }
    var muteKey:String { self["serverId"].text + "\u{0}" + self["category"].text.lowercased() }
}

struct FeedFilter:Equatable {
    var text = "", category = "All", server = "All"
    init(_ view:J = .null) {
        text = view["text"].text
        if !view["category"].text.isEmpty { category = view["category"].text }
        if !view["serverName"].text.isEmpty { server = view["serverName"].text }
    }
    func matches(_ item:J)->Bool {
        (text.isEmpty || item.releaseTitle.range(of:text,options:.caseInsensitive) != nil) &&
        (category == "All" || item["category"].text == category) && (server == "All" || item["serverName"].text == server)
    }
    func arguments(_ name:String,id:String = "")->[String:J] {
        var result:[String:J] = ["name":.string(name.trimmed),"text":.string(text),"category":.string(category),"serverName":.string(server)]
        if !id.isEmpty { result["id"] = .string(id) }
        return result
    }
}

enum ScheduleDay {
    static func key(_ date:Date)->String {
        let parts = Calendar(identifier:.gregorian).dateComponents([.year,.month,.day],from:date)
        return String(format:"%04d-%02d-%02d",parts.year ?? 0,parts.month ?? 0,parts.day ?? 0)
    }
    static func offset(_ n:Int)->Date { Calendar.current.date(byAdding:.day,value:n,to:.now) ?? .now }
    static func followed(_ titles:[J],from:String,to:String)->[J] {
        var events:[J] = []
        for item in titles where !item["dead"].yes {
            let base = item.fields.filter { ["id","type","title","year","posterUrl","genres","plot","rating","tvMazeId","tmdbId"].contains($0.key) }
            if item["type"].text == "Movie" {
                for key in ["theatrical","digital","physical"] {
                    let date = item["releaseDates"][key]
                    if date.text >= from && date.text <= to {
                        events.append(.object(base.merging(["releaseDate":date,"episodeName":.string(key.capitalized)]) { _,new in new }))
                    }
                }
            } else {
                for ep in item["seriesInventory"].array where ep["airDate"].text >= from && ep["airDate"].text <= to {
                    events.append(.object(base.merging(["releaseDate":ep["airDate"],"season":ep["season"],"number":ep["number"],"episodeName":ep["name"]]) { _,new in new }))
                }
            }
        }
        return events.sorted { $0["releaseDate"].text < $1["releaseDate"].text }
    }
}
