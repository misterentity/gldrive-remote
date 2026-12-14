import AVFoundation
import Speech
import SwiftUI

// Audio callbacks run on framework queues. Keep SwiftUI state on the main actor.
private final class AudioFeed:@unchecked Sendable {
    let request = SFSpeechAudioBufferRecognitionRequest()
    private let lock = NSLock()
    private var ended = false
    func append(_ buffer:AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }
        if !ended { request.append(buffer) }
    }
    func finish() {
        lock.lock(); defer { lock.unlock() }
        if !ended { ended = true; request.endAudio() }
    }
}

@MainActor @Observable final class VoiceAssistant {
    enum Phase:String,CaseIterable { case ready = "Ready", listening = "Listening", thinking = "Checking", speaking = "Speaking" }
    private(set) var phase = Phase.ready { didSet { onPhase?(phase) } }
    private(set) var message = "Ask about downloads, races or free space."
    private(set) var running = false
    @ObservationIgnored var onPhase:((Phase)->Void)?
    @ObservationIgnored private static weak var active:VoiceAssistant?
    @ObservationIgnored private var task:Task<Void,Never>?
    @ObservationIgnored private let synth = AVSpeechSynthesizer()
    @ObservationIgnored private var engine:AVAudioEngine?
    @ObservationIgnored private var feed:AudioFeed?
    @ObservationIgnored private var recognition:SFSpeechRecognitionTask?
    @ObservationIgnored private var interruption:Task<Void,Never>?
    @ObservationIgnored private var ownsAudio = false
    @ObservationIgnored private var token = UUID()

    static var authorized:Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized && AVAudioApplication.shared.recordPermission == .granted
    }
    private func permission() async -> Bool {
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            _ = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning:$0 == .authorized) }
            }
        }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,!Task.isCancelled else { return false }
        if AVAudioApplication.shared.recordPermission == .undetermined {
            _ = await AVAudioApplication.requestRecordPermission()
        }
        return Self.authorized
    }
    func stop() {
        token = UUID()
        task?.cancel()
        task = nil
        interruption?.cancel()
        interruption = nil
        endInput()
        synth.stopSpeaking(at:.immediate)
        releaseAudio()
        running = false
        if Self.active === self { Self.active = nil }
        phase = .ready
    }
    private func releaseAudio() {
        if ownsAudio {
            try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
            ownsAudio = false
        }
    }
    private func endInput() {
        if let engine {
            engine.stop()
            engine.inputNode.removeTap(onBus:0)
            self.engine = nil
        }
        feed?.finish()
        feed = nil
        recognition?.cancel()
        recognition = nil
    }
    private func captureAudio(_ input:Bool) throws {
        let session = AVAudioSession.sharedInstance()
        if input {
            try session.setCategory(.playAndRecord,mode:.default,options:[.allowBluetoothHFP,.defaultToSpeaker,.duckOthers])
        } else {
            try session.setCategory(.playback,mode:.spokenAudio,options:[.duckOthers])
        }
        try session.setActive(true)
        ownsAudio = true
    }
    private func listen() async throws -> VoiceRequest {
        try Task.checkCancellation()
        guard let recognizer = SFSpeechRecognizer(locale:Locale(identifier:"en-US")),
              recognizer.supportsOnDeviceRecognition,recognizer.isAvailable else {
            throw Problem("On-device English recognition is unavailable. Try Siri or check your speech settings.")
        }
        try captureAudio(true)
        let listeningToken = token
        defer { if listeningToken == token { endInput(); releaseAudio() } }
        let input = AVAudioEngine()
        let node = input.inputNode
        let format = node.outputFormat(forBus:0)
        guard format.sampleRate > 0,format.channelCount > 0 else { throw Problem("Microphone unavailable. Check the audio connection.") }
        let pipe = AudioFeed()
        pipe.request.requiresOnDeviceRecognition = true
        pipe.request.shouldReportPartialResults = true
        pipe.request.contextualStrings = ["GlDrive","FXP","races","downloads","storage","confirm"]
        let (stream,continuation) = AsyncStream<(String,Bool)>.makeStream()
        feed = pipe
        node.installTap(onBus:0,bufferSize:1024,format:format,block:Self.audioCallback(pipe))
        engine = input
        recognition = recognizer.recognitionTask(with:pipe.request,resultHandler:Self.speechCallback(continuation))
        input.prepare()
        try input.start()
        phase = .listening
        let deadline = Task {
            try await Task.sleep(for:.seconds(9))
            pipe.finish()
            try await Task.sleep(for:.seconds(2))
            continuation.finish()
        }
        var silence:Task<Void,Error>?
        defer { deadline.cancel(); silence?.cancel(); continuation.finish() }
        for await (words,final) in stream {
            try Task.checkCancellation()
            if final { return VoiceRequest.parse(words) }
            silence?.cancel()
            silence = Task {
                try await Task.sleep(for:.milliseconds(1250))
                pipe.finish()
            }
        }
        throw Problem("I didn’t hear a complete question. Tap to try again.")
    }
    nonisolated private static func audioCallback(_ pipe:AudioFeed)->AVAudioNodeTapBlock {
        { buffer,_ in pipe.append(buffer) }
    }
    nonisolated private static func speechCallback(_ stream:AsyncStream<(String,Bool)>.Continuation)
        -> @Sendable (SFSpeechRecognitionResult?,Error?) -> Void {
        { result,error in
            if let result { stream.yield((result.bestTranscription.formattedString,result.isFinal)) }
            if result?.isFinal == true || error != nil { stream.finish() }
        }
    }
    private func speak(_ words:String) async throws {
        try Task.checkCancellation()
        message = words
        try captureAudio(false)
        let speakingToken = token
        defer { if speakingToken == token { releaseAudio() } }
        phase = .speaking
        let line = AVSpeechUtterance(string:words)
        line.voice = AVSpeechSynthesisVoice(language:"en-US")
        synth.speak(line)
        try await Task.sleep(for:.milliseconds(220))
        while synth.isSpeaking { try await Task.sleep(for:.milliseconds(100)) }
    }
    func start(remote:Remote? = nil,topic:VoiceTopic? = nil,car:Bool = false) {
        guard !running else { return }
        Self.active?.stop()
        Self.active = self
        running = true
        let id = UUID()
        token = id
        phase = .thinking
        interruption = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named:AVAudioSession.interruptionNotification).map({ _ in true }) {
                guard !Task.isCancelled else { break }
                self?.stop()
                break
            }
        }
        task = Task {
            defer { if self.token == id { self.stop() } }
            do {
                guard UserDefaults.standard.bool(forKey:"carDashboard") else {
                    throw Problem("Enable CarPlay & Siri in This iPhone first.")
                }
                let request:VoiceRequest
                if let topic { request = .check(topic) }
                else {
                    if !car { _ = await permission() }
                    try Task.checkCancellation()
                    guard Self.authorized else { throw Problem("Allow Speech Recognition and Microphone in iPhone Settings.") }
                    message = "Ask your question."
                    request = try await listen()
                }
                try Task.checkCancellation()
                phase = .thinking
                switch request {
                case .stop: message = "Canceled."
                case .help: try await speak("Ask about downloads, race progress, free space, alerts or the PC connection.")
                case .unknown,.confirm: try await speak("Try asking how fast are my downloads, or how much space is free?")
                case .check(let question):
                    let answer = await VoiceAnswer.read(question)
                    try await speak(answer)
                case .change(let change):
                    guard !car,let remote else { try await speak("Transfer controls are available on the unlocked iPhone."); return }
                    try await manage(change,on:remote)
                }
            } catch {
                if !Task.isCancelled {
                    message = (error as? Problem)?.errorDescription ?? "Voice unavailable. Check the connection and try again."
                    if car { try? await speak(message) }
                }
            }
        }
    }
    private func manage(_ change:VoiceChange,on remote:Remote) async throws {
        guard let session = remote.voiceSession,remote.tool(change.tool) != nil else {
            try await speak("Enable voice controls on a connected, unlocked iPhone with full access.")
            return
        }
        let result = try await remote.run(change.query,change.filter)
        guard let target = change.uniqueTarget(result) else {
            try await speak("I need exactly one matching \(change.noun). Check the queue on your phone.")
            return
        }
        let pending = PendingVoiceChange(change:change,target:target,session:session,created:.now)
        try await speak("Say confirm to \(change.action) the \(change.noun), or cancel.")
        guard try await listen() == .confirm,remote.voiceSession == session else {
            try await speak("Canceled.")
            return
        }
        phase = .thinking
        let latest = try await remote.run(change.query,change.filter)
        try Task.checkCancellation()
        guard let current = remote.voiceSession,pending.permits(latest,session:current,now:.now),
              UIApplication.shared.applicationState == .active else {
            try await speak("The queue or connection changed. Nothing was sent.")
            return
        }
        do {
            _ = try await remote.run(change.tool,target)
            try await speak("The PC accepted the \(change.action) request.")
        } catch {
            try await speak("I couldn’t verify the change. Check the queue before trying again.")
        }
    }
}
