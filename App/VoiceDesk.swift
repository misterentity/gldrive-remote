import SwiftUI
import AVFoundation
import Speech

struct VoiceDesk:View {
    @Environment(Remote.self) private var remote
    @Environment(\.scenePhase) private var phase
    @State private var voice = VoiceAssistant()
    @AppStorage("carDashboard") private var dashboard = false
    @AppStorage("voiceControls") private var controls = false
    @Environment(\.openURL) private var openURL
    let questions:[(VoiceTopic,String,String)] = [
        (.overview,"Overview","square.grid.2x2"),(.downloads,"Downloads","arrow.down.circle"),
        (.races,"Races","arrow.left.arrow.right"),(.storage,"Storage","externaldrive"),
        (.alerts,"Alerts","bell"),(.connection,"PC connection","desktopcomputer")
    ]
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                VStack(spacing:12) {
                    Button {
                        if voice.running { voice.stop() } else { voice.start(remote:remote) }
                    } label: {
                        Image(systemName:voice.running ? "stop.fill" : "mic.fill")
                            .font(.system(size:32,weight:.medium)).frame(width:78,height:78)
                            .foregroundStyle(.white).background(voice.running ? Color.red : Color.live,in:.circle)
                    }.buttonStyle(.plain).accessibilityLabel(voice.running ? "Stop" : "Ask GlDrive").disabled(!dashboard && !voice.running)
                    Text(voice.running ? voice.phase.rawValue : "Ask GlDrive").font(.title2.bold())
                    Text(dashboard ? voice.message : "Enable CarPlay & Siri in This iPhone to get started.")
                        .font(.subheadline).foregroundStyle(Color.dim).multilineTextAlignment(.center)
                    if SFSpeechRecognizer.authorizationStatus() == .denied || AVAudioApplication.shared.recordPermission == .denied {
                        Button("Open iPhone Settings") { if let url = URL(string:UIApplication.openSettingsURLString) { openURL(url) } }
                    }
                }.padding(.vertical,10).frame(maxWidth:.infinity).rowStyle()
                Text("Hear an update").font(.headline)
                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:9) {
                    ForEach(questions,id:\.0) { topic,title,icon in
                        Button { voice.start(topic:topic) } label: {
                            HStack(spacing:8) {
                                Image(systemName:icon).foregroundStyle(Color.live)
                                Text(title).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                                Spacer(minLength:0)
                            }.rowStyle()
                        }.buttonStyle(.plain).disabled(!dashboard || voice.running)
                    }
                }
                Toggle("Voice controls on iPhone",isOn:$controls)
                    .disabled(!controls && (!remote.connected || remote.limited || !dashboard)).rowStyle()
                VStack(alignment:.leading,spacing:8) {
                    Text("Try “Pause the race” or “Resume my download”. Only one eligible transfer can match. Say “Confirm” within 30 seconds. Requires full access and an unlocked, connected app.")
                    Text("English speech is processed on this iPhone. No recordings or transcripts are saved. Tap a topic to listen without using the microphone.")
                }.font(.footnote).foregroundStyle(Color.dim)
            }.insetStack()
        }.workspace("Voice assistant")
        .onDisappear { voice.stop() }
        .onChange(of:phase) { _,value in if value == .background { voice.stop() } }
        .onChange(of:dashboard) { _,value in if !value { voice.stop() } }
        .onChange(of:controls) { _,_ in voice.stop() }
    }
}
