import Combine
import Foundation
import StreamVideo

/// GetStream Video (audio room path). Used only when the backend token
/// endpoint returns `provider: "stream"`; LiveKit is the default provider.
/// The `apiKey`, token and `callId` always come from the backend token
/// endpoint — never hardcoded. Call type defaults to `"audio_room"`
/// (matching the Android client); token TTL is 2 hours.
public final class StreamVideoService: ObservableObject {

    public static let shared = StreamVideoService()

    @Published public var isConnected: Bool = false
    @Published public var participants: [RoomParticipantView] = []

    private var client: StreamVideo?
    private var call: Call?
    private var userId: String?
    private var cancellables: Set<AnyCancellable> = []

    public init() {}

    public func connect(apiKey: String, userId: String, userName: String,
                        token: String, callId: String) async throws {
        leave()
        self.userId = userId
        let client = StreamVideo(
            apiKey: apiKey,
            user: User(id: userId, name: userName),
            token: UserToken(rawValue: token))
        self.client = client
        let call = client.call(callType: "audio_room", callId: callId)
        self.call = call
        call.state.$participants
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuildParticipants() }
            .store(in: &cancellables)
        try await call.join(create: false)
        await MainActor.run {
            self.isConnected = true
            self.rebuildParticipants()
        }
    }

    public func leave() {
        guard let call else { return }
        self.call = nil
        self.client = nil
        cancellables.removeAll()
        Task { try? await call.leave() }
        DispatchQueue.main.async {
            self.isConnected = false
            self.participants = []
        }
    }

    private func rebuildParticipants() {
        guard let call else {
            participants = []
            return
        }
        // Stream knows identity / speaking / audio state only. The
        // authoritative role (HOST/SPEAKER/LISTENER) and avatar come from the
        // REST room detail — screens should overlay those onto this list.
        participants = call.state.participants.map { participant in
            RoomParticipantView(
                userId: participant.id,
                displayName: participant.name,
                photoUrl: participant.profileImageURL?.absoluteString,
                isSpeaking: participant.isSpeaking,
                isMuted: !participant.hasAudio,
                isLocal: participant.id == userId,
                role: "LISTENER")
        }
    }
}
