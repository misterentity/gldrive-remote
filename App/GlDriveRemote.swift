import SwiftUI

@main
struct GlDriveRemote: App {
    @AppStorage("appearance") private var appearance = "light"
    init() { WatchBridge.shared.activate() }
    var body: some Scene {
        WindowGroup { RootView().preferredColorScheme(appearance == "dark" ? .dark : appearance == "system" ? nil : .light) }
            .backgroundTask(.appRefresh(CarRefresh.identifier)) { await CarRefresh.run() }
    }
}

enum Page: String, CaseIterable, Identifiable {
    case overview = "Overview", servers = "Servers", races = "Races", downloads = "Downloads"
    var id: Self { self }
    var icon: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .servers: "server.rack"
        case .races: "arrow.left.arrow.right"
        case .downloads: "arrow.down.circle"
        }
    }
}

enum QueueFilter: String, CaseIterable { case all = "All", active = "Active", queued = "Queued", done = "Completed" }

struct Dashboard: View {
    @State private var page = Page(rawValue: UserDefaults.standard.string(forKey: "PreviewPage") ?? "") ?? .overview
    @State private var filter = QueueFilter.all
    @State private var detail: Detail?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(">_").foregroundStyle(Color.signature)
                Text("GLDRIVE").tracking(0.3)
                Divider().frame(height: 18).padding(.horizontal, 4)
                Text(page.rawValue).font(.system(.subheadline, design: .monospaced, weight: .semibold))
                Spacer(minLength: 2)
                Text("Preview").micro().foregroundStyle(Color.dim)
                    .padding(.horizontal, 7).padding(.vertical, 4).background(Color.header, in: .rect(cornerRadius: 4))
            }.font(.system(.headline, design: .monospaced, weight: .bold))
                .padding(.horizontal, 15).padding(.vertical, 13).background(Color.sheet)
            Divider()
            ScrollView {
                VStack(spacing: 12) {
                    switch page {
                    case .overview:
                        Deck { destination in
                            switch destination {
                            case .servers: page = .servers
                            case .races: page = .races
                            case .active, .queued, .completed:
                                filter = destination == .active ? .active : destination == .queued ? .queued : .done
                                page = .downloads
                            default: detail = destination.info
                            }
                        }
                        Throughput()
                        ServerList(detail: $detail)
                        EventLog()
                    case .servers:
                        ServerList(detail: $detail)
                        Detail.irc.panelBody
                    case .races:
                        TransferList(rows: [.race], detail: $detail).panel("Active races")
                    case .downloads:
                        Picker("Queue filter", selection: $filter) {
                            ForEach(QueueFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        TransferList(rows: Transfer.queue.filter { filter == .all || $0.state == filter },
                                     detail: $detail).panel("Transfer queue")
                    }
                }.padding(12).frame(maxWidth: 640).frame(maxWidth: .infinity)
            }.id(page).background(Color.canvas)
            Divider()
            HStack(spacing: 0) {
                ForEach(Page.allCases) { item in
                    Button {
                        if item == .downloads { filter = .all }
                        page = item
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: item.icon).font(.system(size: 18, weight: .medium))
                            Text(item.rawValue).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                        }.frame(maxWidth: .infinity, minHeight: 54)
                            .foregroundStyle(page == item ? Color.live : .dim)
                            .background(page == item ? Color.liveTint : Color.sheet)
                            .overlay(alignment: .top) { if page == item { Color.live.frame(height: 2) } }
                    }.accessibilityAddTraits(page == item ? .isSelected : [])
                }
            }.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }.buttonStyle(.plain).foregroundStyle(Color.ink).background(Color.sheet)
            .sheet(item: $detail) { item in
                NavigationStack {
                    ScrollView { item.panelBody.padding(14) }.background(Color.canvas)
                        .toolbar { Button("Done") { detail = nil } }
                }.presentationDetents([.medium, .large])
            }
    }
}

struct Detail: Identifiable {
    var id: String { title }
    let title: String
    let fields: [(String, String)]
    @MainActor var panelBody: some View {
        VStack(spacing: 12) {
            ForEach(fields.indices, id: \.self) { index in
                let entry = fields[index]
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.0).foregroundStyle(Color.dim)
                    Spacer()
                    Text(entry.1).monospacedDigit().multilineTextAlignment(.trailing)
                }.font(.subheadline)
            }
        }.padding(12).panel(title)
    }
    static let irc = Detail(title: "IRC", fields: [("Atlas", "Online"), ("Boreal", "Online"), ("Cirrus", "Online")])
}

struct ServerList: View {
    @Binding var detail: Detail?
    private let rows = [("Atlas", 3, 4), ("Boreal", 1, 4), ("Cirrus", 2, 6)]
    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                let pool = "\(row.1) / \(row.2)"
                if index != 0 { Divider().padding(.horizontal, 12) }
                Button {
                    detail = Detail(title: row.0, fields: [("FTP", "Online"), ("IRC", "Online"), ("Pool", pool)])
                } label: {
                    VStack(spacing: 7) {
                        HStack(spacing: 8) {
                            Circle().fill(Color.lampOK).frame(width: 8, height: 8)
                            Text(row.0).font(.system(.subheadline, design: .monospaced, weight: .bold))
                            Text("Online").micro().foregroundStyle(Color.good)
                            Spacer()
                            Text("POOL \(pool)").font(.system(.caption, design: .monospaced)).foregroundStyle(Color.dim)
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(Color.dim)
                        }
                        Meter(fraction: Double(row.1) / Double(row.2), tint: .live)
                    }.padding(12).contentShape(Rectangle())
                }
            }
        }.panel("Server connections")
    }
}

struct EventLog: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("16:22:05   Atlas → Boreal · Race started")
            Text("16:21:43   Cirrus · Download completed")
            Text("16:19:12   Atlas · IRC connected")
        }.font(.system(.caption, design: .monospaced)).padding(12).panel("Operations log / Recent events")
    }
}
