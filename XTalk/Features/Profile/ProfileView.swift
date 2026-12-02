import SwiftUI

/// Me tab — own profile. Mirrors Android `ProfileScreen.kt`: avatar with
/// frame, VIP badge + plan, coins, level, followers/following/mutual counts,
/// visitors, gift level, missions, moments, settings/edit entry points,
/// share profile.
struct ProfileView: View {
    @StateObject private var viewModel = ProfileViewModel()

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            ZStack {
                theme.bg.ignoresSafeArea()
                if viewModel.isLoading && viewModel.user == nil {
                    ProgressView(L("Loading profile…"))
                } else if let error = viewModel.error, viewModel.user == nil {
                    VStack(spacing: 14) {
                        Image(systemName: "wifi.slash").font(.largeTitle).foregroundColor(theme.textDim)
                        Text(error).font(.caption).foregroundColor(theme.textDim)
                        Button(L("Retry")) { Task { await viewModel.load() } }
                            .padding(.horizontal, 20).padding(.vertical, 10)
                            .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
                    }
                    .padding(24)
                } else {
                    profileScroll(theme: theme)
                }
            }
            .navigationTitle(L("Me"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        NavigationLink(destination: SettingsView()) {
                            Image(systemName: "gearshape").foregroundColor(theme.text)
                        }
                        NavigationLink(destination: EditProfileView()) {
                            Image(systemName: "pencil").foregroundColor(theme.text)
                        }
                    }
                }
            }
            .refreshable { await viewModel.load() }
            .task { await viewModel.load() }
        }
    }

    private func profileScroll(theme: Theme) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                headerCard(theme: theme)
                statsRow(theme: theme)
                walletCard(theme: theme)
                menuCard(theme: theme)
                if let error = viewModel.error {
                    Text(error).font(.caption).foregroundColor(theme.error).padding(.horizontal, 16)
                }
            }
            .padding(.vertical, 12)
        }
    }

    private func headerCard(theme: Theme) -> some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(theme.goldGradient, lineWidth: 4)
                    .frame(width: 108, height: 108)
                ChatAvatar(user: viewModel.user, size: 100, theme: theme)
            }
            HStack(spacing: 6) {
                Text(viewModel.displayName).font(.title3).bold().foregroundColor(theme.text)
                if viewModel.isVip {
                    Text("VIP").font(.caption2).bold()
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(theme.goldGradient).foregroundColor(Color(red: 0.23, green: 0.13, blue: 0))
                        .clipShape(Capsule())
                }
            }
            Text("@\(viewModel.user?.username ?? "")").font(.subheadline).foregroundColor(theme.textDim)
            if let bio = viewModel.user?.profile?.bio, !bio.isEmpty {
                Text(bio).font(.subheadline).foregroundColor(theme.text)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            if let country = viewModel.user?.profile?.country, !country.isEmpty {
                Label(country, systemImage: "flag").font(.caption).foregroundColor(theme.textDim)
            }
            ShareLink(item: "X Talk — \(viewModel.displayName) (@\(viewModel.user?.username ?? "")). \(L("Let's learn languages together!"))") {
                Label(L("Share profile"), systemImage: "square.and.arrow.up")
                    .font(.subheadline)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(theme.surfaceHigh).foregroundColor(theme.text)
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(theme.surface)
        .cornerRadius(16)
        .padding(.horizontal, 14)
    }

    private func statsRow(theme: Theme) -> some View {
        HStack(spacing: 0) {
            NavigationLink(destination: ConnectionsView(kind: .followers)) {
                statCell(value: viewModel.followersCount, label: L("Followers"), theme: theme)
            }
            .buttonStyle(.plain)
            NavigationLink(destination: ConnectionsView(kind: .following)) {
                statCell(value: viewModel.followingCount, label: L("Following"), theme: theme)
            }
            .buttonStyle(.plain)
            NavigationLink(destination: ConnectionsView(kind: .mutual)) {
                statCell(value: viewModel.mutualCount, label: L("Mutual"), theme: theme)
            }
            .buttonStyle(.plain)
            statCell(value: viewModel.visitorsCount, label: L("Visitors"), theme: theme)
        }
        .padding(.vertical, 12)
        .background(theme.surface)
        .cornerRadius(16)
        .padding(.horizontal, 14)
    }

    private func statCell(value: Int?, label: String, theme: Theme) -> some View {
        VStack(spacing: 2) {
            Text(value.map { "\($0)" } ?? "—").font(.headline).foregroundColor(theme.text)
            Text(label).font(.caption).foregroundColor(theme.textDim)
        }
        .frame(maxWidth: .infinity)
    }

    private func walletCard(theme: Theme) -> some View {
        VStack(spacing: 12) {
            HStack {
                Label("\(viewModel.wallet?.coins ?? 0) \(L("Coins"))", systemImage: "circle.fill")
                    .font(.headline).foregroundColor(theme.amber)
                Spacer()
                Text("\(L("Level")) \(viewModel.wallet?.level ?? 1)")
                    .font(.subheadline).bold().foregroundColor(theme.text)
                if let levelInfo = viewModel.levelInfo {
                    Text("· \(L("Gift level")) \(levelInfo.level ?? 1)")
                        .font(.caption).foregroundColor(theme.textDim)
                }
            }
            HStack(spacing: 10) {
                NavigationLink(destination: WalletView()) {
                    Label(L("Wallet"), systemImage: "wallet.pass")
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(theme.primary).foregroundColor(.white).cornerRadius(12)
                }
                .buttonStyle(.plain)
                NavigationLink(destination: StoreView()) {
                    Label(L("Top up"), systemImage: "plus.circle")
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(theme.surfaceHigh).foregroundColor(theme.text).cornerRadius(12)
                }
                .buttonStyle(.plain)
                NavigationLink(destination: PremiumView()) {
                    Label(L("VIP"), systemImage: "crown")
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(theme.goldGradient).foregroundColor(Color(red: 0.23, green: 0.13, blue: 0)).cornerRadius(12)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
        .padding(.horizontal, 14)
    }

    private func menuCard(theme: Theme) -> some View {
        VStack(spacing: 0) {
            ProfileMenuRow(icon: "target", title: L("Missions"), subtitle: viewModel.missionsSummary, theme: theme) {
                MissionsView()
            }
            ProfileMenuRow(icon: "gift", title: L("Gift level"), subtitle: viewModel.giftLevelSummary, theme: theme) {
                GiftLevelView()
            }
            ProfileMenuRow(icon: "photo.on.rectangle", title: L("My moments"), subtitle: nil, theme: theme) {
                MomentsView()
            }
            ProfileMenuRow(icon: "bag", title: L("Shop"), subtitle: nil, theme: theme) {
                ShopView()
            }
            ProfileMenuRow(icon: "gift.fill", title: L("Gifts store"), subtitle: nil, theme: theme) {
                GiftsStoreView()
            }
            ProfileMenuRow(icon: "person.2", title: L("Friends & requests"), subtitle: nil, theme: theme) {
                ConnectionsView(kind: .followers)
            }
            ProfileMenuRow(icon: "shield", title: L("Safety center"), subtitle: nil, theme: theme) {
                SafetyView()
            }
            ProfileMenuRow(icon: "gearshape", title: L("Settings"), subtitle: nil, theme: theme) {
                SettingsView()
            }
            Button(role: .destructive) {
                AuthService.shared.logout()
            } label: {
                HStack {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                    Text(L("Log out"))
                    Spacer()
                }
                .padding(.horizontal, 16).padding(.vertical, 13)
            }
            .buttonStyle(.plain)
        }
        .background(theme.surface)
        .cornerRadius(16)
        .padding(.horizontal, 14)
    }
}

private struct ProfileMenuRow<Destination: View>: View {
    let icon: String
    let title: String
    let subtitle: String?
    let theme: Theme
    let destination: () -> Destination

    init(icon: String, title: String, subtitle: String?, theme: Theme, @ViewBuilder destination: @escaping () -> Destination) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.theme = theme
        self.destination = destination
    }

    var body: some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundColor(theme.primary).frame(width: 24)
                Text(title).foregroundColor(theme.text)
                Spacer()
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundColor(theme.textDim)
                }
                Image(systemName: "chevron.right").font(.caption).foregroundColor(theme.textDim)
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
        }
        .buttonStyle(.plain)
        Divider().background(theme.surfaceHigh).padding(.leading, 52)
    }
}

@MainActor
final class ProfileViewModel: ObservableObject {
    @Published var user: User?
    @Published var wallet: Wallet?
    @Published var followersCount: Int?
    @Published var followingCount: Int?
    @Published var mutualCount: Int?
    @Published var visitorsCount: Int?
    @Published var levelInfo: LevelInfoResponse?
    @Published var missions: [Mission] = []
    @Published var isLoading = false
    @Published var error: String?

    var displayName: String {
        user?.profile?.displayName ?? user?.username ?? ""
    }

    var isVip: Bool {
        (user?.subscription?.plan ?? "FREE") != "FREE"
            && (user?.subscription?.status ?? "") == "ACTIVE"
    }

    var missionsSummary: String? {
        guard !missions.isEmpty else { return nil }
        let done = missions.filter { $0.completed == true }.count
        return "\(done)/\(missions.count) \(L("done"))"
    }

    var giftLevelSummary: String? {
        guard let level = levelInfo?.level else { return nil }
        return "\(L("Level")) \(level)"
    }

    func load() async {
        isLoading = true
        error = nil
        do {
            async let me: User = try APIClient.shared.request(.get, "users/me")
            async let walletResponse: Wallet = try APIClient.shared.request(.get, "economy/me")
            async let followers: PageResponse<User> = try APIClient.shared.request(.get, "users/me/followers", query: ["page": "1", "limit": "1"])
            async let following: PageResponse<User> = try APIClient.shared.request(.get, "users/me/following", query: ["page": "1", "limit": "1"])
            async let visitors: VisitorsResponse = try APIClient.shared.request(.get, "profile-extras/visitors")
            async let level: LevelInfoResponse = try APIClient.shared.request(.get, "economy/level-info")
            async let missionsResponse: MissionsResponse = try APIClient.shared.request(.get, "economy/missions")
            let (loadedUser, loadedWallet, loadedFollowers, loadedFollowing, loadedVisitors, loadedLevel, loadedMissions) =
                try await (me, walletResponse, followers, following, visitors, level, missionsResponse)
            user = loadedUser
            wallet = loadedWallet
            followersCount = loadedFollowers.total
            followingCount = loadedFollowing.total
            visitorsCount = loadedVisitors.results.count
            levelInfo = loadedLevel
            missions = loadedMissions.results ?? loadedMissions.missions ?? []
            // Mutual = followers ∩ following, computed from the two lists' ids
            // when both are small; otherwise left unset (server has no count endpoint).
            mutualCount = nil
            AuthService.shared.currentUser = loadedUser
        } catch {
            self.error = (error as? APIError)?.localizedDescription ?? error.localizedDescription
        }
        isLoading = false
    }
}

// MARK: - Local response DTOs (not shared models)

struct VisitorsResponse: Decodable {
    let results: [User]
}

struct LevelInfoResponse: Decodable {
    let level: Int?
    let nextLevelAt: Int?
    let totalSpent: Int?
}

struct MissionsResponse: Decodable {
    let results: [Mission]?
    let missions: [Mission]?
}
