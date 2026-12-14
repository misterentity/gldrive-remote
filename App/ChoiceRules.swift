import Foundation

enum ChoiceRules {
    static func cleanupRequest(_ params:[String:J],batch:[J])->[String:J] {
        var args = params
        args["files"] = .list(batch.flatMap { $0["archiveFiles"].array })
        let snapshots = batch.map { $0["revision"] }
        if !snapshots.isEmpty && snapshots.allSatisfy({ !$0.text.isEmpty }) { args["revisions"] = .list(snapshots) }
        return args
    }
    static func cleanable(_ row:J,titles:[String])->Bool {
        let paths = row["archiveFiles"].array
        guard !row["protectedTitle"].yes,(1...1000).contains(paths.count) else { return false }
        let keys = titles.map { $0.wordsKey.replacingOccurrences(of:" ",with:"") }.filter { !$0.isEmpty }
        return paths.allSatisfy { file in
            let normalized = file.text.wordsKey.replacingOccurrences(of:" ",with:"")
            return !file.text.isEmpty && !keys.contains(where:normalized.contains)
        }
    }
    static func extraction(_ rows:[J],selection:Set<String>)->[J] {
        rows.filter { $0["status"].text != "Done" && selection.contains($0["filePath"].text) }
    }
    static func children(_ key:String,operation:String)->[String] {
        switch key {
        case "itemId": return ["season"]
        case "root","kind": return ["files"]
        case "runId": return ["target"]
        case "movieTmdbId": return ["filmTmdbId"]
        case "serverId","sourceServerId":
            return ["target","channel","path","remotePath","sourcePath","destinationPath","section","id","category","releaseName"] +
                (operation == "ftp.upload" ? [] : ["localPath"])
        case "destinationServerId": return ["destinationPath"]
        case "path","remotePath","sourcePath":
            return ["destinationPath","releaseName"] + (operation == "ftp.upload" ? [] : ["localPath"])
        case "releaseName": return operation == "downloads.enqueue" ? ["localPath"] : []
        case "localPath": return operation == "ftp.upload" ? ["path"] : []
        case "sessionId": return ["mediaId"]
        default: return []
        }
    }
    static func caption(_ key:String,_ op:String,multi:Bool)->String {
        switch key {
        case "root": return op == "companion.files" ? "Choose media location" : "Choose cleanup location"
        case "localPath": return op == "ftp.upload" ? "Choose a file on PC" : "Choose PC destination"
        case "sourcePath": return op.hasPrefix("library.") ? "Choose a staged file" : "Browse source"
        case "destinationPath": return "Browse destination"
        case "serverId": return "Choose a server"
        case "serverIds": return "Choose servers"
        case "sourceServerId": return "Choose source server"
        case "destinationServerId": return "Choose destination server"
        case "itemId","wishlistItemId": return "Choose a wishlist title"
        case "jobId": return "Choose a job"
        case "requestId","requestIds": return multi ? "Choose queued races" : "Choose a queued race"
        case "historyId": return "Choose a race result"
        case "sharedServerId": return "Choose a Plex user"
        case "libraryTitles": return "Choose Plex libraries"
        case "files": return "Choose leftover archives"
        case "paths": return "Choose folders and archives"
        case "id":
            if op.hasPrefix("downloads.") { return "Choose a transfer" }
            if op.hasPrefix("spread.") { return "Choose a race" }
            return "Choose an item"
        default: return "Choose "+key.pretty.lowercased()
        }
    }
    static func prerequisite(_ key:String,_ kind:String,_ fields:[String:String],required:[String])->String? {
        switch kind {
        case "siteFile","siteFolder","channels":
            let parent = key == "destinationPath" ? "destinationServerId" : "sourceServerId"
            if (fields[parent] ?? "").isEmpty && (fields["serverId"] ?? "").isEmpty {
                return key == "destinationPath" ? "Choose a destination server first." : "Choose a server first."
            }
        case "downloads" where required.contains("serverId"):
            if (fields["serverId"] ?? "").isEmpty { return "Choose a server first." }
        case "seasons":
            if (fields["itemId"] ?? "").isEmpty { return "Choose a series first." }
        case "auditTarget":
            if (fields["runId"] ?? "").isEmpty { return "Choose a run first." }
        case "cleanup":
            if (fields["root"] ?? "").isEmpty { return "Choose a cleanup folder first." }
        default: break
        }
        return nil
    }
    static func leaf(_ path:String)->String? {
        guard let part = path.split(whereSeparator:{ $0 == "/" || $0 == "\\" }).last else { return nil }
        let name = String(part)
        guard name != ".",name != "..",!name.contains(":"),name.rangeOfCharacter(from:.controlCharacters) == nil else { return nil }
        return name
    }
    static func outputPath(_ folder:String,from source:String,windows:Bool)->String? {
        guard !folder.isEmpty,let name = leaf(source) else { return nil }
        let separator = windows ? "\\" : "/"
        if windows && (name.rangeOfCharacter(from:CharacterSet(charactersIn:"<>\"|?*")) != nil || name.hasSuffix(".") || name.hasSuffix(" ")) { return nil }
        return folder+(folder.hasSuffix(separator) ? "" : separator)+name
    }
    static func options(_ value:String)->[String] {
        (try? JSONDecoder().decode([String].self,from:Data(value.utf8))) ?? []
    }
    static func selectedJSON(_ values:[String])->String {
        values.isEmpty ? "" : J.list(values.map { .string($0) }).json
    }
    static func suggestedSection(_ path:String,config:J,site:String)->String? {
        guard !site.isEmpty,let server = config["servers"].array.first(where:{ $0["id"].text == site }) else { return nil }
        let matching = server["spreadSite"]["sections"].fields.filter { _,base in
            let prefix = base.text.trimmingCharacters(in:CharacterSet(charactersIn:"/"))
            return !prefix.isEmpty && path.lowercased().hasPrefix("/"+prefix.lowercased()+"/")
        }
        guard let best = matching.values.map({ $0.text.count }).max() else { return nil }
        let exact = matching.filter { $0.value.text.count == best }
        return exact.count == 1 ? exact.keys.first : nil
    }
}
