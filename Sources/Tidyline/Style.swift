import SwiftUI

extension Color {
    private static func pair(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
    static let canvas = pair(0xF4F5F0, 0x191E1D)
    static let paper = pair(0xFFFFFF, 0x242A29)
    static let ink = pair(0x192D29, 0xF1F5EE)
    static let muted = pair(0x596961, 0xB4C0B9)
    static let jade = pair(0x036956, 0x83E0C6)
    static let mint = pair(0xDFF4EB, 0x20473F)
    static let hairline = pair(0xDDE3DC, 0x3B4541)
    static let rust = pair(0x9A482E, 0xFFB598)
}

struct MainAction: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 18)
            .frame(height: 40)
            .foregroundStyle(Color.paper)
            .background(Color.jade, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .opacity(enabled ? (configuration.isPressed ? 0.72 : 1) : 0.45)
    }
}

struct Paper<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.paper, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.hairline))
            .shadow(color: .black.opacity(0.035), radius: 3, y: 2)
    }
}

struct Rule: View {
    var body: some View { Rectangle().fill(Color.hairline).frame(height: 1) }
}
