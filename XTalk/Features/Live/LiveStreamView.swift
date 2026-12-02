import SwiftUI

// MARK: - Live Stream viewer
// Video live stream via LiveKit (token from POST live/{id}/token), live chat
// via SocketService (live:join / live:message / live:viewers), gifts
// (LiveGiftDialog -> gift send), stage, end stream. Mini-player state is
// shared with the shell through MiniPlayerStore (App/Overlays.swift).

// NOTE: the live-stream mini-player state lives in the shared
// `MiniPlayerStore` (App/Overlays.swift) — the shell reads that one source
// of truth, so a stream minimized to another tab shows the same bar as a
// voice room.

struct LiveTokenResponse: Decodable {
    let token: String?
    let viewerToken: String?
    let hostToken: String?
    let url: String?
    let livekitUrl: String?
    enum CodingKeys: String, CodingKey { case token, viewerToken, hostToken, url, livekitUrl }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        token = try c.decodeIfPresent(String.self, forKey: .token)
        viewerToken = try c.decodeIfPresent(String.self, forKey: .viewerToken)
        hostToken = try c.decodeIfPresent(String.self, forKey: .hostToken)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        livekitUrl = try c.decodeIfPresent(String.self, forKey: .livekitUrl)
    }
}

@MainActor
final class LiveStreamViewModel: ObservableObject {
    @Published var stream: LiveStream?
    @Published var chatHistory: [LiveChatMessage] = []
    @Published var gifts: [GiftItem] = []
    @Published var viewers = 0
    @Published var isHost = false
    @Published var isLoading = false
    @Published var error: String?
    @Published var message = ""
    @Published var showGiftSheet = false

    private let liveKit = LiveKitService.shared
    private let socket = SocketService.shared

    func load(streamId: String) async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            stream = try await APIClient.shared.request(.get, "live/\(streamId)")
            chatHistory = (try? await APIClient.shared.request(.get, "live/\(streamId)/messages")) ?? []
            gifts = (try? await APIClient.shared.request(.get, "economy/gifts")) ?? []
            socket.joinLive(streamId)
            updateMiniPlayer(streamId: streamId)
            await connectMedia(streamId: streamId)
        } catch { self.error = error.localizedDescription }
    }

    private func connectMedia(streamId: String) async {
        do {
            let tokenRes: LiveTokenResponse = try await APIClient.shared.request(.post, "live/\(streamId)/token")
            let token = tokenRes.viewerToken ?? tokenRes.hostToken ?? tokenRes.token
            let url = tokenRes.livekitUrl ?? tokenRes.url
            if let token, let url, !token.isEmpty, !url.isEmpty {
                try await liveKit.connect(url: url, token: token)
                isHost = tokenRes.hostToken != nil
                if isHost {
                    // The host can mute from the mini-player; a viewer has
                    // no mic, so the bar hides its mute button.
                    MiniPlayerStore.shared.showsMuteButton = true
                    MiniPlayerStore.shared.onToggleMute = { [weak self] in
                        Task { await self?.toggleStreamMic() }
                    }
                }
            } else {
                message = L("Live video is not available for this stream (no media token from the server). Chat still works.")
            }
        } catch {
            message = L("Could not connect to live video: \(error.localizedDescription). Chat still works.")
        }
    }

    func sendChat(streamId: String, body: String) {
        let clean = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        socket.sendLiveMessage(streamId: streamId, body: clean)
    }

    func sendGift(streamId: String, gift: GiftItem, receiverId: String) async {
        struct Body: Encodable { let roomId: String; let receiverId: String; let giftId: String }
        do {
            try await APIClient.shared.requestVoid(.post, "economy/gifts/send",
                body: Body(roomId: streamId, receiverId: receiverId, giftId: displayText(gift.id)))
            message = L("Gift sent!")
        } catch { self.error = error.localizedDescription }
    }

    func endStream(streamId: String) async {
        do {
            try await APIClient.shared.requestVoid(.post, "live/\(streamId)/end")
            await leave(streamId: streamId)
            message = L("Stream ended.")
        } catch { self.error = error.localizedDescription }
    }

    func leave(streamId: String) async {
        socket.leaveLive(streamId)
        liveKit.disconnect()
        MiniPlayerStore.shared.clearIfStream(streamId)
    }

    /// Mirrors the live stream into the shell's mini-player (single source
    /// of truth — see `MiniPlayerStore` in App/Overlays.swift).
    private func updateMiniPlayer(streamId: String) {
        let store = MiniPlayerStore.shared
        store.isInRoom = true
        store.roomId = nil
        store.streamId = streamId
        store.roomTitle = displayText(stream?.title)
        let hostName = displayText(stream?.host?.displayName)
        store.hostName = hostName.isEmpty ? L("Live") : hostName
        if let urlString = stream?.host?.photoUrl, !urlString.isEmpty {
            store.hostAvatarURL = URL(string: urlString)
        } else {
            store.hostAvatarURL = nil
        }
        store.isMuted = false
        store.isRoomVisible = true
        // Viewers have no mic; the host gets a mute button after the media
        // connection (see connectMedia).
        store.showsMuteButton = false
        store.onToggleMute = {}
        store.onLeave = { [weak self] in Task { await self?.leave(streamId: streamId) } }
    }

    /// Host mic toggle from the mini-player bar.
    private func toggleStreamMic() async {
        let next = !liveKit.isMuted
        do {
            try await liveKit.setMicrophoneEnabled(next)
            MiniPlayerStore.shared.isMuted = next
        } catch {
            message = error.localizedDescription
        }
    }
}

struct LiveStreamView: View {
    let streamId: String
    @StateObject private var vm = LiveStreamViewModel()
    @ObservedObject private var socket = SocketService.shared
    @ObservedObject private var liveKit = LiveKitService.shared
    @State private var chatText = ""
    @State private var showEndConfirm = false
    @Environment(\.dismiss) private var dismiss

    var viewers: Int {
        socket.liveViewers[streamId] ?? vm.viewers
    }

    var body: some View {
        VStack(spacing: 0) {
            // Video stage: LiveKit renders the remote video; until the SDK
            // view is bound by the shell, show the stage placeholder with
            // connection state (never a fake video frame).
            ZStack {
                Rectangle().fill(Color.black).frame(maxWidth: .infinity).frame(height: 260)
                VStack(spacing: 8) {
                    Image(systemName: liveKit.isConnected ? "video.fill" : "video.slash.fill")
                        .font(.largeTitle).foregroundStyle(.white)
                    Text(liveKit.isConnected ? L("Live video connected") : L("Connecting to live video…"))
                        .foregroundStyle(.white).font(.subheadline)
                    if let title = vm.stream.map({ displayText($0.title) }), !title.isEmpty {
                        Text(title).foregroundStyle(.white.opacity(0.8)).font(.caption)
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                Label("\(viewers)", systemImage: "eye.fill")
                    .font(.caption).fontWeight(.semibold).foregroundStyle(.white)
                    .padding(8).background(.black.opacity(0.5)).clipShape(Capsule()).padding(8)
            }
            if let banner = socket.giftBanner {
                Text(displayText(banner)).font(.caption).fontWeight(.semibold)
                    .frame(maxWidth: .infinity).padding(8)
                    .background(ThemeManager.shared.theme.amber.opacity(0.25))
            }
            // Live chat: socket messages + REST history.
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(vm.chatHistory.indices, id: \.self) { i in
                            Text(displayText(vm.chatHistory[i].body)).font(.subheadline)
                        }
                        ForEach(socket.liveMessages.indices, id: \.self) { i in
                            HStack(alignment: .top, spacing: 6) {
                                Text(displayText(socket.liveMessages[i].userId)).font(.caption).fontWeight(.bold)
                                    .foregroundStyle(ThemeManager.shared.theme.primary)
                                Text(displayText(socket.liveMessages[i].body)).font(.subheadline)
                            }
                        }
                        if vm.chatHistory.isEmpty && socket.liveMessages.isEmpty {
                            Text(L("No messages yet — say hello!")).font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding()
                }
            }
            if !vm.message.isEmpty {
                Text(vm.message).font(.caption).foregroundStyle(.secondary).padding(.horizontal)
            }
            if let error = vm.error {
                Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal)
            }
            HStack(spacing: 10) {
                TextField(L("Chat…"), text: $chatText)
                    .textFieldStyle(.roundedBorder)
                Button(L("Send")) {
                    vm.sendChat(streamId: streamId, body: chatText)
                    chatText = ""
                }.buttonStyle(.borderedProminent)
                    .disabled(chatText.trimmingCharacters(in: .whitespaces).isEmpty)
                Button { vm.showGiftSheet = true } label: {
                    Image(systemName: "gift.fill").font(.title3)
                }.buttonStyle(.bordered)
                Button {
                    Task { try? await liveKit.setMicrophoneEnabled(!liveKit.isMuted) }
                } label: {
                    Image(systemName: liveKit.isMuted ? "mic.slash.fill" : "mic.fill").font(.title3)
                }.buttonStyle(.bordered)
                if vm.isHost {
                    Button(L("End")) { showEndConfirm = true }
                        .buttonStyle(.bordered)
                        .foregroundStyle(.red)
                }
            }.padding()
        }
        .navigationTitle(displayText(vm.stream?.title).isEmpty ? L("Live stream") : displayText(vm.stream?.title))
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.load(streamId: streamId) }
        .onAppear { MiniPlayerStore.shared.isRoomVisible = true }
        .onDisappear {
            // Minimizing keeps the stream alive under the mini-player; the
            // bar's leave button (or End for the host) ends it.
            MiniPlayerStore.shared.isRoomVisible = false
        }
        .alert(L("End this stream?"), isPresented: $showEndConfirm) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("End stream"), role: .destructive) {
                Task { await vm.endStream(streamId: streamId); dismiss() }
            }
        }
        .sheet(isPresented: $vm.showGiftSheet) {
            LiveGiftSheet(streamId: streamId, gifts: vm.gifts) { gift in
                Task {
                    await vm.sendGift(streamId: streamId, gift: gift,
                        receiverId: displayText(vm.stream?.hostId).isEmpty ? streamId : displayText(vm.stream?.hostId))
                }
            }
        }
    }
}

private struct LiveGiftSheet: View {
    let streamId: String
    let gifts: [GiftItem]
    let onSend: (GiftItem) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if gifts.isEmpty {
                    Text(L("Gift catalogue is unavailable right now.")).foregroundStyle(.secondary)
                }
                ForEach(gifts, id: \.id) { gift in
                    HStack {
                        Text(displayText(gift.emoji).isEmpty ? "🎁" : displayText(gift.emoji)).font(.title2)
                        VStack(alignment: .leading) {
                            Text(displayText(gift.name)).fontWeight(.medium)
                            Text(L("\(displayInt(gift.price)) coins")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(L("Send")) { onSend(gift); dismiss() }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle(L("Send a gift"))
            .toolbar { Button(L("Close")) { dismiss() } }
        }
    }
}
