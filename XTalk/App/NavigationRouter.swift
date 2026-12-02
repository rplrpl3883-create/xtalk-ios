import SwiftUI

// MARK: - Shared enums (view-name contract)
//
// Defined here, in the navigation layer, so every feature agent references
// the same types. Do not redefine these elsewhere.

enum ConnectionKind: String, Hashable {
    case followers
    case following
    case mutual
}

enum CallType: String, Hashable {
    case audio = "AUDIO"
    case video = "VIDEO"
}

// MARK: - Deep links (push room invites)
//
// Android: `MainActivity.captureRoom(intent)` reads a `roomId` extra and
// stores it in `Push.PendingRoom` + SharedPreferences `pending_navigation`.
// iOS equivalent: the push service (or a `xtalk://room/<id>` URL) writes the
// pending room id here; `HomeShell` consumes it once home is reached,
// navigates to `VoiceRoomsView(joinRoomId:)`, then clears it.

final class DeepLinkStore: ObservableObject {
    static let shared = DeepLinkStore()

    @Published var pendingRoomId: String? {
        didSet {
            if let pendingRoomId {
                UserDefaults.standard.set(pendingRoomId, forKey: Self.pendingRoomKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.pendingRoomKey)
            }
        }
    }

    static let pendingRoomKey = "xtalk_pending_room_id"

    private init() {
        self.pendingRoomId = UserDefaults.standard.string(forKey: Self.pendingRoomKey)
    }

    /// Parses `xtalk://room/<roomId>` (and `xtalk://voice-rooms?join=<id>`).
    func handle(url: URL) {
        guard url.scheme == "xtalk" else { return }
        if url.host == "room", !url.pathComponents.dropFirst().isEmpty {
            pendingRoomId = url.pathComponents.dropFirst().first
            return
        }
        if url.host == "voice-rooms",
           let join = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "join" })?.value {
            pendingRoomId = join
        }
    }
}

// MARK: - Routes
//
// One case per Android NavHost destination (`navigation/Routes.kt` +
// `XTalkNavHost.kt`, inventory §2). 50 routes. The `chatUser` case is the
// resolver: it maps to `ChatWithUserView(userId:)`, which creates (or finds)
// the conversation and then shows the chat — the iOS equivalent of Android's
// `ChatWithUserResolver`.

enum Route: Hashable {
    case splash
    case onboarding
    case accounts
    case login
    case register
    case verifyEmail
    case languageSelection
    case learningGoals
    case home
    case demoChat(partnerId: String)
    case callHistory
    case safety
    case blocked
    case editProfile
    case userProfile(userId: String)
    case momentsCompose
    case visitors
    case settings
    case connections(kind: ConnectionKind, uid: String?)
    case chat(conversationId: String)
    case chatUser(userId: String)
    case voiceRooms(joinRoomId: String?)
    case notifications
    case post(postId: String)
    case premium
    case missions
    case giftLevel
    case shop
    case giftsStore
    case store
    case courses
    case course(courseId: String)
    case lesson(lessonId: String)
    case teachers
    case teacher(teacherId: String)
    case live
    case liveStream(streamId: String)
    case call(callId: String, calleeId: String, type: CallType)
    case vocabulary
    case dailyChallenges
    case pronunciation
    case aiVoice
    case phrasebook
    case studyRooms
    case passport
    case events
    case xclusive
    case world
    case progress
    case friendRequests
}

// MARK: - Router

/// Owns the `NavigationPath` for the logged-in flow. Screens navigate with
/// `router.navigate(to: .userProfile(userId: id))` instead of holding a
/// `NavigationPath` themselves (mirroring Android's callback-lambda style).
final class NavigationRouter: ObservableObject {
    static let shared = NavigationRouter()

    @Published var path = NavigationPath()

    private init() {}

    func navigate(to route: Route) {
        path.append(route)
    }

    func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    func popToRoot() {
        path = NavigationPath()
    }

    /// Replaces the whole stack with a single route (used after login /
    /// onboarding completes and for the chat-user resolver replacement).
    func replace(with route: Route) {
        path = NavigationPath([route])
    }
}

// MARK: - Destination mapping

extension View {
    /// Maps every `Route` case to its screen, per the view-name contract.
    /// Attach once, inside the `NavigationStack` that owns the router's path.
    func xtalkNavigationDestinations() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .splash:
                SplashView()
            case .onboarding:
                OnboardingView()
            case .accounts:
                AccountPickerView()
            case .login:
                LoginView()
            case .register:
                RegisterView()
            case .verifyEmail:
                EmailVerificationView()
            case .languageSelection:
                LanguageSelectionView()
            case .learningGoals:
                LearningGoalsView()
            case .home:
                HomeShell()
            case .demoChat(let partnerId):
                DemoChatView(partnerId: partnerId)
            case .callHistory:
                CallHistoryView()
            case .safety:
                SafetyView()
            case .blocked:
                BlockedView()
            case .editProfile:
                EditProfileView()
            case .userProfile(let userId):
                UserProfileView(userId: userId)
            case .momentsCompose:
                MomentsView(startComposing: true)
            case .visitors:
                VisitorsView()
            case .settings:
                SettingsView()
            case .connections(let kind, let uid):
                ConnectionsView(kind: kind, uid: uid)
            case .chat(let conversationId):
                ChatView(conversationId: conversationId)
            case .chatUser(let userId):
                ChatWithUserView(userId: userId)
            case .voiceRooms(let joinRoomId):
                VoiceRoomsView(joinRoomId: joinRoomId)
            case .notifications:
                NotificationsView()
            case .post(let postId):
                PostDetailView(postId: postId)
            case .premium:
                PremiumView()
            case .missions:
                MissionsView()
            case .giftLevel:
                GiftLevelView()
            case .shop:
                ShopView()
            case .giftsStore:
                GiftsStoreView()
            case .store:
                StoreView()
            case .courses:
                CoursesView()
            case .course(let courseId):
                CourseDetailView(courseId: courseId)
            case .lesson(let lessonId):
                LessonView(lessonId: lessonId)
            case .teachers:
                TeachersView()
            case .teacher(let teacherId):
                TeacherDetailView(teacherId: teacherId)
            case .live:
                LiveHomeView()
            case .liveStream(let streamId):
                LiveStreamView(streamId: streamId)
            case .call(let callId, let calleeId, let type):
                CallView(callId: callId, calleeId: calleeId, type: type)
            case .vocabulary:
                VocabularyView()
            case .dailyChallenges:
                DailyChallengeView()
            case .pronunciation:
                PronunciationView()
            case .aiVoice:
                AiVoiceView()
            case .phrasebook:
                PhrasebookView()
            case .studyRooms:
                StudyRoomsView()
            case .passport:
                PassportView()
            case .events:
                EventsView()
            case .xclusive:
                XclusiveView()
            case .world:
                WorldView()
            case .progress:
                ProgressView()
            case .friendRequests:
                FriendRequestsView()
            }
        }
    }
}
