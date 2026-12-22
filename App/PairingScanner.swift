import AVFoundation
import SwiftUI

struct PairingScanner: View {
    let onRead: (String) -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    @State private var state = StateOfCamera.checking
    @State private var attempt = 0

    private enum StateOfCamera { case checking, denied, restricted, starting, live, failed }

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            if phase == .active && (state == .starting || state == .live) {
                CameraPreview { event in
                    switch event {
                    case .live: state = .live
                    case .failed: state = .failed
                    case .code(let value): onRead(value)
                    }
                }
                .id(attempt)
            }
            if phase != .active || state == .checking || state == .starting {
                Color.canvas.overlay { ProgressView("Starting camera…") }
            } else if state == .live {
                VStack {
                    Spacer()
                    Text("Point your camera at the QR code in GlDrive on your PC.")
                        .font(.callout.weight(.medium)).foregroundStyle(.white)
                        .multilineTextAlignment(.center).padding()
                        .background(.black.opacity(0.72), in: .rect(cornerRadius: 12))
                }.padding()
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "camera.fill").font(.largeTitle).foregroundStyle(Color.live)
                    Text(state == .denied ? "Allow camera access" : "Camera unavailable").font(.title2.bold())
                    if state == .denied {
                        Text("Open Settings and enable Camera for GlDrive Remote, then return here.")
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }.buttonStyle(.borderedProminent).tint(Color.liveFill)
                    } else if state == .restricted {
                        Text("Camera access is restricted on this iPhone.")
                    } else {
                        Text("Close any other app using the camera and try again.")
                        Button("Try again") { attempt += 1 }.buttonStyle(.borderedProminent).tint(Color.liveFill)
                    }
                    Text("You can also scan the code with the iPhone Camera app or paste the pairing link.")
                        .foregroundStyle(Color.dim).font(.footnote)
                    Button("Return to pairing") { dismiss() }
                }.multilineTextAlignment(.center).padding(24)
            }
        }
        .task(id: attempt) { await prepare() }
        .onChange(of: phase) { _, next in
            state = .checking
            if next == .active { attempt += 1 }
        }
    }

    private func prepare() async {
        guard phase == .active else { return }
        state = .checking
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .video)
        }
        guard !Task.isCancelled, phase == .active else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: state = .starting
        case .denied: state = .denied
        case .restricted: state = .restricted
        default: state = .failed
        }
    }
}

private enum ScanEvent: Sendable { case live, failed, code(String) }

private struct CameraPreview: UIViewControllerRepresentable {
    let report: @MainActor (ScanEvent) -> Void
    func makeUIViewController(context: Context) -> CameraController {
        let controller = CameraController()
        controller.report = report
        return controller
    }
    func updateUIViewController(_ controller: CameraController, context: Context) {}
    static func dismantleUIViewController(_ controller: CameraController, coordinator: ()) {
        controller.stop()
    }
}

private final class CameraController: UIViewController {
    var report: ((ScanEvent) -> Void)?
    private let capture = QRSession()
    private lazy var preview = AVCaptureVideoPreviewLayer(session: capture.session)
    private var monitor: Task<Void, Never>?
    private var active = false

    override func viewDidLoad() {
        super.viewDidLoad()
        preview.videoGravity = .resizeAspectFill
        view.layer.addSublayer(preview)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview.frame = view.bounds
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !active else { return }
        active = true
        capture.start { [weak self] event in self?.finish(event) }
        monitor = Task { [weak self] in
            var waiting = 0
            var visible = false
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                guard let self, self.active else { return }
                if self.preview.isPreviewing {
                    if !visible { self.report?(.live); visible = true }
                    waiting = 0
                } else {
                    waiting += 1
                    if waiting >= 24 { self.finish(.failed); return }
                }
            }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        stop()
    }

    private func finish(_ event: ScanEvent) {
        guard active else { return }
        stop()
        report?(event)
    }

    func stop() {
        guard active else { return }
        active = false
        monitor?.cancel()
        monitor = nil
        capture.stop()
    }
}

// Attach the preview on the main thread before starting. All capture configuration,
// delegate callbacks, and blocking start/stop operations share one serial queue.
private final class QRSession: NSObject, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private static let queue = DispatchQueue(label: "org.gldrive.remote.qr")
    private var callback: (@MainActor @Sendable (ScanEvent) -> Void)?

    func start(_ callback: @escaping @MainActor @Sendable (ScanEvent) -> Void) {
        Self.queue.async { [self] in
            self.callback = callback
            guard !session.inputs.isEmpty || configure() else { deliver(.failed); return }
            session.startRunning()
            if !session.isRunning { deliver(.failed) }
        }
    }

    private func configure() -> Bool {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.high) { session.sessionPreset = .high }
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return false }
        session.addOutput(output)
        guard output.availableMetadataObjectTypes.contains(.qr) else { return false }
        output.setMetadataObjectsDelegate(self, queue: Self.queue)
        output.metadataObjectTypes = [.qr]
        return true
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        for case let item as AVMetadataMachineReadableCodeObject in objects {
            guard let text = item.stringValue, (try? Offer.read(text)) != nil else { continue }
            deliver(.code(text))
            return
        }
    }

    private func deliver(_ event: ScanEvent) {
        guard let callback else { return }
        self.callback = nil
        Task { @MainActor in callback(event) }
    }

    func stop() {
        Self.queue.async { [self] in
            callback = nil
            if session.isRunning { session.stopRunning() }
        }
    }
}
