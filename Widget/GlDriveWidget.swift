import WidgetKit
import SwiftUI
import ActivityKit

struct ShortcutEntry:TimelineEntry { let date = Date() }
struct Shortcuts:TimelineProvider {
    func placeholder(in context:Context)->ShortcutEntry { ShortcutEntry() }
    func getSnapshot(in context:Context,completion:@escaping (ShortcutEntry)->Void) { completion(ShortcutEntry()) }
    func getTimeline(in context:Context,completion:@escaping (Timeline<ShortcutEntry>)->Void) {
        completion(Timeline(entries:[ShortcutEntry()],policy:.never))
    }
}
struct DeskWidget:Widget {
    @Environment(\.widgetFamily) var family
    var body:some WidgetConfiguration {
        StaticConfiguration(kind:"GlDriveLinks",provider:Shortcuts()) { _ in
            VStack(alignment:.leading,spacing:10) {
                HStack { Text(">_").foregroundStyle(.purple); Text("GLDRIVE").foregroundStyle(.primary); Spacer() }.font(.system(.headline,design:.monospaced).bold())
                HStack {
                    shortcut("Discover","magnifyingglass","discover")
                    shortcut("Wishlist","star","wishlist")
                }
                HStack {
                    shortcut("Upcoming","calendar","upcoming")
                    shortcut("Downloads","arrow.down.circle","downloads")
                }
                if family == .systemLarge {
                    HStack { shortcut("Briefing","sun.horizon","briefing"); shortcut("Races","arrow.left.arrow.right","races") }
                    HStack { shortcut("Recovery","wrench.and.screwdriver","recovery"); shortcut("Storage","externaldrive","storage") }
                }
            }.containerBackground(.background,for:.widget)
        }.configurationDisplayName("GlDrive shortcuts").description("Jump to your PC’s library and queues.").supportedFamilies([.systemMedium,.systemLarge])
    }
    func shortcut(_ name:String,_ icon:String,_ route:String)->some View {
        SwiftUI.Link(destination:URL(string:"gldrive://open/"+route)!) {
            Label(name,systemImage:icon).font(.subheadline.bold()).frame(maxWidth:.infinity,minHeight:38)
                .foregroundStyle(.blue).background(.blue.opacity(0.1),in:.rect(cornerRadius:10))
        }
    }
}
struct Transfers:Widget {
    var body:some WidgetConfiguration {
        ActivityConfiguration(for:TransferActivity.self) { context in
            ActivityPanel(context:context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Label("GlDrive",systemImage:"arrow.down.circle") }
                DynamicIslandExpandedRegion(.trailing) { Text("\(context.state.count) active") }
                DynamicIslandExpandedRegion(.bottom) { Text(context.isStale ? "Waiting for update" : String(format:"%.1f MiB/s",context.state.rate)) }
            } compactLeading: { Image(systemName:"arrow.down.circle") }
              compactTrailing: { Text(context.isStale ? "–" : "\(context.state.count)") }
              minimal: { Image(systemName:"arrow.down.circle") }
              .widgetURL(URL(string:"gldrive://open/downloads"))
        }.supplementalActivityFamilies([.small])
    }
}
@main struct GlDriveWidgets:WidgetBundle {
    var body:some Widget { DeskWidget()
        CarDashboard()
        DownloadWidget()
        RaceWidget()
        StorageWidget()
        AlertWidget()
        Transfers() }
}
