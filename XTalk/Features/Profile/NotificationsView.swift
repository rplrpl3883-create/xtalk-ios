import SwiftUI

/// Notifications. Mirrors Android `NotificationsScreen.kt`: filter tabs
/// (All/Unread), mark-all-read, accept friend requests; tapping a
/// notification opens the related call/chat/user/post/voice room.
struct NotificationsView: View {
    @StateObject private var viewModel = NotificationsViewModel()
    @State private var filter = Filter.all
    @State private var navigationTarget: NotificationDestination?

    enum Filter: String, CaseIterable {
        case all = "All"
        case unread = "Unread"
    }

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            VStack(spacing: 0) {
                Picker(L("Filter"), selection: $filter) {
                    Text(L("All")).tag(Filter.all)
                    Text(L("Unread")).tag(Filter.unread)
                }
                .pickerStyle(.segmented)
                .padding(14)
                Group {
                    if viewModel.isLoading && viewModel.items.isEmpty {
                        ProgressView(L("Loading notifications…"))
                    } else if let error = viewModel.error, viewModel.items.isEmpty {
                        VStack(spacing: 14) {
                            Image(systemName: "wifi.slash").font(.largeTitle).foregroundColor(theme.textDim)
                            Text(error).font(.caption).foregroundColor(theme.textDim)
                            Button(L("Retry")) { Task { await viewModel.load() } }
                                .padding(.horizontal, 20).padding(.vertical, 10)
                                .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
                        }
                        .padding(24)
                    } else if viewModel.filteredItems(filter: filter).isEmpty {
                        Text(L("No notifications"))
                            .font(.subheadline).foregroundColor(theme.textDim)
                            .padding(.vertical, 40)
                    } else {
                        List(viewModel.filteredItems(filter: filter)) { item in
                            NotificationRow(item: item, theme: theme) {
                                Task { await viewModel.acceptFriendRequest(for: item) }
                            } onTap: {
                                navigationTarget = viewModel.destination(for: item)
                                Task { await viewModel.markRead(item) }
                            }
                        }
                        .listStyle(.plain)
                    }
                }
                Spacer()
            }
            .background(theme.bg)
            .navigationTitle(L("Notifications"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("Mark all read")) { Task { await viewModel.markAllRead() } }
                        .font(.subheadline)
                        .disabled(viewModel.unreadCount == 0)
                }
            }
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
            .navigationDestination(item: $navigationTarget) { target in
                destinationView(for: target)
            }
        }
    }

    @ViewBuilder
    private func destinationView(for target: NotificationDestination) -> some View {
        switch target {
        case .chat(let id): ChatView(conversationId: id)
        case .user(let id): UserProfileView(userId: id)
        case .post(let id): PostDetailView(postId: id)
        case .voiceRoom(let id): VoiceRoomsView(joinRoomId: id)
        case .call(let calleeId, let type): CallView(calleeId: calleeId, type: type)
        case .none: EmptyView()
        }
    }
}

enum NotificationDestination: Hashable, Identifiable {
    case chat(String)
    case user(String)
    case post(String)
    case voiceRoom(String)
    case call(String, CallType)
    case none

    var id: String {
        switch self {
        case .chat(let id): return "chat:\(id)"
        case .user(let id): return "user:\(id)"
        case .post(let id): return "post:\(id)"
        case .voiceRoom(let id): return "room:\(id)"
        case .call(let id, _): return "call:\(id)"
        case .none: return "none"
        }
    }
}

private struct NotificationRow: View {
    let item: NotificationItem
    let theme: Theme
    let onAccept: () -> Void
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                ChatAvatar(user: item.actor, size: 48, theme: theme)
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title ?? notificationTitle)
                        .font(.subheadline).bold()
                        .foregroundColor(theme.text)
                    if let body = item.body {
                        Text(body).font(.caption).foregroundColor(theme.textDim).lineLimit(2)
                    }
                    if let createdAt = item.createdAt,
                       let date = ChatListViewModel.isoDate(createdAt) {
                        Text(RelativeDateFormatter.shared.localizedString(for: date, relativeTo: Date()))
                            .font(.caption2).foregroundColor(theme.textDim)
                    }
                }
                Spacer()
                VStack(spacing: 6) {
                    if item.readAt == nil {
                        Circle().fill(theme.coral).frame(width: 9, height: 9)
                    }
                    if isFriendRequest {
                        Button(L("Accept")) { onAccept() }
                            .font(.caption).bold()
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
                    }
                }
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    private var isFriendRequest: Bool {
        item.type.lowercased().contains("friend")
            && (item.type.lowercased().contains("request") || item.type.lowercased().contains("invite"))
    }

    private var notificationTitle: String {
        switch item.type.lowercased() {
        case let t where t.contains("follow"): return L("New follower")
        case let t where t.contains("like"): return L("Someone liked your Moment")
        case let t where t.contains("comment"): return L("New comment")
        case let t where t.contains("message"): return L("New message")
        case let t where t.contains("call"): return L("Missed call")
        case let t where t.contains("room"): return L("Voice room")
        default: return L("Notification")
        }
    }
}

@MainActor
final class NotificationsViewModel: ObservableObject {
    @Published var items: [NotificationItem] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var unreadCount = 0

    func load() async {
        isLoading = true
        error = nil
        do {
            async let page: PageResponse<NotificationItem> = try APIClient.shared.request(
                .get, "notifications", query: ["page": "1", "limit": "30"]
            )
            async let unread: UnreadCountResponse = try APIClient.shared.request(.get, "notifications/unread-count")
            let (loaded, unreadResponse) = try await (page, unread)
            items = loaded.results
            unreadCount = unreadResponse.unread
        } catch {
            self.error = (error as? APIError)?.localizedDescription ?? error.localizedDescription
        }
        isLoading = false
    }

    func filteredItems(filter: NotificationsView.Filter) -> [NotificationItem] {
        switch filter {
        case .all: return items
        case .unread: return items.filter { $0.readAt == nil }
        }
    }

    func markRead(_ item: NotificationItem) async {
        guard item.readAt == nil else { return }
        do {
            try await APIClient.shared.requestVoid(.post, "notifications/\(item.id)/read", body: EmptyBody())
            unreadCount = max(0, unreadCount - 1)
            await load()
        } catch { self.error = error.localizedDescription }
    }

    func markAllRead() async {
        do {
            try await APIClient.shared.requestVoid(.post, "notifications/read-all", body: EmptyBody())
            unreadCount = 0
            await load()
        } catch { self.error = error.localizedDescription }
    }

    func acceptFriendRequest(for item: NotificationItem) async {
        // The request id is carried in the notification payload on the
        // server; when it is not present we cannot accept it from here.
        guard let requestId = item.data?.friendRequestId ?? item.data?.requestId else {
            error = L("This friend request can't be opened from here. Open Friends to accept it.")
            return
        }
        do {
            try await APIClient.shared.requestVoid(.post, "friends/requests/\(requestId)/accept", body: EmptyBody())
            await load()
        } catch { self.error = error.localizedDescription }
    }

    /// Maps a notification to the screen it should open, from its type and
    /// actor. Payload ids (conversation/post/room) are not exposed by the
    /// shared model, so chat-type notifications open the chat list's
    /// conversation when the actor is known, and other types open the actor.
    func destination(for item: NotificationItem) -> NotificationDestination {
        let type = item.type.lowercased()
        if type.contains("post") || type.contains("like") || type.contains("comment") {
            if let postId = item.data?.postId { return .post(postId) }
        }
        if type.contains("room") || type.contains("voice") {
            if let roomId = item.data?.roomId { return .voiceRoom(roomId) }
        }
        if type.contains("call") {
            if let actorId = item.actor?.id { return .call(actorId, .audio) }
        }
        if type.contains("message") {
            if let conversationId = item.data?.conversationId { return .chat(conversationId) }
        }
        if let actorId = item.actor?.id { return .user(actorId) }
        return .none
    }
}
