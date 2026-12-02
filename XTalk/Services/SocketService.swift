import Foundation
import SocketIO

public struct ReadUpdate: Equatable {
    public var conversationId: String
    public var userId: String

    public init(conversationId: String, userId: String) {
        self.conversationId = conversationId
        self.userId = userId
    }
}

/// Socket.io realtime layer (`{base}/ws`, contract §5).
///
/// Realtime delivery is a convenience layer: REST stays the source of truth
/// (screens refetch after socket notifications, as on Android).
/// Auth is the handshake `auth.token` = JWT access token. Auto-reconnect is
/// disabled on purpose: on disconnect we refresh the (15-minute) access
/// token and rebuild the manager with a fresh token, then re-join rooms.
public final class SocketService: ObservableObject {

    public static let shared = SocketService()

    private static let socketBaseURL = URL(string: "https://xtalk-production.up.railway.app")!

    @Published public var isConnected: Bool = false
    @Published public var incomingMessage: ChatMessage?
    @Published public var typingUsers: [String: String] = [:]
    @Published public var liveViewers: [String: Int] = [:]
    @Published public var liveMessages: [LiveChatMessage] = []
    @Published public var giftBanner: GiftBannerEvent?
    @Published public var onlineUserIds: Set<String> = []
    @Published public var lastReadUpdate: ReadUpdate?

    private var manager: SocketManager?
    private var socket: SocketIOClient?
    private var joinedConversations: Set<String> = []
    private var joinedStreams: Set<String> = []
    private var shouldStayConnected = false

    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()

    private init() {}

    // MARK: - Connection

    public func connect() {
        guard let token = AuthService.shared.session?.accessToken, !token.isEmpty else {
            return
        }
        shouldStayConnected = true
        teardownSocket()
        let manager = SocketManager(
            socketURL: Self.socketBaseURL,
            config: [
                .log(false),
                .forceWebSocket(true),
                .path("/ws"),
                // Handshake auth. If the server's socket.io version requires
                // it, fall back to .connectParams(["token": token]).
                .auth(["token": token]),
                // No library auto-reconnect: we reconnect manually with a
                // fresh access token (see the .disconnect handler).
                .reconnects(false),
            ])
        self.manager = manager
        let socket = manager.defaultSocket
        self.socket = socket
        registerHandlers(on: socket)
        socket.connect()
    }

    public func disconnect() {
        shouldStayConnected = false
        joinedConversations.removeAll()
        joinedStreams.removeAll()
        teardownSocket()
        DispatchQueue.main.async { self.isConnected = false }
    }

    private func teardownSocket() {
        socket?.disconnect()
        socket = nil
        manager = nil
    }

    private func rejoinAll() {
        for conversationId in joinedConversations {
            socket?.emit("conversation:join", ["conversationId": conversationId])
        }
        for streamId in joinedStreams {
            socket?.emit("live:join", ["streamId": streamId])
        }
    }

    // MARK: - Server events

    private func registerHandlers(on socket: SocketIOClient) {
        socket.on(clientEvent: .connect) { [weak self] _, _ in
            guard let self else { return }
            DispatchQueue.main.async { self.isConnected = true }
            self.rejoinAll()
        }

        socket.on(clientEvent: .disconnect) { [weak self] _, _ in
            guard let self else { return }
            DispatchQueue.main.async { self.isConnected = false }
            // Reconnect with a fresh access token (15-minute TTL).
            guard self.shouldStayConnected else { return }
            Task {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard self.shouldStayConnected else { return }
                try? await AuthService.shared.refreshTokenIfNeeded()
                guard self.shouldStayConnected else { return }
                await MainActor.run { self.connect() }
            }
        }

        socket.on("message:new") { [weak self] data, _ in
            guard let self,
                  let message: ChatMessage = self.decodeFirst(data) else { return }
            DispatchQueue.main.async { self.incomingMessage = message }
        }

        socket.on("presence:online") { [weak self] data, _ in
            guard let self, let userId = self.dict(data)?["userId"] as? String else { return }
            DispatchQueue.main.async { self.onlineUserIds.insert(userId) }
        }

        socket.on("presence:offline") { [weak self] data, _ in
            guard let self, let userId = self.dict(data)?["userId"] as? String else { return }
            DispatchQueue.main.async { self.onlineUserIds.remove(userId) }
        }

        socket.on("typing") { [weak self] data, _ in
            guard let self, let payload = self.dict(data),
                  let conversationId = payload["conversationId"] as? String,
                  let userId = payload["userId"] as? String else { return }
            DispatchQueue.main.async {
                self.typingUsers[conversationId] = userId
                // Typing indicators expire after 5 s without a refresh.
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                    if self.typingUsers[conversationId] == userId {
                        self.typingUsers[conversationId] = nil
                    }
                }
            }
        }

        socket.on("read:update") { [weak self] data, _ in
            guard let self, let payload = self.dict(data),
                  let conversationId = payload["conversationId"] as? String,
                  let userId = payload["userId"] as? String else { return }
            DispatchQueue.main.async {
                self.lastReadUpdate = ReadUpdate(conversationId: conversationId, userId: userId)
            }
        }

        socket.on("live:viewers") { [weak self] data, _ in
            guard let self, let payload = self.dict(data),
                  let streamId = payload["streamId"] as? String,
                  let viewers = payload["viewers"] as? Int else { return }
            DispatchQueue.main.async { self.liveViewers[streamId] = viewers }
        }

        socket.on("live:message") { [weak self] data, _ in
            guard let self,
                  let message: LiveChatMessage = self.decodeFirst(data) else { return }
            DispatchQueue.main.async {
                self.liveMessages.append(message)
                if self.liveMessages.count > 200 {
                    self.liveMessages.removeFirst(self.liveMessages.count - 200)
                }
            }
        }

        socket.on("banner:gift") { [weak self] data, _ in
            guard let self,
                  let event: GiftBannerEvent = self.decodeFirst(data) else { return }
            DispatchQueue.main.async { self.giftBanner = event }
        }
    }

    // MARK: - Client events

    public func joinConversation(_ id: String) {
        joinedConversations.insert(id)
        socket?.emit("conversation:join", ["conversationId": id])
    }

    /// NOTE: on Android chat messages are sent via REST
    /// (`POST /conversations/:id/messages`), not over the socket. This emit
    /// follows contract §5.1 (`message:send`); screens should prefer the
    /// REST send and treat the socket as the delivery channel.
    public func sendMessage(conversationId: String, type: String,
                            body: String?, replyToId: String?) {
        var payload: [String: Any] = [
            "conversationId": conversationId,
            "type": type,
        ]
        if let body { payload["body"] = body }
        if let replyToId { payload["replyToId"] = replyToId }
        socket?.emit("message:send", payload)
    }

    public func sendTyping(conversationId: String) {
        socket?.emit("typing", ["conversationId": conversationId])
    }

    public func markRead(conversationId: String) {
        socket?.emit("read", ["conversationId": conversationId])
    }

    public func joinLive(_ streamId: String) {
        joinedStreams.insert(streamId)
        socket?.emit("live:join", ["streamId": streamId])
    }

    public func leaveLive(_ streamId: String) {
        joinedStreams.remove(streamId)
        socket?.emit("live:leave", ["streamId": streamId])
    }

    public func sendLiveMessage(streamId: String, body: String) {
        socket?.emit("live:message", ["streamId": streamId, "body": body])
    }

    // MARK: - Payload helpers

    private func dict(_ data: [Any]) -> [String: Any]? {
        data.first as? [String: Any]
    }

    private func decodeFirst<T: Decodable>(_ data: [Any], as type: T.Type = T.self) -> T? {
        guard let first = data.first,
              let jsonData = try? JSONSerialization.data(withJSONObject: first) else {
            return nil
        }
        return try? decoder.decode(T.self, from: jsonData)
    }
}
