import Foundation

struct CloudConfig: Equatable {
    let provider: CloudProvider
    let baseURL: String
    let apiKey: String
    let model: String
}

enum CloudBrainError: LocalizedError {
    case missingKey
    case invalidURL
    case offline
    case timeout
    case cancelled
    case http(Int, String)
    case invalidResponse
    case empty
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .missingKey:
            return "Не указан API-ключ. Добавь его в настройках."
        case .invalidURL:
            return "Некорректный адрес API. Проверь Base URL в настройках."
        case .offline:
            return "Нет подключения к интернету."
        case .timeout:
            return "Облачный мозг не ответил вовремя."
        case .cancelled:
            return "Запрос отменён."
        case .http(let code, let message):
            switch code {
            case 401, 403:
                return "API-ключ не подошёл (код \(code)). Проверь ключ в настройках."
            case 402:
                return "У облачного API закончился баланс (402)."
            case 404:
                return "Модель или адрес API не найдены (404)."
            case 429:
                return "Облачный API просит подождать: лимит запросов исчерпан (429)."
            default:
                return "Облачный API вернул ошибку \(code)\(message.isEmpty ? "" : ": \(message)")"
            }
        case .invalidResponse:
            return "Облачный API вернул непонятный ответ."
        case .empty:
            return "Облачный мозг промолчал. Попробуй ещё раз."
        case .transport(let message):
            return "Ошибка сети: \(message)"
        }
    }
}

private struct CloudChatResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }
        let message: Message
    }
    let choices: [Choice]
}

struct CloudBrain {
    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 45
        configuration.timeoutIntervalForResource = 90
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    func isConfigured(_ config: CloudConfig) -> Bool {
        !config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !config.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func chat(system: String, messages: [ChatMessage], config: CloudConfig) async throws -> String {
        var payloadMessages: [[String: String]] = [["role": "system", "content": system]]
        for message in messages.filter({ !$0.isError }).suffix(12) {
            payloadMessages.append([
                "role": message.role == .user ? "user" : "assistant",
                "content": TextTools.truncate(message.text, to: 1200)
            ])
        }
        let body: [String: Any] = [
            "model": config.model,
            "messages": payloadMessages,
            "temperature": 0.8,
            "top_p": 0.95,
            "max_tokens": 700,
            "stream": false
        ]
        let data = try await send(body: body, config: config)
        guard let decoded = try? JSONDecoder().decode(CloudChatResponse.self, from: data) else {
            throw CloudBrainError.invalidResponse
        }
        let answer = Self.cleanOutput(decoded.choices.first?.message.content ?? "")
        guard !answer.isEmpty else { throw CloudBrainError.empty }
        return answer
    }

    func test(config: CloudConfig) async throws -> String {
        let body: [String: Any] = [
            "model": config.model,
            "messages": [["role": "user", "content": "Ответь одним словом: работает"]],
            "temperature": 0,
            "max_tokens": 16,
            "stream": false
        ]
        let data = try await send(body: body, config: config)
        guard let decoded = try? JSONDecoder().decode(CloudChatResponse.self, from: data) else {
            throw CloudBrainError.invalidResponse
        }
        let answer = Self.cleanOutput(decoded.choices.first?.message.content ?? "")
        guard !answer.isEmpty else { throw CloudBrainError.empty }
        return answer
    }

    static func cleanOutput(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["NERD AI:", "NERD AI —", "NERD AI -", "NERD:"]
        for prefix in prefixes where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    private func send(body: [String: Any], config: CloudConfig) async throws -> Data {
        let key = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw CloudBrainError.missingKey }
        guard !config.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CloudBrainError.invalidURL
        }
        let url = try endpoint(from: config.baseURL)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        if config.provider == .openrouter {
            request.setValue("https://nerd-ai.local", forHTTPHeaderField: "HTTP-Referer")
            request.setValue("NERD AI", forHTTPHeaderField: "X-Title")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw CloudBrainError.invalidResponse
            }
            guard (200..<300).contains(http.statusCode) else {
                throw CloudBrainError.http(http.statusCode, Self.apiErrorMessage(from: data))
            }
            return data
        } catch let error as CloudBrainError {
            throw error
        } catch is CancellationError {
            throw CloudBrainError.cancelled
        } catch let error as URLError {
            switch error.code {
            case .cancelled:
                throw CloudBrainError.cancelled
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
                throw CloudBrainError.offline
            case .timedOut:
                throw CloudBrainError.timeout
            default:
                throw CloudBrainError.transport(error.localizedDescription)
            }
        }
    }

    private func endpoint(from base: String) throws -> URL {
        let trimmed = base
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              components.host != nil else {
            throw CloudBrainError.invalidURL
        }
        if !trimmed.lowercased().hasSuffix("/chat/completions") {
            components.path += "/chat/completions"
        }
        guard let url = components.url else { throw CloudBrainError.invalidURL }
        return url
    }

    private static func apiErrorMessage(from data: Data) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "" }
        if let error = object["error"] as? [String: Any], let message = error["message"] as? String {
            return message
        }
        if let message = object["message"] as? String { return message }
        if let error = object["error"] as? String { return error }
        return ""
    }
}
