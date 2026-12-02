import SwiftUI

// MARK: - 1:1 Audio / Video Call
// Incoming (callId) or outgoing (calleeId); accept / decline, flip camera
// (video), end, mute. LiveKit token via POST calls/{id}/token; history via
// GET calls/history. Mirrors Android CallScreen + CallSession.
//
// NOTE: incoming-call push needs the server APNs payload — today the server
// only sends FCM (Android). Until the backend sends APNs call pushes, an
// incoming call only appears when the app is open (in-app history polling).

struct CallTokenResponse: Decodable {
    let token: String
    let url: String
    enum CodingKeys: String, CodingKey { case token, url }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        token = (try? c.decode(String.self, forKey: .token)) ?? ""
        url = (try? c.decode(String.self, forKey: .url)) ?? ""
    }
}

struct CallHistoryItem: Decodable, Identifiable {
    let id: String
    let callerId: String?
    let calleeId: String?
    let type: String?
    let status: String?
    let startedAt: String?
    let endedAt: String?
    enum CodingKeys: String, CodingKey { case id, callerId, calleeId, type, status, startedAt, endedAt }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        callerId = try c.decodeIfPresent(String.self, forKey: .callerId)
        calleeId = try c.decodeIfPresent(String.self, forKey: .calleeId)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        status = try c.decodeIfPresent(String.self, forKey: .status)
        startedAt = try c.decodeIfPresent(String.self, forKey: .startedAt)
        endedAt = try c.decodeIfPresent(String.self, forKey: .endedAt)
    }
}

@MainActor
final class CallViewModel: ObservableObject {
    @Published var callId: String?
    @Published var statusText = L("Connecting…")
    @Published var isInCall = false
    @Published var error: String?
    @Published var history: [CallHistoryItem] = []
    @Published var callDuration = 0

    private let liveKit = LiveKitService.shared
    private var timerTask: Task<Void, Never>?

    func startOutgoing(calleeId: String, type: CallType) async {
        struct Body: Encodable { let calleeId: String; let type: String }
        struct CreatedCall: Decodable { let id: String? }
        do {
            let created: CreatedCall = try await APIClient.shared.request(.post, "calls",
                body: Body(calleeId: calleeId, type: type.rawValue))
            callId = created.id
            statusText = L("Ringing…")
            if let id = created.id { await connect(callId: id, withVideo: type == .video) }
        } catch { self.error = error.localizedDescription }
    }

    func accept(callId: String, type: CallType) async {
        do {
            try await APIClient.shared.requestVoid(.post, "calls/\(callId)/accept")
            self.callId = callId
            await connect(callId: callId, withVideo: type == .video)
        } catch { self.error = error.localizedDescription }
    }

    func decline(callId: String) async {
        do {
            try await APIClient.shared.requestVoid(.post, "calls/\(callId)/reject")
            statusText = L("Call declined.")
        } catch { self.error = error.localizedDescription }
    }

    private func connect(callId: String, withVideo: Bool) async {
        do {
            let tokenRes: CallTokenResponse = try await APIClient.shared.request(.post, "calls/\(callId)/token")
            guard !tokenRes.token.isEmpty, !tokenRes.url.isEmpty else {
                error = L("Live audio is not set up on this server yet (no call token).")
                return
            }
            try await liveKit.connect(url: tokenRes.url, token: tokenRes.token)
            isInCall = true
            statusText = withVideo ? L("Video call connected") : L("Audio call connected")
            startTimer()
        } catch { self.error = error.localizedDescription }
    }

    func toggleMute() async {
        do { try await liveKit.setMicrophoneEnabled(liveKit.isMuted) }
        catch { self.error = error.localizedDescription }
    }

    func end() async {
        timerTask?.cancel(); timerTask = nil
        if let id = callId {
            try? await APIClient.shared.requestVoid(.post, "calls/\(id)/end")
        }
        liveKit.disconnect()
        isInCall = false
        statusText = L("Call ended.")
    }

    func loadHistory() async {
        do {
            history = try await APIClient.shared.request(.get, "calls/history")
        } catch { self.error = error.localizedDescription }
    }

    private func startTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                self?.callDuration += 1
            }
        }
    }
}

struct CallView: View {
    let callId: String?
    let calleeId: String?
    let type: CallType

    @StateObject private var vm = CallViewModel()
    @ObservedObject private var liveKit = LiveKitService.shared
    @State private var showHistory = false
    @State private var cameraMessage = ""
    @Environment(\.dismiss) private var dismiss

    var isIncoming: Bool { callId != nil && !callId!.isEmpty }

    var body: some View {
        VStack(spacing: 20) {
            // Video stage: LiveKit renders remote/local video; until the SDK
            // view is bound by the shell, show the connection state (never a
            // fake video frame).
            ZStack {
                Rectangle().fill(Color.black).frame(maxWidth: .infinity).frame(height: 280)
                VStack(spacing: 8) {
                    Image(systemName: type == .video ? "video.fill" : "phone.fill")
                        .font(.largeTitle).foregroundStyle(.white)
                    Text(vm.statusText).foregroundStyle(.white).font(.headline)
                    if vm.isInCall {
                        Text(formattedDuration).foregroundStyle(.white.opacity(0.8)).font(.subheadline).monospacedDigit()
                    }
                    Text(liveKit.isConnected ? L("Media connected") : L("Media not connected"))
                        .foregroundStyle(.white.opacity(0.7)).font(.caption)
                }
            }
            if let error = vm.error {
                Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal)
            }
            if !cameraMessage.isEmpty {
                Text(cameraMessage).font(.caption).foregroundStyle(.orange).padding(.horizontal)
            }
            if isIncoming && !vm.isInCall {
                HStack(spacing: 16) {
                    Button(L("Decline")) {
                        Task { await vm.decline(callId: callId ?? ""); dismiss() }
                    }
                    .buttonStyle(.bordered)
                    .foregroundStyle(.red)
                    Button(L("Accept")) {
                        Task { await vm.accept(callId: callId ?? "", type: type) }
                    }.buttonStyle(.borderedProminent)
                }
            } else {
                HStack(spacing: 20) {
                    callButton(icon: liveKit.isMuted ? "mic.slash.fill" : "mic.fill", label: liveKit.isMuted ? L("Unmute") : L("Mute")) {
                        Task { await vm.toggleMute() }
                    }
                    if type == .video {
                        callButton(icon: "camera.rotate.fill", label: L("Flip camera")) {
                            // LiveKitService in the shared contract has no
                            // camera-switch method; the button is honest
                            // about that instead of pretending to flip.
                            cameraMessage = L("Camera switching is not available in the current LiveKit service yet — the call itself is unaffected.")
                        }
                    }
                    callButton(icon: "phone.down.fill", label: L("End")) {
                        Task { await vm.end(); dismiss() }
                    }
                }
            }
            Button(L("Call history")) { showHistory = true }.buttonStyle(.bordered)
            Spacer()
        }
        .navigationTitle(type == .video ? L("Video call") : L("Audio call"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if isIncoming {
                vm.statusText = L("Incoming call…")
            } else if let callee = calleeId, !callee.isEmpty {
                await vm.startOutgoing(calleeId: callee, type: type)
            }
            await vm.loadHistory()
        }
        .onDisappear { Task { await vm.end() } }
        .sheet(isPresented: $showHistory) {
            NavigationStack {
                List(vm.history) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("\(displayText(item.type).isEmpty ? "Call" : displayText(item.type)) — \(displayText(item.status))"))
                            .fontWeight(.medium)
                        Text(L("With: \(displayText(item.callerId).isEmpty ? displayText(item.calleeId) : displayText(item.callerId))"))
                            .font(.caption).foregroundStyle(.secondary)
                        if let started = item.startedAt {
                            Text(started).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .navigationTitle(L("Call history"))
                .toolbar { Button(L("Close")) { showHistory = false } }
            }
        }
    }

    private var formattedDuration: String {
        String(format: "%02d:%02d", vm.callDuration / 60, vm.callDuration % 60)
    }

    private func callButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title2)
                Text(label).font(.caption)
            }
            .frame(width: 72, height: 72)
            .background(ThemeManager.shared.theme.surface).clipShape(Circle())
        }.buttonStyle(.plain)
    }
}
