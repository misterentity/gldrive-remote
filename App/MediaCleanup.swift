import SwiftUI

enum MediaScan:String,CaseIterable {
    case suggested,versions,duplicates,old,largest,samples
    var title:String {
        switch self {
        case .suggested:"Suggested"
        case .versions:"Other editions"
        case .duplicates:"Duplicates"
        case .old:"Old files"
        case .largest:"Largest"
        case .samples:"Samples"
        }
    }
    var icon:String {
        switch self {
        case .suggested:"sparkles"
        case .versions:"rectangle.on.rectangle"
        case .duplicates:"doc.on.doc"
        case .old:"clock"
        case .largest:"arrow.down.right.and.arrow.up.left"
        case .samples:"film"
        }
    }
    var hint:String {
        switch self {
        case .suggested:"Review alternate editions, copies, samples and media over 90 days old or 5 GiB. Age is based on when a file changed."
        case .versions:"These files share a title and year or episode. Compare resolution, cut, language and HDR. Select the file to delete and keep the other edition."
        case .duplicates:"Same size and matching samples. The PC compares every byte before deleting. The retained file stays out of the selection."
        case .old:"Media last modified at least 30 days ago. Check what you want to keep."
        case .largest:"Media sorted by file size. The largest file may be your only copy."
        case .samples:"Media marked as a sample in the file or folder name. Check that the full release exists."
        }
    }
}

struct MediaCleanupPage:View {
    @Environment(Remote.self) private var remote
    let root:String
    let titles:[String]
    var savedChanged:()->Void
    var refreshed:()->Void
    @State private var mode:MediaScan
    @State private var query:String
    @State private var days:Int
    @State private var minimum:Int
    @State private var order = "Recommended"
    @State private var revision = 0
    @State private var offset = 0
    @State private var selected:[String:J] = [:]
    @State private var reviewing = false
    @State private var original:[J] = []
    @State private var preferBest = false
    private func review(_ batch:[J],best:Bool = false) {
        original = batch
        preferBest = best
        reviewing = true
    }
    @State private var showingFilters = false
    @State private var name = ""
    @State private var notice = ""
    private let pageSize = 250

    init(root:String,titles:[String],preset:J = .null,savedChanged:@escaping ()->Void = {},refreshed:@escaping ()->Void = {}) {
        self.root = root; self.titles = titles
        self.savedChanged = savedChanged; self.refreshed = refreshed
        _mode = State(initialValue:MediaScan(rawValue:preset["kind"].text) ?? .suggested)
        _query = State(initialValue:preset["query"].text)
        _days = State(initialValue:Int(preset["days"].double))
        _minimum = State(initialValue:Int(preset["minimum"].double))
    }
    private var params:[String:J] { ["root":.string(root),"kind":.string(mode.rawValue)] }
    private var rows:[J] { selected.values.sorted { $0["folderPath"].text < $1["folderPath"].text } }
    private var canDelete:Bool { remote.connected && !remote.limited && remote.tool("cleanup.delete") != nil }
    private func reset() { selected.removeAll(); reviewing = false }
    private func rescan() { reset(); revision += 1 }
    private func show(_ new:MediaScan) {
        reset()
        mode = new; query = ""; days = 0; minimum = 0; offset = 0; order = "Recommended"; notice = ""
    }
    private func allowed(_ row:J)->Bool {
        ChoiceRules.cleanable(row,titles:titles) && !row["revision"].text.isEmpty
    }
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                Label(root,systemImage:"folder").font(.footnote).textSelection(.enabled)
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(MediaScan.allCases,id:\.self) { item in
                            Button { show(item) } label: {
                                Label(item.title,systemImage:item.icon).font(.subheadline.bold())
                                    .padding(.horizontal,12).frame(minHeight:42)
                                    .foregroundStyle(item == mode ? Color.white : Color.ink)
                                    .background(item == mode ? Color.liveFill : Color.sheet,in:.capsule)
                            }.buttonStyle(.plain)
                        }
                    }
                }
                if !notice.isEmpty { Label(notice,systemImage:"checkmark.circle.fill").font(.subheadline).foregroundStyle(Color.good) }
                Text(mode.hint).font(.footnote).foregroundStyle(Color.dim)
                if !canDelete { Label("Deleting needs a connected PC and full access.",systemImage:"lock").font(.footnote).foregroundStyle(Color.warning) }
                DeskRead(name:"cleanup.scan",args:params.merging(["limit":.number(Decimal(pageSize)),"offset":.number(Decimal(offset))]) { a,_ in a },revision:revision) { data in
                    results(data)
                }.id("\(mode.rawValue)-\(offset)-\(revision)")
            }.insetStack()
        }.workspace("Clean up media")
        .safeAreaInset(edge:.bottom) {
            if !rows.isEmpty {
                HStack {
                    Button("Clear") { reset() }
                    Spacer()
                    Button("Review \(rows.count) · "+capacity(rows.reduce(0.0) { $0+$1["archiveSize"].double })) { review(rows) }
                        .buttonStyle(.borderedProminent).tint(Color.liveFill).disabled(!canDelete)
                }.padding().background(.regularMaterial)
            }
        }
        .navigationDestination(isPresented:$reviewing) {
            MediaDeletionReview(rows:original,params:params,preferBest:preferBest,changed:{ picks in
                selected = Dictionary(picks.map { ($0["folderPath"].text,$0) },uniquingKeysWith:{ a,_ in a })
            }) { count,bytes,held in
                notice = held ? "Quarantined. Open Quarantine to restore. No space freed." : (count == 1 ? "Deleted 1 file" : "Deleted \(count) files")+" · "+capacity(bytes)
                offset = 0; rescan(); refreshed()
            }
        }
        .onChange(of:root) { reset() }
        .onChange(of:remote.connected) { reset() }
    }
    private func add(_ candidates:[J]) {
        for row in candidates where selected.count < 100 {
            let path = row["folderPath"].text
            if selected[path] == nil && allowed(row) { selected[path] = row }
        }
    }
    private func filtered(_ data:J)->[J] {
        let cutoff = Date.now.addingTimeInterval(-Double(days)*86400)
        let list = data["folders"].array.filter { row in
            (days == 0 || (row["newestUtc"].instant ?? .distantFuture) <= cutoff) &&
            row["archiveSize"].double >= Double(minimum)*1048576 &&
            (query.trimmed.isEmpty || row.matches(query,["folderPath","folderName","keepPath","comparePath","reason"]))
        }
        switch order {
        case "Largest": return list.sorted { $0["archiveSize"].double > $1["archiveSize"].double }
        case "Oldest": return list.sorted { $0["newestUtc"].text < $1["newestUtc"].text }
        case "Name": return list.sorted { $0["folderName"].text.localizedStandardCompare($1["folderName"].text) == .orderedAscending }
        default: return list
        }
    }
    @ViewBuilder private func results(_ data:J)->some View {
        let items = filtered(data)
        let eligible = items.filter(allowed)
        let copies = eligible.filter { !$0["keepPath"].text.isEmpty }
        let total = Int(data["total"].double)
        let bytes = eligible.reduce(0.0) { $0 + $1["archiveSize"].double }
        VStack(alignment:.leading,spacing:9) {
            HStack {
                VStack(alignment:.leading,spacing:2) {
                    Text(capacity(bytes)).font(.title2.bold()).monospacedDigit()
                    Text("\(eligible.count) files for review · \(copies.count) copy candidates").font(.caption)
                }
                Spacer()
                Button { rescan() } label: { Image(systemName:"arrow.clockwise").frame(width:40,height:40) }.accessibilityLabel("Scan again")
            }
            if data["partial"].yes { Text("Some items were inaccessible or the scan limit was reached. Try a smaller folder.").foregroundStyle(Color.warning).font(.caption) }
            if total > pageSize || offset > 0 {
                HStack {
                    Button("Previous") { offset = max(0,offset-pageSize) }.disabled(offset == 0)
                    Spacer()
                    Text("Page \(offset/pageSize+1) · \(total) found").font(.caption)
                    Spacer()
                    Button("Next") { offset += pageSize }.disabled(offset+pageSize >= total)
                }
                Text("Filters and totals apply to this page.").font(.caption).foregroundStyle(Color.dim)
            }
        }.rowStyle()
        HStack {
            FindBox(text:$query,prompt:"Find files or folders")
            Button { showingFilters.toggle() } label: {
                Image(systemName:days > 0 || minimum > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle").font(.title2).frame(width:44,height:44)
            }.accessibilityLabel("Filters and saved scans")
        }
        if showingFilters { filters }
        if canDelete && !eligible.isEmpty {
            if selected.isEmpty && (mode == .suggested || mode == .versions) {
                let plan = EditionBatch(eligible)
                if !plan.groups.isEmpty {
                    VStack(alignment:.leading,spacing:5) {
                        Button {
                            var pairs:[J] = []
                            for group in plan.groups where pairs.count + group.files.count <= 100 { pairs += group.files }
                            if !pairs.isEmpty { review(pairs,best:true) }
                        } label: {
                            Label("Keep best version",systemImage:"checkmark.shield.fill").frame(maxWidth:.infinity,minHeight:34)
                        }.buttonStyle(.borderedProminent).tint(Color.liveFill)
                        Text("Review matched versions only · up to 100 files on this page. No files are deleted yet.")
                            .font(.caption).foregroundStyle(Color.dim)
                    }
                }
            }
            let count = eligible.filter { selected[$0["folderPath"].text] != nil }.count
            HStack {
                Menu {
                    Button("Add shown (up to \(100-selected.count) more)") { add(eligible) }
                    if !copies.isEmpty { Button("Add duplicate copies") { add(copies) } }
                    if mode == .suggested {
                        Button("Add sample clips") { add(eligible.filter { $0["reason"].text.hasPrefix("Sample") }) }
                    }
                    Button("Uncheck shown") {
                        for item in eligible { selected.removeValue(forKey:item["folderPath"].text) }
                    }.disabled(count == 0)
                } label: { Label("Select multiple",systemImage:"checklist") }.buttonStyle(.bordered)
                Spacer()
                Text("\(count) checked here").font(.caption)
            }
            if selected.count > count {
                Text("\(selected.count-count) selected outside this view. Review includes all selections.").font(.footnote).foregroundStyle(Color.warning)
            }
            if selected.count >= 100 { Text("Review up to 100 files at a time.").font(.footnote) }
        }
        if items.isEmpty {
            VStack(alignment:.leading,spacing:10) {
                Text("No matches here").font(.headline)
                if !query.trimmed.isEmpty || days > 0 || minimum > 0 {
                    Button("Clear filters") { query = ""; days = 0; minimum = 0 }
                } else if mode != .largest {
                    Button("Show largest media") { show(.largest) }
                } else { Text("Choose a different folder or check that the PC can read this location.") }
            }.rowStyle()
        }
        ForEach(items,id:\.self) { row in
            let path = row["folderPath"].text
            let picked = selected[path] != nil
            MediaCandidate(row:row,allowed:allowed(row),picked:picked) {
                if picked { selected.removeValue(forKey:path) }
                else if selected.count < 100 { selected[path] = row }
            }.disabled(!canDelete || (!picked && selected.count >= 100))
        }
        if rows.count >= 100 { Text("Review up to 100 files at a time.").font(.caption) }
    }
    private var filters:some View {
        VStack(alignment:.leading,spacing:8) {
            Picker("Modified",selection:$days) {
                Text("Any age").tag(0)
                ForEach([1,7,30,90,180,365],id:\.self) { Text("\($0)+ days ago").tag($0) }
            }
            Picker("Size",selection:$minimum) {
                Text("Any size").tag(0)
                Text("100 MiB+").tag(100)
                Text("1 GiB+").tag(1024)
                Text("5 GiB+").tag(5120)
            }
            Picker("Sort",selection:$order) {
                ForEach(["Recommended","Largest","Oldest","Name"],id:\.self) { Text($0) }
            }
            if remote.tool("companion.save_scan") != nil {
                TextField("Save these filters as…",text:$name).textFieldStyle(.roundedBorder)
                ActionButton(title:"Save scan",icon:"bookmark",tool:"companion.save_scan",
                    args:["name":.string(name.trimmed),"root":.string(root),"kind":.string(mode.rawValue),"days":.number(Decimal(days)),"minimum":.number(Decimal(minimum)),"query":.string(query.trimmed)],
                    context:root+"\n"+mode.title) { _ in name = ""; savedChanged() }
                    .disabled(name.trimmed.isEmpty || name.trimmed.count > 60 || query.trimmed.count > 160)
            }
        }.pickerStyle(.menu).rowStyle()
    }
}

struct MediaCandidate:View {
    let row:J
    let allowed:Bool
    let picked:Bool
    let toggle:()->Void
    var body:some View {
        VStack(alignment:.leading,spacing:7) {
            Button(action:toggle) {
                HStack(alignment:.top,spacing:8) {
                    Image(systemName:!allowed ? "lock.fill" : picked ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(Color.live)
                    Text(row["folderName"].text).font(.subheadline.bold()).foregroundStyle(Color.ink).multilineTextAlignment(.leading)
                    Spacer(minLength:0)
                    Text(row["archiveSize"].bytesLabel).font(.footnote.bold()).foregroundStyle(Color.ink)
                }.frame(minHeight:38).contentShape(Rectangle())
            }.disabled(!allowed)
            Text(!allowed ? "Protected · excluded" : row["reason"].text).font(.footnote.weight(.medium))
                .foregroundStyle(!allowed ? Color.warning : Color.live)
            Text(row["folderPath"].text).textSelection(.enabled).font(.caption).foregroundStyle(Color.dim)
            if !row["comparePath"].text.isEmpty {
                Label("Other edition · "+row["compareSize"].bytesLabel,systemImage:"rectangle.on.rectangle").font(.caption.bold()).foregroundStyle(Color.good)
                Text(row["comparePath"].text).font(.caption).textSelection(.enabled)
            }
            if !row["keepPath"].text.isEmpty {
                Label("Keep this copy",systemImage:"checkmark.shield").font(.caption.bold()).foregroundStyle(Color.good)
                Text(row["keepPath"].text).font(.caption).textSelection(.enabled)
            }
            if !row["newestUtc"].text.isEmpty { Text("Modified "+row["newestUtc"].text.shortDate).font(.caption).foregroundStyle(Color.dim) }
        }.rowStyle()
    }
}


// Group only links supplied by this scan. A preference can remove paths from
// the requested deletion, never add a path that wasn't in the original review.
struct EditionBatch {
    struct Group:Identifiable {
        let files:[J]
        let id:String
        let preferred:String?
        let reason:String
        let keys:Set<String>

        init(_ input:[J]) {
            let ordered = input.map { ($0,Quality($0)) }.sorted { a,b in
                a.1 == b.1 ? key(a.0) < key(b.0) : a.1 > b.1
            }
            files = ordered.map { $0.0 }
            keys = Set(input.map(key))
            id = key(ordered[0].0)
            let a = ordered[0].1, b = ordered[1].1
            if a == b {
                preferred = nil
                reason = "Same rank and size. All stay unless you choose."
            } else {
                preferred = id
                if a.match != b.match { reason = "Preferred resolution" }
                else if a.range != b.range { reason = "Preferred dynamic range" }
                else if a.audio != b.audio { reason = "Preferred audio" }
                else if a.height != b.height { reason = "Higher resolution · \(a.height)p" }
                else if a.remux != b.remux { reason = "Remux at the same resolution" }
                else { reason = "Larger file · size breaks the tie" }
            }
        }

        // If the PC links several versions to the same target, also keep
        // every file needed by a remaining deletion. Never rewrite a revision.
        func retaining(_ choice:String?) -> Set<String> {
            guard let choice,keys.contains(choice) else { return keys }
            // Only remove files that the PC compared directly to this keeper.
            return Set(files.filter { key($0) == choice || other($0) != choice }.map(key))
        }
    }

    struct Quality:Comparable {
        let height:Int
        let match,range,audio:Bool
        let remux:Bool
        let bytes:Double
        init(_ row:J) {
            let path = row["folderPath"].text.lowercased().split(whereSeparator:{ $0 == "/" || $0 == "\\" })
            let components = path.suffix(2).reversed()
            let tokens = components.map { $0.split(whereSeparator:{ !$0.isLetter && !$0.isNumber }).map(String.init) }
            height = tokens.lazy.compactMap { parts -> Int? in
                for n in [4320,2160,1440,1080,720,576,480] where parts.contains("\(n)p") { return n }
                if parts.contains("4k") || parts.contains("uhd") { return 2160 }
                return nil
            }.first ?? 0
            let prefs = UserDefaults.standard
            let tags = Set(tokens.flatMap { $0 })
            let size = prefs.integer(forKey:"editionResolution")
            match = size > 0 && size == height
            switch prefs.string(forKey:"editionRange") {
            case "Dolby Vision": range = !tags.isDisjoint(with:["dv","dovi","dolbyvision"]) || (tags.contains("dolby") && tags.contains("vision"))
            case "HDR": range = !tags.isDisjoint(with:["hdr","hdr10","hdr10plus"])
            case "SDR": range = tags.contains("sdr")
            default: range = false
            }
            let sound = prefs.string(forKey:"editionAudio") ?? "Any"
            audio = sound != "Any" && tags.contains(sound.lowercased())
            remux = !prefs.bool(forKey:"ignoreRemux") && tags.contains("remux")
            bytes = row["archiveSize"].double
        }
        static func < (a:Self,b:Self) -> Bool {
            if a.match != b.match { return b.match }
            if a.range != b.range { return b.range }
            if a.audio != b.audio { return b.audio }
            if a.height != b.height { return a.height < b.height }
            if a.remux != b.remux { return b.remux }
            return a.bytes < b.bytes
        }
    }

    static func key(_ row:J) -> String { row["folderPath"].text.lowercased() }
    static func other(_ row:J) -> String { row["comparePath"].text.lowercased() }
    let groups:[Group]
    let singles:[J]

    init(_ rows:[J]) {
        let byPath = Dictionary(rows.map { (Self.key($0),$0) },uniquingKeysWith:{ first,_ in first })
        var graph:[String:Set<String>] = [:]
        for row in rows {
            let a = Self.key(row), b = Self.other(row)
            guard !b.isEmpty, a != b, byPath[b] != nil else { continue }
            graph[a,default:[]].insert(b)
            graph[b,default:[]].insert(a)
        }
        var seen = Set<String>(), result:[Group] = []
        for start in graph.keys.sorted() where !seen.contains(start) {
            var queue = [start], members:[J] = []
            while let path = queue.popLast() {
                guard seen.insert(path).inserted, let row = byPath[path] else { continue }
                members.append(row)
                queue.append(contentsOf:graph[path] ?? [])
            }
            result.append(Group(members))
        }
        groups = result
        singles = rows.filter { !seen.contains(Self.key($0)) }
    }

    static func conflict(_ rows:[J]) -> Bool {
        let paths = Set(rows.map(key))
        return paths.count != rows.count || rows.contains {
            paths.contains(other($0)) || paths.contains($0["keepPath"].text.lowercased())
        }
    }
}

struct MediaDeletionReview:View {
    @Environment(Remote.self) private var remote
    @Environment(\.dismiss) private var dismiss
    let rows:[J]
    let params:[String:J]
    let batch:EditionBatch
    let changed:(([J])->Void)?
    let completed:(Int,Double,Bool)->Void
    @State private var kept:Set<String>
    @State private var busy = false

    init(rows:[J],params:[String:J],preferBest:Bool = false,changed:(([J])->Void)? = nil,completed:@escaping (Int,Double,Bool)->Void) {
        self.rows = rows; self.params = params; self.changed = changed; self.completed = completed
        let plan = EditionBatch(rows)
        batch = plan
        _kept = State(initialValue:preferBest ? plan.groups.reduce(into:Set<String>()) {
            $0.formUnion($1.retaining($1.preferred))
        } : [])
    }

    private var deleting:[J] { rows.filter { !kept.contains(EditionBatch.key($0)) } }
    private var pending:[EditionBatch.Group] { batch.groups.filter { kept.isDisjoint(with:$0.keys) } }
    private func choose(_ group:EditionBatch.Group,_ path:String?) {
        kept = kept.subtracting(group.keys).union(group.retaining(path))
    }
    private func resolve(_ groups:[EditionBatch.Group],best:Bool) {
        var result = kept
        for group in groups { result.formUnion(group.retaining(best ? group.preferred : nil)) }
        kept = result
    }

    var body:some View {
        let active = deleting
        let remaining = pending
        let bytes = active.reduce(0.0) { $0 + $1["archiveSize"].double }
        ScrollView {
            LazyVStack(alignment:.leading,spacing:12) {
                if !batch.groups.isEmpty {
                    Text("Compare versions").font(.title3.bold())
                    Text("Best uses your preferences, then resolution, remux if enabled and size. Check HDR, Dolby Vision, audio and cuts. File size alone can’t prove quality.")
                        .font(.footnote).foregroundStyle(Color.dim)
                    if !batch.singles.isEmpty {
                        let rest = batch.singles.filter { !kept.contains(EditionBatch.key($0)) }
                        if !rest.isEmpty {
                            Button("Exclude \(rest.count) other files from deletion") {
                                kept.formUnion(rest.map(EditionBatch.key))
                            }.font(.subheadline)
                        }
                    }
                    ForEach(remaining) { group in editionCard(group) }
                    ForEach(batch.groups.filter { !kept.isDisjoint(with:$0.keys) }) { group in editionCard(group) }
                }
                if !batch.singles.isEmpty {
                    Text(batch.groups.isEmpty ? "Files for review" : "Other files").font(.headline)
                    Text("Only duplicate candidates are checked byte for byte. Some files may be your only copy.").font(.footnote).foregroundStyle(Color.warning)
                    CardGrid {
                        ForEach(batch.singles,id:\.self) { row in single(row) }
                    }
                }
            }.insetStack().disabled(busy)
        }.workspace("Review cleanup")
        .safeAreaInset(edge:.bottom,spacing:0) {
            VStack(spacing:7) {
                Divider()
                if !remaining.isEmpty {
                    Text(remaining.count == 1 ? "1 title needs a choice" : "\(remaining.count) titles need a choice").font(.headline)
                    Button { resolve(remaining,best:true) } label: {
                        Label("Keep best version",systemImage:"checkmark.shield.fill").frame(maxWidth:.infinity,minHeight:36)
                    }.buttonStyle(.borderedProminent).tint(Color.liveFill)
                    Button("Keep all versions of these titles") { resolve(remaining,best:false) }.font(.subheadline)
                } else if active.isEmpty {
                    Text("All files kept. Nothing to delete.").font(.headline)
                    Button("Back to scan") { dismiss() }.buttonStyle(.bordered)
                } else {
                    confirmation(active,bytes:bytes)
                }
            }.padding(.horizontal,14).padding(.bottom,9).background(.regularMaterial)
        }
        .onAppear { changed?(active) }
        .onChange(of:kept) { changed?(deleting) }
    }

    @ViewBuilder private func editionCard(_ group:EditionBatch.Group) -> some View {
        let keptHere = kept.intersection(group.keys)
        let unresolved = keptHere.isEmpty
        VStack(alignment:.leading,spacing:9) {
            if unresolved {
                Label("Choose a version to keep",systemImage:"exclamationmark.circle").foregroundStyle(Color.warning)
            } else if group.keys == keptHere {
                Label("Keeping all versions",systemImage:"shield").foregroundStyle(Color.good)
            } else {
                Label(keptHere.count == 1 && keptHere.contains(group.id) ? group.reason : "Your selection",systemImage:"checkmark.shield")
                    .foregroundStyle(Color.good)
            }
            CardGrid {
                ForEach(group.files,id:\.self) { file in
                    VStack(alignment:.leading,spacing:8) {
                        let path = EditionBatch.key(file)
                        let saved = keptHere.contains(path)
                        HStack {
                            Text(unresolved ? (group.preferred == path ? "Suggested keep" : "Alternative") : saved ? "Keep" : "Delete")
                                .foregroundStyle(unresolved ? Color.ink : saved ? Color.good : Color.failure)
                            Spacer()
                            Text(file["archiveSize"].bytesLabel).monospacedDigit()
                        }.font(.subheadline.bold())
                        Text(file["folderName"].text).font(.subheadline).textSelection(.enabled)
                        if unresolved || !saved || keptHere == group.keys {
                            Button("Keep this version") { choose(group,path) }.buttonStyle(.bordered)
                        }
                    }.padding(10).frame(maxWidth:.infinity,alignment:.leading)
                        .background(Color.canvas,in:.rect(cornerRadius:7))
                }
            }
            if unresolved { Text(group.reason).font(.caption).foregroundStyle(Color.dim) }
            HStack {
                DisclosureGroup("File paths") {
                    ForEach(group.files,id:\.self) { file in Text(file["folderPath"].text).textSelection(.enabled) }
                }
                if keptHere != group.keys {
                    Button(group.files.count == 2 ? "Keep both" : "Keep all") { choose(group,nil) }.fixedSize()
                }
            }.font(.footnote)
        }.font(.subheadline.weight(.medium)).rowStyle()
    }

    private func single(_ row:J) -> some View {
        let key = EditionBatch.key(row)
        let saved = kept.contains(key)
        return VStack(alignment:.leading,spacing:6) {
            HStack {
                Label((saved ? "Keep" : "Delete")+" · "+row["archiveSize"].bytesLabel,systemImage:saved ? "shield" : "trash")
                    .foregroundStyle(saved ? Color.good : Color.failure)
                Spacer()
                Button(saved ? "Reselect" : "Keep") {
                    if saved { kept.remove(key) } else { kept.insert(key) }
                }.buttonStyle(.bordered)
            }
            Text(row["folderPath"].text).textSelection(.enabled)
            let source = row.first("comparePath","keepPath")
            if !saved && !source.isEmpty {
                Label("Keep",systemImage:"checkmark.shield").foregroundStyle(Color.good)
                Text(source).textSelection(.enabled)
            }
        }.font(.footnote).rowStyle()
    }

    @ViewBuilder private func confirmation(_ active:[J],bytes:Double) -> some View {
        let args = ChoiceRules.cleanupRequest(params,batch:active)
        let count = active.count
        let total = count == 1 ? "1 file" : "\(count) files"
        let others = batch.singles.filter { !kept.contains(EditionBatch.key($0)) }.count
        Text("Delete \(total) · "+capacity(bytes)).font(.headline)
        if others > 0 && !batch.groups.isEmpty {
            Text("Includes \(others) other files outside the version choices.").font(.caption).foregroundStyle(Color.warning)
        }
        if EditionBatch.conflict(active) {
            Text("A retained file is also checked for deletion. Keep it or scan again.").foregroundStyle(Color.warning)
        } else if J.object(args).json.utf8.count > 57000 {
            Text("Too many long paths. Keep some items for a second batch.").foregroundStyle(Color.warning)
        } else if !remote.connected || remote.limited || remote.tool("cleanup.delete") == nil {
            Text("Reconnect with full access to continue.").foregroundStyle(Color.warning)
        } else {
            if remote.tool("companion.hold") != nil {
                ActionButton(title:"Quarantine",icon:"archivebox",tool:"companion.hold",args:args,
                    context:"Hide the selected files in place until restored? No space is freed. Open Quarantine under this folder to restore them.",
                    confirmationTitle:"Quarantine "+total,working:$busy) { result in
                        if result["held"].double == Double(count) { completed(count,bytes,true) }
                    }.id(active).disabled(busy)
            }
            ActionButton(title:"Delete permanently…",icon:"trash",tool:"cleanup.delete",args:args,
                context:"Permanently delete \(total) from the PC and free \(capacity(bytes))? This cannot be undone. Only duplicate copies are verified byte for byte.",
                destructive:true,confirmationTitle:"Permanently delete \(total)",working:$busy) { result in
                    if result["deleted"].array.count == count { completed(count,bytes,false) }
                }.id(active).disabled(busy)
        }
    }
}
