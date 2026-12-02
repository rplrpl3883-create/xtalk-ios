import SwiftUI

/// Past calls list. Mirrors Android `CallHistoryScreen.kt`
/// (`GET calls/history`).
struct CallHistoryView: View {
    @StateObject private var viewModel = CallHistoryViewModel()

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            Group {
                if viewModel.isLoading && viewModel.calls.isEmpty {
                    ProgressView(L("Loading call history…"))
                } else if let error = viewModel.error, viewModel.calls.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "wifi.slash").font(.largeTitle).foregroundColor(theme.textDim)
                        Text(error).font(.caption).foregroundColor(theme.textDim)
                        Button(L("Retry")) { Task { await viewModel.load() } }
                            .padding(.horizontal, 20).padding(.vertical, 10)
                            .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
                    }
                    .padding(24)
                } else if viewModel.calls.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "phone").font(.largeTitle).foregroundColor(theme.textDim)
                        Text(L("No calls yet")).font(.headline).foregroundColor(theme.text)
                        Text(L("Your audio and video calls will appear here."))
                            .font(.caption).foregroundColor(theme.textDim)
                    }
                    .padding(24)
                } else {
                    List(viewModel.calls) { call in
                        CallHistoryRow(call: call, theme: theme)
                    }
                    .listStyle(.plain)
                }
            }
            .background(theme.bg)
            .navigationTitle(L("Call history"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
        }
    }
}

private struct CallHistoryRow: View {
    let call: CallHistoryEntry
    let theme: Theme

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(theme.surfaceHigh).frame(width: 48, height: 48)
                Image(systemName: call.type == "VIDEO" ? "video.fill" : "phone.fill")
                    .foregroundColor(statusColor)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(call.peerName).font(.headline).foregroundColor(theme.text)
                Text("\(call.statusText) · \(call.type == "VIDEO" ? L("Video") : L("Audio"))")
                    .font(.caption).foregroundColor(theme.textDim)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let date = call.date {
                    Text(RelativeDateFormatter.shared.localizedString(for: date, relativeTo: Date()))
                        .font(.caption).foregroundColor(theme.textDim)
                }
                if let duration = call.durationLabel {
                    Text(duration).font(.caption2).foregroundColor(theme.textDim)
                }
                NavigationLink(destination: CallView(calleeId: call.peerId, type: call.type == "VIDEO" ? .video : .audio)) {
                    Image(systemName: "phone.fill").foregroundColor(theme.primary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    private var statusColor: Color {
        switch call.status {
        case "MISSED": return theme.error
        case "REJECTED": return theme.error
        case "ENDED": return theme.success
        default: return theme.textDim
        }
    }
}

@MainActor
final class CallHistoryViewModel: ObservableObject {
    @Published var calls: [CallHistoryEntry] = []
    @Published var isLoading = false
    @Published var error: String?

    func load() async {
        isLoading = true
        error = nil
        do {
            struct Response: Decodable { let results: [CallHistoryEntry]?; let calls: [CallHistoryEntry]? }
            let response: Response = try await APIClient.shared.request(.get, "calls/history")
            calls = (response.results ?? response.calls ?? []).sorted { ($0.startedAt ?? "") > ($1.startedAt ?? "") }
        } catch {
            self.error = (error as? APIError)?.localizedDescription ?? error.localizedDescription
        }
        isLoading = false
    }
}

/// One past call. The shared model list has no `Call` type, so this is a
/// local response DTO for `GET calls/history`.
struct CallHistoryEntry: Decodable, Identifiable {
    let id: String
    let callerId: String?
    let calleeId: String?
    let callerName: String?
    let calleeName: String?
    let type: String
    let status: String
    let startedAt: String?
    let endedAt: String?

    var isOutgoing: Bool {
        callerId == AuthService.shared.currentUser?.id
    }

    var peerId: String {
        isOutgoing ? (calleeId ?? "") : (callerId ?? "")
    }

    var peerName: String {
        isOutgoing ? (calleeName ?? L("Unknown")) : (callerName ?? L("Unknown"))
    }

    var date: Date? {
        guard let startedAt else { return nil }
        return ChatListViewModel.isoDate(startedAt)
    }

    var durationLabel: String? {
        guard let startedAt, let endedAt,
              let start = ChatListViewModel.isoDate(startedAt),
              let end = ChatListViewModel.isoDate(endedAt) else { return nil }
        let seconds = Int(end.timeIntervalSince(start))
        guard seconds > 0 else { return nil }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    var statusText: String {
        switch status {
        case "MISSED": return L("Missed call")
        case "REJECTED": return L("Declined")
        case "ENDED": return isOutgoing ? L("Outgoing call") : L("Incoming call")
        case "RINGING": return L("Ringing")
        case "ONGOING": return L("Ongoing")
        default: return status
        }
    }
}
