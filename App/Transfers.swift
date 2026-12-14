import SwiftUI

struct Transfer: Identifiable {
    let name: String
    let format: String
    let group: String
    let route: String
    let state: QueueFilter
    let amount: Double
    let total: Double
    let speed: Double
    var id: String { name }
    var tint: Color {
        switch state {
        case .active: .live
        case .queued: .warning
        case .done: .good
        case .all: .dim
        }
    }
    var progress: String { String(format: "%.1f / %.1f GiB", amount, total) }
    var rate: String { String(format: "%.1f MiB/s", speed) }
    var release: String { "\(name).\(format).WEB.H265-\(group)" }
    static let race = Transfer(name: "Meridian", format: "2160p", group: "NORTH", route: "Atlas → Boreal", state: .active, amount: 8.7, total: 12.0, speed: 12.8)
    static let queue: [Transfer] = [
        .init(name: "Glass.River", format: "2160p", group: "ORBIT", route: "Atlas", state: .active, amount: 7.8, total: 12.4, speed: 25.3),
        .init(name: "Night.Line", format: "S01E03.1080p", group: "FROST", route: "Boreal", state: .active, amount: 1.2, total: 4.0, speed: 13.1),
        .init(name: "Daybreak", format: "2160p", group: "NORTH", route: "Atlas", state: .queued, amount: 0, total: 9.6, speed: 0),
        .init(name: "The.Summit", format: "1080p", group: "ORBIT", route: "Cirrus", state: .done, amount: 4.3, total: 4.3, speed: 0),
        .init(name: "Drift", format: "2160p", group: "FROST", route: "Atlas", state: .done, amount: 10, total: 10, speed: 0),
        .init(name: "Wide.Sky", format: "1080p", group: "NORTH", route: "Cirrus", state: .done, amount: 3.8, total: 3.8, speed: 0)
    ]
}

struct TransferList: View {
    let rows: [Transfer]
    @Binding var detail: Detail?
    var body: some View {
        VStack(spacing: 8) {
            ForEach(rows) { row in
                Button {
                    detail = Detail(title: row.release, fields: [("Route",row.route),("Status",row.state.rawValue),
                                                                ("Transferred",row.progress),("Speed",row.rate)])
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(row.route).font(.system(.caption, design: .monospaced, weight: .semibold))
                            Spacer()
                            Text(row.state.rawValue).micro().foregroundStyle(row.tint)
                                .padding(.horizontal,6).padding(.vertical,3).background(row.tint.opacity(0.08), in: .rect(cornerRadius: 4))
                        }
                        Text("\(row.name).\(Text(row.format).foregroundStyle(Color.meta))\(Text(".WEB.H265").foregroundStyle(Color.dim))\(Text("-" + row.group).foregroundStyle(Color.groupTag))")
                            .font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                        HStack {
                            Text(row.progress).foregroundStyle(Color.dim)
                            Spacer()
                            if row.speed > 0 { Text(row.rate).foregroundStyle(row.tint).bold() }
                        }.font(.caption).monospacedDigit()
                        Meter(fraction: row.amount / row.total, tint: row.tint)
                    }.padding(10).contentShape(Rectangle())
                        .overlay(Rectangle().strokeBorder(Color.edge))
                        .overlay(alignment: .leading) { row.tint.frame(width: 3) }
                }
            }
        }.padding(8)
    }
}
