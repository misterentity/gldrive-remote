import SwiftUI
import UIKit

// The resource is a BGRA glyph atlas followed by character codes. Only
// the current frame needs a full-size pixel buffer.
struct EyeSequence {
    static let columns = 160, rows = 88, count = 100
    static let width = columns * 8, height = rows * 12
    static let start = 8 + 256 * 8 * 12 * 4
    private let data: Data

    init?() {
        guard let url = Bundle.main.url(forResource:"GlDrive",withExtension:"eye"),
              let bytes = try? Data(contentsOf:url,options:.mappedIfSafe),
              bytes.count == Self.start + Self.count * Self.columns * Self.rows,
              bytes.starts(with:"GLEYE001".utf8) else { return nil }
        data = bytes
    }

    func image(_ frame:Int) -> CGImage? {
        guard (0..<Self.count).contains(frame) else { return nil }
        let stride = Self.width * 4
        let offset = Self.start + frame * Self.columns * Self.rows
        var pixels = Data(count:stride * Self.height)
        data.withUnsafeBytes { (source:UnsafeRawBufferPointer) in
            pixels.withUnsafeMutableBytes { (output:UnsafeMutableRawBufferPointer) in
                for y in 0..<Self.rows {
                    for x in 0..<Self.columns {
                        let id = Int(source[offset + y * Self.columns + x])
                        if id == 0 { continue }
                        let tile = 8 + id * 384
                        let dest = y * 12 * stride + x * 32
                        for line in 0..<12 {
                            let bits = source.loadUnaligned(fromByteOffset:tile + line * 32,as:SIMD8<UInt32>.self)
                            output.storeBytes(of:bits,toByteOffset:dest + line * stride,as:SIMD8<UInt32>.self)
                        }
                    }
                }
            }
        }
        guard let provider = CGDataProvider(data:pixels as CFData) else { return nil }
        return CGImage(width:Self.width,height:Self.height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:stride,
                       space:CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo:[.byteOrder32Little,CGBitmapInfo(rawValue:CGImageAlphaInfo.noneSkipFirst.rawValue)],
                       provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
    }
}

struct StartupEye: UIViewRepresentable {
    let finished: () -> Void

    func makeUIView(context:Context) -> Player {
        let player = Player()
        player.finished = finished
        return player
    }
    func updateUIView(_ uiView:Player,context:Context) {}
    static func dismantleUIView(_ uiView:Player,coordinator:()) { uiView.stop() }

    final class Player:UIView {
        var finished:(()->Void)?
        private var clock:CADisplayLink?
        private var start:CFTimeInterval?
        private var previous = -1
        private let frames = EyeSequence()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { stop(); return }
            guard clock == nil else { return }
            isOpaque = true
            backgroundColor = .black
            layer.contentsGravity = .resizeAspect
            layer.minificationFilter = .trilinear
            let timer = CADisplayLink(target:self,selector:#selector(tick(_:)))
            timer.preferredFrameRateRange = CAFrameRateRange(minimum:15,maximum:30,preferred:30)
            timer.add(to:.main,forMode:.common)
            clock = timer
        }

        @objc private func tick(_ timer:CADisplayLink) {
            if start == nil { start = timer.timestamp }
            let n = Int((timer.timestamp - (start ?? timer.timestamp)) * 30 + 0.5)
            guard n != previous else { return }
            guard let image = frames?.image(n) else {
                stop()
                finished?()
                return
            }
            previous = n
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.contents = image
            CATransaction.commit()
        }
        func stop() {
            clock?.invalidate()
            clock = nil
            layer.contents = nil
        }
    }
}
