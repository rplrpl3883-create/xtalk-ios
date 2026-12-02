import SwiftUI
import UIKit

// MARK: - Practice Hub state
//
// The Practice Speaking hub is an overlay state in the shell on Android
// (not a tab): while it is open the bottom bar is hidden, and back closes
// it first. The Learn agent drives `PracticeHubStore.shared.isPresented`;
// `HomeShell` only observes it.

final class PracticeHubStore: ObservableObject {
    static let shared = PracticeHubStore()

    @Published var isPresented = false

    private init() {}
}

// MARK: - Moments badge
//
// The Moments tab badge counts posts created in the last 24 h. The Moments
// agent publishes the count whenever the feed refreshes; `HomeShell` only
// observes it (no feed access from the shell).

extension Notification.Name {
    static let xtalkMomentsNewCount = Notification.Name("xtalk.moments.newCount")
}

// MARK: - Home shell
//
// Five tabs in forced-LTR physical order: Me | Voice | Chats | Connect |
// Moments. Default tab is Chats. Mirrors Android `feature/home/HomeShell.kt`.
// There is no nested navigation per tab — tab switching is local state;
// detail screens push onto the shared `NavigationRouter` path.

enum HomeTab: String, CaseIterable {
    case me
    case voice
    case chats
    case connect
    case moments

    /// Physical LTR order in the bottom bar.
    static var barOrder: [HomeTab] { [.me, .voice, .chats, .connect, .moments] }

    var title: String {
        switch self {
        case .me: return L("Me")
        case .voice: return L("Voice")
        case .chats: return L("Chats")
        case .connect: return L("Connect")
        case .moments: return L("Moments")
        }
    }

    var icon: String {
        switch self {
        case .me: return "person.fill"
        case .voice: return "waveform"
        case .chats: return "message.fill"
        case .connect: return "globe"
        case .moments: return "photo.on.rectangle"
        }
    }
}

struct HomeShell: View {
    @ObservedObject private var themeManager = ThemeManager.shared
    @ObservedObject private var miniPlayer = MiniPlayerStore.shared
    @ObservedObject private var practiceHub = PracticeHubStore.shared
    @ObservedObject private var deepLinkStore = DeepLinkStore.shared

    @State private var selectedTab: HomeTab = .chats
    @State private var unreadChats = 0
    @State private var newMoments = 0
    @State private var voiceJoinRoomId: String? = nil
    @State private var showSafetyNotice = false

    private static let safetyNoticeShownKey = "xtalk_safety_notice_shown"

    var body: some View {
        ZStack(alignment: .bottom) {
            theme.bg.ignoresSafeArea()

            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 0) {
                Spacer()
                // Floating mini-player when in a voice room / live stream
                // whose own view is not on screen (user minimized it or
                // switched tabs). Tapping it re-opens the session.
                if miniPlayer.isInRoom && !miniPlayer.isRoomVisible {
                    LiveMiniBar {
                        if let roomId = miniPlayer.roomId {
                            voiceJoinRoomId = roomId
                            selectedTab = .voice
                        } else if let streamId = miniPlayer.streamId {
                            NavigationRouter.shared.navigate(to: .liveStream(streamId))
                        }
                    }
                    .padding(.horizontal, XDimens.screenPadding)
                    .padding(.bottom, 8)
                }
                if isBottomBarVisible {
                    bottomBar
                }
            }
        }
        .navigationBarHidden(true)
        .overlay(GlobalOverlays())
        .fullScreenCover(isPresented: $practiceHub.isPresented) {
            PracticeHubView()
        }
        .sheet(isPresented: $showSafetyNotice) {
            SafetyNoticePopup(isPresented: $showSafetyNotice)
        }
        .task {
            await refreshBadges()
            maybeShowSafetyNotice()
            consumePendingRoom()
        }
        .onChange(of: selectedTab) { _, tab in
            if tab == .chats {
                Task { await refreshUnreadChats() }
            }
            if tab == .moments {
                // Android: tapping Moments triggers momentsVm.refresh().
                NotificationCenter.default.post(name: .xtalkMomentsRefresh, object: nil)
            }
        }
        .onChange(of: deepLinkStore.pendingRoomId) { _, _ in
            consumePendingRoom()
        }
        .onReceive(NotificationCenter.default.publisher(for: .xtalkMomentsNewCount)) { note in
            if let count = note.userInfo?["count"] as? Int {
                newMoments = count
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await refreshBadges() }
        }
    }

    // MARK: Tab content

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .me:
            ProfileView()
        case .voice:
            VoiceRoomsView(joinRoomId: voiceJoinRoomId) { voiceJoinRoomId = nil }
        case .chats:
            ChatListView()
        case .connect:
            DiscoverView()
        case .moments:
            MomentsView()
        }
    }

    // MARK: Bottom bar (forced LTR)

    private var isBottomBarVisible: Bool {
        // Hidden while a voice room / live stream view is open, and while the
        // Practice Hub is open — mirroring Android `HomeShell`. When the user
        // minimizes a room, the mini-player bar shows instead.
        if practiceHub.isPresented { return false }
        if miniPlayer.isInRoom && miniPlayer.isRoomVisible { return false }
        return true
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            ForEach(HomeTab.barOrder, id: \.self) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 3) {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 22, weight: selectedTab == tab ? .semibold : .regular))
                            badge(for: tab)
                                .offset(x: 10, y: -6)
                        }
                        Text(tab.title)
                            .font(.system(size: themeManager.scaled(XFontSize.small), weight: selectedTab == tab ? .semibold : .regular))
                    }
                    .foregroundColor(selectedTab == tab ? theme.primary : theme.textDim)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .background(theme.surface)
        .overlay(Rectangle().fill(theme.divider).frame(height: 1), alignment: .top)
        // Forced-LTR island: the tab order is always Me | Voice | Chats |
        // Connect | Moments, even in Arabic (RTL) mode.
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private func badge(for tab: HomeTab) -> some View {
        let count: Int? = {
            switch tab {
            case .chats: return unreadChats > 0 ? unreadChats : nil
            case .moments: return newMoments > 0 ? newMoments : nil
            default: return nil
            }
        }()
        if let count {
            Text(count > 99 ? "99+" : "\(count)")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(theme.coral)
                .clipShape(Capsule())
        }
    }

    // MARK: Badges

    private func refreshBadges() async {
        await refreshUnreadChats()
    }

    /// Chats unread count — sum of unread over conversations.
    /// `GET conversations/unread-count` → `{ unread: number }`.
    private func refreshUnreadChats() async {
        do {
            let response: UnreadCountResponse = try await APIClient.shared.request(.get, "conversations/unread-count")
            await MainActor.run { unreadChats = response.unread }
        } catch {
            // Badges are best-effort: a failed fetch leaves the last value.
        }
    }

    private func maybeShowSafetyNotice() {
        if !UserDefaults.standard.bool(forKey: Self.safetyNoticeShownKey) {
            showSafetyNotice = true
            UserDefaults.standard.set(true, forKey: Self.safetyNoticeShownKey)
        }
    }

    // MARK: Deep link

    /// Consumes a pending room id once home is reached (Android:
    /// `XTalkNavHost` navigates to `voice_rooms?join=<roomId>` then clears it).
    private func consumePendingRoom() {
        guard let roomId = deepLinkStore.pendingRoomId, !roomId.isEmpty else { return }
        voiceJoinRoomId = roomId
        selectedTab = .voice
        deepLinkStore.pendingRoomId = nil
    }

    // MARK: Back behaviour
    //
    // Android back inside the shell: if the Practice Hub is open → close
    // it; else if the selected tab is not Chats (and no room is open) → go
    // to the Chats tab. Returns true when the back press was consumed.

    @discardableResult
    func handleShellBack() -> Bool {
        if practiceHub.isPresented {
            practiceHub.isPresented = false
            return true
        }
        if selectedTab != .chats {
            selectedTab = .chats
            return true
        }
        return false
    }

    private var theme: Theme { themeManager.theme }
}

// MARK: - Supporting types

private struct UnreadCountResponse: Decodable {
    let unread: Int
}

extension Notification.Name {
    /// Posted when the Moments tab is tapped so the feed refreshes
    /// (Android: `momentsVm.refresh()` on tab tap).
    static let xtalkMomentsRefresh = Notification.Name("xtalk.moments.refresh")
}
