import SwiftUI

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

enum NerdTheme {
    static let background = Color(hex: 0x050706)
    static let surface = Color(hex: 0x0F1412)
    static let surfaceHigh = Color(hex: 0x161D1A)
    static let card = Color(hex: 0x101513)
    static let ink = Color(hex: 0xF3F7F4)
    static let muted = Color(hex: 0x93A29B)
    static let faint = Color(hex: 0x5E6D66)
    static let mint = Color(hex: 0xBFD8CC)
    static let accent = Color(hex: 0xC8F36B)
    static let accentDeep = Color(hex: 0x93E04E)
    static let coral = Color(hex: 0xFF8A72)
    static let violet = Color(hex: 0x9D8CFF)
    static let stroke = Color.white.opacity(0.08)
}

struct NerdBackground: View {
    var body: some View {
        ZStack {
            NerdTheme.background
            RadialGradient(
                colors: [NerdTheme.mint.opacity(0.11), .clear],
                center: UnitPoint(x: 0.5, y: 0.36),
                startRadius: 10,
                endRadius: 350
            )
            RadialGradient(
                colors: [NerdTheme.accent.opacity(0.065), .clear],
                center: UnitPoint(x: 0.92, y: 0.04),
                startRadius: 10,
                endRadius: 300
            )
            LinearGradient(
                colors: [.clear, Color.black.opacity(0.42)],
                startPoint: .center,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

extension View {
    func nerdCard(padding: CGFloat = 16, radius: CGFloat = 24) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(NerdTheme.card)
                    .overlay {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(NerdTheme.stroke, lineWidth: 1)
                    }
            }
    }
}

struct NerdSectionTitle: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .tracking(1.7)
            .foregroundStyle(NerdTheme.muted)
            .padding(.leading, 4)
    }
}
