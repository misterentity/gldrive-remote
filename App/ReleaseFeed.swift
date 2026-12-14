import SwiftUI

struct ReleaseFeed:View {
    @Environment(Remote.self) var remote
    @State private var rows:[J] = []
    @State private var views:[J] = []
    @State private var muted:[J] = []
    @State private var filter = FeedFilter()
    @State private var selected = ""
    @State private var viewName = ""
    @State private var unread = false
    @State private var issue = ""
    @State private var busy = false
    @State private var generation = UUID()
    @State private var limit = 60
    @State private var preferences = false
    @State private var loaded = false
    private var selection:J { views.first { $0["view"]["id"].text == selected }?["view"] ?? .null }
    private var usingView:Bool { selection != .null && filter == FeedFilter(selection) }
    private var revision:Int { (remote.revision["alerts"] ?? 0) + (remote.revision["feed"] ?? 0) }
    private var read:Set<String> { Set(selection["readIds"].array.map(\.text)) }
    var body:some View {
        let hidden = Set(muted.map(\.muteKey))
        let seen = read
        let visible = rows.filter { !hidden.contains($0.muteKey) }
        let matched = visible.filter { filter.matches($0) && (!unread || !usingView || !seen.contains($0["id"].text)) }
        DeskPage(title:"Notifications",group:"Notifications") {
            NavigationLink { Form { UpdateChoices() }.navigationTitle("Notifications") } label: {
                Label("Alerts and quiet hours",systemImage:"bell.badge").rowStyle()
            }
            if !views.isEmpty { saved }
            FindBox(text:$filter.text,prompt:"Filter release names")
            HStack {
                menu("Category","category",$filter.category)
                menu("Server","serverName",$filter.server)
                Spacer()
                Button { select(.null) } label: { Image(systemName:"arrow.counterclockwise").frame(width:36,height:40) }.accessibilityLabel("Reset filters")
            }
            if usingView {
                Toggle("Unread only",isOn:$unread).font(.subheadline)
                ActionButton(title:"Mark view read",icon:"checkmark.circle",tool:"feed.mark_read",args:["id":selection["id"]],context:"Mark every retained release in \(selection["name"].text) read, including items below the current page.") { _ in refresh() }
            }
            if remote.tool("feed.save") != nil || !muted.isEmpty { settings }
            if !issue.isEmpty { ErrorNote(message:issue) { refresh() } }
            if busy && !loaded { ProgressView("Loading release history…") }
            if loaded {
                HStack {
                    Text("\(matched.count) releases · \(rows.count-visible.count) muted")
                    Spacer()
                    if busy { ProgressView() }
                }.font(.caption.bold()).foregroundStyle(Color.dim)
                if matched.isEmpty {
                    EmptyNote(title:"No matching releases",icon:"bell",note:"Try a different filter or check muted categories.")
                }
                ForEach(Array(matched.prefix(limit)),id:\.self) { item in
                    let isNew = usingView && !seen.contains(item["id"].text)
                    NavigationLink(value:Route.release(item,"")) {
                        EntryCard(title:item.releaseTitle,subtitle:[isNew ? "Unread" : "",item["serverName"].text,item["category"].text].summaryLine,tint:isNew ? .signature : .live) {
                            HStack {
                                Text(item["timestamp"].text.shortDate)
                                Spacer()
                                Image(systemName:"chevron.right")
                            }
                        }.multilineTextAlignment(.leading)
                    }.buttonStyle(.plain)
                }
                if matched.count > limit { Button("Show more releases") { limit += 60 }.rowStyle() }
                JumpLink(title:"Alerts and problems",icon:"exclamationmark.triangle",route:.group("Alerts & problems"))
                if !rows.isEmpty && !remote.limited {
                    ActionButton(title:"Clear all release history",icon:"trash",tool:"notifications.clear",args:[:],context:"Permanently clear the entire notification history on the PC, including hidden and muted releases. This affects all views.",destructive:true) { _ in refresh() }
                }
            }
        }.task { await load() }
        .onChange(of:revision) { _,_ in refresh() }
        .onChange(of:filter) { _,_ in limit = 60; if !usingView { unread = false } }
        .refreshable { await load() }
    }
    private var saved:some View {
        Menu {
            Button("All releases") { select(.null) }
            ForEach(views,id:\.self) { entry in
                Button(entry["view"]["name"].text+" · "+entry["unread"].text+" unread") { select(entry["view"]) }
            }
        } label: {
            HStack {
                Label(selection == .null ? "All releases" : selection["name"].text+(usingView ? "" : " · Edited"),systemImage:"line.3.horizontal.decrease.circle")
                Spacer()
                if usingView, let entry = views.first(where:{ $0["view"]["id"].text == selected }) {
                    StatusTag(text:entry["unread"].text+" unread")
                }
                Image(systemName:"chevron.down")
            }.rowStyle()
        }
    }
    private func menu(_ label:String,_ key:String,_ value:Binding<String>)->some View {
        let choices = Set(rows.map { $0[key].text }).union([value.wrappedValue]).subtracting(["","All"]).sorted()
        return Menu {
            Picker(label,selection:value) {
                Text("All").tag("All")
                ForEach(choices,id:\.self) { choice in Text(choice).tag(choice) }
            }
        } label: {
            Label(value.wrappedValue == "All" ? label : value.wrappedValue,systemImage:"chevron.down").font(.footnote.bold()).lineLimit(1).frame(minHeight:40)
        }
    }
    private var settings:some View {
        DisclosureGroup("Saved views and mutes",isExpanded:$preferences) {
            VStack(alignment:.leading,spacing:10) {
                if remote.tool("feed.save") != nil {
                    TextField("View name",text:$viewName).textFieldStyle(.roundedBorder)
                    let invalid = viewName.trimmed.isEmpty || viewName.utf16.count > 80 || filter.text.utf16.count > 512
                    ActionButton(title:"Save as new view",icon:"plus",tool:"feed.save",args:filter.arguments(viewName),context:"Save these filters as "+viewName.trimmed+" on the PC.") { value in
                        select(value); refresh()
                    }.disabled(invalid)
                    if selection != .null {
                        ActionButton(title:"Update selected view",icon:"pencil",tool:"feed.save",args:filter.arguments(viewName,id:selected),context:"Replace the filters for "+selection["name"].text+" and keep its read history.") { value in
                            select(value); refresh()
                        }.disabled(invalid)
                        ActionButton(title:"Remove selected view",icon:"minus.circle",tool:"feed.remove",args:["id":selection["id"]],context:"Remove "+selection["name"].text+". The release history stays on the PC.",destructive:true) { _ in select(.null); refresh() }
                    }
                }
                Text("Mute a category from a release. Mutes apply across all feed views and leave automatic downloads, races and alerts unchanged.").font(.footnote).foregroundStyle(Color.dim)
                ForEach(muted,id:\.self) { item in
                    let name = [remote.siteName(item["serverId"].text),item["category"].text].summaryLine
                    ActionButton(title:"Unmute "+name,icon:"bell",tool:"feed.mute",args:["serverId":item["serverId"],"category":item["category"],"muted":.flag(false)],context:name) { _ in refresh() }
                }
            }.padding(.top,10)
        }.rowStyle()
    }
    private func select(_ value:J) {
        selected = value["id"].text; viewName = value["name"].text; filter = FeedFilter(value)
        unread = false; limit = 60
    }
    @State private var reload:Task<Void,Never>?
    private func refresh() {
        reload?.cancel()
        reload = Task {
            do { try await Task.sleep(for:.milliseconds(350)) } catch { return }
            await load()
        }
    }
    private func load() async {
        let id = UUID()
        generation = id; busy = true; issue = ""
        defer { if generation == id { busy = false } }
        do {
            let prefs = remote.tool("feed.views") != nil ? try await remote.run("feed.views") : J.null
            let result = try await remote.pages("notifications.list",limit:1000)
            guard !Task.isCancelled && id == generation else { return }
            let keep = usingView
            let old = selection
            views = prefs["views"].array; muted = prefs["mutedCategories"].array
            if old != .null && selection == .null { select(.null) }
            else if keep && FeedFilter(old) != FeedFilter(selection) { select(selection) }
            var ids = Set<String>()
            rows = result.filter { ids.insert($0["id"].text).inserted }.sorted { $0["timestamp"].text > $1["timestamp"].text }
            loaded = true
        } catch { if !Task.isCancelled && id == generation { issue = error.localizedDescription } }
    }
}
