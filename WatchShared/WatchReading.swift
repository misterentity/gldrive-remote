import Foundation

// The watch gets a single aggregate snapshot. There is no PC identity, address,
// signing key, tool call, or path in this wire format.
struct WatchReading:Codable,Equatable,Sendable {
    struct Stats:Codable,Equatable,Sendable {
        let active,waiting,finished,failed:Int
        let progress,rate:Double?
        let races,queued:Int
        let remaining:Int?
        let direct:Int
        let free:Int64?
        var low:Bool { free.map { $0 < 10_737_418_240 } ?? false }
        var percent:String { progress.map { "\(Int((min(1,max(0,$0))*100).rounded(.down)))%" } ?? "—" }
        var space:String { free.map { String(format:"%.1f GiB",Double($0)/1073741824) } ?? "Unknown" }
        var speed:String { rate.map { String(format:"%.1f MiB/s",$0) } ?? "—" }
    }
    enum State:String,Codable,Sendable { case disabled, reconnect, available, unreachable }
    let state:State
    let sent:Date
    let measured:Date?
    let expires:Date?
    let stats:Stats?
    static func blank(_ state:State)->Self {
        Self(state:state,sent:.now,measured:nil,expires:nil,stats:nil)
    }
    func visible(_ now:Date)->Stats? {
        guard state == .available || state == .unreachable,let expires,now < expires,let measured,
              (-30..<86400).contains(now.timeIntervalSince(measured)) else { return nil }
        return stats
    }
    func fresh(_ now:Date)->Bool {
        guard state == .available,visible(now) != nil,let measured else { return false }
        return (0..<60).contains(now.timeIntervalSince(measured))
    }
    func packed()->Data { (try? JSONEncoder().encode(self)) ?? Data() }
    static func decode(_ data:Data)->Self? {
        guard data.count <= 4096 else { return nil }
        return try? JSONDecoder().decode(Self.self,from:data)
    }
}
