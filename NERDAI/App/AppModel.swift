import Foundation
import Combine

@MainActor
final class AppModel: ObservableObject {
    // MARK: - Состояние интерфейса

    @Published var messages: [ChatMessage] = []
    @Published var books: [PDFBook] = []
    @Published var activeBookID: UUID?
    @Published var settings: AppSettings {
        didSet {
            if settings != oldValue {
                saveSettings()
            }
        }
    }
    @Published var apiKey: String {
        didSet {
            if apiKey != oldValue {
                KeychainStore.set(apiKey, for: Self.apiKeyAccount)
            }
        }
    }
    @Published var inputText = ""
    @Published var isThinking = false
    @Published var isImportingPDF = false
    @Published var importStatus = ""
    @Published var isQuizActive = false
    @Published var currentQuiz: QuizQuestion?
    @Published var quizNumber = 0
    @Published var connectionTest: ConnectionTestState = .idle
    @Published var banner: String?

    // MARK: - Сервисы

    let voice = VoiceManager()
    let localBrain = LocalBrain()
    let network = NetworkMonitor()
    let cloud = CloudBrain()

    // MARK: - Приватное

    private static let settingsKey = "nerd_settings"
    private static let activeBookKey = "activeBookID"
    private static let apiKeyAccount = "cloud_api_key"

    private let chatFile: URL
    private var askedQuizKeys = Set<String>()
    private var quizBookID: UUID?
    private var currentTask: Task<Void, Never>?
    private var autoListenAfterSpeech = true
    private var bannerTask: Task<Void, Never>?
    private var didBootstrap = false

    // MARK: - Init

    init() {
        let support = PDFLibrary.appSupport
        let chatURL = support.appendingPathComponent("chat.json")
        self.chatFile = chatURL
        self.settings = Self.loadSettings()
        self.apiKey = KeychainStore.get(Self.apiKeyAccount)
        self.books = PDFLibrary.loadBooks()
        if let raw = UserDefaults.standard.string(forKey: Self.activeBookKey),
           let id = UUID(uuidString: raw),
           self.books.contains(where: { $0.id == id }) {
            self.activeBookID = id
        }
        self.messages = Self.loadMessages(from: chatURL)

        voice.onFinalTranscript = { [weak self] text in
            self?.send(text, fromVoice: true)
        }
        voice.onSpeechFinished = { [weak self] natural in
            self?.handleSpeechFinished(natural: natural)
        }
    }

    // MARK: - Вычисляемые свойства

    var activeBook: PDFBook? {
        guard let activeBookID = activeBookID else { return nil }
        return books.first(where: { $0.id == activeBookID })
    }

    var hasCloudKey: Bool {
        !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Запуск

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        // В unit-тестах не тратим время и память на загрузку 400-мегабайтной модели.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return
        }
        network.start()
        _ = await localBrain.prepare()
    }

    // MARK: - Настройки

    private static func loadSettings() -> AppSettings {
        guard let data = UserDefaults.standard.data(forKey: settingsKey),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return decoded
    }

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
    }

    func selectProvider(_ provider: CloudProvider) {
        guard settings.provider != provider else { return }
        settings.provider = provider
        if provider != .custom {
            settings.cloudBaseURL = provider.defaultBaseURL
            settings.cloudModel = provider.defaultModel
        }
        connectionTest = .idle
    }

    func currentCloudConfig() -> CloudConfig {
        CloudConfig(
            provider: settings.provider,
            baseURL: settings.cloudBaseURL,
            apiKey: apiKey,
            model: settings.cloudModel
        )
    }

    func testCloudConnection() {
        let config = currentCloudConfig()
        guard network.isOnline else {
            connectionTest = .failure("Нет подключения к интернету.")
            return
        }
        guard !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            connectionTest = .failure("Сначала вставь API-ключ.")
            return
        }
        guard !config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !config.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            connectionTest = .failure("Заполни адрес API и название модели.")
            return
        }
        connectionTest = .testing
        Task { [weak self] in
            guard let self else { return }
            do {
                let reply = try await self.cloud.test(config: config)
                self.connectionTest = .success("Ключ работает. Облако ответило: «\(TextTools.truncate(reply, to: 80))»")
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.connectionTest = .failure(message)
            }
        }
    }

    // MARK: - Отправка сообщений

    func send(_ text: String, fromVoice: Bool = false) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isThinking else { return }
        voice.cancelListening()
        voice.interruptSpeech()
        inputText = ""
        messages.append(ChatMessage(role: .user, text: trimmed))
        persistChat()

        if isQuizActive {
            handleQuizAnswer(trimmed)
            return
        }

        isThinking = true
        currentTask?.cancel()
        currentTask = Task { [weak self] in
            await self?.generateReply(to: trimmed)
        }
    }

    /// Кнопка микрофона: стоп → отмена генерации → начать слушать.
    func toggleMic() {
        if voice.isListening {
            voice.stopListening()
            return
        }
        if isThinking {
            cancelReply()
        }
        voice.startListening()
    }

    func cancelReply() {
        currentTask?.cancel()
        currentTask = nil
        localBrain.stop()
        isThinking = false
    }

    private func generateReply(to userText: String) async {
        let currentDoc = activeBook
        let mode = settings.mode
        let cloudConfig = currentCloudConfig()
        let cloudReady = cloud.isConfigured(cloudConfig)
        let canTryCloud = mode != .localOnly && network.isOnline && cloudReady

        var reply: String?
        var source: String?

        if canTryCloud {
            let cloudContext = currentDoc.map {
                PDFRetriever.relevantContext(for: userText, in: $0, maxCharacters: 5000)
            }
            let system = PromptBuilder.systemPrompt(
                documentContext: cloudContext,
                documentTitle: currentDoc?.title
            )
            do {
                let answer = try await cloud.chat(system: system, messages: messages, config: cloudConfig)
                guard !Task.isCancelled else {
                    isThinking = false
                    return
                }
                reply = answer
                source = "\(settings.provider.title) · онлайн"
            } catch {
                if Task.isCancelled || isCancellation(error) {
                    isThinking = false
                    return
                }
                if mode == .cloudOnly {
                    isThinking = false
                    let reason = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    appendAssistant(
                        "Облачный мозг споткнулся: \(reason) Проверь ключ и интернет в настройках — или переключись на «Авто» / «Офлайн».",
                        source: "Облако · ошибка",
                        isError: true,
                        speak: true,
                        autoListen: true
                    )
                    return
                }
                let reason = (error as? LocalizedError)?.errorDescription ?? "облако недоступно"
                presentBanner("Облако не ответило (\(reason)). Отвечаю локально.")
                // Ниже — автоматический fallback на офлайн-мозг.
            }
        } else if mode == .cloudOnly {
            isThinking = false
            let reason: String
            if !network.isOnline {
                reason = "нет интернета"
            } else if !cloudReady {
                reason = "не заполнены ключ, адрес API или модель"
            } else {
                reason = "облако недоступно"
            }
            appendAssistant(
                "Включён режим «Только онлайн», но облако не готово: \(reason). Открой настройки или выбери «Авто» / «Офлайн».",
                source: "Облако · ошибка",
                isError: true,
                speak: true,
                autoListen: true
            )
            return
        }

        if reply == nil {
            let localContext = currentDoc.map {
                PDFRetriever.relevantContext(for: userText, in: $0, maxCharacters: 1700)
            }
            let system = PromptBuilder.systemPrompt(
                documentContext: localContext,
                documentTitle: currentDoc?.title
            )
            let loaded = await localBrain.prepare()
            if Task.isCancelled {
                isThinking = false
                return
            }
            if loaded {
                do {
                    let answer = try await localBrain.generate(system: system, messages: messages)
                    guard !Task.isCancelled else {
                        isThinking = false
                        return
                    }
                    reply = answer
                    source = "\(localBrain.modelName) · офлайн"
                } catch {
                    if Task.isCancelled {
                        isThinking = false
                        return
                    }
                    reply = nil
                }
            }
            if reply == nil {
                reply = OfflineFallbackBrain.reply(to: userText, messages: messages, document: currentDoc)
                source = "Быстрый офлайн-мозг"
            }
        }

        guard !Task.isCancelled else {
            isThinking = false
            return
        }
        isThinking = false
        let finalText = (reply ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        appendAssistant(
            finalText.isEmpty ? "Я тут. Мысль была, но я её уронил. Повтори вопрос?" : finalText,
            source: source ?? "NERD AI",
            speak: true,
            autoListen: true
        )
    }

    func appendAssistant(
        _ text: String,
        source: String?,
        documentName: String? = nil,
        isError: Bool = false,
        speak: Bool = true,
        autoListen: Bool = true
    ) {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        let message = ChatMessage(
            role: .assistant,
            text: cleaned,
            source: source,
            documentName: documentName ?? activeBook?.title,
            isError: isError
        )
        messages.append(message)
        persistChat()
        autoListenAfterSpeech = autoListen
        if speak, settings.speechEnabled {
            voice.speak(cleaned, rate: Float(settings.speechRate), voiceIdentifier: settings.voiceIdentifier)
        }
    }

    private func handleSpeechFinished(natural: Bool) {
        guard natural, settings.autoListen, settings.speechEnabled, autoListenAfterSpeech, !isThinking else {
            return
        }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 380_000_000)
            guard let self, !Task.isCancelled else { return }
            guard !self.isThinking, self.settings.autoListen, self.settings.speechEnabled, self.autoListenAfterSpeech else { return }
            guard !self.voice.isSpeaking, !self.voice.isListening else { return }
            self.voice.startListening()
        }
    }

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let cloudError = error as? CloudBrainError, case .cancelled = cloudError { return true }
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }

    // MARK: - История

    private func persistChat() {
        if messages.count > 120 {
            messages.removeFirst(messages.count - 120)
        }
        guard let data = try? JSONEncoder().encode(messages) else { return }
        try? data.write(to: chatFile, options: .atomic)
    }

    private static func loadMessages(from url: URL) -> [ChatMessage] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([ChatMessage].self, from: data)) ?? []
    }

    func clearChat() {
        cancelReply()
        voice.cancelListening()
        voice.interruptSpeech()
        if isQuizActive { stopQuizSilently() }
        messages.removeAll()
        persistChat()
    }

    func presentBanner(_ text: String) {
        banner = text
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            guard !Task.isCancelled else { return }
            self?.banner = nil
        }
    }

    // MARK: - PDF

    func importPDF(from url: URL) {
        guard !isImportingPDF else { return }
        voice.cancelListening()
        voice.interruptSpeech()
        isImportingPDF = true
        importStatus = "Читаю PDF…"
        Task { [weak self] in
            guard let self else { return }
            do {
                let book = try await PDFLibrary.extractBook(from: url)
                if self.isQuizActive { self.stopQuizSilently() }
                self.books.append(book)
                PDFLibrary.saveBooks(self.books)
                self.activeBookID = book.id
                self.persistActiveBookID()
                self.isImportingPDF = false
                self.importStatus = ""
                let text = "Загрузил «\(book.title)» — \(book.pageCount) стр. Теперь спрашивай по нему или жми «Экзамен». Обещаю не придираться… почти."
                self.appendAssistant(text, source: "PDF", speak: true, autoListen: true)
            } catch {
                self.isImportingPDF = false
                self.importStatus = ""
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.presentBanner(message)
            }
        }
    }

    func selectBook(_ id: UUID) {
        guard activeBookID != id else { return }
        if isQuizActive { stopQuizSilently() }
        activeBookID = id
        persistActiveBookID()
    }

    func removeBook(_ book: PDFBook) {
        if quizBookID == book.id { stopQuizSilently() }
        books.removeAll(where: { $0.id == book.id })
        if activeBookID == book.id {
            activeBookID = books.first?.id
            persistActiveBookID()
        }
        PDFLibrary.deleteFile(for: book)
        PDFLibrary.saveBooks(books)
    }

    private func persistActiveBookID() {
        if let activeBookID = activeBookID {
            UserDefaults.standard.set(activeBookID.uuidString, forKey: Self.activeBookKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.activeBookKey)
        }
    }

    // MARK: - Экзамен по PDF

    func toggleQuiz() {
        if isQuizActive {
            stopQuiz()
        } else {
            startQuiz()
        }
    }

    func startQuiz() {
        guard let book = activeBook else {
            presentBanner("Сначала прикрепи PDF — потом устроим экзамен.")
            return
        }
        guard !QuizEngine.candidates(in: book).isEmpty else {
            presentBanner("В этом PDF не нашлось подходящих фраз для экзамена. Попробуй другой документ.")
            return
        }
        cancelReply()
        voice.cancelListening()
        voice.interruptSpeech()
        if isQuizActive { stopQuizSilently() }

        isQuizActive = true
        quizBookID = book.id
        askedQuizKeys.removeAll()
        quizNumber = 0
        guard let question = QuizEngine.makeQuestion(from: book, askedKeys: askedQuizKeys) else {
            stopQuizSilently()
            presentBanner("Не получилось составить вопрос. Попробуй ещё раз.")
            return
        }
        askedQuizKeys.insert(question.key)
        quizNumber = 1
        currentQuiz = question
        let intro = "Экзамен по документу «\(book.title)». Отвечай голосом или текстом, я буду спрашивать дальше. Поехали!\n\nВопрос 1. \(question.prompt)"
        appendAssistant(intro, source: "Экзамен по PDF", documentName: book.title, speak: true, autoListen: true)
    }

    func stopQuiz() {
        guard isQuizActive else { return }
        stopQuizSilently()
        appendAssistant(
            "Экзамен отложен. Возвращаемся к обычному умному разговору.",
            source: "Экзамен по PDF",
            speak: true,
            autoListen: true
        )
    }

    private func stopQuizSilently() {
        isQuizActive = false
        currentQuiz = nil
        quizNumber = 0
        quizBookID = nil
        askedQuizKeys.removeAll()
    }

    private func handleQuizAnswer(_ text: String) {
        guard let question = currentQuiz,
              let book = books.first(where: { $0.id == quizBookID }) ?? activeBook else {
            stopQuizSilently()
            presentBanner("Экзамен потерял документ. Начни его заново.")
            return
        }

        isThinking = true
        currentTask?.cancel()
        currentTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard let self, !Task.isCancelled else { return }

            let correct = QuizEngine.check(answer: text, for: question)
            var reply = correct
                ? QuizEngine.praise()
                : "Не совсем. Правильный ответ: «\(question.answer)». \(QuizEngine.consolation())"

            self.isThinking = false
            if let next = QuizEngine.makeQuestion(from: book, askedKeys: self.askedQuizKeys) {
                self.askedQuizKeys.insert(next.key)
                self.quizNumber += 1
                self.currentQuiz = next
                reply += "\n\nВопрос \(self.quizNumber). \(next.prompt)"
                self.appendAssistant(reply, source: "Экзамен по PDF", documentName: book.title, speak: true, autoListen: true)
            } else {
                self.stopQuizSilently()
                reply += "\n\nВопросы в документе закончились. Экзамен сдан — или, как минимум, выжит. Ты молодец!"
                self.appendAssistant(reply, source: "Экзамен по PDF", documentName: book.title, speak: true, autoListen: false)
            }
        }
    }
}
