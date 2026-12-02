import SwiftUI

// MARK: - DTOs

/// One seated participant in a voice room (from GET voice-rooms/{id}).
/// The server shape is not pinned field-by-field, so user display fields
/// are optional and may also arrive nested under `user`.
struct RoomSeatParticipant: Identifiable, Decodable {
    var id: String { userId }
    var userId: String
    var role: String
    var isMuted: Bool
    var joinedAt: String?
    var displayName: String?
    var photoUrl: String?
    var username: String?
    var level: Int?

    enum CodingKeys: String, CodingKey {
        case userId, role, isMuted, joinedAt, displayName, photoUrl, username, level, user
    }

    enum UserKeys: String, CodingKey {
        case id, displayName, photoUrl, username
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = (try? c.decode(String.self, forKey: .userId))
            ?? (try? c.decode(String.self, forKey: .user))
            ?? ""
        role = (try? c.decode(String.self, forKey: .role)) ?? "LISTENER"
        isMuted = (try? c.decode(Bool.self, forKey: .isMuted)) ?? false
        joinedAt = try c.decodeIfPresent(String.self, forKey: .joinedAt)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        photoUrl = try c.decodeIfPresent(String.self, forKey: .photoUrl)
        username = try c.decodeIfPresent(String.self, forKey: .username)
        level = try c.decodeIfPresent(Int.self, forKey: .level)
        if let user = try? c.nestedContainer(keyedBy: UserKeys.self, forKey: .user) {
            if userId.isEmpty { userId = (try? user.decode(String.self, forKey: .id)) ?? "" }
            if displayName == nil { displayName = try user.decodeIfPresent(String.self, forKey: .displayName) }
            if photoUrl == nil { photoUrl = try user.decodeIfPresent(String.self, forKey: .photoUrl) }
            if username == nil { username = try user.decodeIfPresent(String.self, forKey: .username) }
        }
    }
}

/// GET voice-rooms/{id} — the room detail polled every ~3 s while inside.
struct RoomDetail: Decodable {
    var id: String
    var hostId: String?
    var title: String?
    var description: String?
    var languageCode: String?
    var mode: String?
    var topic: String?
    var isPrivate: Bool?
    var theme: String?
    var notice: String?
    var status: String?
    var listenersCount: Int?
    var participants: [RoomSeatParticipant]?
    var stageRequests: [RoomSeatParticipant]?
    var hostName: String?
    var hostPhotoUrl: String?

    enum CodingKeys: String, CodingKey {
        case id, hostId, title, description, languageCode, mode, topic,
             isPrivate, theme, notice, status, listenersCount, participants,
             stageRequests, host, hostName
    }

    enum HostKeys: String, CodingKey { case displayName, username, photoUrl }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        hostId = try c.decodeIfPresent(String.self, forKey: .hostId)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        languageCode = try c.decodeIfPresent(String.self, forKey: .languageCode)
        mode = try c.decodeIfPresent(String.self, forKey: .mode)
        topic = try c.decodeIfPresent(String.self, forKey: .topic)
        isPrivate = try c.decodeIfPresent(Bool.self, forKey: .isPrivate)
        theme = try c.decodeIfPresent(String.self, forKey: .theme)
        notice = try c.decodeIfPresent(String.self, forKey: .notice)
        status = try c.decodeIfPresent(String.self, forKey: .status)
        listenersCount = try c.decodeIfPresent(Int.self, forKey: .listenersCount)
        participants = try c.decodeIfPresent([RoomSeatParticipant].self, forKey: .participants)
        stageRequests = try c.decodeIfPresent([RoomSeatParticipant].self, forKey: .stageRequests)
        hostName = try c.decodeIfPresent(String.self, forKey: .hostName)
        if let host = try? c.nestedContainer(keyedBy: HostKeys.self, forKey: .host) {
            if hostName == nil {
                hostName = try host.decodeIfPresent(String.self, forKey: .displayName)
                    ?? host.decodeIfPresent(String.self, forKey: .username)
            }
            hostPhotoUrl = try host.decodeIfPresent(String.self, forKey: .photoUrl)
        }
    }
}

/// POST voice-rooms/{id}/token — media token. `provider` is "livekit" or
/// "stream" (the Android DTO uses uppercase; both are accepted).
struct VoiceTokenResponse: Decodable {
    var token: String
    var url: String
    var provider: String?
    var apiKey: String?
    var callType: String?
    var callId: String?
    var userId: String?
    var role: String?
    var isMuted: Bool?
    var canPublish: Bool?

    var isStream: Bool { provider?.lowercased() == "stream" }
}

/// One gift event from GET economy/rooms/{id}/gifts.
struct RoomGiftEvent: Decodable {
    var id: String?
    var giftId: String?
    var giftName: String?
    var senderId: String?
    var senderName: String?
    var receiverId: String?
    var receiverName: String?
    var createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id, giftId, giftName, senderId, senderName, receiverId,
             receiverName, createdAt, gift, sender, receiver
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id)
        giftId = try c.decodeIfPresent(String.self, forKey: .giftId)
        giftName = try c.decodeIfPresent(String.self, forKey: .giftName)
        senderId = try c.decodeIfPresent(String.self, forKey: .senderId)
        senderName = try c.decodeIfPresent(String.self, forKey: .senderName)
        receiverId = try c.decodeIfPresent(String.self, forKey: .receiverId)
        receiverName = try c.decodeIfPresent(String.self, forKey: .receiverName)
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
    }
}

/// Host level and voice-time usage use the shared models:
/// `HostLevel` / `HostLevelTask` (Models/StoreModels.swift) and the
/// `VoiceUsageResponse` DTO below.

/// GET voice-usage — own voice-time usage today.
struct VoiceUsageResponse: Decodable {
    var joinMinutesUsed: Int?
    var joinMinutesLimit: Int?
    var hostingMinutesUsed: Int?
    var hostingMinutesLimit: Int?

    enum CodingKeys: String, CodingKey {
        case joinMinutesUsed, joinMinutes, joinMinutesLimit, joinLimit,
             hostingMinutesUsed, hostingMinutes, hostingMinutesLimit, hostingLimit
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        joinMinutesUsed = try c.decodeIfPresent(Int.self, forKey: .joinMinutesUsed)
            ?? c.decodeIfPresent(Int.self, forKey: .joinMinutes)
        joinMinutesLimit = try c.decodeIfPresent(Int.self, forKey: .joinMinutesLimit)
            ?? c.decodeIfPresent(Int.self, forKey: .joinLimit)
        hostingMinutesUsed = try c.decodeIfPresent(Int.self, forKey: .hostingMinutesUsed)
            ?? c.decodeIfPresent(Int.self, forKey: .hostingMinutes)
        hostingMinutesLimit = try c.decodeIfPresent(Int.self, forKey: .hostingMinutesLimit)
            ?? c.decodeIfPresent(Int.self, forKey: .hostingLimit)
    }
}

/// Room leaderboard rows use the shared `LeaderboardEntry` model
/// (Models/StoreModels.swift): displayName / username, score / coinsSpent.
///
/// Lucky bags use the shared `LuckyBag` model (Models/StoreModels.swift):
/// `claimedByMe` marks a claimed bag; there is no sender name field.

// MARK: - In-room chat store
//
// The shared LiveKitService / StreamVideoService contracts expose no
// data-channel or custom-event API, so in-room chat cannot be sent or
// received through them yet. This store holds the UI state and the one
// method a future service extension needs to call; the composer explains
// the limitation honestly instead of pretending to send.

@MainActor
final class RoomChatStore: ObservableObject {
    struct ChatMessage: Identifiable {
        var id = UUID()
        var senderName: String
        var body: String
        var isOwn: Bool
    }

    @Published var messages: [ChatMessage] = []
    /// True once a chat transport becomes available.
    @Published var transportAvailable = false

    func append(senderName: String, body: String, isOwn: Bool = false) {
        messages.append(ChatMessage(senderName: senderName, body: body, isOwn: isOwn))
        if messages.count > 200 { messages.removeFirst(messages.count - 200) }
    }
}

// MARK: - View model

@MainActor
final class RoomViewModel: ObservableObject {
    enum MicFx: String, CaseIterable {
        case off = "Off"
        case real = "Real"
        case beautiful = "Beautiful"
        case sweet = "Sweet"
    }

    let roomId: String

    @Published var detail: RoomDetail?
    @Published var isLoading = false
    @Published var isJoining = false
    @Published var isJoined = false
    @Published var audioConnected = false
    @Published var micOn = false
    @Published var canPublish = false
    @Published var myRole = "LISTENER"
    @Published var errorMessage: String?
    @Published var noticeMessage: String?
    @Published var gifts: [GiftItem] = []
    @Published var wallet: Wallet?
    @Published var giftEvents: [RoomGiftEvent] = []
    @Published var activeGift: GiftItem?
    @Published var leaderboard: [LeaderboardEntry] = []
    @Published var hostLevel: HostLevel?
    @Published var voiceUsage: VoiceUsageResponse?
    @Published var luckyBags: [LuckyBag] = []
    @Published var micFx: MicFx = .off
    @Published var micFxNote: String?
    @Published var stageRequested = false
    @Published var selectedSeat: RoomSeatParticipant?
    @Published var giftReceiver: RoomSeatParticipant?

    var chatStore = RoomChatStore()
    private var pollTask: Task<Void, Never>?
    private var giftSince: String?
    private var tokenProviderIsStream = false

    init(roomId: String) {
        self.roomId = roomId
    }

    var me: User? { AuthService.shared.currentUser }
    var myId: String? { me?.id }
    var isHost: Bool { detail?.hostId == myId }
    var isModerator: Bool {
        detail?.participants?.contains { $0.userId == myId && $0.role.uppercased() == "MODERATOR" } == true
    }
    var canModerate: Bool { isHost || isModerator }
    var mySeat: RoomSeatParticipant? {
        detail?.participants?.first { $0.userId == myId }
    }

    /// Seats: host first, then speakers, padded with empty seats to 8.
    var seats: [RoomSeatParticipant?] {
        let seated = (detail?.participants ?? [])
            .filter { ["HOST", "SPEAKER", "MODERATOR"].contains($0.role.uppercased()) }
            .sorted { a, b in
                let rank: (String) -> Int = { $0.uppercased() == "HOST" ? 0 : $0.uppercased() == "MODERATOR" ? 1 : 2 }
                return rank(a.role) < rank(b.role)
            }
        var result: [RoomSeatParticipant?] = seated.map { $0 }
        while result.count < 8 { result.append(nil) }
        return Array(result.prefix(8))
    }

    var listeners: [RoomSeatParticipant] {
        (detail?.participants ?? []).filter { $0.role.uppercased() == "LISTENER" }
    }

    // MARK: Lifecycle

    func enter() async {
        await loadDetail()
        await loadGifts()
        await loadWallet()
        await loadHostLevel()
        await loadVoiceUsage()
        await join()
        startPolling()
    }

    func leaveRoom() async {
        pollTask?.cancel()
        pollTask = nil
        if tokenProviderIsStream {
            StreamVideoService.shared.leave()
        } else {
            LiveKitService.shared.disconnect()
        }
        audioConnected = false
        if isJoined {
            isJoined = false
            try? await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/leave")
        }
        MiniPlayerStore.shared.clearIfRoom(roomId)
    }

    /// Stops the 3s detail polling without leaving the room (the user
    /// minimized the room — the mini-player keeps the session alive).
    func pausePolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// Mirrors the live session into the shell's mini-player.
    private func updateMiniPlayer() {
        let store = MiniPlayerStore.shared
        store.isInRoom = true
        store.roomId = roomId
        store.streamId = nil
        store.roomTitle = displayText(detail?.title)
        store.hostName = displayText(detail?.hostName)
        if let urlString = detail?.hostPhotoUrl, !urlString.isEmpty {
            store.hostAvatarURL = URL(string: urlString)
        } else {
            store.hostAvatarURL = nil
        }
        store.isMuted = !micOn
        store.isRoomVisible = true
        store.showsMuteButton = true
        store.onToggleMute = { [weak self] in Task { await self?.toggleMic() } }
        store.onLeave = { [weak self] in Task { await self?.leaveRoom() } }
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                guard !Task.isCancelled else { return }
                await loadDetail()
                await pollGiftFeed()
            }
        }
    }

    // MARK: REST

    func loadDetail() async {
        do {
            detail = try await APIClient.shared.request(.get, "voice-rooms/\(roomId)")
        } catch {
            // Polling failures are transient; keep the last good state.
            if detail == nil { errorMessage = userFacingError(error) }
        }
    }

    func join() async {
        guard !isJoined else { return }
        isJoining = true
        errorMessage = nil
        defer { isJoining = false }
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/join")
            isJoined = true
            let token: VoiceTokenResponse = try await APIClient.shared.request(.post, "voice-rooms/\(roomId)/token")
            tokenProviderIsStream = token.isStream
            myRole = token.role?.uppercased() ?? "LISTENER"
            canPublish = token.canPublish ?? (myRole != "LISTENER")
            micOn = !(token.isMuted ?? false)
            if token.isStream {
                guard let apiKey = token.apiKey else {
                    throw APIError.server(L("The server did not return a Stream API key."))
                }
                try await StreamVideoService.shared.connect(
                    apiKey: apiKey,
                    userId: token.userId ?? myId ?? "",
                    userName: me?.profile?.displayName ?? me?.username ?? "",
                    token: token.token,
                    callId: token.callId ?? roomId
                )
                audioConnected = StreamVideoService.shared.isConnected
            } else {
                try await LiveKitService.shared.connect(url: token.url, token: token.token)
                audioConnected = LiveKitService.shared.isConnected
                if canPublish {
                    try? await LiveKitService.shared.setMicrophoneEnabled(micOn)
                }
            }
            await loadDetail()
            updateMiniPlayer()
        } catch {
            // 403 ROOM_TIME_LIMIT carries the server's own message and is
            // shown verbatim; 429 VOICE_FULL means the room is full.
            if let api = error as? APIError, case .forbidden(let message) = api {
                errorMessage = message ?? L("The host's daily room-time limit has been reached.")
            } else {
                errorMessage = userFacingError(error)
            }
            isJoined = false
        }
    }

    func toggleMic() async {
        guard canPublish else {
            errorMessage = L("You are a listener. Request the stage to speak.")
            return
        }
        if tokenProviderIsStream {
            // The shared StreamVideoService exposes no microphone control.
            errorMessage = L("Microphone control is not available for Stream rooms in this build yet.")
            return
        }
        do {
            let next = !micOn
            try await LiveKitService.shared.setMicrophoneEnabled(next)
            micOn = next
            MiniPlayerStore.shared.isMuted = !next
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func leaveSeat() async {
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/seat/leave")
            myRole = "LISTENER"
            canPublish = false
            await loadDetail()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    // MARK: Stage

    func requestStage() async {
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/stage/request")
            stageRequested = true
            noticeMessage = L("Stage request sent. The host will decide.")
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func cancelStageRequest() async {
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/stage/cancel")
            stageRequested = false
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func inviteToStage(_ participant: RoomSeatParticipant) async {
        struct InviteBody: Encodable { var userId: String }
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/stage/invite", body: InviteBody(userId: participant.userId))
            noticeMessage = L("Stage invitation sent to \(participant.displayName ?? "").")
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func acceptInvite() async {
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/stage/invite/accept")
            myRole = "SPEAKER"
            canPublish = true
            await loadDetail()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func declineInvite() async {
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/stage/invite/decline")
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func rejectStageRequest(_ participant: RoomSeatParticipant) async {
        struct RejectBody: Encodable { var userId: String }
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/stage/reject", body: RejectBody(userId: participant.userId))
            await loadDetail()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    // MARK: Moderation

    func muteParticipant(_ participant: RoomSeatParticipant) async {
        struct UserBody: Encodable { var userId: String }
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/mute", body: UserBody(userId: participant.userId))
            await loadDetail()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func unmuteParticipant(_ participant: RoomSeatParticipant) async {
        struct UserBody: Encodable { var userId: String }
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/unmute", body: UserBody(userId: participant.userId))
            await loadDetail()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func kickParticipant(_ participant: RoomSeatParticipant) async {
        struct UserBody: Encodable { var userId: String }
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/remove", body: UserBody(userId: participant.userId))
            await loadDetail()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func addModerator(_ participant: RoomSeatParticipant) async {
        struct UserBody: Encodable { var userId: String }
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/moderators/add", body: UserBody(userId: participant.userId))
            noticeMessage = L("\(participant.displayName ?? "") is now a moderator.")
            await loadDetail()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    // MARK: Room management (host)

    func setTheme(_ themeId: String) async {
        struct ThemeBody: Encodable { var theme: String }
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/theme", body: ThemeBody(theme: themeId))
            await loadDetail()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func setNotice(_ text: String) async {
        struct NoticeBody: Encodable { var text: String }
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/notice", body: NoticeBody(text: text))
            await loadDetail()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func closeRoom() async {
        do {
            try await APIClient.shared.requestVoid(.post, "voice-rooms/\(roomId)/close")
            await leaveRoom()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    // MARK: Gifts

    func loadGifts() async {
        do {
            let response: FlexibleList<GiftItem> = try await APIClient.shared.request(.get, "economy/gifts")
            gifts = response.results
        } catch {
            // The gift catalogue is not fatal to the room.
            if gifts.isEmpty { errorMessage = userFacingError(error) }
        }
    }

    func loadWallet() async {
        wallet = try? await APIClient.shared.request(.get, "economy/me")
    }

    func sendGift(_ gift: GiftItem, to receiver: RoomSeatParticipant) async {
        struct SendGiftBody: Encodable {
            var roomId: String
            var receiverId: String
            var giftId: String
        }
        do {
            try await APIClient.shared.requestVoid(
                .post, "economy/gifts/send",
                body: SendGiftBody(roomId: roomId, receiverId: receiver.userId, giftId: gift.id)
            )
            activeGift = gift
            await loadWallet()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    private func pollGiftFeed() async {
        var query: [String: String] = [:]
        if let since = giftSince { query["since"] = since }
        guard let response: FlexibleList<RoomGiftEvent> = try? await APIClient.shared.request(.get, "economy/rooms/\(roomId)/gifts", query: query.isEmpty ? nil : query) else { return }
        let fresh = response.results
        guard !fresh.isEmpty else { return }
        giftEvents.append(contentsOf: fresh)
        if giftEvents.count > 100 { giftEvents.removeFirst(giftEvents.count - 100) }
        giftSince = fresh.compactMap(\.createdAt).max()
        // Show the effect for a gift sent to someone in this room.
        if let latest = fresh.last, let giftId = latest.giftId,
           let gift = gifts.first(where: { $0.id == giftId }) {
            activeGift = gift
        }
    }

    func loadLeaderboard() async {
        do {
            let response: FlexibleList<LeaderboardEntry> = try await APIClient.shared.request(.get, "economy/rooms/\(roomId)/leaderboard")
            leaderboard = response.results
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    // MARK: Host level / usage

    func loadHostLevel() async {
        hostLevel = try? await APIClient.shared.request(.get, "host-level/me")
    }

    func loadVoiceUsage() async {
        voiceUsage = try? await APIClient.shared.request(.get, "voice-usage")
    }

    func claimHostTask(key: String) async {
        struct ClaimBody: Encodable { var key: String }
        do {
            try await APIClient.shared.requestVoid(.post, "host-level/claim", body: ClaimBody(key: key))
            await loadHostLevel()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    // MARK: Lucky bags

    func loadLuckyBags() async {
        do {
            let response: FlexibleList<LuckyBag> = try await APIClient.shared.request(.get, "lucky-bag/room/\(roomId)")
            luckyBags = response.results
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func claimLuckyBag(_ bag: LuckyBag) async {
        do {
            try await APIClient.shared.requestVoid(.post, "lucky-bag/\(bag.id)/claim")
            noticeMessage = L("Lucky bag claimed!")
            await loadLuckyBags()
            await loadWallet()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    // MARK: Mic FX

    /// Mic effects are applied in the LiveKit capture path on Android.
    /// The shared iOS audio service exposes no audio-processor hook, so
    /// only Off is really applied; other choices are reported honestly
    /// instead of pretending to change the voice.
    func selectMicFx(_ fx: MicFx) {
        if fx == .off {
            micFx = .off
            micFxNote = nil
            return
        }
        micFx = .off
        micFxNote = L("Mic effect “\(fx.rawValue)” is not available yet — the audio service in this build has no voice-effect processor. Your voice stays unchanged (Off).")
    }
}

// MARK: - View

/// The voice room: 8-seat grid (host seat 1, top-right), LiveKit (primary)
/// or Stream (server-chosen) audio, stage, moderation, gifts, lucky bags,
/// host level, themes and the golden heart canvas. Room state is polled
/// every ~3 s like Android. Mirrors Android VoiceRoomsScreen (in-room UI).
struct RoomView: View {
    var roomId: String

    @StateObject private var vm: RoomViewModel
    @ObservedObject private var themeManager = ThemeManager.shared
    @ObservedObject private var liveKit = LiveKitService.shared
    @Environment(\.dismiss) private var dismiss

    @State private var showGiftSheet = false
    @State private var showLeaderboard = false
    @State private var showHostLevel = false
    @State private var showThemes = false
    @State private var showMicFx = false
    @State private var showLuckyBag = false
    @State private var showNoticeEditor = false
    @State private var noticeDraft = ""
    @State private var showRoomInfo = false
    @State private var showCloseConfirm = false
    @State private var showLeaveConfirm = false
    @State private var showChat = false
    @State private var showSelectedProfile = false

    init(roomId: String) {
        self.roomId = roomId
        _vm = StateObject(wrappedValue: RoomViewModel(roomId: roomId))
    }

    var body: some View {
        let t = themeManager.theme
        ZStack {
            RoomTheme(themeId: vm.detail?.theme ?? "default").gradient
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                ScrollView {
                    VStack(spacing: 12) {
                        if let notice = vm.detail?.notice, !notice.isEmpty {
                            noticeCard(notice)
                        }
                        if let error = vm.errorMessage {
                            Text(error)
                                .font(.system(size: 13))
                                .foregroundColor(.white)
                                .padding(10)
                                .frame(maxWidth: .infinity)
                                .background(Color.red.opacity(0.75))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .padding(.horizontal, 16)
                        }
                        if let notice = vm.noticeMessage {
                            Text(notice)
                                .font(.system(size: 13))
                                .foregroundColor(.white)
                                .padding(10)
                                .frame(maxWidth: .infinity)
                                .background(Color.black.opacity(0.5))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .padding(.horizontal, 16)
                        }

                        // Golden heart canvas (programmatic, 110pt heart).
                        GoldenHeartCanvas()
                            .frame(height: 150)

                        // 8-seat grid, forced RTL so the host seat is
                        // top-right, exactly like Android's room canvas.
                        seatGrid

                        if vm.isLoading && vm.detail == nil {
                            ProgressView(L("Loading room…")).tint(.white)
                        } else if !vm.isJoined {
                            Button(action: { Task { await vm.join() } }) {
                                HStack {
                                    if vm.isJoining { ProgressView().tint(.white) }
                                    Text(L("Join room"))
                                        .font(.system(size: 16, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(t.primary)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .padding(.horizontal, 16)
                            .disabled(vm.isJoining)
                        }

                        // Stage requests (host / moderator view).
                        if vm.canModerate, let requests = vm.detail?.stageRequests, !requests.isEmpty {
                            stageRequestsCard(requests)
                        }

                        // Recent gifts in the room.
                        if !vm.giftEvents.isEmpty {
                            giftFeedCard
                        }
                    }
                    .padding(.bottom, 12)
                }

                bottomControls
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(vm.detail?.title ?? L("Voice room"))
        .toolbarBackground(.hidden, for: .navigationBar)
        .task { await vm.enter() }
        .onAppear { MiniPlayerStore.shared.isRoomVisible = true }
        .onDisappear {
            // Minimizing (tab switch / back) keeps the session alive under
            // the mini-player; only the Leave button / host Close ends it.
            MiniPlayerStore.shared.isRoomVisible = false
            Task { await vm.pausePolling() }
        }
        .navigationDestination(isPresented: $showSelectedProfile) {
            if let seat = vm.selectedSeat {
                UserProfileView(userId: seat.userId)
            }
        }
        .fullScreenCover(isPresented: $showChat) {
            RoomChatSheet(vm: vm)
        }
        .sheet(isPresented: $showGiftSheet) {
            GiftSheet(vm: vm)
        }
        .sheet(isPresented: $showLeaderboard) {
            RoomLeaderboardSheet(vm: vm)
        }
        .sheet(isPresented: $showHostLevel) {
            HostLevelSheet(vm: vm)
        }
        .sheet(isPresented: $showThemes) {
            RoomThemesSheet(vm: vm)
        }
        .sheet(isPresented: $showMicFx) {
            MicFxSheet(vm: vm)
        }
        .sheet(isPresented: $showLuckyBag) {
            LuckyBagSheet(vm: vm)
        }
        .sheet(isPresented: $showRoomInfo) {
            RoomInfoSheet(vm: vm)
        }
        .alert(L("Close this room?"), isPresented: $showCloseConfirm) {
            Button(L("Close room"), role: .destructive) {
                Task {
                    await vm.closeRoom()
                    dismiss()
                }
            }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("Everyone will be removed from the room."))
        }
        .alert(L("Leave the room?"), isPresented: $showLeaveConfirm) {
            Button(L("Leave"), role: .destructive) { Task { await vm.leaveRoom() } }
            Button(L("Stay"), role: .cancel) {}
        }
        .sheet(isPresented: $showNoticeEditor) {
            noticeEditorSheet
        }
        .overlay {
            if let gift = vm.activeGift {
                GiftEffectView(gift: gift)
                    .onTapGesture { vm.activeGift = nil }
            }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "headphones")
                Text("\(vm.detail?.listenersCount ?? 0)")
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.35))
            .clipShape(Capsule())

            if let lang = vm.detail?.languageCode {
                Text(lang.uppercased())
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.35))
                    .clipShape(Capsule())
            }
            if let mode = vm.detail?.mode {
                Text(mode == "music" ? L("Music") : L("Chat"))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.35))
                    .clipShape(Capsule())
            }

            Spacer()

            Button(action: { showRoomInfo = true }) {
                Image(systemName: "info.circle")
                    .font(.system(size: 20))
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
                    .background(Color.black.opacity(0.35))
                    .clipShape(Circle())
            }
            Menu {
                if vm.isHost {
                    Button(L("Set room notice")) {
                        noticeDraft = vm.detail?.notice ?? ""
                        showNoticeEditor = true
                    }
                    Button(L("Change theme")) { showThemes = true }
                    Button(L("Close room"), role: .destructive) { showCloseConfirm = true }
                }
                Button(L("Host level")) { showHostLevel = true }
                Button(L("Leaderboard")) {
                    Task { await vm.loadLeaderboard() }
                    showLeaderboard = true
                }
                Button(L("Leave room"), role: .destructive) { showLeaveConfirm = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20))
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
                    .background(Color.black.opacity(0.35))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func noticeCard(_ notice: String) -> some View {
        HStack(spacing: 10) {
            Text(L("Notice"))
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color(red: 0.96, green: 0.72, blue: 0.18))
                .foregroundColor(.black)
                .clipShape(Capsule())
            Text(notice)
                .font(.system(size: 13))
                .foregroundColor(.white)
                .lineLimit(3)
            Spacer()
            Image(systemName: "megaphone")
                .foregroundColor(.white.opacity(0.8))
        }
        .padding(12)
        .background(Color.black.opacity(0.4))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
    }

    // MARK: Seats

    private var seatGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
        return LazyVGrid(columns: columns, spacing: 14) {
            ForEach(Array(vm.seats.enumerated()), id: \.offset) { index, seat in
                SeatView(
                    seat: seat,
                    isHostSeat: index == 0,
                    isSpeaking: seat.map { isSpeaking($0.userId) } ?? false,
                    isMe: seat?.userId == vm.myId,
                    onTap: {
                        if let seat { vm.selectedSeat = seat }
                    }
                )
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .padding(.horizontal, 16)
        .confirmationDialog(
            vm.selectedSeat.map { L("Seat: \($0.displayName ?? $0.username ?? "")") } ?? "",
            isPresented: Binding(
                get: { vm.selectedSeat != nil },
                set: { if !$0 { vm.selectedSeat = nil } }
            )
        ) {
            seatActions
        }
    }

    @ViewBuilder
    private var seatActions: some View {
        if let seat = vm.selectedSeat {
            if seat.userId != vm.myId {
                Button(L("View profile")) { showSelectedProfile = true }
                if vm.canModerate {
                    if seat.isMuted {
                        Button(L("Unmute")) { Task { await vm.unmuteParticipant(seat) } }
                    } else {
                        Button(L("Mute")) { Task { await vm.muteParticipant(seat) } }
                    }
                    if seat.role.uppercased() == "LISTENER" {
                        Button(L("Invite to stage")) { Task { await vm.inviteToStage(seat) } }
                    }
                    if vm.isHost && seat.role.uppercased() != "MODERATOR" {
                        Button(L("Make moderator")) { Task { await vm.addModerator(seat) } }
                    }
                    Button(L("Kick from room"), role: .destructive) { Task { await vm.kickParticipant(seat) } }
                }
            } else {
                if vm.mySeat != nil && !vm.isHost {
                    Button(L("Leave the stage")) { Task { await vm.leaveSeat() } }
                }
                Button(L("Send a gift")) {
                    vm.giftReceiver = seat
                    showGiftSheet = true
                }
            }
            Button(L("Cancel"), role: .cancel) { vm.selectedSeat = nil }
        }
    }

    private func isSpeaking(_ userId: String) -> Bool {
        liveKit.participants.contains { $0.userId == userId && $0.isSpeaking }
    }

    // MARK: Stage requests / gift feed

    private func stageRequestsCard(_ requests: [RoomSeatParticipant]) -> some View {
        let t = themeManager.theme
        return VStack(alignment: .leading, spacing: 10) {
            Text(L("Stage requests"))
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
            ForEach(requests) { request in
                HStack(spacing: 10) {
                    AvatarImageView(photoUrl: request.photoUrl, displayName: request.displayName, size: 36)
                    Text(request.displayName ?? request.username ?? L("User"))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white)
                    Spacer()
                    Button(L("Accept")) {
                        Task { await vm.inviteToStage(request) }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(t.success)
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                    Button(L("Reject")) {
                        Task { await vm.rejectStageRequest(request) }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.2))
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                }
            }
        }
        .padding(14)
        .background(Color.black.opacity(0.4))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
    }

    private var giftFeedCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(vm.giftEvents.suffix(3).enumerated()), id: \.offset) { _, event in
                HStack(spacing: 6) {
                    Image(systemName: "gift.fill")
                        .foregroundColor(Color(red: 0.96, green: 0.72, blue: 0.18))
                    Text("\(event.senderName ?? L("Someone")) → \(event.receiverName ?? L("Someone")): \(event.giftName ?? L("a gift"))")
                        .font(.system(size: 13))
                        .foregroundColor(.white)
                }
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.4))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
    }

    // MARK: Bottom controls

    private var bottomControls: some View {
        let t = themeManager.theme
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button(action: { Task { await vm.toggleMic() } }) {
                    Image(systemName: vm.micOn ? "mic.fill" : "mic.slash.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                        .frame(width: 52, height: 52)
                        .background(vm.micOn ? t.primary : Color.black.opacity(0.5))
                        .clipShape(Circle())
                }
                .disabled(!vm.canPublish)
                .opacity(vm.canPublish ? 1 : 0.5)

                Button(action: {
                    vm.giftReceiver = vm.detail?.participants?.first { $0.userId == vm.detail?.hostId }
                    showGiftSheet = true
                }) {
                    Image(systemName: "gift.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                        .frame(width: 52, height: 52)
                        .background(Color.black.opacity(0.5))
                        .clipShape(Circle())
                }

                Button(action: {
                    if vm.stageRequested {
                        Task { await vm.cancelStageRequest() }
                    } else {
                        Task { await vm.requestStage() }
                    }
                }) {
                    Image(systemName: "hand.raised.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                        .frame(width: 52, height: 52)
                        .background(vm.stageRequested ? t.amber : Color.black.opacity(0.5))
                        .clipShape(Circle())
                }
                .disabled(vm.myRole != "LISTENER" || !vm.isJoined)

                Button(action: { showMicFx = true }) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                        .frame(width: 52, height: 52)
                        .background(Color.black.opacity(0.5))
                        .clipShape(Circle())
                }

                Button(action: { showLuckyBag = true }) {
                    Image(systemName: "bag.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                        .frame(width: 52, height: 52)
                        .background(Color.black.opacity(0.5))
                        .clipShape(Circle())
                }

                Button(action: { showChat = true }) {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                        .frame(width: 52, height: 52)
                        .background(Color.black.opacity(0.5))
                        .clipShape(Circle())
                }

                Spacer()

                Button(action: { showLeaveConfirm = true }) {
                    Image(systemName: "phone.down.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                        .frame(width: 52, height: 52)
                        .background(Color.red)
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 16)

            if vm.myRole == "LISTENER" && vm.isJoined {
                Text(L("You are listening. Raise your hand to request the stage."))
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.8))
            }
            if let fxNote = vm.micFxNote {
                Text(fxNote)
                    .font(.system(size: 12))
                    .foregroundColor(.white)
                    .padding(8)
                    .background(Color.black.opacity(0.5))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal, 16)
            }
        }
        .padding(.bottom, 12)
        .padding(.top, 8)
        .background(Color.black.opacity(0.25))
    }

    // MARK: Sheets

    private var noticeEditorSheet: some View {
        let t = themeManager.theme
        return NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Room notice"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(t.text)
                TextField(L("Guidelines for this room (up to 500 characters)"), text: $noticeDraft, axis: .vertical)
                    .lineLimit(4...8)
                    .modifier(XTextFieldStyle())
                Button(action: {
                    Task { await vm.setNotice(noticeDraft) }
                    showNoticeEditor = false
                }) {
                    Text(L("Save notice"))
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(t.primary)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Spacer()
            }
            .padding(20)
            .background(t.bg.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { showNoticeEditor = false }
                }
            }
        }
    }
}

// MARK: - Seat

struct SeatView: View {
    var seat: RoomSeatParticipant?
    var isHostSeat: Bool
    var isSpeaking: Bool
    var isMe: Bool
    var onTap: () -> Void

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        let t = themeManager.theme
        Button(action: onTap) {
            VStack(spacing: 5) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        Circle()
                            .fill(t.seat)
                            .frame(width: 68, height: 68)
                        if let seat {
                            AvatarImageView(photoUrl: seat.photoUrl, displayName: seat.displayName, size: 62)
                        } else {
                            Image(systemName: "plus")
                                .font(.system(size: 20))
                                .foregroundColor(.white.opacity(0.6))
                        }
                    }
                    .overlay(
                        Circle()
                            .stroke(isSpeaking ? Color.green : Color.clear, lineWidth: 3)
                            .frame(width: 68, height: 68)
                    )
                    .overlay(
                        // Host seat: double icy frost ring (Android).
                        Group {
                            if isHostSeat && seat != nil {
                                Circle()
                                    .stroke(Color.white.opacity(0.85), lineWidth: 2)
                                    .frame(width: 76, height: 76)
                                Circle()
                                    .stroke(Color(red: 0.75, green: 0.91, blue: 1.0).opacity(0.6), lineWidth: 1.5)
                                    .frame(width: 82, height: 82)
                            }
                        }
                    )
                    if let seat, seat.role.uppercased() == "HOST" {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 13))
                            .foregroundColor(Color(red: 0.96, green: 0.72, blue: 0.18))
                            .background(Circle().fill(Color.black.opacity(0.6)).frame(width: 22, height: 22))
                            .offset(x: 4, y: -4)
                    }
                    if let seat, seat.isMuted {
                        Image(systemName: "mic.slash.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.white)
                            .padding(4)
                            .background(Circle().fill(Color.red))
                            .offset(x: 2, y: 52)
                    }
                }
                if let seat {
                    Text(seat.displayName ?? seat.username ?? L("User"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .frame(width: 76)
                    HStack(spacing: 3) {
                        if let level = seat.level {
                            Text("Lv \(level)")
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(t.primary)
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }
                        if seat.role.uppercased() == "MODERATOR" {
                            Text(L("Mod"))
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(red: 0.12, green: 0.53, blue: 0.90))
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }
                        if isMe {
                            Text(L("You"))
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.25))
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }
                    }
                } else {
                    Text(L("Empty"))
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.6))
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Golden heart canvas

/// Programmatic golden heart with ribbons and sparkles, mirroring Android's
/// GoldenRoomBackdrop / GoldenHeartBubbles (110pt heart, centred).
struct GoldenHeartCanvas: View {
    @State private var phase = 0.0

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            // Curved golden ribbons behind the heart.
            for i in 0..<3 {
                var ribbon = Path()
                let y = center.y - 40 + CGFloat(i) * 40
                ribbon.move(to: CGPoint(x: 0, y: y))
                ribbon.addCurve(
                    to: CGPoint(x: size.width, y: y - 24),
                    control1: CGPoint(x: size.width * 0.33, y: y + 30),
                    control2: CGPoint(x: size.width * 0.66, y: y - 50)
                )
                context.stroke(
                    ribbon,
                    with: .color(Color(red: 0.96, green: 0.72, blue: 0.18).opacity(0.35 - Double(i) * 0.08)),
                    style: StrokeStyle(lineWidth: 10 - CGFloat(i) * 2, lineCap: .round)
                )
            }
            // The heart, 110pt, centred.
            let heartSize: CGFloat = 110
            let heart = heartPath(center: center, size: heartSize)
            context.fill(
                heart,
                with: .linearGradient(
                    Gradient(colors: [Color(red: 1.0, green: 0.82, blue: 0.36), Color(red: 0.96, green: 0.72, blue: 0.18)]),
                    startPoint: CGPoint(x: center.x, y: center.y - heartSize / 2),
                    endPoint: CGPoint(x: center.x, y: center.y + heartSize / 2)
                )
            )
            // Sparkles.
            var rng = SeededRandom(seed: 42)
            for _ in 0..<24 {
                let x = CGFloat(rng.next()) * size.width
                let y = CGFloat(rng.next()) * size.height
                let r = 1 + CGFloat(rng.next()) * 2.5
                let dot = Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2))
                context.fill(dot, with: .color(.white.opacity(0.25 + Double(rng.next()) * 0.5)))
            }
        }
        .frame(height: 150)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                phase = 1
            }
        }
        .scaleEffect(1 + phase * 0.04)
    }

    private func heartPath(center: CGPoint, size: CGFloat) -> Path {
        let s = size / 100
        var path = Path()
        path.move(to: CGPoint(x: center.x, y: center.y + 32 * s))
        path.addCurve(to: CGPoint(x: center.x - 48 * s, y: center.y - 6 * s),
                      control1: CGPoint(x: center.x - 18 * s, y: center.y + 12 * s),
                      control2: CGPoint(x: center.x - 48 * s, y: center.y + 14 * s))
        path.addCurve(to: CGPoint(x: center.x - 22 * s, y: center.y - 34 * s),
                      control1: CGPoint(x: center.x - 48 * s, y: center.y - 26 * s),
                      control2: CGPoint(x: center.x - 40 * s, y: center.y - 36 * s))
        path.addCurve(to: CGPoint(x: center.x, y: center.y - 14 * s),
                      control1: CGPoint(x: center.x - 10 * s, y: center.y - 34 * s),
                      control2: CGPoint(x: center.x, y: center.y - 26 * s))
        path.addCurve(to: CGPoint(x: center.x + 22 * s, y: center.y - 34 * s),
                      control1: CGPoint(x: center.x, y: center.y - 26 * s),
                      control2: CGPoint(x: center.x + 10 * s, y: center.y - 34 * s))
        path.addCurve(to: CGPoint(x: center.x + 48 * s, y: center.y - 6 * s),
                      control1: CGPoint(x: center.x + 40 * s, y: center.y - 36 * s),
                      control2: CGPoint(x: center.x + 48 * s, y: center.y - 26 * s))
        path.addCurve(to: CGPoint(x: center.x, y: center.y + 32 * s),
                      control1: CGPoint(x: center.x + 48 * s, y: center.y + 14 * s),
                      control2: CGPoint(x: center.x + 18 * s, y: center.y + 12 * s))
        path.closeSubpath()
        return path
    }
}

/// Tiny deterministic pseudo-random generator so the sparkles are stable
/// between draws.
private struct SeededRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 11) & 0x1FFF_FFFF_FFFF) / Double(0x1FFF_FFFF_FFFF)
    }
}

// MARK: - Sheets

struct GiftSheet: View {
    @ObservedObject var vm: RoomViewModel
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var selectedGift: GiftItem?
    @State private var selectedReceiver: RoomSeatParticipant?

    private var receiver: RoomSeatParticipant? {
        selectedReceiver ?? vm.giftReceiver
            ?? vm.detail?.participants?.first { $0.userId == vm.detail?.hostId }
    }

    private var tieredGifts: [(title: String, gifts: [GiftItem])] {
        let sorted = vm.gifts.sorted { ($0.price ?? 0) < ($1.price ?? 0) }
        return [
            (L("Common"), sorted.filter { ($0.price ?? 0) < 100 }),
            (L("Rare"), sorted.filter { ($0.price ?? 0) >= 100 && ($0.price ?? 0) < 500 }),
            (L("Legendary"), sorted.filter { ($0.price ?? 0) >= 500 && ($0.price ?? 0) < 2000 }),
            (L("Exclusive"), sorted.filter { ($0.price ?? 0) >= 2000 }),
        ].filter { !$0.gifts.isEmpty }
    }

    var body: some View {
        let t = themeManager.theme
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "bitcoinsign.circle.fill")
                        .foregroundColor(t.amber)
                    Text(L("Balance: \(vm.wallet?.coins ?? 0) coins"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(t.text)
                    Spacer()
                    if let receiver {
                        Menu {
                            ForEach(vm.seats.compactMap { $0 }) { seat in
                                Button(seat.displayName ?? seat.username ?? "") {
                                    selectedReceiver = seat
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(L("To: \(receiver.displayName ?? receiver.username ?? "")"))
                                Image(systemName: "chevron.down").font(.system(size: 11))
                            }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(t.primary)
                        }
                    }
                }
                .padding(16)

                if vm.gifts.isEmpty {
                    Spacer()
                    Text(L("No gifts in the catalogue right now."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(tieredGifts, id: \.title) { tier in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(tier.title)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(t.text)
                                        .padding(.horizontal, 16)
                                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                                        ForEach(tier.gifts) { gift in
                                            Button(action: { selectedGift = gift }) {
                                                VStack(spacing: 4) {
                                                    GiftThumbView(gift: gift, size: 52)
                                                    Text(gift.name ?? L("Gift"))
                                                        .font(.system(size: 11, weight: .medium))
                                                        .foregroundColor(t.text)
                                                        .lineLimit(1)
                                                    HStack(spacing: 2) {
                                                        Image(systemName: "bitcoinsign.circle.fill")
                                                            .font(.system(size: 10))
                                                            .foregroundColor(t.amber)
                                                        Text("\(gift.price ?? 0)")
                                                            .font(.system(size: 11, weight: .semibold))
                                                            .foregroundColor(t.text)
                                                    }
                                                }
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 8)
                                                .background(selectedGift?.id == gift.id ? t.primary.opacity(0.25) : t.surfaceHigh)
                                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        }
                        .padding(.bottom, 16)
                    }
                }

                if let gift = selectedGift, let receiver {
                    let price = gift.price ?? 0
                    let affordable = (vm.wallet?.coins ?? 0) >= price
                    Button(action: {
                        Task {
                            await vm.sendGift(gift, to: receiver)
                            dismiss()
                        }
                    }) {
                        Text(L("Send \(gift.name ?? L("Gift")) for \(price) coins"))
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(affordable ? t.primary : t.surfaceHigh)
                            .foregroundColor(affordable ? .white : t.textDim)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(!affordable)
                    .padding(16)
                }
            }
            .background(t.bg.ignoresSafeArea())
            .navigationTitle(L("Send a gift"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { dismiss() }
                }
            }
        }
    }
}

/// Small gift thumbnail: remote image when the catalogue provides one,
/// otherwise the gift emoji.
struct GiftThumbView: View {
    var gift: GiftItem
    var size: CGFloat

    var body: some View {
        let imageUrl = gift.imageUrl ?? "https://pub-fc34ba44f98348eea53d381866f420f3.r2.dev/gifts/v118/\(gift.id).webp"
        AsyncImage(url: URL(string: imageUrl)) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFit()
            default:
                Text(gift.emoji ?? "🎁")
                    .font(.system(size: size * 0.6))
            }
        }
        .frame(width: size, height: size)
    }
}

struct RoomLeaderboardSheet: View {
    @ObservedObject var vm: RoomViewModel
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = themeManager.theme
        NavigationStack {
            List {
                if vm.leaderboard.isEmpty {
                    Text(L("No gifts sent in this room yet."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                }
                ForEach(Array(vm.leaderboard.enumerated()), id: \.offset) { index, row in
                    HStack(spacing: 12) {
                        Text("\(index + 1)")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(index == 0 ? t.amber : t.text)
                            .frame(width: 28)
                        AvatarImageView(photoUrl: row.photoUrl, displayName: row.displayName ?? row.username, size: 40)
                        Text(row.displayName ?? row.username ?? L("User"))
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(t.text)
                        Spacer()
                        Text("\(row.score ?? row.coinsSpent ?? 0)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(t.amber)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(t.bg.ignoresSafeArea())
            .navigationTitle(L("Room leaderboard"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { dismiss() }
                }
            }
        }
    }
}

struct HostLevelSheet: View {
    @ObservedObject var vm: RoomViewModel
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = themeManager.theme
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let level = vm.hostLevel {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L("Host level \(level.level ?? 1)"))
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(t.text)
                            Text(L("Hosting limit: \(level.minutesPerDay ?? 60) minutes per day"))
                                .font(.system(size: 14))
                                .foregroundColor(t.textDim)
                            if let usage = vm.voiceUsage {
                                Text(L("Used today: \(usage.hostingMinutesUsed ?? 0) min hosting · \(usage.joinMinutesUsed ?? 0) min joining (limit \(usage.joinMinutesLimit ?? 300) min)"))
                                    .font(.system(size: 14))
                                    .foregroundColor(t.textDim)
                            }
                            if let xp = level.xp, let next = level.nextLevelXp {
                                ProgressView(value: Double(xp), total: Double(max(next, 1)))
                                    .tint(t.primary)
                                Text(L("\(xp) / \(next) XP to the next level"))
                                    .font(.system(size: 12))
                                    .foregroundColor(t.textDim)
                            }
                        }
                        if let tasks = level.tasks, !tasks.isEmpty {
                            Text(L("Host tasks"))
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(t.text)
                            ForEach(Array(tasks.enumerated()), id: \.offset) { _, task in
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(task.title ?? task.key)
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(t.text)
                                        Text(L("\(task.progress ?? 0) / \(task.target ?? 0) · \(task.xp ?? 0) XP"))
                                            .font(.system(size: 12))
                                            .foregroundColor(t.textDim)
                                    }
                                    Spacer()
                                    if task.claimed == true {
                                        Text(L("Claimed"))
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(t.success)
                                    } else if task.claimable == true {
                                        Button(L("Claim")) { Task { await vm.claimHostTask(key: task.key) } }
                                            .font(.system(size: 13, weight: .semibold))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 7)
                                            .background(t.primary)
                                            .foregroundColor(.white)
                                            .clipShape(Capsule())
                                    }
                                }
                                .padding(12)
                                .background(t.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    } else {
                        ProgressView(L("Loading host level…"))
                            .padding(.top, 40)
                    }
                }
                .padding(20)
            }
            .background(t.bg.ignoresSafeArea())
            .navigationTitle(L("Host level"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { dismiss() }
                }
            }
        }
    }
}

struct RoomThemesSheet: View {
    @ObservedObject var vm: RoomViewModel
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.dismiss) private var dismiss

    private let themes = [
        ("photo_beach", "Beach"), ("photo_forest", "Forest"), ("default", "Default"),
        ("sunset", "Sunset"), ("ocean", "Ocean"), ("forest", "Forest green"),
        ("night", "Night"), ("rose", "Rose"), ("gold", "Gold"), ("aurora", "Aurora"),
    ]

    var body: some View {
        let t = themeManager.theme
        NavigationStack {
            List(themes, id: \.0) { theme in
                Button(action: {
                    Task { await vm.setTheme(theme.0) }
                    dismiss()
                }) {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(RoomTheme(themeId: theme.0).gradient)
                            .frame(width: 56, height: 36)
                        Text(L(theme.1))
                            .font(.system(size: 16))
                            .foregroundColor(t.text)
                        Spacer()
                        if vm.detail?.theme == theme.0 {
                            Image(systemName: "checkmark").foregroundColor(t.primary)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(t.bg.ignoresSafeArea())
            .navigationTitle(L("Room theme"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { dismiss() }
                }
            }
        }
    }
}

struct MicFxSheet: View {
    @ObservedObject var vm: RoomViewModel
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = themeManager.theme
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(L("Mic effects"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(t.text)
                Text(L("Off / Real / Beautiful (reverb) / Sweet (+2 semitones). Effects are applied in the LiveKit capture path on Android."))
                    .font(.system(size: 13))
                    .foregroundColor(t.textDim)
                ForEach(RoomViewModel.MicFx.allCases, id: \.self) { fx in
                    Button(action: {
                        vm.selectMicFx(fx)
                        if fx == .off { dismiss() }
                    }) {
                        HStack {
                            Text(L(fx.rawValue))
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(t.text)
                            Spacer()
                            if vm.micFx == fx {
                                Image(systemName: "checkmark").foregroundColor(t.primary)
                            }
                        }
                        .padding(14)
                        .background(t.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
                if let note = vm.micFxNote {
                    Text(note)
                        .font(.system(size: 13))
                        .foregroundColor(t.amber)
                }
                Spacer()
            }
            .padding(20)
            .background(t.bg.ignoresSafeArea())
            .navigationTitle(L("Mic effects"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { dismiss() }
                }
            }
        }
    }
}

struct LuckyBagSheet: View {
    @ObservedObject var vm: RoomViewModel
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = themeManager.theme
        NavigationStack {
            List {
                if vm.luckyBags.isEmpty {
                    Text(L("No lucky bags in this room right now."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                }
                ForEach(vm.luckyBags) { bag in
                    HStack(spacing: 12) {
                        Image(systemName: "bag.fill")
                            .font(.system(size: 22))
                            .foregroundColor(t.amber)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(bag.name ?? L("Lucky bag"))
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(t.text)
                            Text(L("\(bag.totalCoins ?? 0) coins in the bag"))
                                .font(.system(size: 12))
                                .foregroundColor(t.textDim)
                        }
                        Spacer()
                        if bag.claimedByMe == true {
                            Text(L("Claimed"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(t.success)
                        } else {
                            Button(L("Claim")) { Task { await vm.claimLuckyBag(bag) } }
                                .font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(t.primary)
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .scrollContentBackground(.hidden)
            .background(t.bg.ignoresSafeArea())
            .navigationTitle(L("Lucky bags"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { dismiss() }
                }
            }
            .task { await vm.loadLuckyBags() }
        }
    }
}

struct RoomInfoSheet: View {
    @ObservedObject var vm: RoomViewModel
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = themeManager.theme
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let detail = vm.detail {
                        Text(detail.title ?? L("Voice room"))
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(t.text)
                        if let description = detail.description, !description.isEmpty {
                            Text(description)
                                .font(.system(size: 15))
                                .foregroundColor(t.text)
                        }
                        infoRow(L("Host"), value: detail.hostName ?? "")
                        infoRow(L("Language"), value: detail.languageCode?.uppercased() ?? "—")
                        infoRow(L("Mode"), value: detail.mode == "music" ? L("Music") : L("Chat"))
                        infoRow(L("Topic"), value: detail.topic ?? "—")
                        infoRow(L("Listeners"), value: "\(detail.listenersCount ?? 0)")
                        if let usage = vm.voiceUsage {
                            infoRow(
                                L("Your voice time today"),
                                value: L("Join \(usage.joinMinutesUsed ?? 0)/\(usage.joinMinutesLimit ?? 300) min · Host \(usage.hostingMinutesUsed ?? 0)/\(usage.hostingMinutesLimit ?? 60) min")
                            )
                        }
                        Text(L("Free voice time is 300 minutes a day for joining; hosting minutes depend on your host level (60 at level 1, up to 300 at level 30). VIP is unlimited."))
                            .font(.system(size: 13))
                            .foregroundColor(t.textDim)
                    }
                }
                .padding(20)
            }
            .background(t.bg.ignoresSafeArea())
            .navigationTitle(L("Room info"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { dismiss() }
                }
            }
        }
    }

    private func infoRow(_ label: String, value: String) -> some View {
        let t = themeManager.theme
        return HStack {
            Text(label).font(.system(size: 14)).foregroundColor(t.textDim)
            Spacer()
            Text(value).font(.system(size: 14, weight: .medium)).foregroundColor(t.text)
        }
    }
}

/// In-room chat panel.
///
/// Honest limitation: the shared LiveKitService / StreamVideoService
/// contracts expose no data-channel or custom-event API, so messages
/// cannot be sent or received yet. The panel shows that plainly instead
/// of faking a chat. Once the audio service exposes a chat channel, wire
/// it into `RoomChatStore` (append on receive, send on submit).
struct RoomChatSheet: View {
    @ObservedObject var vm: RoomViewModel
    @ObservedObject private var chatStore: RoomChatStore
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""

    init(vm: RoomViewModel) {
        self.vm = vm
        _chatStore = ObservedObject(wrappedValue: vm.chatStore)
    }

    var body: some View {
        let t = themeManager.theme
        NavigationStack {
            VStack(spacing: 0) {
                if chatStore.messages.isEmpty {
                    Spacer()
                    VStack(spacing: 10) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 40))
                            .foregroundColor(t.textDim)
                        Text(L("No messages yet"))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(t.text)
                        Text(L("In-room chat is not available in this build yet: the audio service does not expose a chat channel. Messages you send here would not reach anyone, so sending is disabled."))
                            .font(.system(size: 13))
                            .foregroundColor(t.textDim)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(chatStore.messages) { message in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(message.senderName)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(t.primary)
                                    Text(message.body)
                                        .font(.system(size: 15))
                                        .foregroundColor(t.text)
                                }
                                .padding(10)
                                .background(t.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                        .padding(16)
                    }
                }

                HStack(spacing: 10) {
                    TextField(L("Chat is unavailable in this build"), text: $draft)
                        .disabled(true)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(t.surfaceHigh)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    Button(action: {}) {
                        Image(systemName: "paperplane.fill")
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(t.surfaceHigh)
                            .clipShape(Circle())
                    }
                    .disabled(true)
                }
                .padding(16)
            }
            .background(t.bg.ignoresSafeArea())
            .navigationTitle(L("Room chat"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { dismiss() }
                }
            }
        }
    }
}
