import SwiftUI

/// Blocked users list with unblock confirmation. Mirrors Android
/// `BlockedScreen.kt` (`GET users/me/blocked`, `DELETE users/{id}/block`).
struct BlockedView: View {
    @StateObject private var viewModel = BlockedViewModel()
    @State private var userToUnblock: User?

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            Group {
                if viewModel.isLoading && viewModel.users.isEmpty {
                    ProgressView(L("Loading blocked users…"))
                } else if let error = viewModel.error, viewModel.users.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "wifi.slash").font(.largeTitle).foregroundColor(theme.textDim)
                        Text(error).font(.caption).foregroundColor(theme.textDim)
                        Button(L("Retry")) { Task { await viewModel.load() } }
                            .padding(.horizontal, 20).padding(.vertical, 10)
                            .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
                    }
                    .padding(24)
                } else if viewModel.users.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "nosign").font(.largeTitle).foregroundColor(theme.textDim)
                        Text(L("You haven't blocked anyone")).font(.headline).foregroundColor(theme.text)
                        Text(L("Blocked users won't be able to message you or see your profile."))
                            .font(.caption).foregroundColor(theme.textDim)
                            .multilineTextAlignment(.center)
                    }
                    .padding(24)
                } else {
                    List(viewModel.users, id: \.id) { user in
                        HStack(spacing: 12) {
                            ChatAvatar(user: user, size: 48, theme: theme)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(user.profile?.displayName ?? user.username)
                                    .font(.headline).foregroundColor(theme.text)
                                Text("@\(user.username)").font(.caption).foregroundColor(theme.textDim)
                            }
                            Spacer()
                            Button(L("Unblock")) { userToUnblock = user }
                                .font(.subheadline)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(theme.surfaceHigh).foregroundColor(theme.primary)
                                .clipShape(Capsule())
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .background(theme.bg)
            .navigationTitle(L("Blocked users"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
            .alert(L("Unblock this user?"), isPresented: Binding(
                get: { userToUnblock != nil },
                set: { if !$0 { userToUnblock = nil } }
            )) {
                Button(L("Cancel"), role: .cancel) { userToUnblock = nil }
                Button(L("Unblock"), role: .destructive) {
                    if let user = userToUnblock {
                        Task { await viewModel.unblock(user) }
                    }
                    userToUnblock = nil
                }
            } message: {
                if let user = userToUnblock {
                    Text("\(user.profile?.displayName ?? user.username) \(L("will be able to message you and see your profile again."))")
                }
            }
        }
    }
}

@MainActor
final class BlockedViewModel: ObservableObject {
    @Published var users: [User] = []
    @Published var isLoading = false
    @Published var error: String?

    func load() async {
        isLoading = true
        error = nil
        do {
            struct Response: Decodable { let results: [User]?; let users: [User]? }
            let response: Response = try await APIClient.shared.request(.get, "users/me/blocked")
            users = response.results ?? response.users ?? []
        } catch {
            self.error = (error as? APIError)?.localizedDescription ?? error.localizedDescription
        }
        isLoading = false
    }

    func unblock(_ user: User) async {
        do {
            try await APIClient.shared.requestVoid(.delete, "users/\(user.id)/block")
            users.removeAll { $0.id == user.id }
        } catch {
            self.error = error.localizedDescription
        }
    }
}
