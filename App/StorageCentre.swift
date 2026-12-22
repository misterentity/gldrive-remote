import SwiftUI

func capacity(_ value:Double)->String {
    ByteCountFormatter.string(fromByteCount:Int64(clamping:Int(value.rounded())),countStyle:.file)
}
struct StorageCentre:View {
    @Environment(Remote.self) var remote
    @State private var version = 0
    @State private var shortcuts = 0
    @State private var title = ""
    @State private var root = ""
    @State private var mode = "Largest"
    @State private var scan = ""
    @State private var filter = ""
    var body:some View {
        DeskRead(name:"companion.overview",revision:version) { report in
            ForEach(report["drives"].array,id:\.self) { drive in
                let free = drive["free"].double
                let remaining = free - drive["remaining"].double
                let total = max(1,drive["total"].double)
                EntryCard(title:drive["name"].text+"  "+capacity(free)+" free",subtitle:capacity(total)+" total",tint:remaining < 0 ? .failure : .live) {
                    ProgressView(value:min(1,max(0,1-free/total)))
                    Text(remaining < 0 ? capacity(-remaining)+" short for known downloads" : capacity(remaining)+" estimated free after known downloads")
                    if drive["unknown"].double > 0 { Text(drive["unknown"].text+" transfers with unknown size").foregroundStyle(Color.warning) }
                }
            }
            Text("Estimates exclude extraction space and future imports.").font(.footnote)
            if remote.tool("companion.storage") != nil {
                DeskRead(name:"companion.storage",revision:version) { history in
                    Text("Drive growth").font(.headline)
                    ForEach(history["drives"].array,id:\.self) { d in
                        Text(d["name"].text+" · "+capacity(d["total"].double-d["free"].double)+" used · "+d["summary"].text).font(.footnote)
                    }
                }
            }
            NavigationLink("Keep best version preferences") { EditionSettings() }
            let titles = report["titles"].array.map(\.text)
            DisclosureGroup("Protected titles · \(titles.count)") {
                Text("Blocks cleanup on both devices when a title matches the path.").font(.footnote)
                ForEach(titles,id:\.self) { name in
                    ActionButton(title:"Unprotect "+name,icon:"lock.open",tool:"companion.protect",args:["title":.string(name),"enabled":.flag(false)],context:"Allow future cleanup for \(name)?",destructive:true) { _ in version += 1 }
                }
                FindBox(text:$title,prompt:"Title to protect")
                if title.trimmed.count >= 3 {
                    ActionButton(title:"Protect title",icon:"lock",tool:"companion.protect",args:["title":.string(title.trimmed),"enabled":.flag(true)],context:title.trimmed) { _ in
                        title = ""; version += 1
                    }
                }
            }.rowStyle()
            if remote.tool("companion.scans") != nil {
                SavedScans(titles:titles,revision:$shortcuts)
            }
            Text("Choose a cleanup location").font(.headline)
            let mediaCleanup = remote.tool("cleanup.scan")?["inputSchema"]["properties"]["kind"]["enum"].array.contains(.string("suggested")) == true
            let roots = report["roots"].array.map(\.text)
            if roots.isEmpty { Text("Configure a local media or download folder on the PC.") }
            else {
                PCPlaces(path:$root,version:version).onChange(of:root) { scan = "" }
                if !root.isEmpty {
                    Text(root).font(.footnote).textSelection(.enabled)
                    if remote.tool("companion.care") != nil {
                        NavigationLink { CarePlanner(root:root) { version += 1 } } label: {
                            Label("Space goal & Plex watch history",systemImage:"target")
                        }
                        NavigationLink { HeldFiles(root:root) { version += 1 } } label: {
                            Label("Quarantine · restore or delete",systemImage:"archivebox")
                        }
                    }
                    if mediaCleanup {
                        NavigationLink {
                            MediaCleanupPage(root:root,titles:titles,savedChanged:{ shortcuts += 1 }) { version += 1 }
                        } label: {
                            HStack {
                                Image(systemName:"sparkles").font(.title2)
                                VStack(alignment:.leading,spacing:4) {
                                    Text("Find cleanup suggestions").font(.headline)
                                    Text("Other editions, duplicates, old files and samples").font(.footnote)
                                }
                                Spacer()
                                Image(systemName:"chevron.right")
                            }.padding(14).foregroundStyle(.white).background(Color.live,in:.rect(cornerRadius:12))
                        }.buttonStyle(.plain)
                    } else if remote.tool("cleanup.scan") != nil {
                        Text("Update the PC to Remote16 for media deletion and duplicate checks.").font(.caption)
                    }
                    HStack {
                        Button("Browse media") { scan = "media" }
                        if remote.tool("cleanup.scan") != nil { Button("Archives & caches") { scan = "archives" } }
                    }.buttonStyle(.bordered)
                    if scan == "media" {
                        DeskRead(name:"companion.files",args:["root":.string(root)],revision:version) { files in
                            let items = files["items"].array
                            Text("\(files["count"].text) media files · \(items.count) shown"+(files["partial"].yes ? " · partial scan" : "")).font(.footnote)
                            Text("This comparison is read-only. Use Find cleanup suggestions above to review files for deletion.").font(.caption)
                            Picker("Review",selection:$mode) {
                                ForEach(["Largest","Similar names","Lower quality"],id:\.self) { Text($0).tag($0) }
                            }.pickerStyle(.segmented)
                            FindBox(text:$filter,prompt:"Filter filenames")
                            let visible = items.filter { (mode == "Largest" || $0[mode == "Similar names" ? "duplicate" : "lower"].yes) && $0.matches(filter,["relative"]) }
                            if visible.isEmpty { Text("No matching files in this scan.") }
                            ForEach(visible,id:\.self) { file in
                                EntryCard(title:file["name"].text,subtitle:[file["bytes"].bytesLabel,file["quality"].text,file["protectedTitle"].yes ? "Protected" : ""].summaryLine) {
                                    Text(file["relative"].text).textSelection(.enabled)
                                    if file["duplicate"].yes { Text("Possible match · "+file["group"].text).foregroundStyle(Color.warning) }
                                }
                            }
                        }
                    }
                    if scan == "archives" {
                        CleanupDesk(root:root,titles:titles,savedChanged:{ shortcuts += 1 }) { version += 1 }.id(root)
                    }
                }
            }
            if remote.tool("plex.activity") != nil {
                DisclosureGroup("Unwatched in Plex") {
                    DeskRead(name:"plex.activity",args:["view":.string("unwatched")]) { value in
                        Text("Recent unwatched movies for the linked Plex account. Other viewers can have different histories.").font(.footnote)
                        if value["items"].array.isEmpty { Text("No unwatched titles returned.") }
                        ForEach(value["items"].array,id:\.self) { row in
                            let name = row["title"].text
                            Text([name,row["year"].text,titles.contains { name.wordsKey.contains($0.wordsKey) } ? "Protected" : ""].summaryLine).rowStyle()
                        }
                    }
                }.rowStyle()
            }
        }
    }
}
struct PerformanceCentre:View {
    @Environment(Remote.self) var remote
    @State private var previous:J = .null
    @State private var data:J = .null
    @State private var latency = 0
    @State private var errorText = ""
    @State private var live = true
    var body:some View {
        Toggle("Sample PC every 5 seconds",isOn:$live)
            .task(id:String(remote.connected)+String(live)) {
                while remote.connected && !Task.isCancelled {
                    let start = Date.now
                    do {
                        let value = try await remote.run("companion.overview")
                        guard !Task.isCancelled else { return }
                        latency = Int(Date.now.timeIntervalSince(start)*1000)
                        previous = data; data = value
                    } catch { if !Task.isCancelled { errorText = error.localizedDescription }; return }
                    if !live { return }
                    try? await Task.sleep(for:.seconds(5))
                }
            }
        if !errorText.isEmpty { Text(errorText).foregroundStyle(Color.warning) }
        if data != .null {
            Text("PC request round trip · \(latency) ms").font(.caption)
            ForEach(data["links"].array,id:\.self) { link in
                let speed = link["speed"].double
                EntryCard(title:link["name"].text,subtitle:speed > 0 ? String(format:"%.2f Gbps link",speed/1e9) : "Link rate unknown") {
                    if let before = previous["links"].array.first(where:{ $0["name"] == link["name"] }),
                       let a = previous["at"].instant,let b = data["at"].instant,b > a {
                        let seconds = b.timeIntervalSince(a)
                        ForEach(["rx","tx"],id:\.self) { key in
                            let rate = max(0,link[key].double-before[key].double)/seconds
                            let used = speed > 0 ? rate*8/speed : 0
                            Text((key == "rx" ? "Received " : "Sent ")+capacity(rate)+"/s"+(speed > 0 ? String(format:" · %.1f%%",used*100) : ""))
                            if speed > 0 { ProgressView(value:min(1,used)) }
                        }
                    } else { Text("Waiting for a second sample…") }
                    Text("Interface errors · "+link["errors"].text)
                }
            }
            Text("Site history").font(.headline)
            Text("Up to 120 recent results per site. Rates use timed transfers only. Hours are in iPhone local time.").font(.footnote)
            ForEach(data["history"].array,id:\.self) { site in
                let rows = site["samples"].array
                if !rows.isEmpty { SiteTiming(name:site["name"].text,rows:rows) }
            }
        }
    }
}
private struct SiteTiming:View {
    let name:String
    let rows:[J]
    var body:some View {
        let timed = rows.filter { $0["ok"].yes && $0["seconds"].double > 0 && $0["bytes"].double > 0 }
        EntryCard(title:name,subtitle:"\(rows.filter { $0["ok"].yes }.count) of \(rows.count) successful") {
            if timed.isEmpty { Text("No transfer timings yet.") }
            else {
                Text("Average "+capacity(rate(timed))+"/s")
                ForEach([0,6,12,18],id:\.self) { hour in
                    let matches = timed.filter { row in
                        guard let date = row["start"].instant else { return false }
                        return Calendar.current.component(.hour,from:date)/6 == hour/6
                    }
                    if !matches.isEmpty {
                        Text(String(format:"%02d–%02d   ",hour,hour+6)+capacity(rate(matches))+"/s · \(matches.count) samples").monospacedDigit()
                    }
                }
            }
        }
    }
    private func rate(_ rows:[J])->Double {
        rows.reduce(0) { $0+$1["bytes"].double } / max(0.001,rows.reduce(0) { $0+$1["seconds"].double })
    }
}

private struct EditionSettings:View {
    @AppStorage("editionResolution") var resolution = 0
    @AppStorage("editionRange") var range = "Any"
    @AppStorage("editionAudio") var audio = "Any"
    @AppStorage("ignoreRemux") var ignore = false
    var body:some View {
        Form {
            Section("On this iPhone") {
                Picker("Resolution",selection:$resolution) {
                    Text("Highest").tag(0)
                    ForEach([2160,1080,720],id:\.self) { n in Text(String(n)+"p").tag(n) }
                }
                Picker("Dynamic range",selection:$range) {
                    ForEach(["Any","Dolby Vision","HDR","SDR"],id:\.self) { Text($0) }
                }
                Picker("Audio",selection:$audio) {
                    ForEach(["Any","Atmos","TrueHD","DTS","AAC"],id:\.self) { Text($0) }
                }
                Toggle("Prefer remux",isOn:Binding(get:{ !ignore },set:{ ignore = !$0 }))
            }
            Text("Matches resolution, range and audio in order, then higher resolution, remux if enabled and larger size. Exact ties are kept. Based on file and folder names. Check cuts and tracks before confirming.")
        }.navigationTitle("Keep best version")
    }
}

private struct CarePlanner:View {
    let root:String
    let refresh:()->Void
    @State private var mode = "target"
    @State private var goal = "100"
    @State private var revision = 0
    @State private var request:[String:J] = [:]
    @State private var checked = Set<String>()
    @State private var batch:[J] = []
    @State private var reviewing = false
    @State private var notice = ""
    @State private var changed = false
    private func clear() { request = [:]; checked = []; batch = []; notice = "" }
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                Text(root).font(.caption)
                Picker("Find",selection:$mode) {
                    Text("Space goal").tag("target")
                    Text("Watched").tag("watched")
                    Text("Unwatched").tag("unwatched")
                    Text("Watched seasons").tag("season")
                }.onChange(of:mode) { clear() }
                if mode == "target" {
                    HStack {
                        TextField("100",text:$goal).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                            .onChange(of:goal) { clear() }
                        Text("GB")
                    }
                    Text("Starts with possible duplicates and samples, then watched files.").font(.footnote)
                }
                Text("Uses exact Plex file paths for this account. Review up to 100 items at a time.").font(.footnote)
                let amount = mode == "target" ? (Int(goal) ?? 0) : 100
                Button("Preview suggestions") {
                    clear(); revision += 1
                    request = ["root":.string(root),"filter":.string(mode),"target":.number(Decimal(amount))]
                }.buttonStyle(.borderedProminent).tint(Color.liveFill).disabled(!(1...100000).contains(amount))
                if !notice.isEmpty { Text(notice).font(.headline) }
                if !request.isEmpty {
                    DeskRead(name:"companion.care",args:request,revision:revision) { report in
                        results(report)
                    }
                }
            }.insetStack()
        }.workspace("Smart cleanup")
        .navigationDestination(isPresented:$reviewing) {
            MediaDeletionReview(rows:batch,params:["root":.string(root),"kind":.string("largest")]) { count,bytes,held in
                reviewing = false; clear(); changed = true
                notice = held ? "Quarantined. No space freed." : "Deleted \(count) · "+capacity(bytes)
            }
        }.onDisappear { if changed { refresh() } }
    }
    @ViewBuilder private func results(_ report:J)->some View {
        let items = report["items"].array
        Text(report["summary"].text)
        if !items.isEmpty {
            HStack {
                Button("Select all") { checked = Set(items.map { $0["file"]["folderPath"].text }) }
                Button("Clear") { checked = [] }
            }
            reviewButton(items)
            ForEach(items,id:\.self) { row in
                let file = row["file"]
                let path = file["folderPath"].text
                Button {
                    if checked.contains(path) { checked.remove(path) } else { checked.insert(path) }
                } label: {
                    HStack {
                        Image(systemName:checked.contains(path) ? "checkmark.circle.fill" : "circle")
                        VStack(alignment:.leading) {
                            Text(row["note"].text+" · "+capacity(file["archiveSize"].double)).font(.subheadline.bold())
                            Text(path).font(.caption).foregroundStyle(.primary)
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }
                Divider()
            }
            reviewButton(items)
        }
    }
    private func reviewButton(_ items:[J])->some View {
        Button("Review selection · \(checked.count)") {
            batch = items.map { $0["file"] }.filter { checked.contains($0["folderPath"].text) }
            reviewing = !batch.isEmpty
        }.buttonStyle(.borderedProminent).tint(Color.liveFill).disabled(checked.isEmpty)
    }
}

private struct HeldFiles:View {
    let root:String
    let refresh:()->Void
    @State private var revision = 0
    @State private var busy = false
    @State private var notice = ""
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                Text(root).font(.caption)
                Text("Files still use drive space until permanently deleted. Restore never overwrites a file.")
                if !notice.isEmpty { Text(notice).font(.headline) }
                DeskRead(name:"companion.recovery",args:["root":.string(root)],revision:revision) { report in
                    let items = report["items"].array
                    if items.isEmpty { Text("No files in quarantine for this folder.") }
                    if items.count == 150 { Text("Showing the latest 150 files.") }
                    ForEach(items,id:\.self) { row in
                        let path = row["original"].text
                        let args:[String:J] = ["id":row["id"],"original":row["original"],"root":.string(root)]
                        Text(capacity(row["bytes"].double)).font(.headline)
                        Text(path).font(.footnote).textSelection(.enabled)
                        ActionButton(title:"Restore",icon:"arrow.uturn.backward",tool:"companion.restore",args:args,context:path,working:$busy) { _ in
                            notice = "Restored"; revision += 1
                        }
                        ActionButton(title:"Delete permanently",icon:"trash",tool:"companion.purge",args:args,context:"This cannot be undone.\n"+path,destructive:true,working:$busy) { _ in
                            notice = "Permanently deleted"; revision += 1
                        }
                        Divider()
                    }
                }
            }.insetStack().disabled(busy)
        }.workspace("Quarantine").onDisappear { if revision > 0 { refresh() } }
    }
}
