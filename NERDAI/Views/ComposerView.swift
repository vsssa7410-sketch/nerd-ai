import SwiftUI
import Foundation

struct ComposerView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var voice: VoiceManager
    @Binding var showImporter: Bool
    @Binding var showLibrary: Bool
    var inputFocused: FocusState<Bool>.Binding

    var body: some View {
        VStack(spacing: 8) {
            if let book = app.activeBook {
                documentBar(book)
            }
            if voice.isListening {
                ListeningStrip()
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            inputRow
        }
        .animation(.easeInOut(duration: 0.22), value: voice.isListening)
    }

    // MARK: - Документ

    private func documentBar(_ book: PDFBook) -> some View {
        HStack(spacing: 8) {
            Button {
                inputFocused.wrappedValue = false
                showLibrary = true
            } label: {
                HStack(spacing: 9) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(NerdTheme.accent.opacity(0.13))
                            .frame(width: 30, height: 30)
                        Image(systemName: "doc.text.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(NerdTheme.accent)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(book.title)
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(NerdTheme.ink)
                            .lineLimit(1)
                        Text(app.isQuizActive ? "Экзамен · вопрос \(app.quizNumber)" : "PDF · \(book.pageCount) стр.")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(app.isQuizActive ? NerdTheme.accent : NerdTheme.muted)
                    }
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(NerdTheme.faint)
                }
                .padding(.leading, 8)
                .padding(.trailing, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(NerdTheme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(NerdTheme.stroke, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Открыть список PDF")

            Spacer(minLength: 0)

            Button {
                inputFocused.wrappedValue = false
                app.toggleQuiz()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: app.isQuizActive ? "xmark" : "graduationcap.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(app.isQuizActive ? "Завершить" : "Экзамен")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                }
                .foregroundStyle(app.isQuizActive ? NerdTheme.coral : NerdTheme.background)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    Capsule().fill(app.isQuizActive ? NerdTheme.surfaceHigh : NerdTheme.accent)
                )
                .overlay(
                    Capsule().strokeBorder(
                        app.isQuizActive ? NerdTheme.coral.opacity(0.35) : Color.clear,
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(app.isQuizActive ? "Завершить экзамен" : "Начать экзамен по PDF")
        }
    }

    // MARK: - Строка ввода

    private var inputRow: some View {
        HStack(alignment: .bottom, spacing: 9) {
            Button {
                inputFocused.wrappedValue = false
                showImporter = true
            } label: {
                Image(systemName: "paperclip")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(NerdTheme.ink)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(NerdTheme.surface))
                    .overlay(Circle().strokeBorder(NerdTheme.stroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Прикрепить PDF")

            HStack(alignment: .bottom, spacing: 4) {
                TextField("Спроси что-нибудь…", text: $app.inputText, axis: .vertical)
                    .font(.system(size: 15.5, weight: .medium))
                    .foregroundStyle(NerdTheme.ink)
                    .tint(NerdTheme.accent)
                    .lineLimit(1...4)
                    .focused(inputFocused)
                    .submitLabel(.send)
                    .onSubmit { sendFromField() }
                    .padding(.leading, 16)
                    .padding(.vertical, 13)

                if !app.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        sendFromField()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(NerdTheme.background)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(NerdTheme.accent))
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 6)
                    .padding(.bottom, 7)
                    .accessibilityLabel("Отправить")
                    .disabled(app.isThinking)
                    .opacity(app.isThinking ? 0.45 : 1)
                }
            }
            .frame(minHeight: 46)
            .background(
                RoundedRectangle(cornerRadius: 23, style: .continuous)
                    .fill(NerdTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 23, style: .continuous)
                    .strokeBorder(
                        NerdTheme.accent.opacity(inputFocused.wrappedValue ? 0.38 : 0),
                        lineWidth: 1
                    )
            )

            micButton
        }
    }

    private var micButton: some View {
        Button {
            inputFocused.wrappedValue = false
            app.toggleMic()
        } label: {
            ZStack {
                if voice.isListening {
                    Circle()
                        .stroke(NerdTheme.coral.opacity(0.35), lineWidth: 2)
                        .frame(width: 62, height: 62)
                        .scaleEffect(voice.isListening ? 1.16 : 1.0)
                        .opacity(0.75)
                        .animation(
                            .easeInOut(duration: 0.85).repeatForever(autoreverses: true),
                            value: voice.isListening
                        )
                }
                Circle()
                    .fill(micFill)
                    .frame(width: 50, height: 50)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                    )
                Image(systemName: micIcon)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(micForeground)
            }
            .frame(width: 62, height: 62)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(micAccessibilityLabel)
        .accessibilityHint(app.isThinking ? "Остановит ответ и включит микрофон" : "Нажми и говори")
    }

    private var micFill: Color {
        if voice.isListening { return NerdTheme.coral }
        if app.isThinking { return NerdTheme.surfaceHigh }
        return NerdTheme.accent
    }

    private var micForeground: Color {
        if app.isThinking && !voice.isListening { return NerdTheme.ink }
        return NerdTheme.background
    }

    private var micIcon: String {
        if voice.isListening { return "stop.fill" }
        if app.isThinking { return "xmark" }
        if voice.isSpeaking { return "waveform" }
        return "mic.fill"
    }

    private var micAccessibilityLabel: String {
        if voice.isListening { return "Остановить запись" }
        if app.isThinking { return "Отменить ответ и включить микрофон" }
        return "Говорить"
    }

    private func sendFromField() {
        let text = app.inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !app.isThinking else { return }
        inputFocused.wrappedValue = false
        app.send(text)
    }
}

// MARK: - Индикатор прослушивания

private struct ListeningStrip: View {
    @EnvironmentObject private var voice: VoiceManager

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            AudioBars(level: voice.audioLevel)
                .frame(width: 27, height: 22)

            Text(voice.transcript.isEmpty ? "Говори, я слушаю…" : voice.transcript)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(voice.transcript.isEmpty ? NerdTheme.muted : NerdTheme.ink)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                voice.stopListening()
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(NerdTheme.background)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(NerdTheme.accent))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Закончить запись и отправить")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(NerdTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(NerdTheme.accent.opacity(0.28), lineWidth: 1)
        )
    }
}

private struct AudioBars: View {
    let level: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 3) {
                ForEach(0..<4, id: \.self) { index in
                    let wave = 0.35 + 0.65 * abs(sin(t * (5.0 + Double(index) * 1.3) + Double(index)))
                    let height = 4 + 18 * Double(max(0.15, min(1, level))) * wave
                    Capsule(style: .continuous)
                        .fill(NerdTheme.accent)
                        .frame(width: 3, height: CGFloat(height))
                }
            }
        }
    }
}
