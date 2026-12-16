import SwiftUI

enum RobotState: Equatable {
    case idle
    case listening
    case thinking
    case speaking
}

/// Объёмный робот-компаньон NERD AI. Нарисован целиком на SwiftUI:
/// градиенты, блики и тени создают ощущение 3D-игрушки, а TimelineView
/// оживляет глаза, уши и «рот» в зависимости от состояния.
struct RobotView: View {
    let state: RobotState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                let scale = min(1.0, geo.size.width / 350.0)
                ZStack {
                    glow(t: t)
                    if state == .listening, !reduceMotion {
                        rings(t: t)
                    }
                    robot(t: t)
                        .scaleEffect(scale)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    // MARK: - Цвета и состояние

    private var glowColor: Color {
        switch state {
        case .idle: return NerdTheme.mint
        case .listening: return NerdTheme.accent
        case .thinking: return NerdTheme.violet
        case .speaking: return NerdTheme.accent
        }
    }

    private var glowStrength: Double {
        switch state {
        case .idle: return 0.2
        case .listening: return 0.5
        case .thinking: return 0.32
        case .speaking: return 0.36
        }
    }

    private var accessibilityText: String {
        switch state {
        case .idle: return "NERD AI отдыхает и ждёт вопроса"
        case .listening: return "NERD AI слушает"
        case .thinking: return "NERD AI думает"
        case .speaking: return "NERD AI говорит"
        }
    }

    // MARK: - Движение

    private func floatOffset(_ t: Double) -> CGFloat {
        guard !reduceMotion else { return 0 }
        let base: Double
        switch state {
        case .listening: base = sin(t * 2.1) * 4
        case .thinking: base = sin(t * 0.9) * 3
        case .speaking: base = sin(t * 3.0) * 4
        case .idle: base = sin(t * 1.25) * 5
        }
        return CGFloat(base)
    }

    private func rotation(_ t: Double) -> Double {
        guard !reduceMotion else { return 0 }
        switch state {
        case .idle: return sin(t * 0.7) * 3
        case .listening: return sin(t * 2.2) * 4
        case .thinking: return -2 + sin(t * 1.5) * 1.5
        case .speaking: return sin(t * 3.0) * 2
        }
    }

    private func headTilt(_ t: Double) -> Double {
        guard !reduceMotion else { return 0 }
        switch state {
        case .idle: return sin(t * 0.8) * 1.2
        case .listening: return sin(t * 3.4) * 2.2
        case .thinking: return -3 + sin(t * 1.6) * 1.2
        case .speaking: return sin(t * 6.0) * 1.8
        }
    }

    private func isBlinking(_ t: Double) -> Bool {
        guard state == .idle else { return false }
        let phase = t.truncatingRemainder(dividingBy: 4.6)
        return phase > 4.43 && phase < 4.56
    }

    // MARK: - Слои робота

    private func glow(t: Double) -> some View {
        let pulse = reduceMotion ? 1.0 : 0.9 + 0.1 * sin(t * 2.2)
        return Circle()
            .fill(
                RadialGradient(
                    colors: [glowColor.opacity(glowStrength * pulse), .clear],
                    center: .center,
                    startRadius: 12,
                    endRadius: 150
                )
            )
            .frame(width: 380, height: 300)
            .blur(radius: 26)
            .offset(y: 6)
    }

    private func rings(t: Double) -> some View {
        ForEach(0..<2, id: \.self) { index in
            let phase = (t * 0.6 + Double(index) * 0.5).truncatingRemainder(dividingBy: 1.0)
            RoundedRectangle(cornerRadius: 82, style: .continuous)
                .stroke(NerdTheme.accent.opacity((1 - phase) * 0.35), lineWidth: 1.2)
                .frame(width: 250, height: 196)
                .scaleEffect(CGFloat(1.0 + phase * 0.26))
                .opacity(1 - phase)
        }
    }

    private func robot(t: Double) -> some View {
        ZStack {
            Ellipse()
                .fill(Color.black.opacity(0.62))
                .frame(width: 190, height: 22)
                .blur(radius: 14)
                .offset(y: 121)
            ear(side: -1, t: t)
            ear(side: 1, t: t)
            head(t: t)
        }
        .frame(width: 350, height: 250)
        .offset(y: floatOffset(t))
        .rotation3DEffect(.degrees(rotation(t)), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
    }

    private func ear(side: CGFloat, t: Double) -> some View {
        let baseAngle: Double = side < 0 ? -9 : 9
        let wiggle: Double
        if reduceMotion {
            wiggle = 0
        } else if state == .speaking {
            wiggle = sin(t * 9 + (side < 0 ? 0 : 1.1)) * 2.5
        } else if state == .listening {
            wiggle = sin(t * 4 + (side < 0 ? 0 : 0.9)) * 1.6
        } else {
            wiggle = 0
        }
        let colors: [Color] = side < 0
            ? [Color(hex: 0xB8D0C5), Color(hex: 0x7B958A), Color(hex: 0x465C52)]
            : [Color(hex: 0xA9C2B7), Color(hex: 0x708A80), Color(hex: 0x3F544B)]
        return Capsule(style: .continuous)
            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 44, height: 74)
            .overlay {
                Capsule(style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.34), .clear], startPoint: .topLeading, endPoint: .center))
                    .padding(6)
                    .blur(radius: 2)
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.5), radius: 10, x: 0, y: 10)
            .rotationEffect(.degrees(baseAngle + wiggle))
            .offset(x: side * 148, y: 4)
    }

    private func head(t: Double) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 66, style: .continuous)
                .fill(Color.black.opacity(0.72))
                .frame(width: 244, height: 190)
                .blur(radius: 18)
                .offset(y: 18)

            RoundedRectangle(cornerRadius: 66, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x849C91), Color(hex: 0x3D5148)], startPoint: .top, endPoint: .bottom))
                .frame(width: 244, height: 190)
                .offset(y: 6)

            RoundedRectangle(cornerRadius: 64, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xC7DAD0), Color(hex: 0x9DB8AC), Color(hex: 0x6C877B), Color(hex: 0x4A6056)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 238, height: 184)
                .overlay {
                    RoundedRectangle(cornerRadius: 64, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.6), Color.white.opacity(0.05), Color.black.opacity(0.32)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.2
                        )
                }
                .overlay {
                    // Верхний блик-«глянец» корпуса
                    RoundedRectangle(cornerRadius: 58, style: .continuous)
                        .fill(LinearGradient(colors: [Color.white.opacity(0.24), .clear], startPoint: .top, endPoint: .bottom))
                        .frame(width: 206, height: 52)
                        .blur(radius: 5)
                        .offset(y: -57)
                }
                .shadow(color: .black.opacity(0.55), radius: 18, x: 0, y: 16)
                .shadow(color: glowColor.opacity(glowStrength * 0.8), radius: 26, x: 0, y: 0)

            screen(t: t)
                .offset(y: -2)
        }
        .rotationEffect(.degrees(headTilt(t)))
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.75), value: state)
    }

    private func screen(t: Double) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 52, style: .continuous)
                .fill(Color.black.opacity(0.4))
                .frame(width: 198, height: 142)
                .blur(radius: 5)

            RoundedRectangle(cornerRadius: 48, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x3C4140), Color(hex: 0x151716), Color(hex: 0x060707)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 188, height: 132)
                .overlay {
                    RoundedRectangle(cornerRadius: 48, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.25), Color.black.opacity(0.85)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.5
                        )
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 44, style: .continuous)
                        .fill(LinearGradient(colors: [Color.white.opacity(0.13), .clear], startPoint: .top, endPoint: .bottom))
                        .frame(width: 176, height: 56)
                        .offset(y: -33)
                        .blur(radius: 3)
                        .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
                }

            face(t: t)
                .frame(width: 188, height: 132)
        }
    }

    private func face(t: Double) -> some View {
        let blink = isBlinking(t)
        let eyeHeight: CGFloat
        switch state {
        case .thinking: eyeHeight = 36
        case .listening: eyeHeight = 46
        case .speaking, .idle: eyeHeight = 42
        }
        let eyeScaleY: CGFloat = blink ? 0.1 : 1.0
        let lookX: CGFloat = state == .thinking ? -7 : 0
        let lookY: CGFloat = state == .thinking ? -8 : (state == .listening ? -6 : -5)

        return ZStack {
            HStack(spacing: 27) {
                eye(height: eyeHeight)
                    .scaleEffect(y: eyeScaleY, anchor: .center)
                eye(height: eyeHeight)
                    .scaleEffect(y: eyeScaleY, anchor: .center)
            }
            .offset(x: lookX, y: lookY)

            mouth(t: t)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.7), value: state)
    }

    private func eye(height: CGFloat) -> some View {
        Capsule(style: .continuous)
            .fill(LinearGradient(colors: [Color.white, Color(hex: 0xEAF1EC)], startPoint: .top, endPoint: .bottom))
            .frame(width: 24, height: height)
            .overlay {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.5))
                    .frame(width: 10, height: height * 0.5)
                    .blur(radius: 5)
                    .offset(y: -height * 0.14)
            }
            .shadow(color: Color.white.opacity(0.35), radius: 9, x: 0, y: 0)
    }

    @ViewBuilder
    private func mouth(t: Double) -> some View {
        if state == .speaking {
            HStack(spacing: 5) {
                ForEach(0..<5, id: \.self) { index in
                    let phase = t * 9.0 + Double(index) * 0.9
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.92))
                        .frame(width: 4, height: CGFloat(5 + 11 * abs(sin(phase))))
                }
            }
            .frame(height: 20)
            .offset(y: 43)
        } else if state == .thinking {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { index in
                    let phase = (t * 2.2 + Double(index) * 0.3).truncatingRemainder(dividingBy: 1.0)
                    Circle()
                        .fill(Color.white.opacity(0.35 + 0.55 * abs(sin(phase * .pi))))
                        .frame(width: 5, height: 5)
                }
            }
            .offset(y: 43)
        } else if state == .listening {
            Capsule(style: .continuous)
                .fill(NerdTheme.accent.opacity(0.95))
                .frame(width: 20, height: 3)
                .offset(y: 44)
        }
    }
}
