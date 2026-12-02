import Foundation

/// Authentication state and all auth flows (contract §3).
///
/// Tokens are stored ONLY in the Keychain (`KeychainHelper`), never in
/// UserDefaults. The cached `User` JSON in UserDefaults is not secret.
/// Access tokens live 15 minutes; refresh tokens rotate (30 days) and reuse
/// of an old refresh token revokes the whole token family server-side, so
/// concurrent refreshes are serialised through a single in-flight task.
public final class AuthService: ObservableObject {

    public static let shared = AuthService()

    @Published public var session: AuthSession?
    @Published public var currentUser: User?

    public var isLoggedIn: Bool { session != nil }

    private enum Keys {
        static let accessToken = "xtalk.accessToken"
        static let refreshToken = "xtalk.refreshToken"
        static let currentUser = "xtalk.currentUser"
    }

    private struct TokenPair: Decodable {
        var accessToken: String
        var refreshToken: String
    }

    private struct GoogleConfigResponse: Decodable {
        var clientId: String?
        var googleClientId: String?
    }

    private var ongoingRefresh: Task<Void, Error>?

    private init() {
        restoreSession()
    }

    // MARK: - Session persistence

    private func restoreSession() {
        guard let accessToken = KeychainHelper.load(key: Keys.accessToken),
              let refreshToken = KeychainHelper.load(key: Keys.refreshToken),
              let userData = UserDefaults.standard.data(forKey: Keys.currentUser),
              let user = try? JSONDecoder().decode(User.self, from: userData),
              !accessToken.isEmpty, !refreshToken.isEmpty else {
            return
        }
        session = AuthSession(accessToken: accessToken, refreshToken: refreshToken, user: user)
        currentUser = user
    }

    private func saveSession(_ newSession: AuthSession) async {
        KeychainHelper.save(key: Keys.accessToken, value: newSession.accessToken)
        KeychainHelper.save(key: Keys.refreshToken, value: newSession.refreshToken)
        if let userData = try? JSONEncoder().encode(newSession.user) {
            UserDefaults.standard.set(userData, forKey: Keys.currentUser)
        }
        await MainActor.run {
            self.session = newSession
            self.currentUser = newSession.user
        }
    }

    private func clearLocalSession() async {
        KeychainHelper.delete(key: Keys.accessToken)
        KeychainHelper.delete(key: Keys.refreshToken)
        UserDefaults.standard.removeObject(forKey: Keys.currentUser)
        await MainActor.run {
            self.session = nil
            self.currentUser = nil
        }
    }

    // MARK: - Email / password

    public func login(email: String, password: String) async throws {
        let newSession: AuthSession = try await APIClient.shared.request(
            .post, "auth/login", body: ["email": email, "password": password])
        await saveSession(newSession)
    }

    public func register(email: String, username: String, password: String,
                         displayName: String, dateOfBirth: String,
                         country: String?) async throws {
        var body: [String: String] = [
            "email": email,
            "username": username,
            "password": password,
            "displayName": displayName,
            "dateOfBirth": dateOfBirth,
        ]
        if let country { body["country"] = country }
        let newSession: AuthSession = try await APIClient.shared.request(
            .post, "auth/register", body: body)
        await saveSession(newSession)
    }

    // MARK: - Email codes

    public func sendLoginCode(email: String) async throws {
        try await APIClient.shared.requestVoid(
            .post, "auth/login-code/send", body: ["email": email])
    }

    public func loginWithCode(email: String, code: String) async throws {
        let newSession: AuthSession = try await APIClient.shared.request(
            .post, "auth/login-code/verify", body: ["email": email, "code": code])
        await saveSession(newSession)
    }

    public func sendSignupCode(email: String) async throws {
        try await APIClient.shared.requestVoid(
            .post, "auth/signup-code", body: ["email": email])
    }

    // MARK: - Social sign-in

    /// Google client id comes from the server — never hardcoded.
    public func googleClientID() async throws -> String {
        let config: GoogleConfigResponse = try await APIClient.shared.request(
            .get, "auth/google/config")
        guard let clientId = config.clientId ?? config.googleClientId else {
            throw APIError.server("Google sign-in is not configured")
        }
        return clientId
    }

    public func googleSignIn(idToken: String) async throws {
        let newSession: AuthSession = try await APIClient.shared.request(
            .post, "auth/google", body: ["idToken": idToken])
        await saveSession(newSession)
    }

    /// NOTE: the backend contract lists no Apple sign-in endpoint yet — the
    /// server must add `POST /auth/apple` before this can work. The call is
    /// wired to that path so it starts working as soon as the server does.
    public func signInWithApple(identityToken: String) async throws {
        let newSession: AuthSession = try await APIClient.shared.request(
            .post, "auth/apple", body: ["identityToken": identityToken])
        await saveSession(newSession)
    }

    // MARK: - Email verification / password reset

    public func verifyEmail(code: String) async throws {
        try await APIClient.shared.requestVoid(
            .post, "auth/verify-email", body: ["code": code])
    }

    public func resendVerification() async throws {
        try await APIClient.shared.requestVoid(.post, "auth/resend-verification")
    }

    public func forgotPassword(email: String) async throws {
        try await APIClient.shared.requestVoid(
            .post, "auth/forgot-password", body: ["email": email])
    }

    public func resetPassword(email: String, code: String,
                              newPassword: String) async throws {
        try await APIClient.shared.requestVoid(
            .post, "auth/reset-password",
            body: ["email": email, "code": code, "newPassword": newPassword])
    }

    // MARK: - Current user / logout / refresh

    /// Refreshes `GET /auth/me` and updates the cached user.
    public func fetchMe() async throws {
        let user: User = try await APIClient.shared.request(.get, "auth/me")
        await MainActor.run { self.currentUser = user }
        if var current = session {
            current.user = user
            await saveSession(current)
        }
    }

    /// Best-effort server logout; the local session is cleared regardless.
    public func logout() async throws {
        if let refreshToken = session?.refreshToken {
            try? await APIClient.shared.requestVoid(
                .post, "auth/logout", body: ["refreshToken": refreshToken])
        }
        await clearLocalSession()
    }

    /// Rotates the token pair. Concurrent callers share one in-flight refresh
    /// — reusing an old refresh token would revoke the whole token family.
    public func refreshTokenIfNeeded() async throws {
        if let task = ongoingRefresh {
            return try await task.value
        }
        let task = Task<Void, Error> { try await self.performRefresh() }
        ongoingRefresh = task
        defer { ongoingRefresh = nil }
        return try await task.value
    }

    private func performRefresh() async throws {
        guard let refreshToken = session?.refreshToken else {
            throw APIError.unauthorized
        }
        let pair: TokenPair = try await APIClient.shared.request(
            .post, "auth/refresh", body: ["refreshToken": refreshToken],
            allowRetry: false)
        guard var current = session else { throw APIError.unauthorized }
        current.accessToken = pair.accessToken
        current.refreshToken = pair.refreshToken
        await saveSession(current)
    }
}
