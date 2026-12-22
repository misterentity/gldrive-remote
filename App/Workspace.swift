import SwiftUI

extension Remote {
    var sites:[J] { cache["servers.list"]?.rows ?? [] }
    var spreadState:J { cache["spread.status"] ?? .null }
    var raceIDs:[String] { spreadState["connectedServerIds"].array.map(\.text).sorted { siteName($0) < siteName($1) } }
    func siteName(_ id:String) -> String {
        sites.first { $0["id"].text == id }?.label ?? (id.isEmpty ? "Unknown site" : id)
    }
    func pages(_ name:String,_ extra:[String:J] = [:],limit:Int = 50) async throws -> [J] {
        var values = [J](), size = limit
        repeat {
            try Task.checkCancellation()
            var args = extra
            args["limit"] = .number(Decimal(size)); args["offset"] = .number(Decimal(values.count))
            do {
                let response = try await run(name,args)
                try Task.checkCancellation()
                values += response.rows
                if response.rows.isEmpty || values.count >= (Int(response["total"].text) ?? values.count) { break }
            } catch {
                guard size > 1, error.localizedDescription.contains("4 MiB") else { throw error }
                size = max(1,size/2)
            }
        } while true
        return values
    }
}

struct FindBox:View {
    @Binding var text:String
    let prompt:String
    var body:some View {
        HStack(spacing:9) {
            Image(systemName:"magnifyingglass").foregroundStyle(Color.dim)
            TextField(prompt,text:$text).textInputAutocapitalization(.never).autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName:"xmark.circle.fill").foregroundStyle(Color.dim).frame(width:34,height:40) }
                    .accessibilityLabel("Clear")
            }
        }.padding(.horizontal,12).frame(minHeight:46).background(Color.sheet,in:.rect(cornerRadius:9))
            .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(Color.edge))
    }
}
struct Facets:View {
    let labels:[String]
    @Binding var choice:String
    var counts:[String:Int] = [:]
    var body:some View {
        ScrollView(.horizontal) {
            HStack(spacing:7) {
                ForEach(labels,id:\.self) { value in
                    Button { choice = value } label: {
                        HStack(spacing:5) {
                            Text(value)
                            if let count = counts[value] { Text("\(count)").monospacedDigit().opacity(0.8) }
                        }.font(.footnote.weight(.semibold)).padding(.horizontal,13).frame(minHeight:38)
                            .foregroundStyle(choice == value ? Color.white : .ink)
                            .background(choice == value ? Color.liveFill : Color.sheet,in:Capsule())
                            .overlay(Capsule().strokeBorder(choice == value ? Color.live : .edge))
                    }.accessibilityAddTraits(choice == value ? .isSelected : [])
                }
            }.padding(.vertical,3)
        }.scrollIndicators(.hidden)
    }
}
struct StatusTag:View {
    let text:String
    var tint:Color = .live
    var body:some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(tint)
            .padding(.horizontal,8).padding(.vertical,5).background(tint.opacity(0.09),in:.rect(cornerRadius:5))
    }
}
struct EntryCard<Content:View>:View {
    let title:String
    var subtitle:String = ""
    var tint:Color = .live
    @ViewBuilder var content:() -> Content
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            if !subtitle.isEmpty { Text(subtitle).font(.caption.weight(.semibold)).foregroundStyle(tint) }
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                .fixedSize(horizontal:false,vertical:true).multilineTextAlignment(.leading)
            content().font(.footnote).foregroundStyle(Color.dim)
        }.padding(14).frame(maxWidth:.infinity,alignment:.leading).background(Color.sheet)
            .overlay(alignment:.leading) { tint.frame(width:3) }.clipShape(.rect(cornerRadius:8))
            .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(Color.edge)).contentShape(Rectangle())
    }
}
struct EmptyNote:View {
    let title:String
    let icon:String
    let note:String
    var body:some View {
        ContentUnavailableView { Label(title,systemImage:icon) } description: { Text(note) }
            .padding(.vertical,18).frame(maxWidth:.infinity)
    }
}
struct ErrorNote:View {
    let message:String
    let retry:() -> Void
    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            Label(message,systemImage:"exclamationmark.triangle").foregroundStyle(Color.failure)
            Button("Try again",action:retry).buttonStyle(.bordered)
        }.font(.subheadline).rowStyle()
    }
}
struct ActionButton:View {
    @Environment(Remote.self) private var remote
    let title:String
    let icon:String
    let tool:String
    let args:[String:J]
    let context:String
    var destructive = false
    var success = "Done"
    var confirmationTitle:String? = nil
    var working:Binding<Bool>? = nil
    var completed:(J)->Void = { _ in }
    @State private var asking = false
    @State private var pending = ""
    @State private var message = ""
    @State private var failed = false
    @State private var submitted:[String:J]?
    var body:some View {
        if remote.tool(tool) != nil {
            VStack(alignment:.leading,spacing:5) {
                Button { submitted = args; asking = true } label: {
                    Label(pending.isEmpty ? title : pending,systemImage:icon)
                        .font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44)
                        .foregroundStyle(destructive ? Color.failure : .live)
                        .background(destructive ? Color.failure.opacity(0.07) : .liveTint,in:.rect(cornerRadius:8))
                }.disabled(!remote.connected || !pending.isEmpty)
                if !message.isEmpty {
                    Label(message,systemImage:failed ? "exclamationmark.circle" : "checkmark.circle")
                        .foregroundStyle(failed ? Color.failure : .good).font(.footnote)
                }
            }
            .alert((confirmationTitle ?? title)+"?",isPresented:$asking) {
                Button(confirmationTitle ?? title,role:destructive ? .destructive : nil) { Task { await send() } }
                Button("Cancel",role:.cancel) {}
            } message: { Text(context) }
            .onChange(of:args) { message = "" }
        }
    }
    private func send() async {
        guard pending.isEmpty, remote.connected, remote.tool(tool) != nil else { return }
        guard let submitted, submitted == args else { failed = true; message = "Details changed. Review and try again."; return }
        message = ""; pending = "Sending…"; working?.wrappedValue = true
        defer { pending = ""; working?.wrappedValue = false }
        do {
            let result = try await remote.run(tool,submitted) { pending = $0 }
            if tool == "agent_audit_action" && result["applied"] == .flag(false) {
                throw Problem("Change declined. "+result["rejectionReasons"].array.map(\.text).summaryLine)
            }
            if result["applied"] == .flag(false) { throw Problem("Change was not applied. Refresh and try again.") }
            if result["accepted"] == .flag(false) || result["status"].text == "denied" {
                throw Problem(result["message"].text.isEmpty ? "The PC declined this change." : result["message"].text)
            }
            if tool.hasPrefix("spread.") { remote.refresh("races") }
            if tool.hasPrefix("downloads.") || tool == "wishlist.season_pull" { remote.refresh("downloads") }
            if tool.hasPrefix("wishlist.") { remote.refresh("wishlist") }
            failed = false
            message = result["message"].text.isEmpty ? success : result["message"].text
            if result["restartRequired"].yes { message += " · Restart GlDrive to apply." }
            completed(result)
        } catch { failed = true; message = error.localizedDescription }
    }
}
extension View {
    func workspace(_ title:String) -> some View {
        self.background(Color.canvas).scrollDismissesKeyboard(.interactively)
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
    func insetStack() -> some View {
        self.padding(14).frame(maxWidth:940).frame(maxWidth:.infinity)
    }
}
struct JumpLink:View {
    let title:String
    let icon:String
    let route:Route
    var body:some View {
        NavigationLink(value:route) {
            HStack {
                Label(title,systemImage:icon)
                Spacer()
                Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(Color.dim)
            }.rowStyle()
        }
    }
}
struct SiteMenu:View {
    @Environment(Remote.self) var remote
    @Binding var selection:String
    var body:some View {
        Menu {
            Picker("Site",selection:$selection) {
                Text("All sites").tag("")
                ForEach(remote.sites.filter { $0["ftpEnabled"] != .flag(false) },id:\.self) { site in
                    Text(site.label).tag(site["id"].text)
                }
            }
        } label: {
            Label(selection.isEmpty ? "All sites" : remote.siteName(selection),systemImage:"server.rack")
                .lineLimit(1).font(.subheadline.weight(.semibold)).frame(minHeight:40)
        }
    }
}

// The same child tree stays mounted as a window changes shape.
struct AdaptivePair<Content:View>:View {
    let wide:Bool
    @ViewBuilder var content:()->Content
    var body:some View {
        let layout = wide ? AnyLayout(HStackLayout(alignment:.top,spacing:12))
                          : AnyLayout(VStackLayout(spacing:12))
        layout { content() }
    }
}

// Flow by the width proposed by the parent, including sheets and split windows.
// One card per row on a narrow display or when the text size needs more space.
struct CardGrid<Content:View>:View {
    @ScaledMetric(relativeTo:.body) private var minimum:CGFloat = 304
    @ViewBuilder var content:()->Content

    var body:some View {
        LazyVGrid(columns:[GridItem(.adaptive(minimum:max(292,minimum)),spacing:12,alignment:.top)],
                  alignment:.leading,spacing:12,content:content)
    }
}
