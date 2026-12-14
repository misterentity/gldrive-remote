import SwiftUI

struct SavedScans:View {
    @Environment(Remote.self) private var remote
    let titles:[String]
    @Binding var revision:Int
    @State private var expanded = false
    var body:some View {
        DeskRead(name:"companion.scans",revision:revision) { response in
            let items = response.rows
            HStack {
                Text("Saved scans").font(.headline)
                Spacer()
                Button("Refresh",systemImage:"arrow.clockwise") { revision += 1 }.labelStyle(.iconOnly)
            }
            if items.isEmpty {
                Text("Choose a folder below, tap Clean up and save a set of filters to use here or on the PC.").font(.footnote).foregroundStyle(Color.dim)
            }
            ForEach(items.prefix(expanded ? items.count : 3),id:\.self) { item in
                NavigationLink {
                    SavedRun(item:item,titles:titles,revision:$revision)
                } label: {
                    HStack {
                        Image(systemName:"bookmark.fill").foregroundStyle(Color.live)
                        VStack(alignment:.leading,spacing:4) {
                            Text(item["name"].text).font(.subheadline.bold()).foregroundStyle(Color.ink)
                            Text(item.summaryFilters).font(.caption).foregroundStyle(Color.dim)
                            Text(item["root"].text).font(.caption).foregroundStyle(Color.dim).lineLimit(2)
                        }
                        Spacer()
                        Image(systemName:"chevron.right")
                    }.rowStyle()
                }.buttonStyle(.plain)
            }
            if items.count > 3 { Button(expanded ? "Show fewer" : "All \(items.count) saved scans") { expanded.toggle() } }
        }
    }
}
private extension J {
    var summaryFilters:String {
        let kind = ["cache":"Caches","archives":"Archives","empty":"Empty folders"][self["kind"].text] ?? MediaScan(rawValue:self["kind"].text)?.title ?? "Cleanup"
        return [kind,self["days"].double > 0 ? self["days"].text+"d+" : "",
                self["minimum"].double > 0 ? self["minimum"].text+" MiB+" : "",self["query"].text].summaryLine
    }
}

private struct SavedRun:View {
    @Environment(\.dismiss) private var dismiss
    let item:J
    let titles:[String]
    @Binding var revision:Int
    @State private var generation = 0
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                Text(item["root"].text).font(.footnote).textSelection(.enabled)
                if MediaScan(rawValue:item["kind"].text) != nil {
                    NavigationLink {
                        MediaCleanupPage(root:item["root"].text,titles:titles,preset:item,savedChanged:{ revision += 1 })
                    } label: { Label("Run media scan",systemImage:"magnifyingglass").rowStyle() }
                } else {
                CleanupDesk(root:item["root"].text,titles:titles,preset:item,savedChanged:{ revision += 1 }) {
                    generation += 1
                }.id(generation)
                }
                ActionButton(title:"Forget saved scan",icon:"bookmark.slash",tool:"companion.forget_scan",
                             args:["id":item["id"]],context:"Remove this shortcut on both devices. Files stay in place.",destructive:true) { _ in
                    revision += 1
                    dismiss()
                }
            }.insetStack()
        }.workspace(item["name"].text)
    }
}
