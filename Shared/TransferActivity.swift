import ActivityKit
struct TransferActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var count:Int
        var rate:Double
        var summary:CarSummary? = nil
    }
}
