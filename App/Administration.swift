import SwiftUI

struct AgentDesk:View {
    @Environment(Remote.self) var remote
    @State private var tab = "Status"
    @State private var query = ""
    @State private var reload = 0
    @State private var pointer = ""
    @State private var note = ""
    private let names = ["Status":"agent_status","Audit":"agent_audit","Outcomes":"agent_outcomes","Freezes":"agent_status","Memo":"agent_memo"]
    var body:some View {
        DeskPage(title:"Tuning agent",group:"Tuning agent") {
            Facets(labels:["Status","Audit","Outcomes","Freezes","Memo"].filter { remote.tool(names[$0]!) != nil },choice:$tab)
            if tab == "Audit" || tab == "Outcomes" { FindBox(text:$query,prompt:"Filter changes or targets") }
            DeskRead(name:names[tab]!,args:tab == "Memo" ? ["action":.string("get")] : [:],revision:reload) { data in
                switch tab {
                case "Status": status(data)
                case "Freezes": freezes(data["freezes"].array)
                case "Memo":
                    EntryCard(title:"Agent memo",subtitle:data["truncated"].yes ? "Partial text" : "Redacted on PC") {
                        Text(verbatim:data["content"].text.isEmpty ? "No saved memo." : data["content"].text)
                    }
                    JumpLink(title:"Replace memo",icon:"pencil",route:.advanced("agent_memo",["action":.string("set")]))
                default: audit(data)
                }
            }
        }.refreshable { reload += 1 }
    }
    @ViewBuilder private func status(_ data:J)->some View {
        let settings = data["settings"]
        EntryCard(title:data["available"].yes ? "Agent available" : "Agent unavailable",subtitle:data["manualRunActive"].yes ? "Manual run in progress" : "No manual run in progress") {
            Text(settings["enabled"].yes ? "Schedule enabled" : "Schedule off")
            Text("\(settings["dryRunsRemaining"].text) dry runs remaining · \(data["freezes"].array.count) freezes")
        }
        if data["available"].yes {
            if !data["manualRunActive"].yes {
                ActionButton(title:"Run agent",icon:"play",tool:"agent_run",args:[:],context:"Call the configured external model. This may apply settings on your PC.",destructive:true) { _ in reload += 1 }
            }
            ActionButton(title:"Abort and stop schedule",icon:"stop",tool:"agent_abort",args:[:],context:"Cancel the current run and stop scheduled runs until GlDrive restarts.",destructive:true) { _ in reload += 1 }
        }
        if remote.tool("agent_simulate") != nil { NavigationLink { SimulateDesk() } label: { Label("Simulate a change",systemImage:"play.square").rowStyle() } }
        DetailsBlock(data:settings,title:"Agent settings")
    }
    @ViewBuilder private func freezes(_ rows:[J])->some View {
        if remote.tool("agent_freeze") != nil {
            VStack(alignment:.leading,spacing:10) {
                ChoiceButton(kind:"settings",value:$pointer,title:"Browse desktop settings")
                TextField("Settings path",text:$pointer).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Reason (optional)",text:$note)
                ActionButton(title:"Freeze target",icon:"snowflake",tool:"agent_freeze",args:["action":.string("set"),"pointer":.string(pointer.trimmed),"note":.string(note)],context:"Block agent changes to "+pointer.trimmed) { _ in
                    pointer = ""; note = ""; reload += 1
                }.disabled(!pointer.trimmed.hasPrefix("/") || pointer.trimmed == "/")
            }.textFieldStyle(.roundedBorder).rowStyle()
        }
        if rows.isEmpty { Text("No frozen targets").rowStyle() }
        ForEach(rows,id:\.self) { row in
            EntryCard(title:row["path"].text.isEmpty ? "All settings" : row["path"].text,subtitle:row["frozenAt"].text.shortDate) {
                Text(row["note"].text)
                ActionButton(title:"Unfreeze",icon:"sun.max",tool:"agent_freeze",args:["action":.string("remove"),"pointer":row["path"]],context:"Allow agent changes to "+(row["path"].text.isEmpty ? "all settings" : row["path"].text),destructive:true) { _ in reload += 1 }
            }
        }
    }
    @ViewBuilder private func audit(_ data:J)->some View {
        let rows = data.rows.filter { $0.matches(query,["target","category","reasoning","runId","rejectionReason"]) }
        if data["truncated"].yes { Text("Only recent changes are shown.").font(.footnote) }
        if rows.isEmpty { Text(data["message"].text.isEmpty ? "No matching changes" : data["message"].text).rowStyle() }
        ForEach(Array(rows.enumerated()),id:\.offset) { _,row in
            let applied = row["applied"].yes && !row["dryRun"].yes
            let state = row["undone"].yes ? "Resolved" : applied ? "Applied" : row["dryRun"].yes ? "Preview" : row["rejectionReason"].text
            DisclosureGroup {
                Tree(value:row)
                if tab == "Audit", !row["undone"].yes, !row["runId"].text.isEmpty, !row["target"].text.isEmpty,
                   applied || row["dryRun"].yes || row["rejectionReason"].text == "pending-approval" {
                    ActionButton(title:applied ? "Undo change" : "Approve and apply",icon:"checkmark.shield",tool:"agent_audit_action",args:["runId":row["runId"],"target":row["target"],"action":.string(applied ? "undo" : "apply")],context:"Change \(row["target"].text) on the PC. Review the recorded values first.",destructive:true)
                }
            } label: {
                VStack(alignment:.leading,spacing:4) {
                    Text(row["target"].text)
                    Text([row["category"].text,state,row["ts"].text.shortDate].summaryLine).font(.caption).foregroundStyle(Color.dim)
                }
            }.rowStyle()
        }
    }
}

struct ComputerDesk:View {
    @Environment(Remote.self) var remote
    @State private var checks = 0
    var body:some View {
        DeskPage(title:"Desktop app",group:"Desktop app") {
            let app = remote.cache["app.status"] ?? .null
            EntryCard(title:"GlDrive "+remote.version,subtitle:remote.limited ? "Limited access" : "Full access",tint:.good) {
                if let start = app["startedAt"].instant { Text("Running since \(start.formatted(date:.abbreviated,time:.shortened))") }
                if !app["freeBytes"].bytesLabel.isEmpty { Text(app["freeBytes"].bytesLabel+" free on download drive") }
                Text(Offer.tailnet(remote.activeEndpoint) ? "Connected over Tailscale" : "Connected over private network")
            }
            JumpLink(title:"This iPhone",icon:"iphone",route:.device)
            if remote.tool("app.update_check") != nil {
                Button { checks += 1 } label: { Label("Check for updates",systemImage:"arrow.clockwise").rowStyle() }
                if checks > 0 {
                    DeskRead(name:"app.update_check",revision:checks) { result in
                        Text(result["message"].text).rowStyle()
                        if result["available"] != .null {
                            DetailsBlock(data:result["available"],title:"Release details")
                            ActionButton(title:"Install official update",icon:"arrow.down.circle",tool:"app.update_install",args:[:],context:"Updating closes GlDrive and may replace this companion-enabled version with a release that lacks Remote. You may need to restore it at the PC.",destructive:true)
                        }
                    }
                }
            }
            ActionButton(title:"Restart GlDrive",icon:"power",tool:"app.restart",args:[:],context:"Stop current jobs and disconnect this iPhone while GlDrive restarts.",destructive:true)
        }.refreshable { remote.refresh("app") }
    }
}

struct CredentialDesk:View {
    @Environment(Remote.self) var remote
    @State private var kind = "FTP"
    @State private var site = ""
    @State private var service = "plex"
    @State private var present:Bool?
    private var target:[String:J] {
        let key = kind == "API" ? "service" : "serverId"
        return ["kind":.string(kind.lowercased()),key:.string(kind == "API" ? service : site)]
    }
    var body:some View {
        DeskPage(title:"Credentials",group:"Credentials") {
            Facets(labels:["FTP","Proxy","IRC","API"],choice:$kind)
            if kind == "API" {
                Picker("Service",selection:$service) {
                    ForEach(["plex","tmdb","omdb","openrouter"],id:\.self) { value in Text(value.uppercased()).tag(value) }
                }.rowStyle()
            } else {
                Picker("Server",selection:$site) {
                    Text("Choose a server").tag("")
                    ForEach(remote.sites,id:\.self) { row in Text(row.label).tag(row["id"].text) }
                }.rowStyle()
            }
            if kind == "API" || !site.isEmpty {
                let title = kind == "API" ? service.uppercased() : remote.siteName(site)+" · "+kind
                ActionButton(title:"Check saved credential",icon:"key",tool:"credentials_manage",args:target.merging(["action":.string("get")]) { _,new in new },context:"Check whether a credential exists for "+title+". The value stays on the PC.",success:"Checked") { result in present = result["present"].yes }
                if let present { StatusTag(text:present ? "Saved on PC" : "No credential saved",tint:present ? .good : .warning) }
                JumpLink(title:"Set or replace",icon:"square.and.pencil",route:.advanced("credentials_manage",target.merging(["action":.string("set")]) { _,new in new }))
                JumpLink(title:"Review or reveal",icon:"eye",route:.advanced("credentials_manage",target.merging(["action":.string("get")]) { _,new in new }))
                ActionButton(title:"Delete credential",icon:"trash",tool:"credentials_manage",args:target.merging(["action":.string("delete")]) { _,new in new },context:"Delete the stored credential for "+title+" from Windows Credential Manager.",destructive:true) { _ in present = false }
                Text("Revealed values clear after 30 seconds or when leaving the screen.").font(.footnote).foregroundStyle(Color.dim)
            }
        }.onChange(of:target) { present = nil }.onDisappear { present = nil }
    }
}
