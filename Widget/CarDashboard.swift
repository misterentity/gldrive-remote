import SwiftUI
import WidgetKit
import AppIntents

struct CarEntry:TimelineEntry,Sendable {
    let date:Date
    let reading:CarReading?
    let online:Bool
    let enabled:Bool
    static var sample:CarEntry {
        CarEntry(date:.now,reading:CarReading(summary:CarSummary(active:2,waiting:4,finished:6,failed:1,progress:0.68,rate:8.7,races:1,queued:3,remaining:12,direct:1,free:153_200_000_000),date:.now),online:true,enabled:true)
    }
}
// Widgets in a stack can request timelines together. Share one status connection
// for the current grant so the extension leaves capacity for the interactive app.
private actor WidgetReading {
    static let shared = WidgetReading()
    private var current:(secret:Data,task:Task<CarReading?,Never>)?
    func refresh() async -> CarReading? {
        guard let grant = CarStore.grant,grant.expires > .now else { return nil }
        if let current,current.secret == grant.secret { return await current.task.value }
        let task = Task { await CarStore.refresh() }
        current = (grant.secret,task)
        let reading = await task.value
        if current?.secret == grant.secret { current = nil }
        return reading
    }
}

struct CarTimeline:TimelineProvider {
    func placeholder(in context:Context)->CarEntry { .sample }
    func getSnapshot(in context:Context,completion:@escaping(CarEntry)->Void) {
        completion(context.isPreview ? .sample : CarEntry(date:.now,reading:CarStore.saved,online:false,enabled:CarStore.grant != nil))
    }
    func getTimeline(in context:Context,completion:@escaping(Timeline<CarEntry>)->Void) {
        nonisolated(unsafe) let deliver = completion
        Task {
            let initial = CarStore.grant
            let cached = CarStore.saved
            let fetched = cached?.current(.now) == true ? cached : await WidgetReading.shared.refresh()
            let final = CarStore.grant
            let now = Date.now
            let enabled = final != nil
            let live = initial?.secret == final?.secret && (final?.expires ?? .distantPast) > now ? fetched : nil
            let reading = live ?? CarStore.saved
            var entries = [CarEntry(date:now,reading:reading,online:live != nil,enabled:enabled)]
            if let live {
                entries.append(CarEntry(date:max(now.addingTimeInterval(1),live.date.addingTimeInterval(60)),reading:live,online:false,enabled:true))
            }
            if let expiry = CarStore.grant?.expires,expiry > now {
                entries.removeAll { $0.date >= expiry }
                entries.append(CarEntry(date:expiry,reading:nil,online:false,enabled:true))
            }
            deliver(Timeline(entries:entries,policy:enabled ? .after(now.addingTimeInterval(900)) : .never))
        }
    }
}

struct CarDashboard:Widget {
    var body:some WidgetConfiguration {
        StaticConfiguration(kind:"GlDriveDriveStatus",provider:CarTimeline()) { entry in
            CarCard(entry:entry).containerBackground(.background,for:.widget)
        }
        .configurationDisplayName("GlDrive status")
        .description("Transfer progress, race files and storage. Enable CarPlay & Siri in GlDrive first.")
        .supportedFamilies([.systemSmall])
    }
}

enum DashboardTopic:String,CaseIterable {
    case downloads = "Downloads", races = "Races", storage = "Storage", alerts = "Alerts"
    var symbol:String {
        switch self {
        case .downloads:"arrow.down.circle.fill"
        case .races:"arrow.left.arrow.right"
        case .storage:"externaldrive.fill"
        case .alerts:"bell.fill"
        }
    }
    var hint:String {
        switch self {
        case .downloads:"Active and queued downloads, progress and transfer speed."
        case .races:"Direct FXP transfers, remaining files and queued races."
        case .storage:"Free space on your download drive and warnings below 10 GiB."
        case .alerts:"Completed downloads, failures and low space."
        }
    }
}

struct DownloadWidget:Widget { var body:some WidgetConfiguration { DashboardTopic.downloads.configuration } }
struct RaceWidget:Widget { var body:some WidgetConfiguration { DashboardTopic.races.configuration } }
struct StorageWidget:Widget { var body:some WidgetConfiguration { DashboardTopic.storage.configuration } }
struct AlertWidget:Widget { var body:some WidgetConfiguration { DashboardTopic.alerts.configuration } }

extension DashboardTopic {
    @MainActor var configuration:some WidgetConfiguration {
        let topic = self
        return StaticConfiguration(kind:"GlDrive"+topic.rawValue,provider:CarTimeline()) { entry in
            TopicCard(topic:topic,entry:entry).containerBackground(.background,for:.widget)
        }.configurationDisplayName("GlDrive "+topic.rawValue)
            .description(Text(topic.hint)).supportedFamilies([.systemSmall])
    }
}

struct TopicCard:View {
    let topic:DashboardTopic
    let entry:CarEntry
    var body:some View {
        if let reading = entry.reading {
            let s = reading.summary
            VStack(alignment:.leading,spacing:3) {
                HStack(spacing:5) {
                    Image(systemName:topic.symbol).foregroundStyle(.purple)
                    Text(topic.rawValue).bold()
                    Spacer(minLength:0)
                    Image(systemName:entry.online ? "checkmark.circle.fill" : "clock")
                        .foregroundStyle(entry.online ? Color.green : Color.secondary)
                }
                Spacer(minLength:0)
                switch topic {
                case .downloads:
                    metric(s.percent ?? "\(s.active) active",.blue)
                    if let progress = s.progress { ProgressView(value:max(0,min(1,progress))).tint(.blue) }
                    Text("\(s.active) active · \(s.waiting) queued")
                    if let speed = s.speed { Text(speed).bold() }
                case .races:
                    metric("\(s.races) running",.green)
                    Text("\(s.direct) direct FXP")
                    Text((s.remaining.map { "\($0) left · " } ?? "") + "\(s.queued) queued")
                case .storage:
                    metric(s.storage,s.low ? .orange : .primary)
                    Text("Free on download drive")
                    Label(s.free == nil ? "Unavailable" : s.low ? "Below 10 GiB" : "10 GiB or more",
                          systemImage:s.low ? "exclamationmark.triangle.fill" : s.free == nil ? "questionmark.circle" : "checkmark.circle")
                        .foregroundStyle(s.low ? Color.orange : Color.secondary)
                case .alerts:
                    metric("\(s.failed) failed",s.failed > 0 ? .orange : .primary)
                    Text("\(s.finished) completed")
                    Text(s.low ? "Low storage" : s.free == nil ? "Space unknown" : "\(s.storage) free")
                        .foregroundStyle(s.low ? Color.orange : Color.primary)
                }
                Spacer(minLength:0)
                HStack(spacing:3) {
                    Text(entry.online ? "Updated" : "Last seen")
                    Text(reading.date,style:.time)
                }.foregroundStyle(.secondary)
            }.font(.caption).monospacedDigit().lineLimit(1).minimumScaleFactor(0.64)
                .accessibilityElement(children:.combine)
        } else { CarCard(entry:entry) }
    }
    private func metric(_ text:String,_ color:Color)->some View {
        Text(text).font(.title2.bold()).foregroundStyle(color)
    }
}

struct CarCard:View {
    let entry:CarEntry
    var body:some View {
        VStack(alignment:.leading,spacing:4) {
            HStack(spacing:4) {
                Image(systemName:"terminal.fill").foregroundStyle(.purple)
                Text("GLDRIVE").fontDesign(.monospaced).bold()
                Spacer(minLength:2)
                Image(systemName:entry.online ? "checkmark.circle.fill" : "clock")
                    .foregroundStyle(entry.online ? Color.green : Color.secondary)
                    .accessibilityLabel(entry.online ? "Recent PC update" : "No recent PC update")
            }.font(.caption)
            if let reading = entry.reading {
                let s = reading.summary
                HStack {
                    Label("\(s.active)",systemImage:"arrow.down.circle.fill").foregroundStyle(.blue)
                    Spacer(minLength:2)
                    Text(s.percent ?? "\(s.waiting) queued").font(.subheadline.bold())
                }.font(.title3.bold())
                if let progress = s.progress { ProgressView(value:progress,total:1).tint(.blue) }
                if let speed = s.speed { Text(speed).font(.caption.bold()) }
                HStack {
                    Image(systemName:"arrow.left.arrow.right").foregroundStyle(.green)
                    Text(s.direct > 0 ? "FXP" : "\(s.races) racing")
                    Spacer(minLength:2)
                    Text(s.remaining.map { "\($0) left" } ?? "\(s.queued) queued")
                }
                HStack(spacing:3) {
                    Image(systemName:"externaldrive")
                    Text(s.storage)
                    Spacer(minLength:2)
                    Label("\(s.failed)",systemImage:"exclamationmark.triangle").foregroundStyle(s.failed > 0 ? Color.orange : Color.secondary)
                }.foregroundStyle(s.low ? Color.orange : Color.primary)
                Spacer(minLength:0)
                HStack(spacing:3) {
                    Text(entry.online ? "Updated" : "Last seen")
                    Text(reading.date,style:.time)
                }.foregroundStyle(.secondary)
            } else {
                Spacer()
                Text(entry.enabled ? "Open GlDrive to reconnect" : "Set up on iPhone").font(.headline).lineLimit(2)
                Text("This iPhone → CarPlay & Siri").foregroundStyle(.secondary).lineLimit(2)
                Spacer()
            }
        }.monospacedDigit().font(.caption).lineLimit(1).minimumScaleFactor(0.72)
    }
}

struct ActivityPanel:View {
    @Environment(\.activityFamily) var family
    let context:ActivityViewContext<TransferActivity>
    var body:some View {
        let state = context.state
        if family == .small {
            VStack(alignment:.leading,spacing:5) {
                Label("GLDRIVE",systemImage:"terminal.fill").font(.caption.bold()).foregroundStyle(.purple)
                HStack {
                    Label("\(state.count)",systemImage:"arrow.down.circle.fill")
                    Spacer()
                    Text(state.summary?.percent ?? "Downloads")
                }.font(.headline)
                if let summary = state.summary {
                    if let p = summary.progress { ProgressView(value:p,total:1) }
                    Text([summary.direct > 0 ? "Direct FXP" : "\(summary.races) racing",summary.remaining.map { "\($0) left" } ?? ""].filter { !$0.isEmpty }.joined(separator:" · "))
                    Text(summary.low ? "Low space · "+summary.storage : "\(summary.finished) done · \(summary.failed) failed")
                        .foregroundStyle(summary.low || summary.failed > 0 ? Color.orange : Color.primary)
                }
                if context.isStale { Text("Last update").foregroundStyle(.secondary) }
                else if let rate = state.summary?.speed { Text(rate).foregroundStyle(.blue) }
                else if state.summary == nil { Text(String(format:"%.1f MiB/s",state.rate)) }
            }.font(.caption.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).padding(8)
        } else {
            HStack {
                Image(systemName:"arrow.down.circle.fill").font(.title).foregroundStyle(.blue)
                VStack(alignment:.leading) {
                    Text("GlDrive").font(.headline)
                    Text("\(state.count) active transfers").font(.subheadline)
                    if let summary = state.summary {
                        Text("\(summary.races) racing · \(summary.finished) done · \(summary.failed) failed").font(.caption)
                    }
                }
                Spacer()
                Text(context.isStale ? "Last update" : state.summary?.speed ?? (state.summary == nil ? String(format:"%.1f MiB/s",state.rate) : state.summary?.percent ?? ""))
                    .monospacedDigit()
            }.padding().widgetURL(URL(string:"gldrive://open/downloads"))
        }
    }
}
