import SwiftUI

struct SiteBoard:View {
    @Environment(Remote.self) var remote
    var irc = false
    @State private var query = ""
    @State private var choice = "All"
    private func category(_ row:J)->String {
        irc ? (row["ircState"].text == "Connected" ? "Connected" : "Other") : row.siteState
    }
    var body:some View {
        let labels = irc ? ["All","Connected","Other"] : ["All","Online","Held","Offline","IRC only","Disabled"]
        let matches = remote.sites.filter { $0.matches(query,["name","host","state","ircState","driveLetter"]) }
        let rows = matches.filter { choice == "All" || category($0) == choice }
        FindBox(text:$query,prompt:"Find a server")
        Facets(labels:labels,choice:$choice,counts:Dictionary(grouping:matches,by:category).mapValues(\.count))
        if rows.isEmpty { EmptyNote(title:"No servers here",icon:"server.rack",note:"Try another filter or check your desktop configuration.") }
        CardGrid {
            ForEach(rows,id:\.self) { row in
                let site = row["id"].text
                NavigationLink(value:irc ? Route.channels(site) : Route.detail("servers",row)) {
                    LiveRow(family:"servers",row:row).background(Color.sheet,in:.rect(cornerRadius:8))
                        .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(Color.edge))
                }.buttonStyle(.plain)
            }
        }
    }
}

struct SiteHealth:View {
    @Environment(Remote.self) var remote
    let site:String
    @State private var reload = 0
    private var args:[String:J] { ["serverId":.string(site)] }
    var body:some View {
        DeskPage(title:remote.siteName(site),group:"Servers") {
            HStack { Text("Favourite server"); Spacer(); PinButton(pin:Bookmark(kind:"site",title:remote.siteName(site),site:site,term:"")) }.rowStyle()
            if remote.tool("servers.get") != nil {
                DeskRead(name:"servers.get",args:args,revision:reload + (remote.revision["servers"] ?? 0)) { row in
                    controls(row)
                }
            } else if let row = remote.sites.first(where:{ $0["id"].text == site }) { controls(row) }
        }.refreshable { reload += 1 }
    }
    @ViewBuilder private func controls(_ row:J)->some View {
        let pool = row["pool"]
        let held = row["authenticationHeld"].yes
        let retry = row["authenticationRetryAtUtc"].text.shortDate
        EntryCard(title:row.label,subtitle:[row.siteState,"IRC "+row["ircState"].text].summaryLine,tint:held ? .warning : row.mounted ? .good : .live) {
            if held { Label(retry.isEmpty ? "Authentication on hold" : "Retry after "+retry,systemImage:"lock").foregroundStyle(Color.warning) }
            if !row["health"]["message"].text.isEmpty { Text(row["health"]["message"].text) }
            if pool != .null {
                let capacity = pool.first("effectiveMaxSize","maxSize")
                Text("\(pool["activeCount"].text) of \(capacity) logins in use · \(row["downloads"].text) downloads")
                Meter(fraction:min(1,pool["activeCount"].double / max(1,Double(capacity) ?? 1)),tint:.live)
                if pool["isExhausted"].yes || pool["isThrottled"].yes { StatusTag(text:pool["isExhausted"].yes ? "Pool exhausted" : "Throttled",tint:.warning) }
            }
        }
        if row.mounted && row["ftpEnabled"] != .flag(false) {
            if remote.tool("ftp.list") != nil { JumpLink(title:"Browse files",icon:"folder",route:.files(site,"/")) }
            if remote.tool("search.query") != nil { JumpLink(title:"Search this site",icon:"magnifyingglass",route:.find("",site,"")) }
        }
        if remote.tool("config_patch") != nil && remote.tool("config_schema") != nil {
            NavigationLink { ServerSettings(site:site) } label: { Label("Edit site, sections and rules",systemImage:"slider.horizontal.3").rowStyle() }
        }
        if remote.tool("irc.status") != nil { JumpLink(title:"Channels and messages",icon:"bubble.left.and.bubble.right",route:.channels(site)) }
        ForEach(row["announceHealth"].array,id:\.self) { channel in
            EntryCard(title:channel["channel"].text,subtitle:"Announcements · "+channel["state"].text) {
                Text(channel["diagnosis"].text)
                if !channel["lastAnnounceAtUtc"].text.isEmpty { Text("Last seen "+channel["lastAnnounceAtUtc"].text.shortDate) }
            }
        }
        if row["ftpEnabled"] != .flag(false) {
            if row.mounted {
                command("Refresh credits","arrow.clockwise","stats_refresh","Read current credits and ratio.")
                command("Reset login pool","arrow.triangle.2.circlepath","pool_reinitialize","Rebuild FTP connections and allow one authentication retry.")
                command("Remount","arrow.clockwise.circle","remount","Stop running services, reconnect and permit one authentication retry.",true)
                command("Unmount","eject","unmount","Stop transfers, races and IRC on this site.",true)
            } else if row["enabled"] != .flag(false) {
                command(held ? "Retry mount" : "Mount","externaldrive.badge.plus","mount","Start services and permit one authentication retry.")
            }
        }
        DetailsBlock(data:row,title:"Login budget, waits and site details")
    }
    private func command(_ title:String,_ icon:String,_ op:String,_ note:String,_ destructive:Bool = false)->some View {
        ActionButton(title:title,icon:icon,tool:"servers."+op,args:args,context:remote.siteName(site)+"\n"+note,destructive:destructive) { _ in remote.refresh("servers") }
    }
}

struct ChannelBoard:View {
    @Environment(Remote.self) var remote
    let site:String
    @State private var query = ""
    @State private var choice = "All"
    @State private var reload = 0
    @State private var target = ""
    private var args:[String:J] { ["serverId":.string(site)] }
    private var name:String { remote.siteName(site) }
    private var connected:Bool { remote.sites.first { $0["id"].text == site }?["ircState"].text == "Connected" }
    var body:some View {
        DeskPage(title:name+" · IRC",group:"IRC") {
            if connected {
                FindBox(text:$query,prompt:"Find a channel, topic or nickname")
                Facets(labels:["All","Unread","Channels","Private","System"],choice:$choice)
                DeskRead(name:"irc.status",args:args,revision:reload + (remote.revision["irc:"+site] ?? 0)) { info in
                    targets(info)
                }
                DisclosureGroup("Join a channel or start a chat") {
                    ChoiceButton(kind:"channels",value:$target,site:site,title:"Choose a channel")
                    TextField("#channel or nickname",text:$target).textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder).padding(.vertical,10)
                    if target.hasPrefix("#") || target.hasPrefix("&") {
                        ActionButton(title:"Join channel",icon:"plus",tool:"irc.join",args:["serverId":.string(site),"target":.string(target)],context:[name,target].summaryLine) { _ in reload += 1 }
                            .disabled(!ChatTarget.valid(target) || target.count < 2)
                    } else if remote.tool("irc.history") != nil {
                        JumpLink(title:"Open conversation",icon:"bubble",route:.chat(site,target)).disabled(!ChatTarget.valid(target))
                    }
                }.rowStyle()
            } else {
                EmptyNote(title:"IRC disconnected",icon:"bubble.left",note:"Start IRC if it’s enabled for this server.")
                ActionButton(title:"Start IRC",icon:"play",tool:"irc.start",args:args,context:name) { _ in remote.refresh("servers") }
            }
            ActionButton(title:"Reconnect IRC",icon:"arrow.clockwise",tool:"irc.reconnect",args:args,context:"Restart IRC on "+name+" using the saved settings.",destructive:true) { _ in remote.refresh("servers"); reload += 1 }
        }.refreshable { reload += 1 }
    }
    @ViewBuilder private func targets(_ info:J)->some View {
        let chats = info.conversations.filter {
            (choice == "All" || choice == $0.kind || (choice == "Unread" && $0.unread > 0)) &&
            (query.trimmed.isEmpty || ($0.title+" "+$0.summary).localizedCaseInsensitiveContains(query.trimmed))
        }
        Text([info["currentNick"].text,info["unread"].text+" unread on PC",info["highlights"].text+" highlights"].summaryLine)
            .font(.footnote).foregroundStyle(Color.dim)
        if chats.isEmpty { EmptyNote(title:"No matches",icon:"bubble",note:"Choose All to see every conversation.") }
        ForEach(chats) { chat in
            NavigationLink(value:Route.chat(site,chat.id)) {
                EntryCard(title:chat.title,subtitle:chat.unread > 0 ? "\(chat.unread) unread" : "",tint:chat.unread > 0 ? .signature : .live) {
                    if !chat.summary.isEmpty { Text(chat.summary).lineLimit(2).multilineTextAlignment(.leading) }
                }
            }.buttonStyle(.plain).disabled(remote.tool("irc.history") == nil)
        }
    }
}
