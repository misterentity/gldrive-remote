import SwiftUI

struct ChoiceSummary:View {
    @Environment(Remote.self) var remote
    let kind:String
    let multiple:Bool
    let label:String?
    @Binding var raw:String
    @State private var expanded = false

    private func display(_ value:String)->String {
        if kind == "servers" { return remote.siteName(value) }
        if kind == "queued",let row = remote.spreadState["queued"].array.first(where:{ $0["requestId"].text == value }) { return row.releaseTitle }
        if ["jobs","races","history","wishes","downloads","profiles","snapshots","sessions","seasons","views","shares","plexServers","notices","films","movies","problems","alerts"].contains(kind),let label,!label.isEmpty { return label }
        return value
    }

    var body:some View {
        let values = multiple ? ChoiceRules.options(raw) : [raw]
        if multiple && !values.isEmpty {
            HStack {
                Text("\(values.count) selected").font(.subheadline.bold())
                Spacer()
                Button("Clear all") { raw = "" }.font(.caption)
            }
            ForEach(Array(values.prefix(expanded ? values.count : 3).enumerated()),id:\.offset) { index,item in
                HStack {
                    Text(display(item)).font(.footnote).multilineTextAlignment(.leading).lineLimit(4).textSelection(.enabled)
                    Spacer()
                    Button {
                        var next = values
                        next.remove(at:index)
                        raw = ChoiceRules.selectedJSON(next)
                    } label: {
                        Image(systemName:"minus.circle").frame(width:38,height:38)
                    }.buttonStyle(.borderless).accessibilityLabel("Remove "+display(item))
                }.padding(.leading,10).background(Color.liveTint,in:.rect(cornerRadius:8))
            }
            if values.count > 3 {
                Button(expanded ? "Show fewer" : "Review all \(values.count)") { expanded.toggle() }.font(.footnote)
            }
        } else {
            HStack {
                Text(display(raw)).font(.subheadline).textSelection(.enabled)
                Spacer()
                Button { raw = "" } label: { Image(systemName:"xmark.circle.fill").frame(width:36,height:36) }
                    .buttonStyle(.borderless).accessibilityLabel("Clear selection")
            }.padding(.leading,10).background(Color.liveTint,in:.rect(cornerRadius:8))
        }
    }
}

struct PCPlaces:View {
    @Environment(Remote.self) var remote
    @Binding var path:String
    let version:Int
    @State private var all = false
    var body:some View {
        if remote.tool("companion.browse") != nil {
            DeskRead(name:"companion.browse",args:["path":.string(""),"kind":.string("folder"),"query":.string(""),"offset":.number(0)],revision:version) { result in
                let locations = result.rows
                VStack(alignment:.leading,spacing:0) {
                    ForEach(locations.prefix(all ? locations.count : 4),id:\.self) { row in
                        let folder = row["path"].text
                        let on = folder == path
                        let available = row["available"] != .flag(false)
                        Button {
                            path = on ? "" : folder
                        } label: {
                            HStack(spacing:12) {
                                Image(systemName:on ? "checkmark.circle.fill" : available ? "folder" : "externaldrive.badge.exclamationmark").foregroundStyle(available ? Color.live : Color.dim)
                                VStack(alignment:.leading,spacing:3) {
                                    Text(row["name"].text).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                                    Text(folder).font(.caption).foregroundStyle(Color.dim).lineLimit(3)
                                    if !available { Text("Unavailable on PC").font(.caption).foregroundStyle(Color.warning) }
                                }
                                Spacer()
                            }.padding(12).background(on ? Color.liveTint : Color.sheet).contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(!available || !remote.connected)
                        Divider()
                    }
                    if locations.count > 4 {
                        Button(all ? "Show fewer" : "All \(locations.count) locations") { all.toggle() }.font(.footnote).padding(12)
                    }
                }.clipShape(.rect(cornerRadius:10)).overlay(RoundedRectangle(cornerRadius:10).strokeBorder(Color.edge))
            }
        }
        ChoiceButton(kind:"folder",value:$path,title:"Browse cleanup locations")
    }
}

struct RaceTransportLine:View {
    let active:[J]
    var body:some View {
        let known = !active.isEmpty && active.allSatisfy { $0["transport"].text == "Direct FXP" }
        let rate = active.reduce(0.0) { $0 + $1["speedBps"].double }
        let measured = active.filter { $0["speedBps"].double > 0 }.count
        if known {
            Label("Direct FXP",systemImage:"arrow.left.arrow.right").font(.subheadline.bold()).foregroundStyle(Color.good)
            Text("Server to server · \(active.count) in flight").font(.footnote)
            if rate > 0 {
                Text(String(format:"%.2f MiB/s estimated · %d of %d reporting",rate/1048576,measured,active.count)).font(.caption).foregroundStyle(Color.dim)
            } else {
                Text("Waiting for a size update from the destination.").font(.caption).foregroundStyle(Color.dim)
            }
        } else {
            Text(String(format:"%d moving · %.1f MiB/s",active.count,rate/1048576)).font(.footnote)
        }
    }
}
