import SwiftUI
import Charts

struct SpeedGraph: View {
    let points:[Double]
    var caption = "Download speed · recent updates"
    var body: some View {
        VStack(alignment:.leading) {
            Text(String(format:"%.1f MiB/s",points.last ?? 0)).font(.title2.bold().monospacedDigit()).foregroundStyle(Color.live)
            Chart(points.indices,id:\.self) { i in
                AreaMark(x:.value("Sample",i),y:.value("Speed",points[i])).foregroundStyle(Color.liveTint)
                LineMark(x:.value("Sample",i),y:.value("Speed",points[i])).foregroundStyle(Color.live)
            }.chartXAxis(.hidden).frame(height:75)
            Text(caption).font(.caption).foregroundStyle(Color.dim)
        }.padding(12).panel("Throughput")
    }
}
struct ServerEditor: View {
    @Environment(Remote.self) var remote
    @Environment(\.scenePhase) var phase
    @Environment(\.dismiss) var dismiss
    @State var name = ""
    @State var host = ""
    @State var port = "21"
    @State var user = ""
    @State var password = ""
    @State var busy = false
    @State var message = ""
    @State var created = false
    @State var confirm = false
    var body: some View {
        Form {
            Section("FTP connection") {
                TextField("Site name",text:$name)
                TextField("Host",text:$host)
                TextField("Port",text:$port).keyboardType(.numberPad)
                TextField("Username",text:$user)
                SecureField("Password",text:$password)
            }.disabled(created || busy).textInputAutocapitalization(.never).autocorrectionDisabled()
            Section {
                Button(busy ? "Saving…" : "Review server") { confirm = true }
                    .disabled(!remote.connected || busy || created || [name,host,user,password].contains("") || !(1...65535).contains(Int(port) ?? 0))
            } footer: {
                Text("The PC creates a disabled site, stores the FTP password in Windows Credential Manager, then enables the site. Certificate decisions stay on the PC.")
            }
            if !message.isEmpty { Text(message).foregroundStyle(Color.warning) }
        }.navigationTitle("Add a server").navigationBarTitleDisplayMode(.inline)
            .onChange(of:phase) { _,p in if p == .background { password = "" } }
            .alert("Create and enable \(name)?",isPresented:$confirm) {
                Button("Create") { Task { await save() } }
                Button("Cancel",role:.cancel) {}
            } message: { Text("\(host) · port \(port) · \(user)\nSaving refreshes the server list and can initiate connections.") }
    }
    private func save() async {
        busy = true; message = ""
        defer { busy = false; password = "" }
        let id = J.string(String(UUID().uuidString.prefix(8)).lowercased())
        let site = J.object(["id":id,"name":.string(name),"enabled":.flag(false),
                             "connection":.object(["host":.string(host),"port":.number(Decimal(Int(port) ?? 21)),"username":.string(user)])])
        let operation = J.object(["op":.string("add"),"path":.string("/servers/-"),"value":site])
        do {
            let settings = try await remote.run("config_get",["pointer":.string("/servers")])
            let path = "/servers/\(settings["value"].array.count)"
            _ = try await remote.run("config_preview",["operations":.list([operation])])
            let saved = try await remote.run("config_patch",["operations":.list([operation]),"expectedRevision":settings["revision"]])
            created = true
            guard !password.isEmpty else { throw RemoteError.lost }
            _ = try await remote.run("credentials_manage",["action":.string("set"),"kind":.string("ftp"),"serverId":id,"value":.string(password)])
            password = ""
            let test = J.object(["op":.string("test"),"path":.string(path+"/id"),"value":id])
            let enable = J.object(["op":.string("replace"),"path":.string(path+"/enabled"),"value":.flag(true)])
            _ = try await remote.run("config_patch",["operations":.list([test,enable]),"expectedRevision":saved["revision"]])
            remote.refresh("servers")
            dismiss()
        } catch {
            message = (created ? "Site created. Check credentials and enablement in Settings before retrying. " : "") + error.localizedDescription
        }
    }
}
struct Conversation: View {
    @Environment(Remote.self) var remote
    @Environment(\.scenePhase) var phase
    let site:String
    let target:String
    @State var messages:[J] = []
    @State var text = ""
    @State var issue = ""
    @State var busy = false
    @State var action = false
    @State private var leaving = false
    @Environment(\.dismiss) private var dismiss
    @State var search = ""
    var args:[String:J] { ["serverId":.string(site),"target":.string(target)] }
    var visible:[J] { search.isEmpty ? messages : messages.filter { ($0["nick"].text + " " + $0["text"].text).localizedCaseInsensitiveContains(search) } }
    var body: some View {
        VStack(spacing:0) {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:10) {
                    ForEach(Array(visible.enumerated()),id:\.offset) { i,m in
                        VStack(alignment:.leading,spacing:4) {
                            HStack {
                                Text(m["nick"].text).foregroundStyle(Color.signature)
                                Spacer()
                                Text(String(m["timestamp"].text.dropFirst(11).prefix(8))).foregroundStyle(Color.dim)
                            }.font(.caption.monospaced().bold())
                            Text(m["text"].text).font(.callout)
                        }
                    }
                }.padding(12)
            }.defaultScrollAnchor(.bottom).background(Color.sheet).refreshable { await fetch() }
            if !issue.isEmpty { Text(issue).font(.caption).foregroundStyle(Color.failure) }
            if target != "*" && remote.tool("irc.send") != nil {
                HStack {
                    if remote.tool("irc.action") != nil { Button(action ? "/me" : "Aa") { action.toggle() }.accessibilityLabel(action ? "Send as action" : "Send as message") }
                    TextField("Message \(target)",text:$text,axis:.vertical).textFieldStyle(.roundedBorder)
                    Button { Task { await send() } } label: { Image(systemName:"arrow.up.circle.fill").font(.title) }
                        .disabled(busy || text.trimmed.isEmpty || text.contains(where: \.isNewline) || !remote.connected).accessibilityLabel("Send")
                }.padding(10).background(Color.header)
            }
        }.navigationTitle(target).navigationBarTitleDisplayMode(.inline)
            .searchable(text:$search,prompt:"Search last 200 messages")
            .toolbar {
                if target.hasPrefix("#") || target.hasPrefix("&"), remote.tool("irc.status") != nil {
                    NavigationLink { ChannelInfo(site:site,target:target) } label: { Image(systemName:"person.2").accessibilityLabel("Topic and members") }
                }
                if (target.hasPrefix("#") || target.hasPrefix("&")), remote.tool("irc.part") != nil {
                    Button("Leave") { leaving = true }
                }
            }
            .alert("Leave \(target) on \(remote.siteName(site))?",isPresented:$leaving) {
                Button("Leave",role:.destructive) {
                    Task {
                        do {
                            _ = try await remote.run("irc.part",args)
                            remote.refresh("irc:"+site)
                            dismiss()
                        } catch { issue = error.localizedDescription }
                    }
                }
                Button("Cancel",role:.cancel) {}
            }
            .task(id:"\(remote.connected)-\(remote.revision["irc:"+site] ?? 0)-\(phase == .active)") { if phase == .active { await fetch() } }
            .onChange(of:phase) { _,p in if p == .background { messages = []; text = "" } }
            .onDisappear { messages = [] }
    }
    private func fetch() async {
        guard remote.connected, phase == .active, remote.tool("irc.history") != nil else { return }
        do {
            let result = try await remote.run("irc.history",args.merging(["limit":.number(200)]) { _,b in b })
            if !Task.isCancelled, phase == .active { messages = Array(result.rows.suffix(200)); issue = "" }
        } catch { if !Task.isCancelled { issue = error.localizedDescription } }
    }
    private func send() async {
        busy = true
        defer { busy = false }
        let draft = text
        do {
            _ = try await remote.run(action ? "irc.action" : "irc.send",args.merging(["text":.string(draft)]) { _,b in b })
            if text == draft { text = "" }
            await fetch()
        } catch { issue = error.localizedDescription }
    }
}
