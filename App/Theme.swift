import SwiftUI

// Semantic equivalents of GlDrive/UI/Themes/LightTheme.xaml.
extension Color {
    init(rgb: Int) {
        self.init(.sRGB, red: Double(rgb >> 16 & 255) / 255,
                  green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
    static let canvas = Color(rgb: 0xF3F4F7), header = Color(rgb: 0xEEF0F4)
    static let edge = Color(rgb: 0xD5D9E0), line = Color(rgb: 0xE3E6EB)
    static let ink = Color(rgb: 0x16181D), dim = Color(rgb: 0x596070)
    static let live = Color(rgb: 0x1565D8), liveTint = Color(rgb: 0xEAF2FE)
    static let signature = Color(rgb: 0x7B1FA2), good = Color(rgb: 0x25743D)
    static let meta = Color(rgb: 0x00695C), groupTag = Color(rgb: 0x6A1B9A)
    static let warning = Color(rgb: 0xA64B00), failure = Color(rgb: 0xB42323)
    static let console = Color(rgb: 0x0F141D), tile = Color(rgb: 0x182030)
    static let consoleEdge = Color(rgb: 0x2B3649), consoleDim = Color(rgb: 0x93A0B5)
    static let consoleText = Color(rgb: 0xF3F6FB)
    static let lampOK = Color(rgb: 0x1FB45A), lampLive = Color(rgb: 0x2F80FF)
    static let lampWarning = Color(rgb: 0xF59E0B), lampOff = Color(rgb: 0xCDD2DB)
}

extension View {
    func micro() -> some View {
        self.font(.caption2.weight(.semibold)).textCase(.uppercase)
    }
    func panel(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(.caption.weight(.semibold)).textCase(.uppercase)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading).background(Color.header)
            Divider()
            self
        }
        .background(.white).clipShape(.rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.edge))
    }
}

struct Meter: View {
    let fraction: Double
    let tint: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Color.line
                tint.frame(width: g.size.width * min(1, max(0, fraction)))
            }
        }.frame(height: 5).accessibilityHidden(true)
    }
}
