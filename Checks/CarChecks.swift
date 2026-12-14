import Foundation

@main struct CarChecks {
    static func main() throws {
        func parse(_ json:String) throws -> CarSummary {
            try CarSummary.decode(JSONDecoder().decode(J.self,from:Data(json.utf8)))
        }
        let active = try parse(#"{"active":2,"waiting":4,"finished":11,"failed":1,"progress":0.687,"rate":8.7,"races":1,"queued":3,"remaining":12,"direct":1,"free":10737418240}"#)
        precondition(active.moving && active.percent == "68%" && active.speed == "8.7 MiB/s")
        precondition(active.remaining == 12 && active.direct == 1 && !active.low)
        let idle = try parse(#"{"active":0,"waiting":2,"finished":0,"failed":0,"races":0,"queued":1,"direct":0}"#)
        precondition(!idle.moving && idle.percent == nil && idle.speed == nil && !idle.low && idle.storage == "Unknown")
        let race = try parse(#"{"active":0,"waiting":0,"finished":1,"failed":1,"races":1,"queued":0,"direct":1,"free":10737418239}"#)
        precondition(race.moving && race.low)
        let reading = CarReading(summary:active,date:.now)
        precondition(reading.current(reading.date.addingTimeInterval(59)))
        precondition(!reading.current(reading.date.addingTimeInterval(60)))
        precondition(!reading.current(reading.date.addingTimeInterval(-1)))
        precondition((try? parse("{}")) == nil)
        print("Car summary, optional metrics, storage and freshness checks passed")
    }
}
