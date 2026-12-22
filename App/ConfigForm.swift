import Foundation

struct FormProblem:LocalizedError {
    let errorDescription:String?
    init(_ text:String) { errorDescription = text }
}

// Pure rules for turning the desktop settings schema into forms and JSON Patch operations.
enum ConfigForm {
    static let hidden:Set<String> = ["controlApi","remoteAccess"]

    static func escape(_ key:String)->String {
        key.replacingOccurrences(of:"~",with:"~0").replacingOccurrences(of:"/",with:"~1")
    }
    static func parts(_ pointer:String)->[String] {
        pointer.split(separator:"/",omittingEmptySubsequences:false).dropFirst().map {
            $0.replacingOccurrences(of:"~1",with:"/").replacingOccurrences(of:"~0",with:"~")
        }
    }
    static func spec(_ schema:J)->J { schema["anyOf"].array.first ?? schema }
    static func nullable(_ schema:J)->Bool { schema["anyOf"].array.contains { $0["type"].text == "null" } }
    static func scalar(_ schema:J)->Bool { ["string","integer","number","boolean"].contains(spec(schema)["type"].text) }
    static func simpleList(_ schema:J)->Bool {
        let s = spec(schema)
        return s["type"].text == "array" && scalar(s["items"]) && spec(s["items"])["enum"].array.isEmpty
    }
    static func inline(_ schema:J)->Bool { scalar(schema) || simpleList(schema) }

    static func schema(_ root:J,at pointer:String)->J {
        parts(pointer).reduce(root) { node,part in
            let s = spec(node)
            if s["type"].text == "array" { return s["items"] }
            let child = s["properties"][part]
            return child == .null ? s["additionalProperties"] : child
        }
    }
    static func display(_ value:J)->String {
        if case .list(let items) = value { return items.map(\.text).joined(separator:"\n") }
        return value.text
    }
    static func parse(_ text:String,_ schema:J)throws->J {
        let s = spec(schema)
        if nullable(schema) && text.isEmpty { return .null }
        switch s["type"].text {
        case "string": return .string(text)
        case "array":
            return .list(try text.split(whereSeparator:\.isNewline).map { $0.trimmingCharacters(in:.whitespaces) }
                .filter { !$0.isEmpty }.map { try parse($0,s["items"]) })
        case "boolean":
            guard ["true","false"].contains(text) else { throw FormProblem("Choose on or off.") }
            return .flag(text == "true")
        case "integer":
            guard let n = Int64(text.trimmingCharacters(in:.whitespaces)) else { throw FormProblem("Enter a whole number.") }
            return .number(Decimal(n))
        case "number":
            let clean = text.trimmingCharacters(in:.whitespaces)
            guard Double(clean)?.isFinite == true,let n = Decimal(string:clean,locale:Locale(identifier:"en_US_POSIX")) else { throw FormProblem("Enter a number.") }
            return .number(n)
        default: throw FormProblem("This setting needs its own screen.")
        }
    }
    static func patch(_ op:String,_ path:String,_ value:J? = nil)->J {
        var fields:[String:J] = ["op":.string(op),"path":.string(path)]
        if let value { fields["value"] = value }
        return .object(fields)
    }
    // Only fields whose text differs from the saved value become operations.
    static func changes(_ pointer:String,_ original:J,_ schema:J,_ draft:[String:String])throws->[J] {
        let s = spec(schema)
        return try draft.keys.sorted().compactMap { key in
            let old = original[key]
            guard let text = draft[key],old == .null || display(old) != text else { return nil }
            let child = s["properties"][key]
            let value:J
            do { value = try parse(text,child == .null ? s["additionalProperties"] : child) }
            catch { throw FormProblem(key.settingLabel+": "+error.localizedDescription) }
            if value == old { return nil }
            return patch(old == .null ? "add" : "replace",pointer+"/"+escape(key),value)
        }
    }
    // Omitted fields take the desktop's own defaults.
    static func newItem(_ schema:J,_ draft:[String:String],id:String)throws->J {
        let s = spec(schema)
        var fields:[String:J] = [:]
        for (key,text) in draft where !text.isEmpty {
            do { fields[key] = try parse(text,s["properties"][key]) }
            catch { throw FormProblem(key.settingLabel+": "+error.localizedDescription) }
        }
        guard !fields.isEmpty else { throw FormProblem("Fill in at least one field.") }
        if s["properties"]["id"]["type"].text == "string" && fields["id"] == nil { fields["id"] = .string(id) }
        return .object(fields)
    }
    static func title(_ item:J,_ index:Int)->String {
        if !item["ircSection"].text.isEmpty { return item["ircSection"].text+" → "+item["remoteSection"].text }
        for key in ["name","label","title","expression","pattern","channel","host","id"] where !item[key].text.isEmpty { return item[key].text }
        return item.text.isEmpty ? "Item \(index+1)" : item.text
    }
    static func redacted(_ value:J)->Bool {
        switch value {
        case .string(let text): text == "[redacted]"
        case .list(let items): items.contains(where:redacted)
        case .object(let fields): fields.values.contains(where:redacted)
        default: false
        }
    }
    // The PC restores hidden values by position, so moving one would attach it to the wrong item.
    static func move(_ pointer:String,_ items:[J],from:Int,to:Int)->[J]? {
        guard items.indices.contains(from),items.indices.contains(to),from != to,!items.contains(where:redacted) else { return nil }
        return [patch("remove",pointer+"/\(from)"),patch("add",pointer+"/\(to)",items[from])]
    }
    static func impact(_ preview:J)->[String] {
        preview["servers"].array.compactMap { row in
            var effects = [String]()
            if row["remount"].yes { effects.append("reconnects") }
            if row["ircRestart"].yes { effects.append("restarts IRC") }
            return effects.isEmpty ? nil : row["serverId"].text+"|"+effects.joined(separator:" and ")
        }
    }
}

extension String {
    var settingLabel:String {
        ["Irc":"IRC","Ftp":"FTP","Tls":"TLS","Url":"URL","Imdb":"IMDb"].reduce(pretty) {
            $0.replacingOccurrences(of:"\\b"+$1.key+"\\b",with:$1.value,options:.regularExpression)
        }
    }
}
extension J {
    func at(_ pointer:String)->J {
        ConfigForm.parts(pointer).reduce(self) { node,part in
            if case .list(let items) = node {
                guard let i = Int(part),items.indices.contains(i) else { return .null }
                return items[i]
            }
            return node[part]
        }
    }
}

// Tracks which identifiers were already present, so only new ones are announced.
struct ArrivalTracker {
    private var seen:Set<String>?
    mutating func arrivals(_ ids:Set<String>,announceFirst:Bool = false)->Int {
        defer { seen = ids }
        guard let seen else { return announceFirst ? ids.count : 0 }
        return ids.subtracting(seen).count
    }
    mutating func reset() { seen = nil }
}
