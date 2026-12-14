import SwiftUI

struct DeskPage<Content:View>:View {
    let title:String
    let group:String
    @ViewBuilder var content:()->Content
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) { content() }.insetStack()
        }.workspace(title).toolbar {
            NavigationLink(value:Route.tools(group)) {
                Image(systemName:"ellipsis.circle").accessibilityLabel("All \(group) tools")
            }
        }
    }
}

struct DeskRead<Content:View>:View {
    @Environment(Remote.self) private var remote
    let name:String
    var args:[String:J] = [:]
    var revision:Int = 0
    @ViewBuilder var content:(J)->Content
    @State private var data:J?
    @State private var issue = ""
    @State private var retry = 0
    @State private var progress = ""
    private struct Request:Hashable {
        let name:String, args:[String:J], revision:Int, retry:Int
    }
    var body:some View {
        Group {
            if let data { content(data) }
            else if !issue.isEmpty { ErrorNote(message:issue) { retry += 1 } }
            else { ProgressView(progress.isEmpty ? "Loading…" : progress).frame(maxWidth:.infinity) }
        }.task(id:Request(name:name,args:args,revision:revision,retry:retry)) {
            data = nil; issue = ""; progress = ""
            guard remote.tool(name) != nil, remote.connected else { issue = "This view is unavailable for the current connection."; return }
            do {
                let value = try await remote.run(name,args) { if !Task.isCancelled { progress = $0 } }
                if !Task.isCancelled { data = value }
            } catch { if !Task.isCancelled { issue = error.localizedDescription } }
        }
    }
}

struct DetailsBlock:View {
    let data:J
    var title = "Details"
    var body:some View {
        DisclosureGroup(title) { Tree(value:data).padding(.top,8) }.rowStyle()
    }
}
