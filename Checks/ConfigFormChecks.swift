import Foundation

@main enum ConfigFormChecks {
    static func main() throws {
        func decode(_ text:String)throws->J { try JSONDecoder().decode(J.self,from:Data(text.utf8)) }
        let schema = try decode(#"""
        {"type":"object","properties":{"servers":{"type":"array","items":{"type":"object","properties":{
          "id":{"type":"string"},"name":{"type":"string"},"port":{"type":"integer"},"ratio":{"type":"number"},"enabled":{"type":"boolean"},
          "note":{"anyOf":[{"type":"string"},{"type":"null"}]},
          "affils":{"type":"array","items":{"type":"string"}},"ports":{"type":"array","items":{"type":"integer"}},
          "sections":{"type":"object","additionalProperties":{"type":"string"}},
          "rules":{"type":"array","items":{"type":"object","properties":{"pattern":{"type":"string"}}}}}}}}}
        """#)
        let config = try decode(#"{"servers":[{"id":"a","name":"Atlas","port":21,"ratio":1.5,"enabled":true,"note":null,"affils":["ONE","TWO"],"ports":[],"sections":{"TV/HD":"/tv"},"rules":[{"pattern":"x"},{"pattern":"y"}]}]}"#)
        let site = config.at("/servers/0"), siteSchema = ConfigForm.schema(schema,at:"/servers/0")
        precondition(config.at("/servers/0/sections/TV~1HD").text == "/tv")
        precondition(config.at("/servers/9/name") == .null && config.at("") == config)
        precondition(ConfigForm.schema(schema,at:"/servers/0/sections/TV~1HD")["type"].text == "string")
        precondition(ConfigForm.inline(siteSchema["properties"]["affils"]) && !ConfigForm.inline(siteSchema["properties"]["rules"]))

        // Several fields save as one patch, and untouched text produces nothing.
        let ops = try ConfigForm.changes("/servers/0",site,siteSchema,["name":"Atlas","port":"2121","enabled":"false","affils":"ONE\n THREE \n","note":"hi"])
        precondition(ops.map { $0["path"].text } == ["/servers/0/affils","/servers/0/enabled","/servers/0/note","/servers/0/port"])
        precondition(ops[0]["value"] == .list([.string("ONE"),.string("THREE")]) && ops[1]["value"] == .flag(false))
        precondition(ops[2]["op"].text == "add" && ops[3]["value"] == .number(2121))
        let unchanged = try ConfigForm.changes("/servers/0",site,siteSchema,["note":""])
        precondition(unchanged.isEmpty)
        for bad in ["","12x","1.5"] { precondition((try? ConfigForm.changes("",site,siteSchema,["port":bad])) == nil) }
        precondition((try? ConfigForm.parse("1,5",siteSchema["properties"]["ratio"])) == nil || (try? ConfigForm.parse("1,5",siteSchema["properties"]["ratio"])) != .number(15))
        let dictionary = try ConfigForm.changes("/servers/0/sections",site["sections"],siteSchema["properties"]["sections"],["TV/HD":"/new"])
        precondition(dictionary[0]["path"].text == "/servers/0/sections/TV~1HD" && dictionary[0]["op"].text == "replace")

        let added = try ConfigForm.newItem(siteSchema,["name":"Boreal","port":"","enabled":"false"],id:"12345678")
        precondition(added == .object(["id":.string("12345678"),"name":.string("Boreal"),"enabled":.flag(false)]))
        precondition((try? ConfigForm.newItem(siteSchema,["name":""],id:"x")) == nil)

        let rules = site["rules"].array
        precondition(ConfigForm.move("/r",rules,from:0,to:1)?.map { $0["path"].text } == ["/r/0","/r/1"])
        precondition(ConfigForm.move("/r",rules,from:0,to:-1) == nil && ConfigForm.move("/r",rules,from:1,to:2) == nil)
        precondition(ConfigForm.move("/r",[.object(["key":.string("[redacted]")]),.null],from:0,to:1) == nil)
        let effects = ConfigForm.impact(try decode(#"{"servers":[{"serverId":"a","remount":true,"ircRestart":true},{"serverId":"b","remount":false,"ircRestart":false}]}"#))
        precondition(effects == ["a|reconnects and restarts IRC"])

        precondition("ircSection".settingLabel == "IRC Section" && "loginCap".settingLabel == "Login Cap")

        var alerts = ArrivalTracker()
        precondition(alerts.arrivals(["a"]) == 0 && alerts.arrivals(["a","b"]) == 1 && alerts.arrivals(["b"]) == 0)
        precondition(alerts.arrivals(["a","b"]) == 1)
        alerts.reset()
        precondition(alerts.arrivals(["z"]) == 0)
        var approvals = ArrivalTracker()
        precondition(approvals.arrivals(["r"],announceFirst:true) == 1 && approvals.arrivals(["r"],announceFirst:true) == 0)
        print("Settings form and arrival checks passed")
    }
}
