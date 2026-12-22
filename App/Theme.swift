import SwiftUI

// Semantic equivalents of GlDrive/UI/Themes/LightTheme.xaml.
extension Color {
    init(rgb: Int) {
        self.init(.sRGB, red: Double(rgb >> 16 & 255) / 255,
                  green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255)
    }
    private init(_ light:Int,dark:Int) {
        self.init(uiColor:UIColor { UIColor(Color(rgb:$0.userInterfaceStyle == .dark ? dark : light)) })
    }
    static let canvas = Color(0xF3F4F7,dark:0x0E1116), header = Color(0xEEF0F4,dark:0x20262F)
    static let sheet = Color(0xFFFFFF,dark:0x181D25)
    static let edge = Color(0xD5D9E0,dark:0x343C49), line = Color(0xE3E6EB,dark:0x2A313C)
    static let ink = Color(0x16181D,dark:0xEDF0F5), dim = Color(0x596070,dark:0xA3ACBB)
    static let live = Color(0x1565D8,dark:0x6BA6FF), liveTint = Color(0xEAF2FE,dark:0x1B2C47)
    // Solid fills stay dark enough for white text in both appearances.
    static let liveFill = Color(rgb: 0x1565D8)
    static let signature = Color(0x7B1FA2,dark:0xD08BEB), good = Color(0x25743D,dark:0x5CC47D)
    static let meta = Color(0x00695C,dark:0x4DB6AC), groupTag = Color(0x6A1B9A,dark:0xC792E0)
    static let warning = Color(0xA64B00,dark:0xF2A65A), failure = Color(0xB42323,dark:0xFF8A80)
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
        .background(Color.sheet).clipShape(.rect(cornerRadius: 6))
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
