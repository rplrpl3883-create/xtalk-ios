import SwiftUI

// MARK: - View model

@MainActor
final class ConnectionsViewModel: ObservableObject {
    let kind: ConnectionKind
    let uid: String?

    @Published var followers: [DiscoveryPartner] = []
    @Published var following: [DiscoveryPartner] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    init(kind: ConnectionKind, uid: String?) {
        self.kind = kind
        self.uid = uid
    }

    private func path(_ list: String) -> String {
        if let uid { return "users/\(uid)/\(list)" }
        return "users/me/\(list)"
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let followersResponse: PageResponse<DiscoveryPartner> = APIClient.shared.request(.get, path("followers"), query: ["page": "1", "limit": "50"])
            async let followingResponse: PageResponse<DiscoveryPartner> = APIClient.shared.request(.get, path("following"), query: ["page": "1", "limit": "50"])
            let (f, g) = try await (followersResponse, followingResponse)
            followers = f.results
            following = g.results
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    /// Mutual friends = people who both follow and are followed.
    var mutual: [DiscoveryPartner] {
        let followingIds = Set(following.map(\.id))
        return followers.filter { followingIds.contains($0.id) }
    }

    func follow(_ partner: DiscoveryPartner) async {
        do {
            if partner.isFollowing == true {
                try await APIClient.shared.requestVoid(.delete, "users/\(partner.id)/follow")
            } else {
                try await APIClient.shared.requestVoid(.post, "users/\(partner.id)/follow")
            }
            updatePartner(partner.id) { p in
                if p.isFollowing == nil { p.isFollowing = true } else { p.isFollowing?.toggle() }
            }
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    private func updatePartner(_ id: String, _ change: (inout DiscoveryPartner) -> Void) {
        if let i = followers.firstIndex(where: { $0.id == id }) {
            change(&followers[i])
        }
        if let i = following.firstIndex(where: { $0.id == id }) {
            change(&following[i])
        }
    }
}

// MARK: - View

/// Followers / Mutual friends / Following tabs.
/// GET users/me/{followers,following} or users/{id}/{followers,following}.
/// Mirrors Android ConnectionsScreen.
struct ConnectionsView: View {
    var kind: ConnectionKind
    var uid: String? = nil

    @StateObject private var vm: ConnectionsViewModel
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var selectedTab: ConnectionKind
    @State private var selectedPartner: DiscoveryPartner?

    init(kind: ConnectionKind, uid: String? = nil) {
        self.kind = kind
        self.uid = uid
        _vm = StateObject(wrappedValue: ConnectionsViewModel(kind: kind, uid: uid))
        _selectedTab = State(initialValue: kind)
    }

    var body: some View {
        let t = themeManager.theme
        VStack(spacing: 0) {
            Picker(L("Connections"), selection: $selectedTab) {
                Text(L("Followers")).tag(ConnectionKind.followers)
                Text(L("Mutual friends")).tag(ConnectionKind.mutual)
                Text(L("Following")).tag(ConnectionKind.following)
            }
            .pickerStyle(.segmented)
            .padding(16)

            if vm.isLoading && currentList.isEmpty {
                Spacer()
                ProgressView(L("Loading…"))
                Spacer()
            } else if let error = vm.errorMessage, currentList.isEmpty {
                Spacer()
                VStack(spacing: 12) {
                    Text(error)
                        .font(.system(size: 14))
                        .foregroundColor(t.error)
                        .multilineTextAlignment(.center)
                    Button(L("Retry")) { Task { await vm.load() } }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(t.primary)
                }
                .padding(24)
                Spacer()
            } else if currentList.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "person.2")
                        .font(.system(size: 36))
                        .foregroundColor(t.textDim)
                    Text(emptyText)
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                }
                Spacer()
            } else {
                List(currentList) { partner in
                    PartnerCardView(partner: partner) {
                        Task { await vm.follow(partner) }
                    } onOpen: {
                        selectedPartner = partner
                    }
                    .listRowBackground(t.surface)
                    .listRowSeparator(.hidden)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(t.bg)
            }
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Connections"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.load() }
        .refreshable { await vm.load() }
        .navigationDestination(item: $selectedPartner) { partner in
            UserProfileView(userId: partner.id)
        }
    }

    private var currentList: [DiscoveryPartner] {
        switch selectedTab {
        case .followers: return vm.followers
        case .following: return vm.following
        case .mutual: return vm.mutual
        }
    }

    private var emptyText: String {
        switch selectedTab {
        case .followers: return L("No followers yet.")
        case .following: return L("Not following anyone yet.")
        case .mutual: return L("No mutual friends yet.")
        }
    }
}
