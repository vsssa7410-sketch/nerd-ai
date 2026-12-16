import AVFoundation
import Combine
import Speech
import UIKit

/// Отвечает за две стороны голоса: распознавание русской речи (Speech framework,
/// по возможности прямо на устройстве) и живую озвучку (AVSpeechSynthesizer).
@MainActor
final class VoiceManager: NSObject, ObservableObject {
    @Published var isListening = false
    @Published var isSpeaking = false
    @Published var transcript = ""
    @Published var audioLevel: CGFloat = 0
    @Published var errorText: String?

    var onFinalTranscript: ((String) -> Void)?
    var onSpeechFinished: ((Bool) -> Void)?

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU"))
    private let audioEngine = AVAudioEngine()
    private let synthesizer = AVSpeechSynthesizer()
    private let audioSession = AVAudioSession.sharedInstance()

    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var tapInstalled = false
    private var isStarting = false
    private var isFinishing = false
    private var hasSpeech = false
    private var lastSpeechDate: Date?
    private var listenStartedAt: Date?
    private var silenceTask: Task<Void, Never>?
    private var finalizeTask: Task<Void, Never>?
    private var errorClearTask: Task<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: - Микрофон

    func startListening() {
        guard !isListening, !isStarting else { return }
        Task { await beginListening() }
    }

    /// Останавливает запись и отправляет распознанный текст в чат.
    func stopListening() {
        guard isListening, !isFinishing else { return }
        isFinishing = true
        stopEngineAndEndAudio()
        finalizeTask?.cancel()
        finalizeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard let self, !Task.isCancelled, self.isListening, self.isFinishing else { return }
            self.finalizeListening(send: true)
        }
    }

    /// Останавливает запись без отправки текста (например, когда пользователь
    /// передумал и отправил сообщение с клавиатуры).
    func cancelListening() {
        guard isListening || isFinishing || recognitionTask != nil else { return }
        finalizeTask?.cancel()
        finalizeTask = nil
        silenceTask?.cancel()
        silenceTask = nil
        if audioEngine.isRunning { audioEngine.stop() }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        isListening = false
        isFinishing = false
        transcript = ""
        audioLevel = 0
        hasSpeech = false
        lastSpeechDate = nil
        listenStartedAt = nil
        try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func beginListening() async {
        guard !isListening, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        errorText = nil
        interruptSpeech()

        guard await ensurePermissions() else { return }
        guard let recognizer = speechRecognizer else {
            showError("Русский распознаватель речи недоступен на этом iPhone.")
            return
        }
        guard recognizer.isAvailable else {
            showError("Распознавание речи сейчас недоступно. Попробуй ещё раз чуть позже.")
            return
        }

        do {
            try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            showError("Не удалось включить микрофон: \(error.localizedDescription)")
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        if recognizer.supportsOnDeviceRecognition {
            // Русская речь распознаётся прямо на iPhone, даже в самолёте.
            request.requiresOnDeviceRecognition = true
        } else {
            request.requiresOnDeviceRecognition = false
        }

        transcript = ""
        hasSpeech = false
        lastSpeechDate = nil
        isFinishing = false
        listenStartedAt = Date()
        recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            cleanupAfterFailedStart()
            showError("Микрофон пока не готов. Попробуй нажать ещё раз.")
            return
        }
        if tapInstalled {
            inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            request.append(buffer)
            let level = VoiceManager.rmsLevel(buffer: buffer)
            Task { @MainActor [weak self] in
                self?.handleAudioLevel(level)
            }
        }
        tapInstalled = true

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                self?.handleRecognition(result: result, error: error)
            }
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            cleanupAfterFailedStart()
            showError("Микрофон не запустился: \(error.localizedDescription)")
            return
        }

        isListening = true
        dismissKeyboard()
        startSilenceWatcher()
    }

    private func cleanupAfterFailedStart() {
        if audioEngine.isRunning { audioEngine.stop() }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        isListening = false
        isFinishing = false
        transcript = ""
        audioLevel = 0
        try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func stopEngineAndEndAudio() {
        silenceTask?.cancel()
        silenceTask = nil
        if audioEngine.isRunning { audioEngine.stop() }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        recognitionRequest?.endAudio()
        audioLevel = 0
    }

    private func handleAudioLevel(_ level: CGFloat) {
        guard isListening else { return }
        audioLevel = level
        // Порог подобран так, чтобы отличать речь от тишины и лёгкого фона.
        if level > 0.42 {
            hasSpeech = true
            lastSpeechDate = Date()
        }
    }

    private func startSilenceWatcher() {
        silenceTask?.cancel()
        silenceTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self, self.isListening, !self.isFinishing else { return }
                if self.hasSpeech, let last = self.lastSpeechDate, Date().timeIntervalSince(last) > 1.7 {
                    self.stopListening()
                    return
                }
                if let start = self.listenStartedAt, Date().timeIntervalSince(start) > 45 {
                    self.stopListening()
                    return
                }
            }
        }
    }

    private func handleRecognition(result: SFSpeechRecognitionResult?, error: Error?) {
        if let result {
            transcript = result.bestTranscription.formattedString
            if result.isFinal {
                finalizeListening(send: true)
                return
            }
        }
        if let error {
            if isFinishing || !transcript.isEmpty {
                finalizeListening(send: true)
            } else if isListening {
                let nsError = error as NSError
                if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                    finalizeListening(send: false)
                } else {
                    showError("Не расслышал. Попробуй ещё раз, чуть громче.")
                    finalizeListening(send: false)
                }
            }
        }
    }

    private func finalizeListening(send: Bool) {
        guard isListening || isFinishing else { return }
        finalizeTask?.cancel()
        finalizeTask = nil
        silenceTask?.cancel()
        silenceTask = nil
        if audioEngine.isRunning { audioEngine.stop() }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil

        isListening = false
        isFinishing = false
        audioLevel = 0
        hasSpeech = false
        lastSpeechDate = nil
        listenStartedAt = nil

        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        transcript = ""
        try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)

        if send, !text.isEmpty {
            onFinalTranscript?(text)
        } else if send, errorText == nil {
            showError("Не расслышал. Попробуй ещё раз.")
        }
    }

    private func ensurePermissions() async -> Bool {
        let micGranted = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            self.audioSession.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
        guard micGranted else {
            showError("Нет доступа к микрофону. Включи его: Настройки → NERD AI → Микрофон.")
            return false
        }

        let status = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { authStatus in
                continuation.resume(returning: authStatus)
            }
        }
        guard status == .authorized else {
            if status == .denied || status == .restricted {
                showError("Нет доступа к распознаванию речи. Включи «Распознавание речи» для NERD AI в настройках iPhone.")
            } else {
                showError("Распознавание речи недоступно.")
            }
            return false
        }
        return true
    }

    private static func rmsLevel(buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return 0 }
        let frameCount = Int(buffer.frameLength)
        let data = channels[0]
        var sum: Float = 0
        for i in 0..<frameCount {
            let sample = data[i]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(frameCount))
        let decibels = 20 * log10(max(rms, 0.00001))
        let normalized = (decibels + 55) / 45
        return CGFloat(max(0, min(1, normalized)))
    }

    // MARK: - Голос

    func speak(_ text: String, rate: Float, voiceIdentifier: String) {
        let clean = SpeechSanitizer.cleanForSpeech(text)
        guard !clean.isEmpty else { return }
        cancelListening()
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        do {
            try audioSession.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            // Если сессию не удалось перенастроить, AVSpeechSynthesizer всё равно попробует сказать.
        }
        let utterance = AVSpeechUtterance(string: clean)
        utterance.voice = voice(for: voiceIdentifier)
        utterance.rate = rate
        utterance.pitchMultiplier = 1.03
        utterance.volume = 1
        utterance.preUtteranceDelay = 0.04
        utterance.postUtteranceDelay = 0.08
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    /// Мгновенно замолкает, не запуская авто-прослушивание.
    func interruptSpeech() {
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
    }

    private func finishSpeaking(natural: Bool) {
        guard isSpeaking else { return }
        isSpeaking = false
        try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
        onSpeechFinished?(natural)
    }

    private func voice(for identifier: String) -> AVSpeechSynthesisVoice? {
        let voices = Self.russianVoices()
        if !identifier.isEmpty, let chosen = voices.first(where: { $0.identifier == identifier }) {
            return chosen
        }
        return voices.first ?? AVSpeechSynthesisVoice(language: "ru-RU")
    }

    static func russianVoices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("ru") }
            .sorted { qualityRank($0.quality) > qualityRank($1.quality) }
    }

    static func voiceDisplayName(_ voice: AVSpeechSynthesisVoice) -> String {
        let quality: String
        switch voice.quality {
        case .premium: quality = "Premium"
        case .enhanced: quality = "Enhanced"
        default: quality = "Compact"
        }
        return "\(voice.name) · \(quality)"
    }

    private static func qualityRank(_ quality: AVSpeechSynthesisVoiceQuality) -> Int {
        switch quality {
        case .premium: return 3
        case .enhanced: return 2
        default: return 1
        }
    }

    // MARK: - Ошибки

    func showError(_ message: String) {
        errorText = message
        errorClearTask?.cancel()
        errorClearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            guard !Task.isCancelled else { return }
            self?.errorText = nil
        }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

extension VoiceManager: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.finishSpeaking(natural: true)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.finishSpeaking(natural: false)
        }
    }
}
