import SwiftUI

struct Insights:View {
    @Environment(Remote.self) var remote
    let group:String
    @State private var name:String
    @State private var days:Int
    @State private var site:String
    @State private var draft:String
    @State private var release:String
    @State private var query = ""
    @State private var reload = 0
    init(_ name:String,_ seed:[String:J] = [:]) {
        group = name.hasPrefix("ops.") ? "Activity" : name == "release.trace" ? "Release dossier" : "Statistics"
        _name = State(initialValue:name)
        _days = State(initialValue:Int(seed["days"]?.text ?? "") ?? 7)
        _site = State(initialValue:seed["serverId"]?.text ?? "")
        _release = State(initialValue:seed["release"]?.text ?? "")
        _draft = State(initialValue:seed["release"]?.text ?? "")
    }
    var args:[String:J] {
        var values:[String:J] = ["days":.number(Decimal(days))]
        if group == "Activity" && !site.isEmpty { values["serverId"] = .string(site) }
        if group == "Release dossier" { values["release"] = .string(release) }
        return values
    }
    var body:some View {
        DeskPage(title:group,group:group) {
            if group == "Release dossier" {
                FindBox(text:$draft,prompt:"Exact release name").submitLabel(.search).onSubmit { trace() }
                Button("Show release history") { trace() }.buttonStyle(.borderedProminent).tint(Color.liveFill).disabled(draft.trimmed.isEmpty)
            } else if group == "Activity" {
                if remote.tool("ops.incidents") != nil {
                    Picker("Activity",selection:$name) {
                        Text("Timeline").tag("ops.timeline")
                        Text("Incidents").tag("ops.incidents")
                    }.pickerStyle(.segmented)
                }
                SiteMenu(selection:$site)
                if name == "ops.timeline" { FindBox(text:$query,prompt:"Filter events, errors or releases") }
            } else if remote.tool("spread.report") != nil && remote.tool("stats.summary") != nil {
                Picker("Report",selection:$name) {
                    Text("Traffic & outcomes").tag("stats.summary")
                    Text("Race wins").tag("spread.report")
                }.pickerStyle(.segmented)
            }
            Picker("History",selection:$days) {
                ForEach([1,7,30,90],id:\.self) { n in Text(n == 1 ? "1 day" : "\(n) days").tag(n) }
            }.pickerStyle(.segmented)
            if name != "release.trace" || !release.isEmpty {
                DeskRead(name:name,args:args,revision:reload) { value in
                    if name == "ops.incidents" { incidents(value) }
                    else if name == "ops.timeline" {
                        let rows = value["events"].array.filter { $0.matches(query,["subject","kind","detail","actor","severity","serverId"]) }
                        let result = value.fields.merging(["events":J.list(rows)]) { _,new in new }
                        if rows.isEmpty && !query.isEmpty { Text("No matching events.").rowStyle() }
                        else { DesktopReport(name:name,data:.object(result)) }
                    } else { DesktopReport(name:name,data:value) }
                    DetailsBlock(data:value,title:"Full report")
                }
                JumpLink(title:"Advanced filters",icon:"slider.horizontal.3",route:.advanced(name,args))
            }
        }.refreshable { reload += 1 }
    }
    private func trace() {
        guard !draft.trimmed.isEmpty else { return }
        release = draft.trimmed; reload += 1
    }
    @ViewBuilder private func incidents(_ data:J)->some View {
        let rows = data["incidents"].array
        if rows.isEmpty { EmptyNote(title:"No incidents recorded",icon:"checkmark.circle",note:"Try a longer period or another site.") }
        ForEach(rows,id:\.self) { row in
            DisclosureGroup {
                DesktopReport(name:"ops.timeline",data:row)
                if !row["precedingChanges"].array.isEmpty {
                    DetailsBlock(data:row["precedingChanges"],title:"Preceding changes")
                }
            } label: {
                VStack(alignment:.leading,spacing:6) {
                    Text(remote.siteName(row["serverId"].text))
                    Text([row["fromUtc"].text.shortDate,row["eventCount"].text+" events"].summaryLine).font(.caption).foregroundStyle(Color.dim)
                }
            }.rowStyle()
        }
    }
}
