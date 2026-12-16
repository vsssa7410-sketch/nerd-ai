import Foundation

enum BrainMode: String, Codable, CaseIterable, Identifiable {
    case auto
    case localOnly
    case cloudOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "Авто"
        case .localOnly: return "Офлайн"
        case .cloudOnly: return "Онлайн"
        }
    }
}

enum CloudProvider: String, Codable, CaseIterable, Identifiable {
    case deepseek
    case openai
    case openrouter
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .deepseek: return "DeepSeek"
        case .openai: return "OpenAI"
        case .openrouter: return "OpenRouter"
        case .custom: return "Свой сервер"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .deepseek: return "https://api.deepseek.com/v1"
        case .openai: return "https://api.openai.com/v1"
        case .openrouter: return "https://openrouter.ai/api/v1"
        case .custom: return ""
        }
    }

    var defaultModel: String {
        switch self {
        case .deepseek: return "deepseek-chat"
        case .openai: return "gpt-4o-mini"
        case .openrouter: return "deepseek/deepseek-chat"
        case .custom: return ""
        }
    }
}

struct AppSettings: Codable, Equatable {
    var mode: BrainMode = .auto
    var provider: CloudProvider = .deepseek
    var cloudBaseURL: String = CloudProvider.deepseek.defaultBaseURL
    var cloudModel: String = CloudProvider.deepseek.defaultModel
    var speechEnabled: Bool = true
    var speechRate: Double = 0.48
    var voiceIdentifier: String = ""
    var autoListen: Bool = true

    init() {}

    private enum CodingKeys: String, CodingKey {
        case mode, provider, cloudBaseURL, cloudModel, speechEnabled, speechRate, voiceIdentifier, autoListen
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        mode = try c.decodeIfPresent(BrainMode.self, forKey: .mode) ?? defaults.mode
        provider = try c.decodeIfPresent(CloudProvider.self, forKey: .provider) ?? defaults.provider
        cloudBaseURL = try c.decodeIfPresent(String.self, forKey: .cloudBaseURL) ?? defaults.cloudBaseURL
        cloudModel = try c.decodeIfPresent(String.self, forKey: .cloudModel) ?? defaults.cloudModel
        speechEnabled = try c.decodeIfPresent(Bool.self, forKey: .speechEnabled) ?? defaults.speechEnabled
        speechRate = try c.decodeIfPresent(Double.self, forKey: .speechRate) ?? defaults.speechRate
        voiceIdentifier = try c.decodeIfPresent(String.self, forKey: .voiceIdentifier) ?? defaults.voiceIdentifier
        autoListen = try c.decodeIfPresent(Bool.self, forKey: .autoListen) ?? defaults.autoListen
    }
}

enum ConnectionTestState: Equatable {
    case idle
    case testing
    case success(String)
    case failure(String)
}
