import SwiftUI

struct PreTrends:View {
    @State private var mode = "Titles"
    let rows:[J]
    let choose:(String)->Void
    var body:some View {
        let names = rows.filter { !$0.isNuked }.map { mode == "Titles" ? $0.mediaHint["title"].text : $0["group"].text }
        let counts = Dictionary(grouping:names.filter { !$0.isEmpty },by:{ $0 }).mapValues(\.count)
        let top = counts.keys.sorted {
            counts[$0] == counts[$1] ? $0 < $1 : (counts[$0] ?? 0) > (counts[$1] ?? 0)
        }
        VStack(alignment:.leading,spacing:8) {
            Picker("Trending",selection:$mode) { Text("Titles").tag("Titles"); Text("Groups").tag("Groups") }.pickerStyle(.segmented)
            Text("Ranked by releases on the loaded pages, excluding nukes. Tap a result to filter.").font(.caption).foregroundStyle(Color.dim)
            ForEach(Array(top.prefix(5)),id:\.self) { name in
                Button { choose(name) } label: {
                    HStack {
                        Text(name).lineLimit(2).frame(maxWidth:.infinity,alignment:.leading)
                        Meter(fraction:Double(counts[name] ?? 0)/Double(max(1,counts.values.max() ?? 1)),tint:.live).frame(width:105)
                        Text(String(counts[name] ?? 0)).monospacedDigit().frame(width:30)
                    }.font(.subheadline).frame(minHeight:36)
                }
            }
        }.padding().background(Color.sheet,in:.rect(cornerRadius:10))
    }
}
