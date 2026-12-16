import SwiftUI
import UniformTypeIdentifiers
import Foundation

struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var voice: VoiceManager
    @EnvironmentObject private var brain: LocalBrain
    @EnvironmentObject private var network: NetworkMonitor

    @State private var showSettings = false
    @State private var showLibrary = false
    @State private var showImporter = false
    @FocusState private var inputFocused: Bool

    private var robotState: RobotState {
        if voice.isListening { return .listening }
        if app.isThinking { return .thinking }
        if voice.isSpeaking { return .speaking }
        return .idle
    }

    var body: some View {
        ZStack {
            NerdBackground()

            GeometryReader { geometry in
                VStack(spacing: 0) {
                    TopBar(showSettings: $showSettings)
                        .padding(.horizontal, 20)
                        .padding(.top, 4)

                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 0) {
                                if app.messages.isEmpty {
                                    HeroTitle()
                                        .padding(.top, 12)
                                    RobotView(state: robotState)
                                        .frame(width: 350, height: 250)
                                        .padding(.top, 4)
                                    EmptyHints { suggestion in
                                        inputFocused = false
                                        app.send(suggestion)
                                    }
                                    .padding(.top, 2)
                                } else {
                                    RobotView(state: robotState)
                                        .frame(width: 350, height: 250)
                                        .scaleEffect(0.6)
                                        .frame(height: 150)
                                    ChatList(isThinking: app.isThinking)
                                        .padding(.top, 2)
                                }
                                Color.clear
                                    .frame(height: 10)
                                    .id("bottom")
                            }
                            .padding(.horizontal, 20)
                            .frame(maxWidth: .infinity)
                        }
                        .scrollDismissesKeyboard(.interactively)
                        .onChange(of: app.messages.count) { _, _ in
                            scrollToBottom(proxy)
                        }
                        .onChange(of: app.isThinking) { _, thinking in
                            if thinking { scrollToBottom(proxy) }
                        }
                    }

                    ComposerView(
                        showImporter: $showImporter,
                        showLibrary: $showLibrary,
                        inputFocused: $inputFocused
                    )
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
                    .padding(.bottom, 6)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }

            if app.isImportingPDF {
                ImportOverlay(text: app.importStatus.isEmpty ? "Разбираю PDF…" : app.importStatus)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showLibrary) {
            LibraryView()
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { app.importPDF(from: url) }
            case .failure(let error):
                app.presentBanner("Не удалось открыть файл: \(error.localizedDescription)")
            }
        }
        .overlay(alignment: .top) {
            if let text = app.banner ?? voice.errorText {
                BannerView(text: text, icon: app.banner != nil ? "info.circle.fill" : "mic.slash.fill")
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.86), value: app.banner)
        .animation(.spring(response: 0.4, dampingFraction: 0.86), value: voice.errorText)
        .task {
            await app.bootstrap()
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.25)) {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }
}

// MARK: - Верхняя панель

private struct TopBar: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var brain: LocalBrain
    @EnvironmentObject private var network: NetworkMonitor
    @Binding var showSettings: Bool

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [NerdTheme.accent, NerdTheme.mint],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 22, height: 22)
                    Circle()
                        .fill(NerdTheme.background)
                        .frame(width: 8, height: 8)
                }
                Text("NERD")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(NerdTheme.ink)
                Text("AI")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(NerdTheme.accent)
            }

            Spacer(minLength: 4)

            StatusPill(
                mode: app.settings.mode,
                isOnline: network.isOnline,
                hasKey: app.hasCloudKey,
                brainReady: brain.isReady
            )

            Button {
                showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(NerdTheme.ink)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(NerdTheme.surface))
                    .overlay(Circle().strokeBorder(NerdTheme.stroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Настройки")
        }
        .frame(height: 48)
    }
}

private struct StatusPill: View {
    let mode: BrainMode
    let isOnline: Bool
    let hasKey: Bool
    let brainReady: Bool

    private var status: (text: String, color: Color) {
        switch mode {
        case .cloudOnly:
            return ("ОНЛАЙН", NerdTheme.accent)
        case .localOnly:
            return brainReady ? ("ЛОКАЛЬНО", NerdTheme.accent) : ("ЗАГРУЗКА", NerdTheme.muted)
        case .auto:
            if isOnline, hasKey {
                return ("ОНЛАЙН", NerdTheme.accent)
            }
            if !isOnline {
                return ("ОФЛАЙН", NerdTheme.mint)
            }
            return brainReady ? ("ЛОКАЛЬНО", NerdTheme.accent) : ("ЗАГРУЗКА", NerdTheme.muted)
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(status.color)
                .frame(width: 6, height: 6)
                .shadow(color: status.color.opacity(0.7), radius: 4)
            Text(status.text)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(NerdTheme.muted)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Capsule().fill(NerdTheme.surface.opacity(0.9)))
        .overlay(Capsule().strokeBorder(NerdTheme.stroke, lineWidth: 1))
    }
}

// MARK: - Заглавный экран

private struct HeroTitle: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("NERD AI")
                .font(.system(size: 58, weight: .heavy, design: .rounded))
                .foregroundStyle(NerdTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("КАРМАННЫЙ УМНИК С ЧУВСТВОМ ЮМОРА")
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .tracking(2.1)
                .foregroundStyle(NerdTheme.muted)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
    }
}

private struct FeaturePill: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(NerdTheme.accent)
            Text(text)
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .foregroundStyle(NerdTheme.ink.opacity(0.88))
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(Capsule().fill(NerdTheme.surfaceHigh.opacity(0.85)))
        .overlay(Capsule().strokeBorder(NerdTheme.stroke, lineWidth: 1))
    }
}

private struct EmptyHints: View {
    let onPick: (String) -> Void
    private let suggestions = ["Расскажи анекдот", "Что ты умеешь?", "Который час?"]

    var body: some View {
        VStack(spacing: 13) {
            HStack(spacing: 8) {
                FeaturePill(icon: "waveform", text: "Голос")
                FeaturePill(icon: "doc.text.fill", text: "PDF-экзамен")
                FeaturePill(icon: "bolt.fill", text: "Офлайн")
            }

            Text("Нажми на микрофон и спроси что угодно — или начни с идеи:")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(NerdTheme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)

            HStack(spacing: 7) {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button {
                        onPick(suggestion)
                    } label: {
                        Text(suggestion)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(NerdTheme.ink.opacity(0.9))
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(NerdTheme.surface))
                            .overlay(Capsule().strokeBorder(NerdTheme.stroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            Text("01 · Byte    ·    офлайн-мозг Qwen3")
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(NerdTheme.faint)
                .padding(.top, 2)
        }
    }
}

// MARK: - Чат

private struct ChatList: View {
    @EnvironmentObject private var app: AppModel
    let isThinking: Bool

    var body: some View {
        LazyVStack(spacing: 12) {
            ForEach(app.messages) { message in
                MessageRow(message: message)
            }
            if isThinking {
                TypingIndicator()
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct MiniAvatar: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(NerdTheme.surfaceHigh)
                .overlay(Circle().strokeBorder(NerdTheme.stroke, lineWidth: 1))
            HStack(spacing: 4) {
                Capsule().fill(NerdTheme.ink).frame(width: 4, height: 8)
                Capsule().fill(NerdTheme.ink).frame(width: 4, height: 8)
            }
        }
        .frame(width: 30, height: 30)
    }
}

private struct MessageRow: View {
    let message: ChatMessage

    var body: some View {
        if message.role == .user {
            HStack(alignment: .top) {
                Spacer(minLength: 54)
                Text(message.text)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(NerdTheme.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(NerdTheme.accent.opacity(0.14))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(NerdTheme.accent.opacity(0.22), lineWidth: 1)
                    )
                    .textSelection(.enabled)
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                MiniAvatar()
                VStack(alignment: .leading, spacing: 6) {
                    Text(bodyText)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(message.isError ? NerdTheme.coral.opacity(0.95) : NerdTheme.ink)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    if let source = message.source, !source.isEmpty {
                        HStack(spacing: 5) {
                            Image(systemName: sourceIcon(source))
                                .font(.system(size: 9, weight: .semibold))
                            Text(source.uppercased())
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .tracking(1.05)
                                .lineLimit(1)
                        }
                        .foregroundStyle(NerdTheme.faint)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(message.isError ? Color(hex: 0x21120F) : NerdTheme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(
                            message.isError ? NerdTheme.coral.opacity(0.25) : NerdTheme.stroke,
                            lineWidth: 1
                        )
                )
            }
        }
    }

    private var bodyText: AttributedString {
        guard !message.text.contains("_____"), !message.isError else {
            return AttributedString(message.text)
        }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let parsed = try? AttributedString(markdown: message.text, options: options) {
            return parsed
        }
        return AttributedString(message.text)
    }

    private func sourceIcon(_ source: String) -> String {
        let lower = source.lowercased()
        if lower.contains("экзамен") || lower.contains("pdf") { return "doc.text.fill" }
        if lower.contains("ошибк") { return "exclamationmark.triangle.fill" }
        if lower.contains("онлайн") { return "cloud.fill" }
        if lower.contains("офлайн") { return "bolt.fill" }
        return "sparkles"
    }
}

private struct TypingIndicator: View {
    @State private var animating = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            MiniAvatar()
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(NerdTheme.muted)
                        .frame(width: 7, height: 7)
                        .opacity(animating ? 1 : 0.3)
                        .animation(
                            .easeInOut(duration: 0.7)
                                .repeatForever(autoreverses: true)
                                .delay(Double(index) * 0.18),
                            value: animating
                        )
                }
                Text("NERD думает…")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(NerdTheme.muted)
                    .padding(.leading, 4)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(NerdTheme.surface))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(NerdTheme.stroke, lineWidth: 1))
            Spacer(minLength: 40)
        }
        .onAppear { animating = true }
        .accessibilityLabel("NERD AI думает")
    }
}

// MARK: - Всплывающие элементы

private struct BannerView: View {
    let text: String
    let icon: String

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(NerdTheme.accent)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(NerdTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(NerdTheme.surfaceHigh.opacity(0.98))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .strokeBorder(NerdTheme.stroke, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 16, x: 0, y: 7)
    }
}

private struct ImportOverlay: View {
    let text: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.58).ignoresSafeArea()
            VStack(spacing: 13) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(NerdTheme.accent)
                    .scaleEffect(1.25)
                Text(text)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(NerdTheme.ink)
                Text("Текст распознаётся прямо на устройстве")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(NerdTheme.muted)
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(NerdTheme.surfaceHigh)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(NerdTheme.stroke, lineWidth: 1)
            )
        }
    }
}
