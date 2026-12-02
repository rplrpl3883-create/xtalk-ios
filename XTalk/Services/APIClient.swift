import Foundation
import UIKit

// MARK: - Shared contract types

public enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
    case patch = "PATCH"
    case put = "PUT"
    case delete = "DELETE"
}

public enum APIError: Error {
    case unauthorized
    case forbidden(String?)
    case updateRequired(minVersion: Int, url: String?)
    case tampered
    case notFound
    case validation(String)
    case server(String)
    case network(Error)
    case decoding(Error)
    case unknown(Int)
}

public struct PageResponse<T: Decodable>: Decodable {
    public var page: Int
    public var limit: Int
    public var total: Int
    public var results: [T]

    public init(page: Int, limit: Int, total: Int, results: [T]) {
        self.page = page
        self.limit = limit
        self.total = total
        self.results = results
    }
}

public struct CursorResponse<T: Decodable>: Decodable {
    public var results: [T]
    public var nextCursor: String?

    public init(results: [T], nextCursor: String? = nil) {
        self.results = results
        self.nextCursor = nextCursor
    }
}

public struct MediaUploadResponse: Decodable {
    public var id: String
    public var url: String

    public init(id: String, url: String) {
        self.id = id
        self.url = url
    }
}

// MARK: - Error body

/// The server error envelope: `{ statusCode, error, message, path, timestamp }`.
/// `message` may be a String or an array of validation messages.
private struct APIErrorBody: Decodable {
    var statusCode: Int?
    var error: String?
    var message: MessageValue?
    var path: String?
    var timestamp: String?
    var minVersionCode: Int?
    var updateUrl: String?

    enum MessageValue: Decodable {
        case string(String)
        case array([String])

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(String.self) {
                self = .string(value)
            } else if let value = try? container.decode([String].self) {
                self = .array(value)
            } else {
                self = .string("")
            }
        }

        var text: String {
            switch self {
            case .string(let value): return value
            case .array(let values): return values.joined(separator: "\n")
            }
        }
    }
}

// MARK: - API client

/// REST client for `https://xtalk-production.up.railway.app/api/v1`.
///
/// Paths are given WITHOUT the `/api/v1` prefix (e.g. `"auth/login"`).
/// Every request carries the app/device headers from the backend contract
/// (§2.5–2.6). NOTE: `x-app-cert` / `x-app-sig` are NEVER sent — they are
/// Android-only (SHA-256 of the Android signing certificate + HMAC with a
/// build-time key) and must not be faked; see contract §2.5 / §8.1. If the
/// server ever enables `strictApp`, iOS needs a server-side allowance.
public final class APIClient {

    public static let shared = APIClient()

    public static let host = "https://xtalk-production.up.railway.app"
    public static let apiBaseURL = URL(string: host + "/api/v1")!

    private static let appVersionCode = "160"
    private static let appVersionName = "1.3.2"

    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: configuration)
        self.decoder = JSONDecoder()
        self.decoder.keyDecodingStrategy = .convertFromSnakeCase
        self.encoder = JSONEncoder()
        // NOTE: no keyEncodingStrategy — request bodies are encoded with the
        // camelCase keys the server expects (ValidationPipe rejects unknown
        // fields, so snake_case request keys would be dropped/rejected).
    }

    // MARK: - Public API

    public func request<T: Decodable>(_ method: HTTPMethod, _ path: String,
                                      query: [String: String]? = nil,
                                      body: Encodable? = nil) async throws -> T {
        try await request(method, path, query: query, body: body, allowRetry: true)
    }

    public func requestVoid(_ method: HTTPMethod, _ path: String,
                            query: [String: String]? = nil,
                            body: Encodable? = nil) async throws {
        try await requestVoid(method, path, query: query, body: body, allowRetry: true)
    }

    /// Raw-body upload (the media endpoint takes raw bytes, not multipart:
    /// `Content-Type` must be the file's MIME type, contract §4.9).
    /// `fileName` is part of the shared signature; the server does not use
    /// it for raw uploads.
    public func upload(_ path: String, data: Data, fileName: String,
                       mimeType: String) async throws -> MediaUploadResponse {
        let request = buildRequest(.post, path, query: nil, rawBody: data, mimeType: mimeType)
        let responseData = try await send(request, allowRetry: true)
        do {
            return try decoder.decode(MediaUploadResponse.self, from: responseData)
        } catch {
            throw APIError.decoding(error)
        }
    }

    /// Raw-body request that decodes a JSON response (used by AI transcribe:
    /// raw audio in, `{ text }` out).
    public func requestRaw<T: Decodable>(_ method: HTTPMethod, _ path: String,
                                         query: [String: String]? = nil,
                                         data: Data, mimeType: String) async throws -> T {
        let request = buildRequest(method, path, query: query, rawBody: data, mimeType: mimeType)
        let responseData = try await send(request, allowRetry: true)
        do {
            return try decoder.decode(T.self, from: responseData)
        } catch {
            throw APIError.decoding(error)
        }
    }

    /// JSON-body request that returns raw response bytes (used by AI speak:
    /// JSON in, binary WAV out).
    public func requestRawData(_ method: HTTPMethod, _ path: String,
                               query: [String: String]? = nil,
                               body: Encodable? = nil) async throws -> Data {
        let request = buildRequest(method, path, query: query, jsonBody: body)
        return try await send(request, allowRetry: true)
    }

    // MARK: - Internal (same-module) variants without the 401 retry

    /// Used by `AuthService` for the refresh call itself, so a failed refresh
    /// can never recurse into another refresh.
    func request<T: Decodable>(_ method: HTTPMethod, _ path: String,
                               query: [String: String]? = nil,
                               body: Encodable? = nil,
                               allowRetry: Bool) async throws -> T {
        let request = buildRequest(method, path, query: query, jsonBody: body)
        let data = try await send(request, allowRetry: allowRetry)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decoding(error)
        }
    }

    func requestVoid(_ method: HTTPMethod, _ path: String,
                     query: [String: String]? = nil,
                     body: Encodable? = nil,
                     allowRetry: Bool) async throws {
        let request = buildRequest(method, path, query: query, jsonBody: body)
        _ = try await send(request, allowRetry: allowRetry)
    }

    // MARK: - Request building

    private func url(for path: String, query: [String: String]?) -> URL {
        var components = URLComponents(url: Self.apiBaseURL.appendingPathComponent(path),
                                       resolvingAgainstBaseURL: false)!
        if let query, !query.isEmpty {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        return components.url!
    }

    private func headers() -> [String: String] {
        var headers: [String: String] = [
            "x-app-version": Self.appVersionCode,
            "x-app-version-name": Self.appVersionName,
            "x-app-ts": String(Int(Date().timeIntervalSince1970)),
            // Fresh UUID per request — the server remembers nonces; reuse → 409 REPLAYED.
            "x-app-nonce": UUID().uuidString,
            "x-app-install": installId,
            "x-device-id": deviceId,
            "x-device-model": UIDevice.current.model,
            "x-device-name": UIDevice.current.name,
            "x-os-version": UIDevice.current.systemVersion,
        ]
        if let token = AuthService.shared.session?.accessToken, !token.isEmpty {
            headers["Authorization"] = "Bearer \(token)"
        }
        return headers
    }

    private func buildRequest(_ method: HTTPMethod, _ path: String,
                              query: [String: String]?,
                              jsonBody: Encodable? = nil,
                              rawBody: Data? = nil,
                              mimeType: String? = nil) -> URLRequest {
        var request = URLRequest(url: url(for: path, query: query))
        request.httpMethod = method.rawValue
        for (key, value) in headers() {
            request.setValue(value, forHTTPHeaderField: key)
        }
        if let rawBody {
            request.setValue(mimeType ?? "application/octet-stream", forHTTPHeaderField: "Content-Type")
            request.httpBody = rawBody
        } else if let jsonBody {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try? encoder.encode(AnyEncodable(jsonBody))
        }
        return request
    }

    /// Type-erased wrapper so `Encodable?` parameters can be JSON-encoded.
    private struct AnyEncodable: Encodable {
        private let encode: (Encoder) throws -> Void
        init(_ value: Encodable) {
            self.encode = { try value.encode(to: $0) }
        }
        func encode(to encoder: Encoder) throws {
            try encode(encoder)
        }
    }

    // MARK: - Sending & status handling

    private func send(_ request: URLRequest, allowRetry: Bool) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.network(error)
        }
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.unknown(-1)
        }
        switch httpResponse.statusCode {
        case 200..<300:
            return data
        case 401:
            // One refresh + one retry, then give up (never loop).
            guard allowRetry else { throw APIError.unauthorized }
            try await AuthService.shared.refreshTokenIfNeeded()
            var retried = request
            // Rebuild auth + freshness headers (fresh nonce/ts, new token).
            for (key, value) in headers() {
                retried.setValue(value, forHTTPHeaderField: key)
            }
            return try await send(retried, allowRetry: false)
        case 426:
            let body = try? decoder.decode(APIErrorBody.self, from: data)
            throw APIError.updateRequired(minVersion: body?.minVersionCode ?? 0,
                                          url: body?.updateUrl)
        default:
            throw apiError(for: httpResponse.statusCode, data: data)
        }
    }

    private func apiError(for statusCode: Int, data: Data) -> APIError {
        let body = try? decoder.decode(APIErrorBody.self, from: data)
        let message = body?.message?.text
        switch statusCode {
        case 403:
            if message?.contains("APP_TAMPERED") == true
                || body?.error?.contains("APP_TAMPERED") == true {
                return .tampered
            }
            return .forbidden(message)
        case 404:
            return .notFound
        case 400, 422:
            return .validation(message ?? "Validation failed")
        default:
            if let message, !message.isEmpty {
                return .server(message)
            }
            return .unknown(statusCode)
        }
    }

    // MARK: - Persisted install / device ids

    /// Per-install UUID, persisted in UserDefaults (matches Android's
    /// `xt_sec` / `iid`). Not a secret.
    private var installId: String {
        let key = "xtalk.installId"
        if let existing = UserDefaults.standard.string(forKey: key) {
            return existing
        }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: key)
        return fresh
    }

    /// Per-device UUID, persisted in UserDefaults. (Android uses
    /// `Settings.Secure.ANDROID_ID`; iOS has no stable equivalent, so a
    /// persisted random UUID is used instead.)
    private var deviceId: String {
        let key = "xtalk.deviceId"
        if let existing = UserDefaults.standard.string(forKey: key) {
            return existing
        }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: key)
        return fresh
    }
}
