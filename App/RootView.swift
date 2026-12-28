import SwiftUI

struct RootView: View {
    @State private var remote = Remote()
    @Environment(\.scenePhase) var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("introFrequency") private var frequency = IntroFrequency.unlock
    @State private var intro = IntroPlayback.waiting
    @State private var pasted = ""
    @State private var preview = false
    @State private var scanner = false
    @State private var name = "My iPhone"
    @State private var issue = ""
    @State private var forget = false
    private func activate() {
        remote.foreground()
        intro.activate(locked:remote.locked,frequency:frequency,reduceMotion:reduceMotion)
        consumeIntent()
    }
    private func consumeIntent() {
        let route = PendingRoute.take()
        if route != nil { intro = .done }
        if let route,remote.pairing != nil { remote.shortcut = route }
    }
    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            if remote.locked {
                VStack(spacing:20) {
                    Image(systemName:"lock.shield").font(.largeTitle)
                    Button("Unlock GlDrive") { Task { await remote.unlock() } }.buttonStyle(.borderedProminent).tint(Color.liveFill)
                }
            } else if remote.unread {
                unreadPairing
            } else if remote.pairing == nil {
                pairing
            } else if remote.catalog.isEmpty && remote.cache.isEmpty {
                ScrollView {
                    VStack(spacing:18) {
                        brand
                        if remote.status == "Connecting…" || remote.connected { ProgressView() }
                        Text(remote.status).multilineTextAlignment(.center)
                        if let hint = remote.offlineHint { Text(hint).font(.callout).foregroundStyle(Color.dim).multilineTextAlignment(.center) }
                        if remote.status.contains("Tailscale") { LinkView() }
                        Button("Reconnect") { remote.reconnect() }.buttonStyle(.borderedProminent).tint(Color.liveFill)
                        if !remote.connected { AddressHelp().environment(remote) }
                        Button("Forget this PC",role:.destructive) { forget = true }
                    }.padding().frame(maxWidth:530).frame(maxWidth:.infinity)
                }.defaultScrollAnchor(.center,for:.alignment)
            } else { Home().environment(remote) }
            if phase != .active { Color.canvas.ignoresSafeArea().overlay(brand) }
            if intro.visible(active:phase == .active,locked:remote.locked,frequency:frequency,reduceMotion:reduceMotion) && remote.challenges.isEmpty {
                ZStack {
                    Color.black.ignoresSafeArea()
                    StartupEye { intro = .done }
                        .frame(maxWidth:820)
                        .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .onTapGesture { intro = .done }
                .accessibilityElement(children:.ignore)
                .accessibilityLabel("Skip GlDrive intro")
                .accessibilityAddTraits([.isButton,.isModal])
                .accessibilityAction { intro = .done }
                .task {
                    // Failsafe for a display link that never fires.
                    try? await Task.sleep(for:.seconds(4))
                    if !Task.isCancelled { intro = .done }
                }
            }
        }
        .foregroundStyle(Color.ink).tint(Color.live)
        .task { if phase == .active { activate() } }
        .onChange(of:reduceMotion) { if reduceMotion { intro = .done } }
        .onChange(of:phase) { _,next in
            if next == .background { intro = .background; pasted = ""; remote.sleep() }
            if next == .active { activate() }
        }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
            if phase == .active && remote.unread { activate() }
        }
        .onReceive(NotificationCenter.default.publisher(for:.replayGlDriveEye)) { _ in
            if phase == .active && !remote.locked { intro = .replay }
        }
        .onReceive(NotificationCenter.default.publisher(for:.glDriveShortcut)) { _ in consumeIntent() }
        .onReceive(NotificationCenter.default.publisher(for:.openGlDriveAlert)) { event in
            intro = .done
            if remote.pairing != nil,let route = event.object as? String { remote.shortcut = route }
        }
        .onOpenURL { url in
            intro = .done
            if url.scheme == "gldrive",url.host == "open",remote.pairing != nil,
               ["/search","/wishlist","/downloads","/upcoming","/discover","/races","/briefing","/recovery","/storage","/tasks","/alerts","/approvals"].contains(url.path) {
                remote.shortcut = url.path
                return
            }
            guard remote.pairing == nil, !remote.unread, (try? Offer.read(url.absoluteString)) != nil else { return }
            scanner = false
            preview = false
            issue = ""
            pasted = url.absoluteString
        }
        .fullScreenCover(isPresented:$preview) {
            VStack(spacing:0) {
                Button("Exit preview") { preview = false }.padding(8)
                Dashboard()
            }.preferredColorScheme(.light)
        }
        .confirmationDialog("Remove this pairing and its device keys?",isPresented:$forget,titleVisibility:.visible) {
            Button("Forget this PC",role:.destructive) { Task { await remote.unpair() } }
        }
        .alert("Approve on this iPhone",isPresented:Binding(get:{ !remote.challenges.isEmpty },set:{ _ in }),
               presenting:remote.challenges.first) { item in
            Button("Continue") { Task { await remote.decide(item,true) } }
            Button("Deny",role:.cancel) { Task { await remote.decide(item,false) } }
        } message: { item in Text(item.message["description"].text) }
    }
    private var brand: some View {
        HStack(spacing:8) {
            Text(">_").foregroundStyle(Color.signature)
            Text("GLDRIVE")
            Text("Remote").foregroundStyle(Color.dim)
        }.font(.system(.title2,design:.monospaced,weight:.bold))
            .contentShape(Rectangle())
            .onTapGesture { if !remote.locked { intro = .replay } }
            .accessibilityElement(children:.combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Replay the ASCII eye")
    }
    private var unreadPairing: some View {
        VStack(spacing:18) {
            brand
            Text("Your saved pairing could not be read yet.").multilineTextAlignment(.center)
            Text("This can happen right after the iPhone is unlocked. Your pairing is still saved.")
                .font(.callout).foregroundStyle(Color.dim).multilineTextAlignment(.center)
            Button("Try again") { activate() }.buttonStyle(.borderedProminent).tint(Color.liveFill)
            Button("Forget this PC",role:.destructive) { forget = true }
            if let error = remote.lastProblem { Text(error).foregroundStyle(Color.failure).font(.footnote) }
        }.padding().frame(maxWidth:530)
    }
    private var pairing: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                brand.padding(.top,12)
                VStack(alignment:.leading,spacing:10) {
                    Label("PRIVATE CONNECTION",systemImage:"lock.fill").micro().foregroundStyle(Color.consoleDim)
                    Text("Pair with your PC").font(.title2.bold())
                    Text("In GlDrive on Windows, open Settings → Remote, enable access and select Pair a device.")
                        .font(.subheadline).foregroundStyle(Color.consoleText)
                }.padding(18).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.white)
                    .background(Color.console,in:.rect(cornerRadius:8))
                VStack(alignment:.leading,spacing:14) {
                    Text("Device name").micro().foregroundStyle(Color.dim)
                    TextField("My iPhone",text:$name).textFieldStyle(.roundedBorder)
                    Button { scanner = true } label: {
                        Label("Scan pairing code",systemImage:"qrcode.viewfinder").frame(maxWidth:.infinity)
                    }.buttonStyle(.borderedProminent).tint(Color.liveFill).controlSize(.large)
                    HStack {
                        SecureField("Pairing link",text:$pasted).textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled().textInputAutocapitalization(.never)
                        PasteButton(payloadType:String.self) { pasted = $0.first ?? "" }
                    }
                    if let offer = try? Offer.read(pasted) {
                        Text(offer.scope == "full" ? "Full access · includes sensitive actions" : "Limited access · view and operate")
                            .font(.footnote).foregroundStyle(Color.dim)
                    }
                    Button("Pair with PC") {
                        do { try remote.pair(pasted,name); pasted = ""; issue = "" }
                        catch { issue = error.localizedDescription }
                    }.buttonStyle(.borderedProminent).tint(Color.liveFill).disabled(pasted.isEmpty || name.isEmpty)
                    if !issue.isEmpty { Text(issue).foregroundStyle(Color.failure).font(.footnote) }
                    if let error = remote.lastProblem { Text(error).foregroundStyle(Color.failure) }
                }.padding(14).panel("Pairing")
                Button("Explore with sample data") { preview = true }.frame(maxWidth:.infinity)
                    .font(.subheadline.weight(.semibold))
            }.padding(18).frame(maxWidth:550)
        }.sheet(isPresented:$scanner) {
            NavigationStack {
                PairingScanner { text in pasted = text; issue = ""; scanner = false }
                    .navigationTitle("Scan desktop QR").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("Cancel") { scanner = false } }
            }
        }
    }
}
struct LinkView: View {
    var body: some View { SwiftUI.Link("Open Tailscale",destination:URL(string:"tailscale://")!) }
}
