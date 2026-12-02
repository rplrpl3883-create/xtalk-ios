import Foundation

// MARK: - AI types

public struct AIStatus: Codable, Hashable {
    public var enabled: Bool
    public var dailyLimit: Int?
    public var used: Int?
    public var remaining: Int?

    public init(enabled: Bool, dailyLimit: Int? = nil, used: Int? = nil,
                remaining: Int? = nil) {
        self.enabled = enabled
        self.dailyLimit = dailyLimit
        self.used = used
        self.remaining = remaining
    }
}

public struct AIChange: Codable, Hashable {
    public var from: String?
    public var to: String?
    public var why: String?

    public init(from: String? = nil, to: String? = nil, why: String? = nil) {
        self.from = from
        self.to = to
        self.why = why
    }
}

public struct AICorrection: Codable, Hashable {
    public var corrected: String?
    public var changes: [AIChange]?
    public var score: Int?

    public init(corrected: String? = nil, changes: [AIChange]? = nil, score: Int? = nil) {
        self.corrected = corrected
        self.changes = changes
        self.score = score
    }
}

public enum AITutorRole: String, Codable {
    case user
    case model
}

/// One turn of AI tutor / assistant history.
public struct AITutorMessage: Codable, Hashable {
    public var role: AITutorRole
    public var text: String

    public init(role: AITutorRole, text: String) {
        self.role = role
        self.text = text
    }
}

/// One saved translation (`GET /translations/history`). The exact server
/// shape was not pinned down in the backend contract, so fields are optional.
public struct TranslationHistoryItem: Codable, Hashable, Identifiable {
    public var id: String
    public var text: String?
    public var translatedText: String?
    public var source: String?
    public var target: String?
    public var createdAt: String?

    public init(id: String, text: String? = nil, translatedText: String? = nil,
                source: String? = nil, target: String? = nil) {
        self.id = id
        self.text = text
        self.translatedText = translatedText
        self.source = source
        self.target = target
    }
}

// MARK: - AI service

/// Gemini-backed AI endpoints (contract §7). Daily limits: text 60/user/day,
/// STT/TTS 150/day each — the server answers 429 when exceeded. AI not
/// configured on the server → 503.
public struct AIService {

    private struct ReplyResponse: Decodable {
        var reply: String
    }

    private struct TextResponse: Decodable {
        var text: String
    }

    private struct LanguageResponse: Decodable {
        var language: String
    }

    /// The `POST /translate` response key was not pinned down in the backend
    /// contract (§10) — accept any of the plausible keys.
    private struct TranslateResponse: Decodable {
        var translated: String

        private enum CodingKeys: String, CodingKey {
            case translatedText
            case translation
            case translated
            case text
            case result
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if let value = try? container.decode(String.self, forKey: .translatedText) {
                translated = value
            } else if let value = try? container.decode(String.self, forKey: .translation) {
                translated = value
            } else if let value = try? container.decode(String.self, forKey: .translated) {
                translated = value
            } else if let value = try? container.decode(String.self, forKey: .text) {
                translated = value
            } else {
                translated = try container.decode(String.self, forKey: .result)
            }
        }
    }

    public static func status() async throws -> AIStatus {
        try await APIClient.shared.request(.get, "ai/status")
    }

    public static func correct(text: String, language: String,
                               explainIn: String) async throws -> AICorrection {
        try await APIClient.shared.request(
            .post, "ai/correct",
            body: ["text": text, "language": language, "explainIn": explainIn])
    }

    public static func tutor(history: [AITutorMessage], language: String,
                             level: String, explainIn: String) async throws -> String {
        struct Request: Encodable {
            var history: [AITutorMessage]
            var language: String
            var level: String
            var explainIn: String
        }
        let response: ReplyResponse = try await APIClient.shared.request(
            .post, "ai/tutor",
            body: Request(history: history, language: language,
                          level: level, explainIn: explainIn))
        return response.reply
    }

    public static func transcribe(audioData: Data, mimeType: String,
                                  lang: String) async throws -> String {
        let response: TextResponse = try await APIClient.shared.requestRaw(
            .post, "ai/transcribe", query: ["lang": lang],
            data: audioData, mimeType: mimeType)
        return response.text
    }

    /// Returns raw WAV bytes (24 kHz mono 16-bit PCM + WAV header).
    public static func speak(text: String, lang: String) async throws -> Data {
        try await APIClient.shared.requestRawData(
            .post, "ai/speak", body: ["text": text, "lang": lang])
    }

    public static func assistant(history: [AITutorMessage],
                                 lang: String) async throws -> String {
        struct Request: Encodable {
            var history: [AITutorMessage]
            var lang: String
        }
        let response: ReplyResponse = try await APIClient.shared.request(
            .post, "ai/assistant", body: Request(history: history, lang: lang))
        return response.reply
    }

    public static func translate(text: String, source: String,
                                 target: String) async throws -> String {
        let response: TranslateResponse = try await APIClient.shared.request(
            .post, "translate",
            body: ["text": text, "source": source, "target": target])
        return response.translated
    }

    public static func detectLanguage(text: String) async throws -> String {
        let response: LanguageResponse = try await APIClient.shared.request(
            .post, "translate/detect", body: ["text": text])
        return response.language
    }

    public static func translateMessage(id: String, target: String) async throws -> String {
        let response: TranslateResponse = try await APIClient.shared.request(
            .post, "translate/message/\(id)", body: ["target": target])
        return response.translated
    }

    public static func translationHistory(page: Int,
                                          limit: Int) async throws -> PageResponse<TranslationHistoryItem> {
        try await APIClient.shared.request(
            .get, "translations/history",
            query: ["page": String(page), "limit": String(limit)])
    }
}
