import SwiftUI

struct FileSelection:View {
    @Environment(Remote.self) private var remote
    let site:String
    let folder:String
    let rows:[J]
    let reload:() async -> Void
    @State private var selected = Set<String>()
    @State private var removed = Set<String>()
    @State private var mode = "Download"
    @State private var destination = ""
    @State private var query = ""
    @State private var busy = false
    @State private var report = ""
    @State private var confirm = false
    @State private var stop = false
    private var visible:[J] {
        rows.filter { !removed.contains($0["path"].text) && $0.matches(query,["name"]) && ["Directory","File"].contains($0["type"].text) }
    }
    private var chosen:[J] {
        var seen = Set<String>()
        return rows.filter { selected.contains($0["path"].text) && seen.insert($0["path"].text).inserted }
    }
    private var choices:[String] {
        ["Download","Rename","Move","Delete"].filter { remote.tool(tool($0)) != nil }
    }
    private func tool(_ mode:String)->String {
        mode == "Download" ? "ftp.download" : mode == "Delete" ? "ftp.delete" : "ftp.rename"
    }
    private var problem:String? {
        if chosen.isEmpty { return "Choose up to 25 items." }
        let prefix = folder.hasSuffix("/") ? folder : folder+"/"
        if chosen.contains(where:{ $0["path"].text != prefix+$0["name"].text || !validName($0["name"].text) }) {
            return "One or more names cannot be safely processed."
        }
        switch mode {
        case "Rename":
            if chosen.count != 1 || !validName(destination.trimmed) { return "Choose one item and enter a new name without a path." }
        case "Move":
            if !destination.trimmed.hasPrefix("/") || destination.split(separator:"/").contains("..") { return "Choose a folder on this site." }
        case "Download":
            if chosen.contains(where:{ $0["type"].text != "File" }) { return "Select individual files. Use a folder’s actions to queue a release." }
            if destination.trimmed.isEmpty { return "Choose a destination folder on your PC." }
        default: break
        }
        return nil
    }
    private func validName(_ value:String)->Bool {
        !value.isEmpty && value != "." && value != ".." && !value.contains("/") && !value.contains("\\") && !value.contains(":") &&
            value.rangeOfCharacter(from:.controlCharacters) == nil
    }
    var body:some View {
        List {
            Section {
                Text(remote.siteName(site)+" · "+folder).font(.caption.monospaced())
                Picker("Action",selection:$mode) {
                    ForEach(choices,id:\.self) { Text($0) }
                }.pickerStyle(.segmented).onChange(of:mode) { destination = "" }
                if mode == "Download" {
                    ChoiceButton(kind:"folder",value:$destination,title:"Choose PC folder")
                } else if mode == "Move" {
                    ChoiceButton(kind:"siteFolder",value:$destination,site:site,title:"Browse site folders")
                }
                if mode == "Rename" {
                    TextField("New name",text:$destination).textInputAutocapitalization(.never).autocorrectionDisabled()
                } else if mode == "Download" || mode == "Move" {
                    if !destination.isEmpty { Text(destination).font(.footnote).textSelection(.enabled) }
                    DisclosureGroup("Enter destination manually") {
                        TextField(mode == "Download" ? "PC folder" : "/destination/folder",text:$destination).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                }
                if let problem { Text(problem).font(.footnote).foregroundStyle(Color.dim) }
                if mode == "Delete" { Text("Deletes files and empty directories on the server. Nonempty directories are skipped.").font(.footnote).foregroundStyle(Color.failure) }
                Button(mode+" \(selected.count) selected",role:mode == "Delete" ? .destructive : nil) { confirm = true }
                    .disabled(problem != nil || !remote.connected || !choices.contains(mode))
            }.disabled(busy)
            if busy { Button("Stop after current item") { stop = true }.disabled(stop) }
            if !report.isEmpty { Text(report).font(.footnote) }
            Section {
                FindBox(text:$query,prompt:"Filter entries")
                Button(selected.isEmpty ? "Select visible files (up to 25)" : "Deselect all") {
                    selected = selected.isEmpty ? Set(visible.filter { $0["type"].text == "File" }.prefix(25).map { $0["path"].text }) : []
                }
                ForEach(visible,id:\.self) { item in
                    let path = item["path"].text
                    Button {
                        if !selected.insert(path).inserted { selected.remove(path) }
                    } label: {
                        HStack {
                            Image(systemName:selected.contains(path) ? "checkmark.circle.fill" : "circle").foregroundStyle(Color.live)
                            Image(systemName:item["type"].text == "File" ? "doc" : "folder")
                            Text(item["name"].text).font(.subheadline)
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(!selected.contains(path) && selected.count >= 25)
                }
            }.disabled(busy)
        }.navigationTitle("Manage files").navigationBarTitleDisplayMode(.inline)
            .onAppear { if !choices.contains(mode) { mode = choices.first ?? "" } }
            .onDisappear { stop = true }
            .confirmationDialog(mode+" \(selected.count) on "+remote.siteName(site)+"?",isPresented:$confirm,titleVisibility:.visible) {
                Button(mode,role:mode == "Delete" ? .destructive : nil) { Task { await perform() } }
            } message: {
                Text((mode == "Delete" ? "Permanent deletion\n" : destination.trimmed+"\n")+chosen.map { $0["path"].text }.joined(separator:"\n"))
            }
    }
    private func perform() async {
        guard !busy,problem == nil,choices.contains(mode) else { return }
        busy = true; stop = false
        let batch = chosen
        var failures:[String] = []
        var successes = 0
        for (index,row) in batch.enumerated() {
            if stop || !remote.connected { break }
            let path = row["path"].text
            report = "\(index+1) of \(batch.count) · "+row["name"].text
            do {
                var args:[String:J] = ["serverId":.string(site),"path":.string(path)]
                let current = try await remote.run("ftp.stat",args)
                guard current["exists"].yes,current["type"] == row["type"],
                      current["type"].text == "Directory" || current["size"] == row["size"] else { throw Problem("Item changed. Refresh the folder.") }
                if mode == "Delete" && current["type"].text == "File",
                   let before = row["modified"].instant,let now = current["modified"].instant,
                   abs(before.timeIntervalSince(now)) > 1 {
                    throw Problem("File was modified. Refresh the folder.")
                }
                if stop { break }
                switch mode {
                case "Download":
                    let base = destination.trimmed
                    args["localPath"] = .string(base+(base.hasSuffix("\\") ? "" : "\\")+row["name"].text)
                    args["overwrite"] = .flag(false)
                case "Delete": args["recursive"] = .flag(false)
                default:
                    let base = mode == "Move" ? destination.trimmed : folder
                    args["destinationPath"] = .string(base+(base.hasSuffix("/") ? "" : "/")+(mode == "Move" ? row["name"].text : destination.trimmed))
                }
                let result = try await remote.run(tool(mode),args)
                if result["success"] == .flag(false) { throw Problem("Server declined the operation.") }
                successes += 1; selected.remove(path)
                if mode != "Download" { removed.insert(path) }
            } catch {
                failures.append(row["name"].text+" · "+error.localizedDescription)
                if mode == "Delete" || !remote.connected { break }
            }
        }
        report = "\(successes) of \(batch.count) completed. "+failures.prefix(3).joined(separator:"\n")
        if successes > 0 && mode != "Download" { await reload() }
        busy = false
    }
}
