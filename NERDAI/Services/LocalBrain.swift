import Foundation
import LLM

enum LocalBrainState: Equatable {
    case idle
    case loading
    case ready
    case failed(String)

    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }
}

enum LocalBrainError: LocalizedError {
    case missingModel
    case notReady
    case empty

    var errorDescription: String? {
        switch self {
        case .missingModel:
            return "Встроенная офлайн-модель не найдена в приложении."
        case .notReady:
            return "Офлайн-мозг ещё не готов."
        case .empty:
            return "Модель ничего не ответила."
        }
    }
}

/// Локальный мозг NERD AI: Qwen3-0.6B (GGUF, Q4_K_M) через llama.cpp / LLM.swift.
/// Модель лежит внутри бандла и работает без интернета и без API-ключей.
@MainActor
final class LocalBrain: ObservableObject {
    @Published private(set) var state: LocalBrainState = .idle

    let modelName = "Qwen3 0.6B"
    let modelResource = "Qwen3-0.6B-Q4_K_M"
    let modelExtension = "gguf"

    private var llm: LLM?
    private var loadTask: Task<LLM?, Never>?

    var isReady: Bool { state.isReady }

    @discardableResult
    func prepare() async -> Bool {
        if llm != nil {
            if state != .ready { state = .ready }
            return true
        }
        if let runningTask = loadTask {
            let loaded = await runningTask.value
            return finishLoading(loaded)
        }
        guard let url = Bundle.main.url(forResource: modelResource, withExtension: modelExtension) else {
            state = .failed("Модель Qwen3 не встроена в эту сборку")
            return false
        }

        state = .loading
        let task = Task.detached(priority: .userInitiated) { () -> LLM? in
            LLM(
                from: url,
                stopSequence: "<|im_end|>",
                history: [],
                topK: 40,
                topP: 0.9,
                temp: 0.7,
                repeatPenalty: 1.15,
                repetitionLookback: 64,
                historyLimit: 8,
                maxTokenCount: 4096
            )
        }
        loadTask = task
        let loaded = await task.value
        loadTask = nil
        return finishLoading(loaded)
    }

    private func finishLoading(_ loaded: LLM?) -> Bool {
        if let loaded {
            llm = loaded
            state = .ready
            return true
        }
        state = .failed("Не удалось загрузить модель. Возможно, iPhone не хватило памяти.")
        return false
    }

    func generate(system: String, messages: [ChatMessage]) async throws -> String {
        guard await prepare(), let llm = llm else {
            throw LocalBrainError.notReady
        }
        let prompt = PromptBuilder.localPrompt(system: system, messages: messages)
        let raw = await llm.getCompletion(from: prompt)
        let cleaned = Self.cleanOutput(raw)
        guard !cleaned.isEmpty else { throw LocalBrainError.empty }
        return cleaned
    }

    func stop() {
        llm?.stop()
    }

    nonisolated static func cleanOutput(_ raw: String) -> String {
        var text = raw
        text = text.replacingOccurrences(of: "<|im_end|>", with: "")
        text = text.replacingOccurrences(of: "<|endoftext|>", with: "")
        text = text.replacingOccurrences(of: "<|im_start|>", with: "")
        if let end = text.range(of: "</think>") {
            text = String(text[end.upperBound...])
        }
        text = text.replacingOccurrences(of: "<think>", with: "")
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        let prefixes = ["NERD AI:", "NERD AI —", "NERD AI -", "NERD:", "Ассистент:", "Ответ:"]
        for prefix in prefixes where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if text.count > 2, text.hasPrefix("«"), text.hasSuffix("»") {
            text = String(text.dropFirst().dropLast())
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
