import SwiftUI

struct Home: View {
    @Environment(Remote.self) var remote
    @AppStorage("dashboard.hidden") private var hiddenCards = ""
    private func show(_ card:String)->Bool { !hiddenCards.split(separator:",").contains(Substring(card)) }
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var wishes = WishStore()
    @State private var path = [Route]()
    @State private var selection = "Overview"
    @State private var filter = QueueFilter.all
    @State private var query = ""
    @State private var showingSummary = false
    var readOnly: Bool { !remote.connected || remote.catalog.isEmpty }
    let pages = ["Overview","Servers","Races","Downloads","More"]
    let icons = ["square.grid.2x2","server.rack","arrow.left.arrow.right","arrow.down.circle","ellipsis.circle"]
    var servers:[J] { remote.cache["servers.list"]?.rows ?? [] }
    var spread:J { remote.cache["spread.status"] ?? .null }
    var transfers:[J] { remote.cache["downloads.list"]?.rows ?? [] }
    var active:[J] { transfers.filter { ["downloading","extracting","verifying"].contains($0["status"].text.lowercased()) } }
    var queued:[J] { transfers.filter { ["queued","pending","waiting"].contains($0["status"].text.lowercased()) } }
    var finished:[J] { transfers.filter { $0["status"].text.lowercased() == "completed" } }
    var alerts:Int { (remote.cache["problems.list"]?.rows.count ?? 0) + (remote.cache["alerts.list"]?.rows.filter { $0.activeAlert(at:Date()) }.count ?? 0) }
    var online:Int { servers.filter { ["Connected","Mounted"].contains($0["state"].text) || $0["pool"]["isConnected"].yes }.count }
    var values:[Instrument:(String,Color)] {
        let irc = servers.filter { $0["ircState"].text == "Connected" }.count
        let count = servers.count
        let disk = remote.cache["app.status"]?["freeBytes"].double ?? 0
        return [.servers:("\(online)/\(count)",online == count && count > 0 ? .lampOK : .lampWarning),
                .irc:("\(irc)/\(count)",irc > 0 ? .lampOK : .lampOff),
                .races:("\(spread["jobs"].array.count)",spread["jobs"].array.isEmpty ? .lampOff : .lampLive),
                .active:("\(active.count)",active.isEmpty ? .lampOff : .lampLive),
                .queued:("\(queued.count)",queued.isEmpty ? .lampOff : .lampWarning),
                .completed:("\(finished.count)",finished.isEmpty ? .lampOff : .lampOK),
                .problems:("\(alerts)",alerts > 0 ? .lampWarning : .lampOff),
                .disk:(disk > 0 ? String(format:"%.0f GB",disk/1e9) : "—",disk > 0 ? .lampOK : .lampOff)]
    }
    private var deck: some View {
        let attention = alerts > 0 || servers.contains { $0["authenticationHeld"].yes }
        return Deck(status:remote.connected ? (attention ? "ATTENTION" : "ONLINE") : "OFFLINE",
                    lamp:remote.connected ? (attention ? .lampWarning : .lampOK) : .lampOff,
                    top:"v" + (remote.cache["app.status"]?["version"].text ?? remote.version),
                    bottom:remote.limited ? "LIMITED ACCESS" : "FULL ACCESS",values:values) { item in
            switch item {
            case .servers: selection = "Servers"
            case .races: selection = "Races"
            case .irc: if readOnly { selection = "Servers" } else { path.append(.group("IRC")) }
            case .problems: if readOnly { showingSummary = true } else { path.append(.group("Alerts & problems")) }
            case .disk: if readOnly { showingSummary = true } else { path.append(.action("app.status")) }
            default:
                filter = item == .queued ? .queued : item == .active ? .active : .done
                selection = "Downloads"
            }
        }
    }
    private var strip: some View {
        HStack(spacing:6) {
            Button {
                NotificationCenter.default.post(name:.replayGlDriveEye,object:nil)
            } label: {
                HStack(spacing:6) {
                    Text(">_").foregroundStyle(Color.signature)
                    if !typeSize.isAccessibilitySize { Text("GLDRIVE") }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Replay GlDrive ASCII eye")
            Divider().frame(height:16)
            Circle().fill(remote.connected ? Color.good : .warning).frame(width:7,height:7)
            if remote.connected {
                TimelineView(.periodic(from:.now,by:1)) { context in
                    let seconds = Int(remote.unlockedUntil.timeIntervalSince(context.date))
                    if seconds > 0 {
                        Button(String(format:"Unlocked %d:%02d · Lock",seconds/60,seconds%60)) { remote.lock() }
                            .font(.caption.bold()).foregroundStyle(Color.warning)
                    } else { Text("Connected").font(.caption).foregroundStyle(Color.dim) }
                }
            } else {
                Button { remote.reconnect() } label: {
                    VStack(alignment:.leading) {
                        Text(remote.status)
                        Text("Tap to reconnect")
                    }.font(.caption2).foregroundStyle(Color.warning)
                }
            }
            Spacer()
            Button { if readOnly { showingSummary = true } else { path.append(.group("Alerts & problems")) } } label: {
                HStack(spacing:3) { Image(systemName:"bell"); if alerts > 0 { Text("\(alerts)") } }
                    .font(.subheadline).foregroundStyle(alerts > 0 ? Color.warning : .dim)
                    .frame(minWidth:44,minHeight:44).contentShape(Rectangle())
            }.accessibilityLabel("Alerts \(alerts)")
            Button { path.append(.device) } label: { Image(systemName:"iphone").frame(width:44,height:44).contentShape(Rectangle()) }.accessibilityLabel("Device settings")
        }.font(.system(.headline,design:.monospaced,weight:.bold)).padding(.leading,14).padding(.trailing,5).padding(.vertical,3).background(Color.sheet)
    }
    var body: some View {
        GeometryReader { bounds in
            let layout = DashboardLayout(width:bounds.size.width,largeText:typeSize >= .xxLarge,
                                         leading:bounds.safeAreaInsets.leading,trailing:bounds.safeAreaInsets.trailing)
            VStack(spacing:0) {
                strip
                HStack(spacing:0) {
                    if layout.sidebar {
                        sidebar
                        Divider()
                    }
                    workspace(layout)
                }
                if !layout.sidebar && !layout.sideTabs {
                    Divider()
                    HStack(spacing:0) { tabs(vertical:false) }
                        .buttonStyle(.plain).background(Color.sheet)
                }
            }
        }
        .background(Color.sheet).environment(wishes)
        .onChange(of:readOnly) { _,offline in
            path.removeAll()
            if offline { wishes = WishStore() }
            else { openShortcut() }
        }
        .onChange(of:remote.shortcut,initial:true) { openShortcut() }
        .alert("Saved overview",isPresented:$showingSummary) {
            Button("Reconnect") { remote.reconnect() }
            Button("Close",role:.cancel) {}
        } message: { Text("Alerts and problems · \(alerts)\nDisk free · \(values[.disk]?.0 ?? "—")\nReconnect to see live details.") }
    }
    private func workspace(_ layout:DashboardLayout) -> some View {
        VStack(spacing:0) {
            if let hint = remote.offlineHint {
                Button { path.append(.device) } label: {
                    Label(hint,systemImage:"network.slash").font(.caption).multilineTextAlignment(.leading)
                        .frame(maxWidth:.infinity,alignment:.leading).padding(10).background(Color.liveTint)
                }
            }
            if let date = remote.staleFeeds.compactMap({ remote.updated[$0] }).min() {
                HStack {
                    Image(systemName:"clock.arrow.circlepath")
                    Text(readOnly ? "Read-only · last updated \(date,style:.relative) ago" : "Refreshing · oldest data \(date,style:.relative) old")
                    Spacer()
                    if remote.status.contains("Tailscale") { LinkView() }
                }.font(.caption.weight(.medium)).foregroundStyle(Color.warning)
                    .padding(.horizontal,14).padding(.vertical,7).background(Color.header)
            }
            Divider()
            NavigationStack(path:$path) {
                TabView(selection:Binding(get:{ selection },set:{ tab in
                    filter = .all
                    selection = tab
                })) {
                    ForEach(pages.indices,id:\.self) { index in
                        Tab(pages[index],systemImage:icons[index],value:pages[index]) {
                            Group {
                                if selection == pages[index] { pageContent(layout) }
                            }
                            .toolbar(layout.sideTabs ? .visible : .hidden,for:.tabBar)
                        }
                    }
                }
                .tabViewStyle(.tabBarOnly)
                .toolbar(.hidden,for:.navigationBar)
                .navigationDestination(for:Route.self) { route in
                    switch route {
                    case .station("voice"): VoiceDesk()
                    case .station(let page): CompanionPage(page:page)
                    case .pre(let term): PreBrowser(seed:term)
                    case .preDetail(let item): PreDetail(row:item)
                    case .upcoming, .group("Upcoming"): Upcoming()
                    case .program(let item): ProgramInfo(row:item)
                    case .feed: ReleaseFeed()
                    case .group("Notifications") where remote.tool("notifications.list") != nil: ReleaseFeed()
                    case .group("Search") where remote.tool("search.query") != nil: SiteSearch()
                    case .group("Wishlist") where remote.tool("wishlist.list") != nil: WishlistScreen()
                    case .group("Remote files") where remote.tool("ftp.list") != nil: FilesHome()
                    case .group("IRC") where remote.tool("irc.status") != nil:
                        DeskPage(title:"IRC",group:"IRC") { SiteBoard(irc:true) }
                    case .channels(let site): ChannelBoard(site:site)
                    case .group("Statistics") where remote.tool("stats.summary") != nil: Insights("stats.summary")
                    case .group("Activity") where remote.tool("ops.timeline") != nil: Insights("ops.timeline")
                    case .group("Release dossier") where remote.tool("release.trace") != nil: Insights("release.trace")
                    case .group("Library") where remote.tool("library.index") != nil: LibraryDesk()
                    case .group("Plex") where remote.tool("plex.status") != nil: PlexDesk()
                    case .group("Extractor") where remote.tool("extractor.state") != nil: ArchiveDesk()
                    case .group("Tuning agent") where remote.tool("agent_status") != nil: AgentDesk()
                    case .group("Desktop app") where remote.tool("app.status") != nil: ComputerDesk()
                    case .action("app.status",_): ComputerDesk()
                    case .group("Credentials") where remote.tool("credentials_manage") != nil: CredentialDesk()
                    case .group(let name), .tools(let name): ToolGroup(name:name)
                    case .find(let q,let site,let id): SiteSearch(query:q,site:site,wishID:id)
                    case .wishes: WishlistScreen()
                    case .matches: WantedScreen()
                    case .wishInfo(let id): WishInfo(id:id)
                    case .episodes(let id,let title): SeasonScreen(id:id,title:title)
                    case .release(let row,let id): ReleaseScreen(row:row,wishID:id)
                    case .raceSetup(let seed): RaceSetup(seed:seed)
                    case .raceQueue(let row): QueuedRace(row:row)
                    case .racesLive(let row): RaceScreen(row:row)
                    case .history: RaceHistory()
                    case .advanced(let name,let args): Operation(name:name,seed:args)
                    case .advancedFile(let row): Inspector(family:"ftp",row:row)
                    case .action(let name,let args) where ["stats.summary","spread.report","release.trace","ops.timeline","ops.incidents"].contains(name) && args["section"] == nil: Insights(name,args)
                    case .action(let name,let args): Operation(name:name,seed:args)
                    case .detail(let family,let row):
                        if readOnly {
                            ScrollView { Tree(value:row).padding() }.navigationTitle("Saved details").navigationBarTitleDisplayMode(.inline)
                        } else if family == "search" || family == "ftp" { ReleaseScreen(row:row,wishID:"") }
                        else if family == "spread" && row["requestId"] != .null { QueuedRace(row:row) }
                        else if family == "spread" { RaceScreen(row:row) }
                        else if family == "servers" { SiteHealth(site:row["id"].text) }
                        else { Inspector(family:family,row:row) }
                    case .device: DeviceView()
                    case .settings: ConfigurationView()
                    case .newServer: ServerEditor()
                    case .wishlist(let row): WishlistEditor(item:row)
                    case .chat(let site,let target): Conversation(site:site,target:target)
                    case .files(let site,let directory): FileBrowser(site:site,directory:directory)
                    }
                }
            }
        }
    }
    private func pageContent(_ layout:DashboardLayout) -> some View {
        ScrollView {
            LazyVStack(spacing:12) {
                switch selection {
                case "Overview":
                    HStack {
                        Text("Overview").font(.headline)
                        Spacer()
                        NavigationLink { DashboardChoices() } label: { Label("Customize",systemImage:"slider.horizontal.3").font(.footnote.bold()) }
                    }
                    if !readOnly && show("Shortcuts") { PinnedBar() }
                    if show("Summary") && !readOnly && show("Shortcuts") {
                        AdaptivePair(wide:layout.pairedPanels) {
                            deck.frame(maxWidth:.infinity)
                            quickLinks(compact:layout.pairedPanels || layout.sideTabs).frame(maxWidth:.infinity)
                        }
                    } else if show("Summary") { deck }
                    else if !readOnly && show("Shortcuts") { quickLinks(compact:layout.sideTabs) }
                    if let problem = remote.lastProblem { Text(problem).font(.footnote).foregroundStyle(Color.warning) }
                    let activity = !readOnly && show("Recent activity") && !transfers.isEmpty
                    let speed = show("Bandwidth") && !remote.rates.isEmpty
                    if activity || speed {
                        AdaptivePair(wide:layout.pairedPanels) {
                            if activity { RecentActivity() }
                            if speed { SpeedGraph(points:remote.rates) }
                        }
                    }
                    let hasActive = show("Transfers") && !active.isEmpty
                    let hasRaces = show("Races") && !spread["jobs"].array.isEmpty
                    if hasActive || hasRaces {
                        AdaptivePair(wide:layout.pairedPanels) {
                            if hasActive { rows(active,"Active transfers","downloads") }
                            if hasRaces { rows(spread["jobs"].array,"Active races","spread") }
                        }
                    }
                    if show("Sites") { SiteBoard() }
                    if show("Reports") { shortcuts(["stats.summary","ops.timeline"]) }
                case "Servers":
                    SiteBoard()
                    if !readOnly && remote.tool("config_patch") != nil && remote.tool("credentials_manage") != nil {
                        NavigationLink(value:Route.newServer) { Label("Add a server",systemImage:"plus").rowStyle() }
                    }
                    groupLink("Servers","All server controls")
                case "Races":
                    RaceBoard(readOnly:readOnly)
                    groupLink("Races","All race controls")
                case "Downloads":
                    DownloadBoard(initial:filter,readOnly:readOnly)
                    groupLink("Downloads","All download controls")
                default:
                    if readOnly { DeviceViewLink() } else { more }
                }
            }.padding(12).frame(maxWidth:1024).frame(maxWidth:.infinity)
        }.id(selection).background(Color.canvas).refreshable { remote.reload() }
    }
    private var sidebar:some View {
        ScrollView {
            VStack(spacing:3) {
                tabs(vertical:true)
                if !readOnly {
                    Divider().padding(.horizontal,12).padding(.vertical,4)
                    sideLink("Search","magnifyingglass","search.query",.find("","",""))
                    sideLink("Wishlist","star","wishlist.list",.wishes)
                    sideLink("Storage","externaldrive","companion.overview",.station("storage"))
                }
            }.padding(.vertical,4)
        }.frame(width:DashboardLayout.railWidth).scrollIndicators(.hidden)
            .buttonStyle(.plain).background(Color.sheet)
    }
    @ViewBuilder private func sideLink(_ name:String,_ icon:String,_ tool:String,_ route:Route) -> some View {
        if remote.tool(tool) != nil {
            Button { path = [route] } label: {
                tabLabel(name,icon,selected:path.first == route,vertical:true)
            }.accessibilityAddTraits(path.first == route ? .isSelected : [])
        }
    }
    private func tabs(vertical:Bool) -> some View {
        ForEach(pages.indices,id:\.self) { i in
            let selected = selection == pages[i] && (!vertical || !isSideDestination)
            Button {
                path.removeAll()
                selection = pages[i]
                filter = .all
            } label: {
                tabLabel(pages[i],icons[i],selected:selected,vertical:vertical)
            }.accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
    private var isSideDestination:Bool {
        guard let first = path.first else { return false }
        return first == .find("","","") || first == .wishes || first == .station("storage")
    }
    private func tabLabel(_ name:String,_ icon:String,selected:Bool,vertical:Bool) -> some View {
        VStack(spacing:4) {
            Image(systemName:icon).font(.system(size:18,weight:.medium))
            Text(name).font(.caption2.bold()).lineLimit(1).minimumScaleFactor(0.75)
        }.frame(maxWidth:.infinity,minHeight:vertical ? 56 : 53)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(selected ? Color.live : .dim)
            .background(selected ? Color.liveTint : Color.sheet)
            .overlay(alignment:vertical ? .leading : .top) {
                if selected { Color.live.frame(width:vertical ? 3 : nil,height:vertical ? nil : 2) }
            }
            .contentShape(Rectangle())
    }
    private func openShortcut() {
        guard !readOnly,!remote.shortcut.isEmpty else { return }
        defer { remote.shortcut = "" }
        switch remote.shortcut {
        case "/voice", "/discover", "/briefing", "/recovery", "/storage", "/performance", "/tasks", "/rules", "/console", "/pins":
            path = [.station(String(remote.shortcut.dropFirst()))]
        case "/alerts": path = [.group("Alerts & problems")]
        case "/approvals" where remote.tool("approvals.list") != nil: path = [.group("Approvals")]
        case "/races": selection = "Races"; path = []
        case "/feed" where remote.tool("notifications.list") != nil: path = [.feed]
        case "/downloads": selection = "Downloads"; filter = .all; path = []
        case "/search" where remote.tool("search.query") != nil: path = [.find("","","")]
        case "/wishlist" where remote.tool("wishlist.list") != nil: path = [.wishes]
        case "/upcoming": path = [.upcoming]
        default: break
        }
    }
    private func quickLinks(compact:Bool = false) -> some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:typeSize.isAccessibilitySize ? 2 : 3),spacing:8) {
            shortcut("Discover","magnifyingglass","search.query",.station("discover"),compact)
            shortcut("Wishlist","star","wishlist.list",.wishes,compact)
            shortcut("Files","folder","ftp.list",.group("Remote files"),compact)
            shortcut("PreDB","clock.arrow.circlepath","app.status",.pre(""),compact)
            shortcut("Upcoming","calendar","wishlist.list",.upcoming,compact)
            shortcut("Notifications","bell.badge","notifications.list",.feed,compact)
            shortcut("Briefing","sun.horizon","alerts.digest",.station("briefing"),compact)
            shortcut("Recovery","wrench.and.screwdriver","app.status",.station("recovery"),compact)
            shortcut("Tasks","checklist","app.jobs",.station("tasks"),compact)
        }
    }
    @ViewBuilder private func shortcut(_ title:String,_ icon:String,_ tool:String,_ route:Route,_ compact:Bool) -> some View {
        if remote.tool(tool) != nil {
            NavigationLink(value:route) {
                VStack(spacing:6) {
                    Image(systemName:icon).font(.title3)
                    Text(title).font(.footnote.bold()).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                }.padding(.horizontal,3).frame(maxWidth:.infinity,minHeight:compact ? 60 : 72).background(Color.sheet,in:.rect(cornerRadius:9))
                    .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(Color.edge))
            }
        }
    }
    private var more: some View {
        let groups = SectionInfo.screens(for:remote.catalog).keys
        return VStack(spacing:8) {
            TextField("Find a screen or action",text:$query).textFieldStyle(.roundedBorder)
            if query.isEmpty || "Voice assistant".localizedCaseInsensitiveContains(query) {
                NavigationLink(value:Route.station("voice")) { Label("Voice assistant",systemImage:"waveform").rowStyle() }
            }
            StationLinks(query:query)
            if query.isEmpty {
                quickLinks()
                ForEach(groups.sorted(),id:\.self) { group in groupLink(group,group) }
                NavigationLink(value:Route.device) { Label("This iPhone",systemImage:"iphone").rowStyle() }
            } else {
                if "PreDB releases".localizedCaseInsensitiveContains(query) { JumpLink(title:"PreDB",icon:"clock",route:.pre("")) }
                if "Upcoming calendar".localizedCaseInsensitiveContains(query) { JumpLink(title:"Upcoming",icon:"calendar",route:.upcoming) }
                ForEach(remote.catalog.filter { ($0.operation + " " + $0.action + " " + SectionInfo.name($0.family)).localizedCaseInsensitiveContains(query) },id:\.operation) { ToolLink(tool:$0) }
            }
        }
    }
    private func shortcuts(_ names:[String]) -> some View {
        ForEach(names,id:\.self) { name in if !readOnly, let tool = remote.tool(name) { ToolLink(tool:tool) } }
    }
    @ViewBuilder private func groupLink(_ group:String,_ title:String) -> some View {
        if !readOnly { NavigationLink(value:Route.group(group)) { Label(title,systemImage:SectionInfo.icon(group)).rowStyle() } }
    }
    private func rows(_ data:[J],_ title:String,_ family:String) -> some View {
        VStack(spacing:0) {
            if data.isEmpty { Text("No entries").font(.subheadline).foregroundStyle(Color.dim).frame(maxWidth:.infinity,alignment:.leading).padding(14) }
            ForEach(data.indices,id:\.self) { i in
                let r = data[i]
                NavigationLink(value:Route.detail(family,r)) { LiveRow(family:family,row:r) }.buttonStyle(.plain)
                    .disabled(!readOnly && !remote.staleFeeds.isEmpty && r["id"] == .null)
                if i < data.count-1 { Divider() }
            }
        }.panel(title)
    }
}
private struct DeviceViewLink: View {
    var body: some View {
        NavigationLink(value:Route.device) { Label("This iPhone",systemImage:"iphone").rowStyle() }
        Text("Reconnect to use desktop actions.").font(.footnote).foregroundStyle(Color.dim)
    }
}
extension View {
    func rowStyle() -> some View {
        self.font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,alignment:.leading)
            .padding(14).background(Color.sheet,in:.rect(cornerRadius:6))
            .overlay(RoundedRectangle(cornerRadius:6).strokeBorder(Color.edge))
    }
}
struct LiveRow: View {
    let family:String
    let row:J
    var body: some View {
        let status = row["authenticationHeld"].yes ? "Held" : row["enabled"] == .flag(false) ? "Disabled" : row["ftpEnabled"] == .flag(false) ? "IRC only" : row.first("status","state","result","section")
        let tint:Color = status == "Failed" ? .failure : status == "Held" ? .warning : ["Connected","Mounted","Completed"].contains(status) ? .good : family == "spread" ? .signature : .live
        let pool = row["pool"]
        VStack(alignment:.leading,spacing:7) {
            let title = Text(row.label.isEmpty ? "Details" : row.label)
                .font(.system(.subheadline,design:.monospaced,weight:.semibold))
            let indicator = Circle().fill(tint).frame(width:7,height:7)
            let state = Text(status).micro().foregroundStyle(tint)
            let chevron = Image(systemName:"chevron.right").font(.caption2).foregroundStyle(Color.dim)
            ViewThatFits(in:.horizontal) {
                HStack {
                    indicator
                    title.fixedSize()
                    Spacer(minLength:4)
                    state.fixedSize()
                    chevron
                }
                VStack(alignment:.leading,spacing:6) {
                    HStack { indicator; state; Spacer(); chevron }
                    title.lineLimit(3).multilineTextAlignment(.leading)
                }
            }
            if family == "servers" {
                HStack {
                    Text("IRC · " + row["ircState"].text)
                    Spacer()
                    if pool != .null { Text("\(pool["activeCount"].text) / \(pool["maxSize"].text) logins") }
                }.font(.caption.monospacedDigit()).foregroundStyle(Color.dim)
            } else if row["totalBytes"].double > 0 {
                let percent = row["downloadedBytes"].double/row["totalBytes"].double
                Meter(fraction:percent,tint:tint)
                HStack { Text(row["serverName"].text); Spacer(); Text(percent,format:.percent.precision(.fractionLength(1))) }
                    .font(.caption.monospacedDigit()).foregroundStyle(Color.dim)
            }
        }.padding(13).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
    }
}
