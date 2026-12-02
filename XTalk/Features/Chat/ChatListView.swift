import SwiftUI

/// Conversation list (1:1 + groups) — the Chats tab. Mirrors Android
/// `ChatListScreen.kt`: search, shortcut row, online-friends strip,
/// conversation list with unread badges, pin/archive/favourite actions,
/// demo-chat entry, offline error + Retry.
struct ChatListView: View {
    @StateObject private var viewModel = ChatListViewModel()
    @State private var searchText = ""
    @State private var showingArchived = false
    @State private var showingNewGroup = false

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            ZStack {
                theme.bg.ignoresSafeArea()
                if viewModel.isLoading && viewModel.conversations.isEmpty {
                    ProgressView(L("Loading chats…"))
                        .foregroundColor(theme.textDim)
                } else if let error = viewModel.error, viewModel.conversations.isEmpty {
                    errorView(error: error, theme: theme)
                } else {
                    chatList(theme: theme)
                }
            }
            .navigationTitle(L("Chats"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button { showingNewGroup = true } label: {
                            Label(L("New group"), systemImage: "person.3.fill")
                        }
                        Button { showingArchived.toggle() } label: {
                            Label(showingArchived ? L("Hide archived") : L("Show archived"), systemImage: "archivebox")
                        }
                        NavigationLink(destination: DemoChatView(partnerId: "demo-sofia")) {
                            Label(L("Try a demo chat"), systemImage: "sparkles")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle").foregroundColor(theme.text)
                    }
                }
            }
            .searchable(text: $searchText, prompt: L("Search chats"))
            .refreshable { await viewModel.refresh() }
            .task { await viewModel.load() }
            .sheet(isPresented: $showingNewGroup) {
                NewGroupSheet(onCreated: { id in
                    Task { await viewModel.refresh() }
                })
            }
        }
    }

    private func chatList(theme: Theme) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                shortcutRow(theme: theme)
                onlineStrip(theme: theme)
                demoChatEntry(theme: theme)
                ForEach(viewModel.filteredConversations(search: searchText, archived: showingArchived)) { conversation in
                    NavigationLink(destination: ChatView(conversationId: conversation.id)) {
                        ConversationRow(conversation: conversation, theme: theme)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            Task { await viewModel.togglePin(conversation) }
                        } label: {
                            Label(viewModel.isPinned(conversation) ? L("Unpin") : L("Pin"), systemImage: "pin")
                        }
                        Button {
                            Task { await viewModel.toggleArchive(conversation) }
                        } label: {
                            Label(viewModel.isArchived(conversation) ? L("Unarchive") : L("Archive"), systemImage: "archivebox")
                        }
                        if let otherId = viewModel.otherUserId(of: conversation) {
                            Button {
                                Task { await viewModel.toggleFavourite(userId: otherId) }
                            } label: {
                                Label(viewModel.isFavourite(userId: otherId) ? L("Remove from favourites") : L("Add to favourites"), systemImage: "star")
                            }
                        }
                        Button(role: .destructive) {
                            Task { await viewModel.leave(conversation) }
                        } label: {
                            Label(L("Leave chat"), systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                    Divider().background(theme.surfaceHigh).padding(.leading, 76)
                }
                if viewModel.filteredConversations(search: searchText, archived: showingArchived).isEmpty {
                    Text(L("No chats yet. Find a language partner and say hello!"))
                        .font(.subheadline)
                        .foregroundColor(theme.textDim)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                }
            }
        }
    }

    private func shortcutRow(theme: Theme) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ShortcutChip(icon: "safari", title: L("Discover"), theme: theme) { DiscoverView() }
                ShortcutChip(icon: "graduationcap", title: L("Learn"), theme: theme) { LearnHubView() }
                ShortcutChip(icon: "waveform", title: L("Voice"), theme: theme) { VoiceRoomsView() }
                ShortcutChip(icon: "photo.on.rectangle", title: L("Moments"), theme: theme) { MomentsView() }
                ShortcutChip(icon: "bell", title: L("Alerts"), theme: theme) { NotificationsView() }
                ShortcutChip(icon: "crown", title: L("Premium"), theme: theme) { PremiumView() }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private func onlineStrip(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Online now"))
                .font(.subheadline).bold()
                .foregroundColor(theme.text)
                .padding(.horizontal, 14)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(viewModel.onlineFriends) { user in
                        NavigationLink(destination: ChatWithUserView(userId: user.id)) {
                            VStack(spacing: 4) {
                                ChatAvatar(user: user, size: 56, theme: theme)
                                Text(user.profile?.displayName ?? user.username)
                                    .font(.caption)
                                    .lineLimit(1)
                                    .frame(width: 64)
                                    .foregroundColor(theme.text)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    if viewModel.onlineFriends.isEmpty && !viewModel.isLoading {
                        Text(L("No friends online right now"))
                            .font(.caption)
                            .foregroundColor(theme.textDim)
                            .padding(.horizontal, 14)
                    }
                }
                .padding(.horizontal, 14)
            }
        }
        .padding(.bottom, 8)
    }

    private func demoChatEntry(theme: Theme) -> some View {
        NavigationLink(destination: DemoChatView(partnerId: "demo-sofia")) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(theme.accent.opacity(0.2)).frame(width: 56, height: 56)
                    Image(systemName: "sparkles").font(.title3).foregroundColor(theme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(L("Try a demo chat")).font(.headline).foregroundColor(theme.text)
                        Text("Demo").font(.caption2).bold()
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(theme.amber.opacity(0.25)).foregroundColor(theme.amber)
                            .clipShape(Capsule())
                    }
                    Text(L("Practice with an AI language partner — no account needed"))
                        .font(.caption).foregroundColor(theme.textDim)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(theme.textDim)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(theme.surface)
            .cornerRadius(14)
            .padding(.horizontal, 14)
        }
        .buttonStyle(.plain)
        .padding(.bottom, 8)
    }

    private func errorView(error: String, theme: Theme) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.slash").font(.largeTitle).foregroundColor(theme.textDim)
            Text(L("Couldn't load your chats")).font(.headline).foregroundColor(theme.text)
            Text(error).font(.caption).foregroundColor(theme.textDim).multilineTextAlignment(.center)
            Button(L("Retry")) { Task { await viewModel.refresh() } }
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(theme.primary).foregroundColor(.white)
                .clipShape(Capsule())
        }
        .padding(24)
    }
}

// MARK: - View model

@MainActor
final class ChatListViewModel: ObservableObject {
    @Published var conversations: [Conversation] = []
    @Published var onlineFriends: [User] = []
    @Published var unreadTotal = 0
    @Published var isLoading = false
    @Published var error: String?

    private var pinnedIds: Set<String> = []
    private var archivedIds: Set<String> = []
    private var favouriteIds: Set<String> = []

    func load() async {
        guard conversations.isEmpty else { return }
        await refresh()
    }

    func refresh() async {
        isLoading = true
        error = nil
        do {
            async let convs: CursorResponse<Conversation> = try APIClient.shared.request(.get, "conversations", query: ["limit": "50"])
            async let unread: UnreadCountResponse = try APIClient.shared.request(.get, "conversations/unread-count")
            async let pinned: PinnedResponse = try APIClient.shared.request(.get, "chat-extras/pins")
            async let favs: FavouritesResponse = try APIClient.shared.request(.get, "chat-extras/favorites")
            let (loaded, unreadCount, pins, favourites) = try await (convs, unread, pinned, favs)
            conversations = loaded.results
            unreadTotal = unreadCount.unread
            pinnedIds = Set(pins.results.map(\.id))
            favouriteIds = Set(favourites.results.map(\.id))
            await loadOnlineFriends()
        } catch {
            self.error = (error as? APIError)?.localizedDescription ?? error.localizedDescription
        }
        isLoading = false
    }

    private func loadOnlineFriends() async {
        // Recommended partners whose last activity is recent count as online.
        // The server enforces the minors/adults age rule on this endpoint.
        do {
            let page: PageResponse<User> = try APIClient.shared.request(.get, "discovery/recommendations", query: ["limit": "20"])
            let fifteenMinutesAgo = Date().addingTimeInterval(-15 * 60)
            onlineFriends = page.results.filter { user in
                guard let lastActive = user.lastActiveAt else { return false }
                return ChatListViewModel.isoDate(lastActive) ?? Date.distantPast > fifteenMinutesAgo
            }
        } catch {
            onlineFriends = []
        }
    }

    static func isoDate(_ string: String) -> Date? {
        ISO8601DateFormatter().date(from: string)
    }

    func filteredConversations(search: String, archived: Bool) -> [Conversation] {
        var list = conversations
        if !archived {
            list = list.filter { !archivedIds.contains($0.id) }
        } else {
            list = list.filter { archivedIds.contains($0.id) }
        }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !query.isEmpty {
            list = list.filter { conv in
                (conv.title ?? "").lowercased().contains(query)
                    || conv.members.contains { ($0.user?.profile?.displayName ?? $0.user?.username ?? "").lowercased().contains(query) }
                    || (conv.lastMessage?.body ?? "").lowercased().contains(query)
            }
        }
        // Pinned first, then newest.
        return list.sorted { a, b in
            let aPinned = pinnedIds.contains(a.id), bPinned = pinnedIds.contains(b.id)
            if aPinned != bPinned { return aPinned }
            return (a.updatedAt ?? "") > (b.updatedAt ?? "")
        }
    }

    func otherUserId(of conversation: Conversation) -> String? {
        guard conversation.type == "DIRECT" else { return nil }
        let me = AuthService.shared.currentUser?.id
        return conversation.members.first { $0.userId != me }?.userId
    }

    func isPinned(_ conversation: Conversation) -> Bool { pinnedIds.contains(conversation.id) }
    func isArchived(_ conversation: Conversation) -> Bool { archivedIds.contains(conversation.id) }
    func isFavourite(userId: String) -> Bool { favouriteIds.contains(userId) }

    func togglePin(_ conversation: Conversation) async {
        do {
            try await APIClient.shared.requestVoid(.post, "chat-extras/pins/\(conversation.id)", body: EmptyBody())
            if pinnedIds.contains(conversation.id) { pinnedIds.remove(conversation.id) } else { pinnedIds.insert(conversation.id) }
        } catch { self.error = error.localizedDescription }
    }

    func toggleArchive(_ conversation: Conversation) async {
        do {
            try await APIClient.shared.requestVoid(.post, "chat-extras/conversations/\(conversation.id)/archive", body: ArchiveBody(value: !archivedIds.contains(conversation.id)))
            if archivedIds.contains(conversation.id) { archivedIds.remove(conversation.id) } else { archivedIds.insert(conversation.id) }
        } catch { self.error = error.localizedDescription }
    }

    func toggleFavourite(userId: String) async {
        do {
            try await APIClient.shared.requestVoid(.post, "chat-extras/favorites/\(userId)", body: EmptyBody())
            if favouriteIds.contains(userId) { favouriteIds.remove(userId) } else { favouriteIds.insert(userId) }
        } catch { self.error = error.localizedDescription }
    }

    func leave(_ conversation: Conversation) async {
        do {
            try await APIClient.shared.requestVoid(.post, "conversations/\(conversation.id)/leave", body: EmptyBody())
            conversations.removeAll { $0.id == conversation.id }
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Row

struct ConversationRow: View {
    let conversation: Conversation
    let theme: Theme

    private var otherUser: User? {
        let me = AuthService.shared.currentUser?.id
        return conversation.members.first { $0.userId != me }?.user
    }

    private var displayName: String {
        if conversation.type == "GROUP" {
            return conversation.title ?? L("Group chat")
        }
        return otherUser?.profile?.displayName ?? otherUser?.username ?? L("Chat")
    }

    private var photoUrl: String? { otherUser?.profile?.photoUrl }

    var body: some View {
        HStack(spacing: 12) {
            ChatAvatar(user: otherUser, photoUrl: photoUrl, name: displayName, size: 56, theme: theme)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(displayName).font(.headline).foregroundColor(theme.text).lineLimit(1)
                    if conversation.type == "GROUP" {
                        Image(systemName: "person.3.fill").font(.caption).foregroundColor(theme.textDim)
                    }
                    Spacer()
                    if let last = conversation.lastMessage {
                        Text(ChatListViewModel.isoDate(last.createdAt).map { RelativeDateFormatter.shared.localizedString(for: $0, relativeTo: Date()) } ?? "")
                            .font(.caption).foregroundColor(theme.textDim)
                    }
                }
                HStack {
                    Text(lastMessagePreview)
                        .font(.subheadline)
                        .foregroundColor((conversation.unreadCount ?? 0) > 0 ? theme.text : theme.textDim)
                        .lineLimit(1)
                    Spacer()
                    if (conversation.unreadCount ?? 0) > 0 {
                        Text(unreadLabel)
                            .font(.caption2).bold()
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(theme.coral).foregroundColor(.white)
                            .clipShape(Capsule())
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var lastMessagePreview: String {
        guard let last = conversation.lastMessage else { return L("Say hello!") }
        switch last.type {
        case "IMAGE": return "📷 \(L("Photo"))"
        case "VOICE": return "🎙️ \(L("Voice message"))"
        default: return last.body ?? ""
        }
    }

    private var unreadLabel: String {
        let count = conversation.unreadCount ?? 0
        return count > 99 ? "99+" : "\(count)"
    }
}

private struct ShortcutChip<Destination: View>: View {
    let icon: String
    let title: String
    let theme: Theme
    let destination: () -> Destination

    init(icon: String, title: String, theme: Theme, @ViewBuilder destination: @escaping () -> Destination) {
        self.icon = icon
        self.title = title
        self.theme = theme
        self.destination = destination
    }

    var body: some View {
        NavigationLink(destination: destination()) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.title3).foregroundColor(theme.primary)
                    .frame(width: 52, height: 52)
                    .background(theme.surface)
                    .clipShape(Circle())
                Text(title).font(.caption).foregroundColor(theme.text)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Avatar with online dot. Uses the user's photo when available, otherwise a
/// programmatic initial avatar — no copied drawables.
struct ChatAvatar: View {
    let user: User?
    let photoUrl: String?
    let name: String
    let size: CGFloat
    let theme: Theme

    init(user: User?, size: CGFloat, theme: Theme) {
        self.user = user
        self.photoUrl = user?.profile?.photoUrl
        self.name = user?.profile?.displayName ?? user?.username ?? "?"
        self.size = size
        self.theme = theme
    }

    init(user: User?, photoUrl: String?, name: String, size: CGFloat, theme: Theme) {
        self.user = user
        self.photoUrl = photoUrl
        self.name = name
        self.size = size
        self.theme = theme
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if let urlString = photoUrl, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        initialCircle
                    }
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
            } else {
                initialCircle
            }
            if isOnline {
                Circle().fill(theme.online).frame(width: size * 0.22, height: size * 0.22)
                    .overlay(Circle().stroke(theme.bg, lineWidth: 2))
            }
        }
        .frame(width: size, height: size)
    }

    private var initialCircle: some View {
        Circle()
            .fill(avatarColor)
            .frame(width: size, height: size)
            .overlay(
                Text(String(name.prefix(1)).uppercased())
                    .font(.system(size: size * 0.38, weight: .bold))
                    .foregroundColor(.white)
            )
    }

    private var avatarColor: Color {
        let hues: [Double] = [0.72, 0.05, 0.58, 0.95, 0.08, 0.35, 0.85, 0.5]
        let index = abs((user?.id ?? name).hashValue) % hues.count
        return Color(hue: hues[index], saturation: 0.55, brightness: 0.8)
    }

    private var isOnline: Bool {
        guard let lastActive = user?.lastActiveAt,
              let date = ChatListViewModel.isoDate(lastActive) else { return false }
        return date > Date().addingTimeInterval(-15 * 60)
    }
}

private struct NewGroupSheet: View {
    let onCreated: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var searchText = ""
    @State private var candidates: [User] = []
    @State private var selected: Set<String> = []
    @State private var isLoading = false
    @State private var error: String?

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            VStack {
                TextField(L("Group name (optional)"), text: $title)
                    .padding(12).background(theme.surfaceHigh).cornerRadius(12)
                    .padding(.horizontal, 16).padding(.top, 12)
                TextField(L("Search people…"), text: $searchText)
                    .padding(12).background(theme.surfaceHigh).cornerRadius(12)
                    .padding(.horizontal, 16)
                    .onChange(of: searchText) { _ in Task { await search() } }
                if isLoading { ProgressView().padding() }
                if let error { Text(error).font(.caption).foregroundColor(theme.error).padding(.horizontal, 16) }
                List(candidates, id: \.id) { user in
                    Button {
                        if selected.contains(user.id) { selected.remove(user.id) } else { selected.insert(user.id) }
                    } label: {
                        HStack {
                            ChatAvatar(user: user, size: 40, theme: theme)
                            Text(user.profile?.displayName ?? user.username).foregroundColor(theme.text)
                            Spacer()
                            if selected.contains(user.id) {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(theme.primary)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                Spacer()
                Button(L("Create group")) { Task { await create() } }
                    .disabled(selected.isEmpty)
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .background(selected.isEmpty ? theme.textDim : theme.primary)
                    .foregroundColor(.white).clipShape(Capsule())
                    .padding(.bottom, 16)
            }
            .background(theme.bg)
            .navigationTitle(L("New group"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Cancel")) { dismiss() } } }
            .task { await search() }
        }
    }

    private func search() async {
        isLoading = true
        do {
            let page: PageResponse<User> = try await APIClient.shared.request(
                .get, "discovery/search",
                query: ["username": searchText, "page": "1", "limit": "20"]
            )
            candidates = page.results
        } catch { self.error = error.localizedDescription }
        isLoading = false
    }

    private func create() async {
        do {
            struct Body: Encodable { let userIds: [String]; let title: String? }
            let conversation: Conversation = try await APIClient.shared.request(
                .post, "conversations/group",
                body: Body(userIds: Array(selected), title: title.isEmpty ? nil : title)
            )
            onCreated(conversation.id)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Small local response DTOs (not shared models)

struct UnreadCountResponse: Decodable { let unread: Int }
struct PinnedResponse: Decodable { let results: [PinnedConversation] }
struct PinnedConversation: Decodable { let id: String }
struct FavouritesResponse: Decodable { let results: [FavouriteUser] }
struct FavouriteUser: Decodable { let id: String }
struct EmptyBody: Encodable {}
struct ArchiveBody: Encodable { let value: Bool }

enum RelativeDateFormatter {
    static let shared = RelativeDateTimeFormatter()
}
