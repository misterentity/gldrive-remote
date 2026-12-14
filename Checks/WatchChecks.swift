import Foundation
@main struct WatchChecks {
    static func main() throws {
        let now = Date.now
        let stats = WatchReading.Stats(active:2,waiting:1,finished:7,failed:0,progress:0.752,rate:3.5,races:1,queued:2,remaining:9,direct:1,free:10737418239)
        let value = WatchReading(state:.available,sent:now,measured:now,expires:now.addingTimeInterval(90),stats:stats)
        let decoded = WatchReading.decode(value.packed())
        precondition(decoded == value && value.fresh(now))
        precondition(!value.fresh(now.addingTimeInterval(60)) && value.visible(now.addingTimeInterval(60)) == stats)
        precondition(value.visible(now.addingTimeInterval(90)) == nil)
        precondition(stats.low && stats.percent == "75%" && stats.speed == "3.5 MiB/s")
        let stale = WatchReading(state:.unreachable,sent:now,measured:now,expires:now.addingTimeInterval(50),stats:stats)
        precondition(!stale.fresh(now) && stale.visible(now) == stats)
        precondition(WatchReading.blank(.disabled).visible(now) == nil)
        precondition(WatchReading.decode(Data(repeating:0,count:4097)) == nil)
        let json = try JSONSerialization.jsonObject(with:value.packed()) as! [String:Any]
        let payload = json["stats"] as! [String:Any]
        precondition(Set(json.keys) == ["state","sent","measured","expires","stats"])
        precondition(Set(payload.keys) == ["active","waiting","finished","failed","progress","rate","races","queued","remaining","direct","free"])
        print("Watch payload, expiry, stale state and metric checks passed")
    }
}
