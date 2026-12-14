import SwiftUI

enum Instrument: String, CaseIterable {
    case servers, irc, races, active = "Downloading", queued, completed, problems, disk = "Disk free"
    var reading: (String, Color) {
        switch self {
        case .servers, .irc: ("3/3", .lampOK)
        case .races: ("1", .lampLive)
        case .active: ("2", .lampLive)
        case .queued: ("1", .lampWarning)
        case .completed: ("3", .lampOK)
        case .problems: ("0", .lampOff)
        case .disk: ("824 GB", .lampOK)
        }
    }
    var info: Detail {
        switch self {
        case .irc: .irc
        case .disk: Detail(title: "Download disk", fields: [("Volume", "Media"), ("Free", "824 GB"), ("Capacity", "4 TB")])
        case .problems: Detail(title: "Problems", fields: [("Open problems", "None")])
        default: Detail(title: rawValue, fields: [("Count", reading.0)])
        }
    }
}

struct Deck: View {
    var status = "NOMINAL"
    var lamp = Color.lampOK
    var top = "16:22:05"
    var bottom = "UTC · UP 4H 12M"
    var values: [Instrument:(String,Color)]? = nil
    let select: (Instrument) -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                HStack(spacing: 10) {
                    Circle().fill(lamp).frame(width: 11, height: 11)
                        .padding(5).background(lamp.opacity(0.14), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("System status").micro().foregroundStyle(Color.consoleDim)
                        Text(status).font(.system(.title3, design: .monospaced, weight: .bold))
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(top).font(.system(.title3, design: .monospaced, weight: .semibold))
                    Text(bottom).font(.system(.caption2, design: .monospaced)).foregroundStyle(Color.consoleDim)
                }
            }.padding(.horizontal, 3).padding(.top, 2)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: size >= .xxLarge ? 2 : 4), spacing: 6) {
                ForEach(Instrument.allCases, id: \.self) { item in
                    let (value, lamp) = values?[item] ?? item.reading
                    Button { select(item) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.rawValue.uppercased()).font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.consoleDim).lineLimit(1).minimumScaleFactor(0.72)
                            Text(value).font(.system(.headline, design: .monospaced, weight: .bold))
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 7).padding(.top, 11).padding(.bottom, 8)
                            .background(lamp.opacity(lamp == .lampLive ? 0.16 : 0.07)).background(Color.tile)
                            .clipShape(.rect(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.consoleEdge))
                            .overlay(alignment: .top) { Capsule().fill(lamp).frame(height: 3).padding(.horizontal, 8) }
                    }.accessibilityLabel("\(item.rawValue), \(value)")
                }
            }
        }.padding(11).foregroundStyle(Color.consoleText).background(Color.console, in: .rect(cornerRadius: 8))
    }
}

struct Throughput: View {
    private let points: [Double] = [4,7,6,12,12,14,13,17,16,18,11,9,14,26,29,26,28,27,20,24,21,25,34,36,35,33,30,32,28,30,34,32,35,27,24,29,36,37,41,37,38.4]
    private func rate(_ name: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).micro().foregroundStyle(Color.dim)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.title2.weight(.bold)).monospacedDigit()
                Text("MiB/s").font(.caption.weight(.semibold))
            }.foregroundStyle(color)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    var body: some View {
        VStack(spacing: 9) {
            HStack {
                rate("Download speed", "38.4", .live)
                rate("FXP transfer speed", "12.8", .signature)
            }
            Canvas { context, size in
                var grid = Path()
                for i in 0...8 {
                    let x = CGFloat(i) * size.width / 8
                    grid.move(to: CGPoint(x: x,y: 0))
                    grid.addLine(to: CGPoint(x: x,y: size.height))
                }
                for i in 0...4 {
                    let y = CGFloat(i) * size.height / 4
                    grid.move(to: CGPoint(x: 0,y: y))
                    grid.addLine(to: CGPoint(x: size.width,y: y))
                }
                context.stroke(grid, with: .color(.edge))
                var line = Path()
                for (i, v) in points.enumerated() {
                    let pt = CGPoint(x: CGFloat(i) / CGFloat(points.count - 1) * size.width, y: (1 - v/50) * size.height)
                    if i == 0 { line.move(to: pt) } else { line.addLine(to: pt) }
                }
                context.stroke(line, with: .color(.live), lineWidth: 2)
                line.addLine(to: CGPoint(x: size.width, y: size.height))
                line.addLine(to: CGPoint(x: 0, y: size.height))
                line.closeSubpath()
                context.fill(line, with: .color(Color.live.opacity(0.11)))
            }.frame(height: 80).background(Color.canvas)
                .accessibilityLabel("Download speed rose from 4 to 38.4 MiB/s in two minutes")
            Text("Downloads · last 2 minutes · 0–50 MiB/s").font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Color.dim)
        }.padding(12).panel("Throughput")
    }
}
