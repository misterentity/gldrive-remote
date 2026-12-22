#if DEBUG && targetEnvironment(simulator)
import SwiftUI

enum WorkspacePreview {
    static let demo = try! JSONDecoder().decode(J.self,from:Data(#"""
    {
      "companion.overview":{"at":"2026-12-12T17:00:00Z","drives":[{"name":"C:\\","total":2000000000000,"free":557000000000,"remaining":46000000000,"unknown":2},{"name":"D:\\","total":8000000000000,"free":1700000000000,"remaining":122000000000,"unknown":0}],"roots":["D:\\Movies"],"titles":["Example movies"],"links":[{"name":"Ethernet","speed":2500000000,"rx":1000,"tx":1500,"errors":0}],"history":[{"name":"Atlas","samples":[{"start":"2026-12-12T18:00:00Z","bytes":6900000000,"ok":true,"seconds":34},{"start":"2026-12-12T06:00:00Z","bytes":4900000000,"ok":true,"seconds":38}]}]},"collections.status":{"status":"Checked","collectionName":"North Light","movieTmdbId":12,"films":[{"status":"owned","title":"North Light","year":2018,"tmdbId":12},{"status":"downloading","title":"Polar Night","year":2019,"tmdbId":13},{"status":"wanted","title":"Winter Sun","year":2020,"tmdbId":14},{"status":"missing","title":"Northern Sky","year":2021,"tmdbId":15},{"status":"unknown","title":"Beyond the Ice","year":2022,"tmdbId":16}]},"collections.add":{},"config_patch":{},"alerts.digest":{"text":"All sites responding.\n2 completed downloads and 1 transfer awaiting review."},"app.jobs":{"jobs":[{"jobId":"1","name":"Search across sites","status":"Running","createdAt":"2026-12-12T17:00:00Z"}]},"logs_tail":{"redacted":true,"rows":[{"level":"Warning","component":"Download manager","text":"Source incomplete. Waiting before retry.","time":"2026-12-12T17:00:00Z"}]},
      "companion.browse":{"items":[{"name":"Downloads","path":"D:\\Downloads","directory":true,"available":true},{"name":"Movies","path":"D:\\Media\\Movies","directory":true,"available":true},{"name":"TV shows","path":"D:\\Media\\Shows","directory":true,"available":true},{"name":"Staging","path":"E:\\Staging","directory":true,"available":false}]},
      "servers.list":{"items":[{"id":"a","name":"Atlas","state":"Mounted","ircState":"Connected"},{"id":"b","name":"Boreal","state":"Mounted"},{"id":"c","name":"Cirrus","state":"Mounted"}]},
      "config_get":{"revision":"sample","value":{"servers":[{"id":"a","name":"Atlas","spreadSite":{"sections":{"MOVIES":"/movies","TV":"/tv","DOCUMENTARY":"/documentary"}},"irc":{"channels":[{"name":"#announcements"},{"name":"#requests"}]}}],"downloads":{"autoDownloadWishlist":true,"skipIncompleteReleases":true,"preferFastestWantedSource":true,"wantedDecisionWindowEnabled":true,"wantedDecisionWindowMinutes":15,"maxRetries":3,"retryDelaySeconds":30,"sfvRepairEnabled":false},"spread":{"autoRaceOnNotification":false,"sizeAwareRaceQueue":true},"scheduleEnabled":true,"scheduleStartHour":22,"scheduleEndHour":6}},"config_patch":{},
      "plex.activity":{"configured":true,"latencyMs":26,"items":[{"type":"movie","title":"Movies","scannedAt":"1797091871"},{"type":"show","title":"TV shows","scannedAt":"1797091871"}]},
      "ftp.stat":{},"ftp.download":{},"ftp.rename":{},"ftp.delete":{},
      "downloads.order":{"queues":[{"name":"Atlas","serverId":"a","items":[{"id":"1","releaseName":"North.Light.S02E03.1080p.WEB"},{"id":"2","releaseName":"Horizon.2025.2160p"},{"id":"3","releaseName":"In.Motion.2026.1080p"}]}]},
      "plex.sessions":{"configured":true,"items":[{"id":"sample","mediaId":"1","title":"North Light · Aurora","user":"Guest","player":"Living Room","mode":"Direct play","state":"playing","kbps":18400,"position":18200,"duration":53400}]},
      "plex.control":{},"downloads.pause":{},"downloads.resume":{},"downloads.retry":{},"upcoming.search":{},
      "notifications.list":{"total":3,"items":[{"id":"feed1","timestamp":"2026-12-12T13:12:30Z","releaseName":"North.Light.S02E03.1080p.WEB","category":"TV","serverId":"a","serverName":"Atlas","remotePath":"/TV/North.Light.S02E03.1080p.WEB"},{"id":"feed2","timestamp":"2026-12-12T13:02:00Z","releaseName":"Summer.Train.2026.2160p.WEB","serverId":"b","serverName":"Boreal","category":"Movies"},{"id":"feed3","timestamp":"2026-12-12T12:57:00Z","releaseName":"Lights.of.the.City.2015.1080p","serverId":"a","serverName":"Atlas","category":"Movies"}]},
      "feed.views":{"views":[{"view":{"id":"v","name":"Shows","text":"","category":"TV","serverName":"All","readIds":[]},"visible":1,"unread":1}],"mutedCategories":[]},
      "servers.get":{"id":"a","name":"Atlas","state":"Mounted","ircState":"Connected","pool":{"activeCount":2,"maxSize":5},"downloads":4,"announceHealth":[{"channel":"#news","state":"Healthy","diagnosis":"Messages are arriving on schedule."}]},
      "irc.status":{"currentNick":"Alex","unread":7,"highlights":1,"channels":[{"name":"#news","topic":"Site announcements","nicks":["A","B","C"]},{"name":"#general","topic":"Discussion","nicks":["A","B"]}],"targets":["#news","#general","Morgan","*"],"unreadTargets":[{"target":"#news","messages":5},{"target":"Morgan","messages":2}]},
      "irc.history":[],
      "plex.status":{"loggedIn":true,"hasServer":true,"serverName":"Living room","serverId":"p"},
      "plex.libraries":[{"type":"movie","title":"Movies","roots":["/media/films"]},{"type":"show","title":"Series","roots":["/media/tv"]}],
      "plex.shares":[],"plex.servers":[],
      "library.index":{"total":3,"complete":true,"entries":[{"identity":{"title":"Summer Train","year":2026,"kind":"movie","quality":"Q2160p"},"source":"Movies","verifiedOnDisk":true},{"identity":{"title":"North Light","season":1,"episode":3,"kind":"episode","quality":"Q1080p"},"source":"Plex","verifiedOnDisk":false},{"identity":{"title":"Lights of the City","year":2015,"kind":"movie","quality":"Q1080p"},"source":"Movies","verifiedOnDisk":true}]},
      "agent_status":{"available":true,"settings":{"enabled":false,"dryRunsRemaining":2},"freezes":[]},
      "agent_audit":[],"agent_outcomes":[],"agent_memo":{},
      "companion.scans":{"items":[{"id":"1","name":"Weekly cleanup","kind":"archives","root":"D:\\Downloads","days":7,"minimum":1024,"query":""},{"id":"2","name":"Empty TV folders","kind":"empty","root":"D:\\Media\\Shows","days":1,"minimum":0,"query":""}]},
      "extractor.check":{"items":[{"path":"D:\\Downloads\\North.Light.1080p.rar","passed":false,"summary":"1 missing","detail":"A volume number or SFV entry is missing. Finish downloading the set and check again."},{"path":"D:\\Downloads\\Summer.Train.7z","passed":true,"summary":"Readable","detail":"1 part · 4.3 GB · No known gaps"}]},
      "cleanup.scan":{"total":3,"folders":[{"folderName":"North Light • S02","folderPath":"D:\\Downloads\\North Light","archiveSize":3423000000,"mediaCount":1,"newestUtc":"2026-11-28T11:20:00Z","archiveFiles":["D:\\Downloads\\North Light\\episode.rar","D:\\Downloads\\North Light\\episode.r00"]},{"folderName":"Summer Train","folderPath":"D:\\Downloads\\Summer Train","archiveSize":800000000,"mediaCount":2,"newestUtc":"2026-12-01T11:20:00Z","archiveFiles":["D:\\Downloads\\Summer Train\\train.zip"]},{"folderName":"Example movies","folderPath":"D:\\Downloads\\Example movies","archiveSize":1300000000,"protectedTitle":true,"mediaCount":3,"archiveFiles":["D:\\Downloads\\Example movies\\movies.rar"]}]},
      "extractor.state":{"extracting":false,"batchOptions":true,"settings":{"outputMode":0,"overwriteMode":1,"deleteAfterExtract":false},"archives":[{"fileName":"North.Light.1080p.rar","status":"Error","errorMessage":"Missing volume · part 2","filePath":"D:\\Downloads\\North.Light.1080p.rar","size":3100000000,"sizeText":"3.1 GB"},{"fileName":"Summer.Train.7z","filePath":"D:\\Downloads\\Summer.Train.7z","size":4300000000,"status":"Queued","sizeText":"4.3 GB"}]},
      "ops.timeline":{"events":[{"kind":"Transfer","severity":"Info","subject":"North Light","detail":"Download completed","serverId":"a"},{"kind":"Connection","severity":"Info","subject":"Atlas","detail":"FTP session opened.","serverId":"a"}]},
      "ops.incidents":{},
      "stats.summary":{"races":{"completed":36,"cleanRate":0.95,"queueWaitMedianSeconds":3.2},"downloads":{"successRate":0.98},"traffic":[{"dayUtc":"2026-12-10","receivedBytes":8200000000,"sentBytes":6800000000,"downloadBytes":2700000000},{"dayUtc":"2026-12-11","receivedBytes":4400000000,"sentBytes":3200000000,"downloadBytes":910000000},{"dayUtc":"2026-12-12","receivedBytes":9900000000,"sentBytes":7400000000,"downloadBytes":1600000000}]},
      "spread.status":{"connectedServerIds":["a","b","c"],"jobs":[{"id":"live","releaseName":"North.Light.S02E03.1080p.WEB","section":"TV","state":"Running","score":19321,"startedAt":"2026-12-12T17:07:00Z"}],
        "queued":[{"requestId":"r","section":"MOVIES","releaseName":"Summer.Train.2026.2160p.WEB","serverIds":["b","a","c"],"knownSourceServerId":"a","expectedBytes":8258900224}],
        "queuedWaiting":{"r":{"limitingConstraint":"Waiting for a free slot","queuePosition":1}}},
      "spread.detail":{"id":"live","filesTotal":87,"filesComplete":50,"bytesTransferred":4567800000,"state":"Running","activeTransfers":[{"fileName":"north-light.part13.rar","transport":"Direct FXP","bytesTransferred":21375000,"fileSize":47500000,"progressPercent":45,"sourceName":"Atlas","destName":"Boreal","speedBps":3500000}],"sites":[{"name":"Atlas","filesTotal":87,"filesOwned":87,"isSource":true},{"name":"Boreal","filesTotal":87,"filesOwned":50,"speedBps":3500000}],"files":[{"name":"north-light.part13.rar","size":47500000,"inFlightTo":["Boreal"],"ownedBy":["Atlas"],"status":"In flight"}]},
      "wishlist.list":{"total":6,"items":[{"title":"Under the Dome","type":"TvShow","year":2013,"rating":"7.2","genres":"Drama, Mystery","quality":"Q1080p","id":"p1","tvMazeId":1,"status":"Watching","posterUrl":"https://static.tvmaze.com/uploads/images/medium_portrait/610/1525272.jpg","plot":"A small town finds itself sealed inside a mysterious dome. The residents have to work together to find out what happened."},{"title":"Person of Interest","type":"TvShow","year":2011,"quality":"Q1080p","id":"p2","status":"Watching","genres":"Drama, Crime","rating":"8.8","posterUrl":"https://static.tvmaze.com/uploads/images/medium_portrait/163/407679.jpg","plot":"Two unlikely partners investigate predictions of violent crimes in New York."},{"title":"Bitten","type":"TvShow","year":2014,"quality":"Q720p","id":"p3","status":"Paused","genres":"Drama, Fantasy","posterUrl":"https://static.tvmaze.com/uploads/images/medium_portrait/0/15.jpg","plot":"A photographer is called back to the family she left behind."},{"title":"North Light","id":"n","type":"TvShow","year":2024,"quality":"Q1080p","monitorMode":"Missing","tvMazeId":42,"status":"Watching","bestOwned":[{"releaseName":"North.Light.S01E01.1080p.WEB"}]},{"title":"Summer Train","type":"Movie","status":"Paused","quality":"Q2160p","id":"s","year":2026},{"title":"Lights of the City","type":"Movie","status":"Completed","quality":"Any","year":2015,"id":"l"}]},
      "search.query":{"total":2,"servers":[{"serverName":"Atlas","serverId":"a","resultCount":1},{"serverName":"Boreal","serverId":"b","resultCount":1}],"results":[{"releaseName":"North.Light.S02E03.1080p.WEB","serverId":"a","serverName":"Atlas","category":"TV","remotePath":"/TV/North.Light.S02E03.1080p.WEB","size":2577550000},{"releaseName":"North.Light.S02E04.2160p.WEB","serverId":"b","serverName":"Boreal","category":"TV","remotePath":"/TV/North.Light.S02E04.2160p.WEB","size":6611250000}]},
      "ftp.list":{"items":[{"name":"Downloads","type":"Directory","path":"/Downloads"},{"name":"North.Light.S02E03.1080p.WEB","type":"Directory","path":"/North.Light.S02E03.1080p.WEB"},{"name":"readme.txt","type":"File","path":"/readme.txt","size":4821}]},
      "downloads.list":{"items":[{"id":"d","serverId":"a","serverName":"Atlas","releaseName":"North.Light.S02E03.1080p.WEB","status":"Downloading","totalBytes":4300000000,"downloadedBytes":1700000000},{"id":"e","serverId":"b","serverName":"Boreal","releaseName":"Summer.Train.2026.2160p.WEB","status":"Queued"}]},
      "wishlist.series":{"episodes":[{"season":2,"number":1,"state":"Missing","name":"Into the mist","monitored":true},{"season":2,"number":2,"state":"Owned","name":"First day","monitored":true}]}
    }
    """#.utf8))
    static let media:J = {
        let samples:[(String,String,Int,String,String,Bool)] = [
            ("North Light.mkv","Incoming",8400000000,"Possible duplicate · full check before deletion","D:\\Movies\\North Light.mkv",false),
            ("Coastal Road.mp4","Documentaries",7200000000,"Another edition · compare before deleting","",false),
            ("Summit.sample.mkv","Samples",85000000,"Sample clip · check playback","",false),
            ("Night Sky.mkv","Favorites",6210000000,"Modified 125 days ago","",true)
        ]
        let files:[J] = samples.map { name,folder,size,reason,keep,locked in
            let path = "D:\\Media\\"+folder+"\\"+name
            return .object(["folderPath":.string(path),"folderName":.string(name),"archiveSize":.number(Decimal(size)),
                "archiveFiles":.list([.string(path)]),"revision":.string("preview"),"reason":.string(reason),
                "keepPath":.string(keep),"comparePath":.string(folder == "Documentaries" ? "D:\\Media\\Coastal Road.2023.2160p.mkv" : ""),"compareSize":.number(12000000000),"protectedTitle":.flag(locked),"newestUtc":.string("2026-05-21T09:00:00Z")])
        }
        return .object(["total":.number(4),"folders":.list(files)])
    }()
    // Desktop settings, history and sharing samples for the administration forms.
    static let forms:J = try! JSONDecoder().decode(J.self,from:Data(#"""
    {"config_schema":{"schema":{"type":"object","properties":{"servers":{"type":"array","items":{"type":"object","properties":{
        "id":{"type":"string"},"name":{"type":"string"},"enabled":{"type":"boolean"},"ftpEnabled":{"type":"boolean"},"speedLimitKbps":{"type":"integer"},
        "connection":{"type":"object","properties":{"host":{"type":"string"},"port":{"type":"integer"},"username":{"type":"string"},"passivePorts":{"type":"array","items":{"type":"integer"}}}},
        "pool":{"type":"object","properties":{"loginCap":{"type":"integer"},"loginHeadroom":{"type":"integer"}}},
        "irc":{"type":"object","properties":{"enabled":{"type":"boolean"},"channels":{"type":"array","items":{"type":"object","properties":{"name":{"type":"string"},"autoJoin":{"type":"boolean"}}}},"announceRules":{"type":"array","items":{"type":"object","properties":{"channel":{"type":"string"},"pattern":{"type":"string"},"autoRace":{"type":"boolean"},"enabled":{"type":"boolean"}}}}}},
        "spreadSite":{"type":"object","properties":{"sections":{"type":"object","additionalProperties":{"type":"string"}},
          "skiplist":{"type":"array","items":{"type":"object","properties":{"pattern":{"type":"string"},"isRegex":{"type":"boolean"},"action":{"type":"integer","enum":[0,1,2,3],"x-enumNames":["Allow","Deny","Unique","Similar"]},"section":{"type":"string"}}}},
          "sectionMappings":{"type":"array","items":{"type":"object","properties":{"ircSection":{"type":"string"},"remoteSection":{"type":"string"},"path":{"type":"string"},"triggerRegex":{"type":"string"},"enabled":{"type":"boolean"}}}}}}}}}}}},
     "config_get":{"revision":"sample","value":{"enabled":true,"targets":[],"servers":[{"id":"a","name":"Atlas","enabled":true,"ftpEnabled":true,"speedLimitKbps":0,"connection":{"host":"atlas.example","port":21,"username":"guest","passivePorts":[]},"pool":{"loginCap":4,"loginHeadroom":1},
        "irc":{"enabled":true,"channels":[{"name":"#announcements","autoJoin":true}],"announceRules":[]},
        "spreadSite":{"sections":{"TV":"/tv","MOVIES":"/movies"},"skiplist":[{"pattern":"*.sample.*","isRegex":false,"action":1,"section":""},{"pattern":"*.2160p.*","isRegex":false,"action":0,"section":"TV"}],"sectionMappings":[{"ircSection":"TV-HD","remoteSection":"TV","path":"/tv","triggerRegex":".*","enabled":true}]}}]}},
     "config_preview":{"servers":[]},"config_patch":{},"config_restore":{},"credentials_manage":{},"plex.invite":{},"plex.revoke":{},"plex.update_share":{},"library.import":{},"irc.topic":{},
     "config_history":{"versions":[{"number":12,"atUtc":"2026-12-20T17:00:00Z","actor":"GlDrive settings","diff":[{"pointer":"/downloads/retries","before":"3","after":"5"}]}]},
     "plex.libraries":[{"title":"Movies","type":"movie"},{"title":"TV shows","type":"show"},{"title":"Music","type":"artist"}],
     "irc.status":{"currentNick":"guest","channels":[{"name":"#announcements","topic":"Welcome to Atlas","nicks":["@Host","Guest","Visitor"]}],"targets":["#announcements"],"unreadTargets":[]},
     "agent_simulate":{"rows":[{"target":"/servers/0/spreadSite/priority","previewAccepted":true}]},
     "library.plan":{"destinationPath":"D:\\Movies\\Horizon (2025)\\Horizon (2025).mkv","expectedLength":8400000000,"identity":{"title":"Horizon","year":2025}}}
    """#.utf8))
    static let modes = ["site28","sections28","mapping28","skip28","new28","history28","share28","invite28","import28","simulate28","members28","closed28","device28"]
    static func answer(_ name:String)->J? {
        let sample = modes.contains(mode) && forms[name] != .null ? forms[name] : demo[name]
        return sample == .null ? nil : sample
    }
    static var mode:String { ProcessInfo.processInfo.arguments.last ?? "" }
}
struct PreviewNode:View {
    let title:String
    let pointer:String
    var adding = false
    @State private var store = ConfigStore()
    var body:some View {
        ConfigLoader(store:store) {
            if adding { ConfigNewItem(store:store,pointer:pointer) } else { ConfigNode(store:store,title:title,pointer:pointer) }
        }
    }
}
struct PreviewHost:View {
    @State private var remote = Remote()
    @State private var store = WishStore()
    @State private var ready = false
    var body:some View {
        Group {
            if ready {
                NavigationStack {
                    if WorkspacePreview.modes.contains(WorkspacePreview.mode) { forms } else { screens }
                }.environment(remote).environment(store)
                    .preferredColorScheme(UserDefaults.standard.string(forKey:"appearance") == "dark" ? .dark : .light)
                    .foregroundStyle(Color.ink).tint(Color.live)
            }
        }.task { load() }
    }
    @ViewBuilder private var forms:some View {
        switch WorkspacePreview.mode {
        case "site28": ServerSettings(site:"a")
        case "sections28": PreviewNode(title:"Section folders",pointer:"/servers/0/spreadSite/sections")
        case "mapping28": PreviewNode(title:"TV-HD → TV",pointer:"/servers/0/spreadSite/sectionMappings/0")
        case "skip28": PreviewNode(title:"Skiplist rules",pointer:"/servers/0/spreadSite/skiplist/1")
        case "new28": PreviewNode(title:"",pointer:"/servers/0/spreadSite/skiplist",adding:true)
        case "history28": SettingsHistory()
        case "share28": ShareEditor(share:.object(["username":.string("Guest"),"sharedServerId":.string("1"),"sections":.list([.object(["title":.string("Movies")])])])) {}
        case "invite28": ShareEditor {}
        case "import28": ImportDesk()
        case "simulate28": SimulateDesk()
        case "members28": ChannelInfo(site:"a",target:"#announcements")
        case "closed28": ClosedAppAlerts()
        default: DeviceView()
        }
    }
    @ViewBuilder private var screens:some View {
                    switch WorkspacePreview.mode {
                    case "suggest16": MediaCleanupPage(root:"D:\\Media",titles:[])
                    case "review16": MediaDeletionReview(rows:Array(WorkspacePreview.media["folders"].array.prefix(2)),params:["kind":.string("suggested"),"root":.string("D:\\Media")]) { _,_,_ in }
                    case "voice15": VoiceDesk()
                    case "widgets15":
                        ScrollView {
                            VStack(alignment:.leading,spacing:18) {
                                Text("GlDrive widgets").font(.title2.bold())
                                Text("CarPlay and Home Screen · Sample data").font(.subheadline).foregroundStyle(Color.dim)
                                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:14) {
                                    ForEach(DashboardTopic.allCases,id:\.self) { topic in
                                        let dark = topic == .races || topic == .storage
                                        TopicCard(topic:topic,entry:.sample)
                                            .frame(height:136).padding(13)
                                            .background(dark ? Color.black : Color.white,in:.rect(cornerRadius:20))
                                            .foregroundStyle(dark ? Color.white : Color.black)
                                            .environment(\.colorScheme,dark ? .dark : .light)
                                    }
                                }
                                Text("Add a widget").font(.headline)
                                Text("Settings → General → CarPlay → Your car → Widgets → Add Widgets").font(.subheadline).rowStyle()
                            }.insetStack()
                        }.workspace("CarPlay & Siri")
                    case "car14":
                        ScrollView {
                            VStack(alignment:.leading,spacing:18) {
                                Text("GlDrive status").font(.title2.bold())
                                Text("CarPlay widget · Sample data").foregroundStyle(Color.dim)
                                HStack(spacing:12) {
                                    CarCard(entry:.sample).frame(width:142,height:142).padding(12).background(.white,in:.rect(cornerRadius:20))
                                    CarCard(entry:CarEntry(date:.now,reading:CarReading(summary:CarSummary(active:0,waiting:3,finished:4,failed:0,progress:nil,rate:nil,races:0,queued:2,remaining:nil,direct:0,free:6_500_000_000),date:.now.addingTimeInterval(-1400)),online:false,enabled:true))
                                        .frame(width:142,height:142).padding(12).foregroundStyle(.white).background(Color.black,in:.rect(cornerRadius:20)).environment(\.colorScheme,.dark)
                                }
                                Text("Ask Siri").font(.headline)
                                ForEach(["Check GlDrive Remote","Check downloads in GlDrive Remote","Check races in GlDrive Remote","Check storage in GlDrive Remote","Check alerts in GlDrive Remote","Check PC connection in GlDrive Remote"],id:\.self) { phrase in
                                    Label(phrase,systemImage:"waveform").font(.subheadline).rowStyle()
                                }
                            }.insetStack()
                        }.workspace("CarPlay & Siri")
                    case "settings14","settings15": Form { CarOptions() }.navigationTitle("This iPhone")
                    case "scans13": ScrollView { VStack(alignment:.leading,spacing:12) { SavedScans(titles:[],revision:.constant(0)); PCPlaces(path:.constant(""),version:0) }.insetStack() }.workspace("Storage")
                    case "check13": ArchiveDesk()
                    case "save13": ScrollView { VStack(alignment:.leading,spacing:12) { CleanupDesk(root:"D:\\Downloads",titles:[],preset:WorkspacePreview.demo["companion.scans"].rows[0]) {} }.insetStack() }.workspace("Weekly cleanup")
                    case "clean12": ScrollView { VStack(alignment:.leading,spacing:12) { CleanupDesk(root:"D:\\Downloads",titles:["Example movies"]) {} }.insetStack() }.workspace("Cleanup")
                    case "extract12": ArchiveDesk()
                    case "dash7": DashboardChoices()
                    case "schedule7": DownloadWindow()
                    case "plex7": PlexActivity()
                    case "files7": FileSelection(site:"a",folder:"/",rows:WorkspacePreview.demo["ftp.list"].rows) {}
                    case "fxp11": RaceScreen(row:remote.spreadState["jobs"].array[0])
                    case "places11": CompanionPage(page:"storage")
                    case "batch11": FileSelection(site:"a",folder:"/",rows:WorkspacePreview.demo["ftp.list"].rows) {}
                    case "setup11": RaceSetup(seed:[:])
                    case "race7": RaceScreen(row:remote.spreadState["jobs"].array[0])
                    case "locations9": ChoiceButton(kind:"folder",value:.constant(""),title:"Choose cleanup location")
                    case "sections9": ChoiceButton(kind:"sections",value:.constant(""),site:"a",title:"Choose a section")
                    case "channels9": ChoiceButton(kind:"channels",value:.constant(""),site:"a",title:"Choose a channel")
                    case "storage9": CompanionPage(page:"storage")
                    case "discover8": CompanionPage(page:"discover")
                    case "briefing8": CompanionPage(page:"briefing")
                    case "collections8": CompanionPage(page:"collections")
                    case "performance8": CompanionPage(page:"performance")
                    case "storage8": CompanionPage(page:"storage")
                    case "console8": CompanionPage(page:"console")
                    case "recovery8": CompanionPage(page:"recovery")
                    case "tasks8": CompanionPage(page:"tasks")
                    case "rules8": CompanionPage(page:"rules")
                    case "alerts7": Form { UpdateChoices() }.navigationTitle("Notifications")
                    case "pre7": PreBrowser(seed:"")
                    case "order6": QueueOrder()
                    case "plex6": StreamList()
                    case "search6": SiteSearch(query:"North Light")
                    case "wish6": WishlistScreen()
                    case "device6": DeviceView()
                    case "upcoming6": Upcoming()
                    case "pre5": PreBrowser(seed:"")
                    case "news5": ReleaseFeed()
                    case "upcoming5": Upcoming()
                    case "wish5": WishlistScreen()
                    case "info5": WishInfo(id:"p1")
                    case "site4": SiteHealth(site:"a")
                    case "chat4": ChannelBoard(site:"a")
                    case "stats4": Insights("stats.summary")
                    case "activity4": Insights("ops.timeline")
                    case "agent4": AgentDesk()
                    case "plex4": PlexDesk()
                    case "archives4": ArchiveDesk()
                    case "library4": LibraryDesk()
                    case "downloads": ScrollView { DownloadBoard(initial:.all,readOnly:false).insetStack() }.workspace("Downloads")
                    case "wishes": WishlistScreen()
                    case "edit": WishlistEditor(item:WorkspacePreview.demo["wishlist.list"].rows[3])
                    case "episodes": SeasonScreen(id:"n",title:"North Light")
                    case "search": SiteSearch(query:"North Light")
                    case "files": FileBrowser(site:"a",directory:"/")
                    case "setup": RaceSetup(seed:WorkspacePreview.demo["search.query"].rows[0].raceSeed)
                    case "live": RaceScreen(row:remote.spreadState["jobs"].array[0])
                    case "queue": QueuedRace(row:remote.spreadState["queued"].array[0])
                    case "races": ScrollView { RaceBoard(readOnly:false).insetStack() }.workspace("Races")
                    case "result": ReleaseScreen(row:WorkspacePreview.demo["search.query"].rows[0],wishID:"")
                    default: Home()
                    }
    }
    private func load() {
            guard Bundle.main.bundleIdentifier == "org.gldrive.remote.workcheck" else { return }
            let samples:[String] = Array(Set(WorkspacePreview.demo.fields.keys).union(WorkspacePreview.forms.fields.keys))
            remote.catalog = (samples+["companion.save_scan","companion.forget_scan","cleanup.delete","extractor.remove","extractor.add","extractor.start","extractor.clear","feed.save","feed.mark_read","feed.mute","notifications.clear","servers.stats_refresh","servers.pool_reinitialize","servers.remount","servers.unmount","irc.join","irc.reconnect","library.index_refresh","library.lookup","library.plan","agent_run","agent_abort","agent_simulate","plex.test","extractor.cancel","spread.start","spread.stop","spread.pause","spread.reset","spread.queue_site","spread.queue_remove","spread.history","spread.report","release.trace","wishlist.upsert","downloads.enqueue"]).map { .object(["name":.string($0)]) }
            UserDefaults.standard.set(WorkspacePreview.mode == "wish6",forKey:"wishGrid")
            UserDefaults.standard.set(WorkspacePreview.mode == "alerts7",forKey:"quietOn")
            remote.catalog.insert(try! JSONDecoder().decode(J.self,from:Data(#"{"name":"cleanup.scan","inputSchema":{"properties":{"kind":{"enum":["archives","empty","cache"]}}}}"#.utf8)),at:0)
            if ["settings14","settings15","voice15"].contains(WorkspacePreview.mode) {
                UserDefaults.standard.set(true,forKey:"carDashboard")
                remote.carSupported = true
                remote.carReading = CarEntry.sample.reading
            }
            remote.limited = false
            remote.connected = true
            remote.cache = WorkspacePreview.demo.fields
            ready = true
    }
}
#endif
