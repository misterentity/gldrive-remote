import SwiftUI

struct WantedScreen:View {
    @Environment(Remote.self) var remote
    @Environment(WishStore.self) var store
    @State private var data = J.null
    @State private var query = ""
    @State private var error = ""
    @State private var busy = false
    private func title(_ id:String) -> String {
        store.items.first(where:{ $0["id"].text == id })?["title"].text ?? "Wishlist match"
    }
    var body:some View {
        let windows = data["windows"].array
        let offers = data["offers"].array.filter { row in
            row["candidate"].matches(query,["releaseName","category"]) || title(row["candidate"]["wishlistItemId"].text).localizedCaseInsensitiveContains(query)
        }
        ScrollView {
            LazyVStack(alignment:.leading,spacing:11) {
                if busy { ProgressView("Checking the desktop cache…") }
                if !error.isEmpty { ErrorNote(message:error) { Task { await load() } } }
                if !windows.isEmpty {
                    Text("Pending decisions").micro().foregroundStyle(Color.dim)
                    ForEach(windows,id:\.self) { window in
                        EntryCard(title:window["bestRelease"].text,subtitle:title(window["wishlistItemId"].text),tint:.signature) {
                            Text([window["state"].text,window["candidates"].text+" candidates",window["decideAtUtc"].text.shortDate].summaryLine)
                        }
                    }
                }
                if data != .null {
                    if !data["offers"].array.isEmpty {
                        FindBox(text:$query,prompt:"Filter suggested releases")
                        Text("Based on cached listings. Check files before downloading.").font(.footnote).foregroundStyle(Color.dim)
                    }
                    ForEach(offers,id:\.self) { offer in
                        let candidate = offer["candidate"]
                        let id = candidate["wishlistItemId"].text
                        let site = remote.siteName(offer["serverId"].text)
                        let row = J.object(candidate.fields.merging(["serverId":offer["serverId"],"size":candidate["sizeBytes"]]) { _,v in v })
                        NavigationLink(value:Route.release(row,id)) {
                            EntryCard(title:row.releaseTitle,subtitle:[title(id),site].summaryLine) {
                                Text(["Score "+row["score"].text,row["size"].bytesLabel,row["reason"].text].summaryLine)
                            }
                        }.buttonStyle(.plain)
                    }
                    if offers.isEmpty && !busy {
                        EmptyNote(title:"No matching suggestions",icon:"sparkle.magnifyingglass",note:data["indexSweepsEnabled"].yes ? "Suggestions use the last cached site listings." : "Automatic index sweeps are disabled on your PC. You can still search sites directly.")
                        if remote.tool("search.query") != nil { JumpLink(title:"Search sites",icon:"magnifyingglass",route:.find(query,"","")) }
                    }
                }
            }.insetStack()
        }.workspace("Wishlist matches").task(id:remote.revision["wishlist"]) { await load() }.refreshable { await load() }
    }
    private func load() async {
        busy = true; error = ""
        defer { busy = false }
        do {
            let result = try await remote.run("wishlist.wanted")
            try Task.checkCancellation()
            data = result
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
