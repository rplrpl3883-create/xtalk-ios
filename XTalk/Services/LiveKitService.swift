import Combine
import Foundation
import LiveKit

/// LiveKit voice (audio-only). The server chooses the provider per room:
/// use this service when the token endpoint returns `provider: "livekit"`
/// (the default); use `StreamVideoService` for `provider: "stream"`.
/// The LiveKit URL and token always come from the backend token endpoints
/// (`POST /voice-rooms/:id/token`, `/calls/:id/token`, `/live/:id/token`) —
/// never hardcoded. Token TTL is 2 hours.
public final class LiveKitService: ObservableObject {

    public static let shared = LiveKitService()

    @Published public var isConnected: Bool = false
    @Published public var isMuted: Bool = false
    @Published public var participants: [RoomParticipantView] = []

    private var room: Room?
    private var cancellables: Set<AnyCancellable> = []

    private init() {}

    public func connect(url: String, token: String) async throws {
        disconnect()
        let room = Room()
        self.room = room
        observe(room)
        try await room.connect(url: url, token: token)
        await MainActor.run {
            self.isConnected = true
            self.rebuildParticipants()
        }
    }

    public func disconnect() {
        guard let room else { return }
        self.room = nil
        cancellables.removeAll()
        Task { await room.disconnect() }
        DispatchQueue.main.async {
            self.isConnected = false
            self.participants = []
        }
    }

    public func setMicrophoneEnabled(_ enabled: Bool) async throws {
        guard let room else { return }
        try await room.localParticipant.setMicrophone(enabled: enabled)
        await MainActor.run {
            self.isMuted = !enabled
            self.rebuildParticipants()
        }
    }

    // MARK: - Observation

    private func observe(_ room: Room) {
        room.$connectionState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.isConnected = (state == .connected)
            }
            .store(in: &cancellables)

        room.$remoteParticipants
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuildParticipants() }
            .store(in: &cancellables)

        room.$activeSpeakers
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuildParticipants() }
            .store(in: &cancellables)
    }

    private func rebuildParticipants() {
        guard let room else {
            participants = []
            return
        }
        let speakingIds = Set(room.activeSpeakers.map { $0.identity.stringValue })
        var list: [RoomParticipantView] = []
        if let local = room.localParticipant {
            list.append(view(from: local, speakingIds: speakingIds, isLocal: true))
        }
        for participant in room.remoteParticipants {
            list.append(view(from: participant, speakingIds: speakingIds, isLocal: false))
        }
        participants = list
    }

    private func view(from participant: Participant, speakingIds: Set<String>,
                      isLocal: Bool) -> RoomParticipantView {
        // LiveKit knows identity / speaking / mic state only. The
        // authoritative role (HOST/SPEAKER/LISTENER) and avatar come from the
        // REST room detail — screens should overlay those onto this list.
        RoomParticipantView(
            userId: participant.identity.stringValue,
            displayName: participant.name ?? participant.identity.stringValue,
            photoUrl: nil,
            isSpeaking: speakingIds.contains(participant.identity.stringValue),
            isMuted: !participant.isMicrophoneEnabled,
            isLocal: isLocal,
            role: "LISTENER")
    }
}
