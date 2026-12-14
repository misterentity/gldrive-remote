import SwiftUI
import Charts

struct DesktopReport: View {
    @Environment(Remote.self) var remote
    let name:String
    let data:J
    @State private var group = "bySection"

    var body: some View {
        if data["coverage"]["partial"].yes || data["coverage"]["isPartial"].yes || data["partial"].yes {
            Label("Partial history · some observations are unavailable",systemImage:"exclamationmark.triangle")
                .font(.footnote).foregroundStyle(Color.warning)
        }
        switch name {
        case "stats.summary": statistics
        case "spread.report": raceReport
        case "release.trace": timeline(data["timeline"].array,title:data["release"].text)
        case "ops.timeline": timeline(data["events"].array,title:"Recent activity")
        default: EmptyView()
        }
    }
    private func rate(_ j:J) -> String {
        j == .null ? "—" : j.double.formatted(.percent.precision(.fractionLength(1)))
    }
    private func seconds(_ j:J) -> String {
        j == .null ? "—" : String(format:"%.1f s",j.double)
    }
    private func metric(_ key:String,_ value:String,_ tint:Color) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(key).micro().foregroundStyle(Color.dim)
            Text(value).font(.title3.bold().monospacedDigit()).foregroundStyle(tint)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private struct Traffic: Identifiable {
        let id:String
        let received,sent,downloads:Double
    }
    private var totals: [Traffic] {
        let days = Dictionary(grouping:data["traffic"].array) { $0["dayUtc"].text }
        return days.keys.sorted().map { day in
            let samples = days[day] ?? []
            func gb(_ key:String) -> Double { samples.reduce(0.0) { $0+$1[key].double } / 1e9 }
            return Traffic(id:day,received:gb("receivedBytes"),sent:gb("sentBytes"),downloads:gb("downloadBytes"))
        }
    }
    private var statistics: some View {
        let race = data["races"]
        let daily = totals
        return VStack(alignment:.leading,spacing:12) {
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:16) {
                metric("Races completed",race["completed"].text,.signature)
                metric("Clean rate",rate(race["cleanRate"]),.good)
                metric("Median queue wait",seconds(race["queueWaitMedianSeconds"]),.ink)
                metric("Download success",rate(data["downloads"]["successRate"]),.live)
            }.padding(14).panel("Outcomes")
            if !daily.isEmpty {
                VStack(alignment:.leading,spacing:12) {
                    Chart(daily) { row in
                        ForEach(["Received","Sent","Downloads"],id:\.self) { key in
                            let amount = key == "Sent" ? row.sent : key == "Received" ? row.received : row.downloads
                            BarMark(x:.value("UTC",String(row.id.suffix(5))), y:.value("GB",amount))
                                .position(by:.value("Direction",key)).foregroundStyle(by:.value("Direction",key))
                        }
                    }.chartForegroundStyleScale(["Received":Color.live,"Sent":Color.signature,"Downloads":Color.meta])
                        .chartXAxis { AxisMarks(values:.automatic(desiredCount:5)) }
                        .frame(height:185)
                    HStack {
                        metric("Received",String(format:"%.1f GB",daily.reduce(0) { $0+$1.received }),.live)
                        metric("Sent",String(format:"%.1f GB",daily.reduce(0) { $0+$1.sent }),.signature)
                    }
                    Text("Estimated payload per UTC day. Sent and received totals count each endpoint.").font(.caption).foregroundStyle(Color.dim)
                }.padding(12).panel("Traffic · GB")
            } else { Text("No traffic samples for this period.").font(.footnote) }
            if remote.tool("spread.report") != nil {
                NavigationLink(value:Route.action("spread.report",["days":.number(Decimal(days))])) {
                    Label("Wins by section and site",systemImage:"chart.bar").rowStyle()
                }
            }
        }
    }
    var days:Int = 7
    private var raceReport: some View {
        let summary = data["summary"]
        let rows = data[group].array
        return VStack(spacing:12) {
            HStack {
                metric("Wins",summary["wins"].text,.good)
                metric("Losses",summary["losses"].text,.ink)
                metric("Win rate",rate(summary["winRate"]),.signature)
            }.padding(12).panel("Recorded results")
            Picker("Breakdown",selection:$group) {
                Text("Section").tag("bySection")
                Text("Site").tag("bySite")
                Text("Day").tag("byDay")
            }.pickerStyle(.segmented)
            VStack(spacing:12) {
                if rows.isEmpty { Text("No recorded races").foregroundStyle(Color.dim) }
                ForEach(rows.indices,id:\.self) { index in
                    let bucket = rows[index]
                    let record = bucket["totals"]
                    VStack(alignment:.leading,spacing:6) {
                        HStack {
                            Text(bucket["key"].text).font(.subheadline.bold())
                            Spacer()
                            Text(rate(record["winRate"])).font(.subheadline.monospacedDigit().bold())
                        }
                        Meter(fraction:record["winRate"].double,tint:.signature)
                        Text("\(record["wins"].text) wins · \(record["losses"].text) losses · \(record["unknownWinners"].text) unknown")
                            .font(.caption).foregroundStyle(Color.dim)
                    }
                }
                Text("Win rates exclude unknown winners. Resumed races count as separate attempts.")
                    .font(.caption).foregroundStyle(Color.dim)
            }.padding(12).panel("Wins by " + String(group.dropFirst(2)).lowercased())
        }
    }
    private func timeline(_ events:[J],title:String) -> some View {
        LazyVStack(alignment:.leading,spacing:12) {
            if events.isEmpty { Text("No retained events for this period.").font(.footnote) }
            ForEach(events.indices,id:\.self) { i in
                let event = events[i]
                HStack(alignment:.top,spacing:10) {
                    Circle().fill(event["severity"].text == "Error" ? Color.failure : Color.live)
                        .frame(width:8,height:8).padding(.top,5)
                    VStack(alignment:.leading,spacing:5) {
                        Text(event.first("stage","kind")).font(.subheadline.bold())
                        if let time = event["time"].instant {
                            Text(time.formatted(date:.abbreviated,time:.standard)).font(.caption.monospacedDigit()).foregroundStyle(Color.dim)
                        }
                        if event["subject"].text != "" { Text(event["subject"].text).font(.caption.bold()) }
                        Text(event["detail"].text).font(.footnote)
                        if event["serverId"].text != "" { Text(event["serverId"].text).micro().foregroundStyle(Color.meta) }
                    }
                }.accessibilityElement(children:.combine)
                if i < events.count - 1 { Divider() }
            }
        }.padding(12).panel(title)
    }
}
