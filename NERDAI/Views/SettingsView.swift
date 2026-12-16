import SwiftUI
import AVFoundation
import UIKit
import Foundation

struct SettingsView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var brain: LocalBrain
    @EnvironmentObject private var network: NetworkMonitor
    @Environment(\.dismiss) private var dismiss

    @State private var voices: [AVSpeechSynthesisVoice] = []
    @State private var showClearConfirm = false

    var body: some View {
        NavigationStack {
            ZStack {
                NerdBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        brainSection
                        cloudSection
                        voiceSection
                        dataSection
                        aboutSection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 44)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(NerdTheme.accent)
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            voices = VoiceManager.russianVoices()
        }
        .confirmationDialog(
            "Очистить историю чата?",
            isPresented: $showClearConfirm,
            titleVisibility: .visible
        ) {
            Button("Очистить чат", role: .destructive) {
                app.clearChat()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Сообщения исчезнут, но PDF, настройки и API-ключ останутся.")
        }
    }

    // MARK: - Мозг

    private var brainSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            NerdSectionTitle(text: "Мозг")
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 6) {
                    ForEach(BrainMode.allCases) { mode in
                        modeButton(mode)
                    }
                }

                Text(modeHint)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(NerdTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)

                Divider().overlay(NerdTheme.stroke)

                HStack(alignment: .center, spacing: 9) {
                    Circle()
                        .fill(brainColor)
                        .frame(width: 8, height: 8)
                        .shadow(color: brainColor.opacity(0.6), radius: 4)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(brain.modelName) · встроенный мозг")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(NerdTheme.ink)
                        Text(brainStatusText)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(NerdTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if case .loading = brain.state {
                        ProgressView()
                            .tint(NerdTheme.accent)
                            .controlSize(.small)
                    }
                }

                Text("Работает без интернета, ключей и облака. PDF, голос и история тоже остаются на iPhone.")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(NerdTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .nerdCard()
        }
    }

    private func modeButton(_ mode: BrainMode) -> some View {
        let selected = app.settings.mode == mode
        return Button {
            app.settings.mode = mode
        } label: {
            Text(mode.title)
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundStyle(selected ? NerdTheme.background : NerdTheme.ink.opacity(0.85))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(selected ? NerdTheme.accent : NerdTheme.surfaceHigh)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(NerdTheme.stroke, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private var modeHint: String {
        switch app.settings.mode {
        case .auto:
            if app.hasCloudKey {
                return "Сначала пробуем облако. Нет сети или ключ не сработал — отвечает локальный Qwen3."
            }
            return "Без ключа отвечает локальный Qwen3. Добавь API-ключ ниже, чтобы «Авто» подключало облако."
        case .localOnly:
            return "Только встроенный Qwen3 0.6B. Ничего не уходит в интернет — работает даже в самолёте."
        case .cloudOnly:
            return "Только выбранный облачный API. Нужны интернет и ключ; при ошибке NERD честно скажет, что не смог."
        }
    }

    private var brainColor: Color {
        switch brain.state {
        case .ready: return NerdTheme.accent
        case .loading: return NerdTheme.muted
        case .failed: return NerdTheme.coral
        case .idle: return NerdTheme.faint
        }
    }

    private var brainStatusText: String {
        switch brain.state {
        case .ready: return "готова — можно общаться в самолёте"
        case .loading: return "загружается в память…"
        case .failed(let message): return message
        case .idle: return "загрузится при первом запуске"
        }
    }

    // MARK: - Облако

    private var cloudSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            NerdSectionTitle(text: "Облачный мозг")
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Провайдер")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(NerdTheme.ink)
                        Text("API, совместимый с OpenAI")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(NerdTheme.muted)
                    }
                    Spacer(minLength: 8)
                    Menu {
                        ForEach(CloudProvider.allCases) { provider in
                            Button(provider.title) {
                                app.selectProvider(provider)
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(app.settings.provider.title)
                                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(NerdTheme.ink)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(NerdTheme.surfaceHigh))
                        .overlay(Capsule().strokeBorder(NerdTheme.stroke, lineWidth: 1))
                    }
                }

                labeledTextField(
                    title: "Base URL",
                    placeholder: "https://api.example.com/v1",
                    text: $app.settings.cloudBaseURL,
                    keyboard: .URL
                )

                labeledTextField(
                    title: "Модель",
                    placeholder: "название модели",
                    text: $app.settings.cloudModel,
                    keyboard: .default
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text("API-ключ")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(NerdTheme.muted)
                    SecureField("sk-…", text: $app.apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .foregroundStyle(NerdTheme.ink)
                        .tint(NerdTheme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(NerdTheme.surfaceHigh))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(NerdTheme.stroke, lineWidth: 1))
                    Text("Ключ хранится только в Keychain на этом iPhone и отправляется лишь выбранному API.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(NerdTheme.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    app.testCloudConnection()
                } label: {
                    HStack(spacing: 7) {
                        if case .testing = app.connectionTest {
                            ProgressView()
                                .tint(NerdTheme.background)
                                .controlSize(.small)
                        } else {
                            Image(systemName: "bolt.horizontal.circle.fill")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        Text("Проверить подключение")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(NerdTheme.background)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(NerdTheme.accent))
                }
                .buttonStyle(.plain)
                .disabled(isTestingConnection)
                .opacity(isTestingConnection ? 0.7 : 1)

                connectionResultView
            }
            .nerdCard()
        }
    }

    private var isTestingConnection: Bool {
        if case .testing = app.connectionTest { return true }
        return false
    }

    @ViewBuilder
    private var connectionResultView: some View {
        switch app.connectionTest {
        case .idle:
            EmptyView()
        case .testing:
            Text("Стучусь в облако…")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(NerdTheme.muted)
        case .success(let message):
            Label(message, systemImage: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(NerdTheme.accent)
                .fixedSize(horizontal: false, vertical: true)
        case .failure(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(NerdTheme.coral)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func labeledTextField(
        title: String,
        placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(NerdTheme.muted)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(keyboard)
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundStyle(NerdTheme.ink)
                .tint(NerdTheme.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(NerdTheme.surfaceHigh))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(NerdTheme.stroke, lineWidth: 1))
        }
    }

    // MARK: - Голос

    private var voiceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            NerdSectionTitle(text: "Голос")
            VStack(alignment: .leading, spacing: 15) {
                toggleRow(
                    "Озвучивать ответы",
                    subtitle: "Живой голос вместо переписки",
                    isOn: $app.settings.speechEnabled
                )

                toggleRow(
                    "Слушать после ответа",
                    subtitle: "Микрофон включится сам, когда NERD договорит",
                    isOn: $app.settings.autoListen
                )
                .disabled(!app.settings.speechEnabled)
                .opacity(app.settings.speechEnabled ? 1 : 0.5)

                Divider().overlay(NerdTheme.stroke)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Скорость голоса")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(NerdTheme.ink)
                        Spacer()
                        Text(rateLabel)
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .foregroundStyle(NerdTheme.accent)
                    }
                    Slider(value: $app.settings.speechRate, in: 0.36...0.62, step: 0.01)
                        .tint(NerdTheme.accent)
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text("Голос")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(NerdTheme.muted)
                    Menu {
                        Button("Авто (лучший доступный)") {
                            app.settings.voiceIdentifier = ""
                        }
                        ForEach(voices, id: \.identifier) { voice in
                            Button(VoiceManager.voiceDisplayName(voice)) {
                                app.settings.voiceIdentifier = voice.identifier
                            }
                        }
                    } label: {
                        HStack {
                            Text(selectedVoiceLabel)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(NerdTheme.ink)
                                .lineLimit(1)
                            Spacer(minLength: 6)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(NerdTheme.muted)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(NerdTheme.surfaceHigh))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(NerdTheme.stroke, lineWidth: 1))
                    }
                    Text("Для самого естественного звучания скачай расширенный русский голос: Настройки iPhone → Универсальный доступ → Устная речь → Голоса → Русский. NERD сам выберет лучший из установленных.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(NerdTheme.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .nerdCard()
        }
    }

    private func toggleRow(_ title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(NerdTheme.ink)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(NerdTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(NerdTheme.accent)
    }

    private var rateLabel: String {
        switch app.settings.speechRate {
        case ..<0.42: return "Медленно"
        case ..<0.52: return "Обычно"
        default: return "Быстро"
        }
    }

    private var selectedVoiceLabel: String {
        if app.settings.voiceIdentifier.isEmpty {
            if let best = voices.first {
                return "Авто · \(best.name)"
            }
            return "Авто (лучший доступный)"
        }
        if let voice = voices.first(where: { $0.identifier == app.settings.voiceIdentifier }) {
            return VoiceManager.voiceDisplayName(voice)
        }
        return "Выбранный голос"
    }

    // MARK: - Данные

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            NerdSectionTitle(text: "Данные")
            VStack(alignment: .leading, spacing: 12) {
                Text("В истории \(app.messages.count) сообщений, в библиотеке \(app.books.count) PDF.")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(NerdTheme.muted)
                Button {
                    showClearConfirm = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Очистить историю чата")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(NerdTheme.coral)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(NerdTheme.coral.opacity(0.09)))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(NerdTheme.coral.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .nerdCard()
        }
    }

    // MARK: - О приложении

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            NerdSectionTitle(text: "О приложении")
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("NERD AI")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(NerdTheme.ink)
                    Spacer()
                    Text("версия \(appVersion)")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(NerdTheme.muted)
                }
                Text("Офлайн-мозг: Qwen3 0.6B (Apache 2.0), llama.cpp / LLM.swift. PDF: PDFKit + Vision OCR. Голос: Speech framework и AVSpeechSynthesizer.\n\nPDF, история и голос обрабатываются на iPhone. В онлайн-режиме вопрос и найденные фрагменты PDF уходят только выбранному тобой API.")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(NerdTheme.muted)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                Link(destination: URL(string: "https://github.com/vsssa7410-sketch/nerd-ai")!) {
                    HStack(spacing: 6) {
                        Image(systemName: "link")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Исходный код и новые сборки")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(NerdTheme.accent)
                }
            }
            .nerdCard()
        }
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
