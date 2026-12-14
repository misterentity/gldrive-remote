import SwiftUI

struct ArchiveInspector:View {
    @Environment(Remote.self) private var remote
    let rows:[J]
    @Binding var checks:[String:J]
    @Binding var selection:Set<String>
    @State private var working = false
    @State private var issue = ""
    @State private var request:[String]?
    private var paths:[String] { rows.map { $0["filePath"].text } }
    var body:some View {
        let results = paths.compactMap { checks[$0] }
        let problems = results.filter { !$0["passed"].yes }
        let readable = results.filter { $0["passed"].yes }
        VStack(alignment:.leading,spacing:10) {
            if working { ProgressView("Checking archive parts on PC…") }
            else {
                Button(selection.isEmpty ? "Check shown files · \(paths.count)" : "Check selected · \(paths.count)",systemImage:"checklist") {
                    issue = ""
                    request = paths
                }.buttonStyle(.bordered).disabled(!remote.connected || paths.isEmpty || paths.count > 100)
            }
            if paths.count > 100 { Text("Select up to 100 archives for each check.").foregroundStyle(Color.warning) }
            Text("Checks read access, empty parts, RAR gaps and SFV file lists. Archive contents and checksums remain unverified.").font(.caption).foregroundStyle(Color.dim)
            if !issue.isEmpty { Text(issue).foregroundStyle(Color.warning) }
            if !results.isEmpty {
                Text("\(readable.count) readable · \(problems.count) need attention").font(.subheadline.bold())
                ForEach(problems.prefix(3),id:\.self) { result in
                    let path = result["path"].text
                    Text([ChoiceRules.leaf(path) ?? path,result["summary"].text].summaryLine).font(.footnote).foregroundStyle(Color.warning)
                    Text(result["detail"].text).font(.caption)
                }
                if problems.count > 3 { Text("See queue entries for all issues.").font(.caption) }
                HStack {
                    if !readable.isEmpty {
                        Button("Select readable") { selection = Set(readable.map { $0["path"].text }) }
                    }
                    Spacer()
                    Button("Clear checks") { checks.removeAll() }
                }.font(.footnote)
            }
        }.rowStyle()
        .task(id:request) {
            guard let requested = request else { return }
            working = true
            defer { working = false; request = nil }
            do {
                let data = try await remote.run("extractor.check",["paths":.list(requested.map(J.string))])
                try Task.checkCancellation()
                for result in data.rows where requested.contains(result["path"].text) {
                    checks[result["path"].text] = result
                }
            } catch { if !Task.isCancelled { issue = error.localizedDescription } }
        }
    }
}
