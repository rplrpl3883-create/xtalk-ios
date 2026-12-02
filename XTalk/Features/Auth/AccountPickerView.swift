import SwiftUI

// MARK: - Known accounts (local only, max 5, no tokens or passwords)

/// Mirrors Android KnownAccounts: a local list of accounts the user has
/// signed in with before, kept only so the account switcher can offer them.
/// No token or password is ever stored here.
struct KnownAccount: Identifiable, Codable, Equatable {
    var id: String
    var username: String
    var name: String
    var email: String
    var photo: String?
    var method: String

    init(id: String, username: String, name: String, email: String, photo: String? = nil, method: String = "email") {
        self.id = id
        self.username = username
        self.name = name
        self.email = email
        self.photo = photo
        self.method = method
    }
}

enum KnownAccountsStore {
    private static let key = "known_accounts"
    private static let maxAccounts = 5

    static func load() -> [KnownAccount] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let accounts = try? JSONDecoder().decode([KnownAccount].self, from: data) else {
            return []
        }
        return accounts
    }

    static func record(email: String) {
        let trimmed = email.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        var accounts = load()
        let user = AuthService.shared.currentUser
        let id = user?.id ?? trimmed
        accounts.removeAll { $0.id == id || $0.email.lowercased() == trimmed.lowercased() }
        let account = KnownAccount(
            id: id,
            username: user?.username ?? trimmed,
            name: user?.profile?.displayName ?? user?.username ?? trimmed,
            email: trimmed,
            photo: user?.profile?.photoUrl,
            method: "email"
        )
        accounts.insert(account, at: 0)
        save(Array(accounts.prefix(maxAccounts)))
    }

    static func remove(_ account: KnownAccount) {
        save(load().filter { $0.id != account.id })
    }

    private static func save(_ accounts: [KnownAccount]) {
        if let data = try? JSONEncoder().encode(accounts) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    /// Shows the first 1–2 characters + *** + domain, like Android mask().
    static func mask(_ email: String) -> String {
        let parts = email.split(separator: "@", maxSplits: 1)
        guard parts.count == 2 else { return email }
        let local = String(parts[0])
        let shown = local.prefix(2)
        return "\(shown)***@\(parts[1])"
    }
}

// MARK: - View model

@MainActor
final class AccountPickerViewModel: ObservableObject {
    @Published var accounts: [KnownAccount] = KnownAccountsStore.load()
    @Published var selectedEmail: String?
    @Published var showLogin = false

    func refresh() {
        accounts = KnownAccountsStore.load()
    }

    func choose(_ account: KnownAccount) {
        selectedEmail = account.email
        showLogin = true
    }

    func remove(_ account: KnownAccount) {
        KnownAccountsStore.remove(account)
        refresh()
    }
}

// MARK: - View

/// Multi-account picker shown when known accounts exist. Tapping an account
/// opens the login screen with that email prefilled — the account still has
/// to sign in, because no token is stored. Mirrors Android
/// AccountPickerScreen.
struct AccountPickerView: View {
    @StateObject private var vm = AccountPickerViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        let t = themeManager.theme
        VStack(spacing: 0) {
            if vm.accounts.isEmpty {
                Spacer()
                VStack(spacing: 12) {
                    Image(systemName: "person.crop.circle.badge.questionmark")
                        .font(.system(size: 48))
                        .foregroundColor(t.textDim)
                    Text(L("No saved accounts yet"))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(t.text)
                    Text(L("Accounts you sign in with will appear here so you can switch between them."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
                Spacer()
            } else {
                List {
                    Section(L("Choose an account")) {
                        ForEach(vm.accounts) { account in
                            Button(action: { vm.choose(account) }) {
                                HStack(spacing: 12) {
                                    AvatarImageView(photoUrl: account.photo, displayName: account.name, size: 48)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(account.name)
                                            .font(.system(size: 16, weight: .semibold))
                                            .foregroundColor(t.text)
                                        Text("@\(account.username)")
                                            .font(.system(size: 13))
                                            .foregroundColor(t.textDim)
                                        Text(KnownAccountsStore.mask(account.email))
                                            .font(.system(size: 13))
                                            .foregroundColor(t.textDim)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(t.textDim)
                                }
                                .padding(.vertical, 4)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) { vm.remove(account) } label: {
                                    Label(L("Remove"), systemImage: "trash")
                                }
                            }
                        }
                    }
                    Section {
                        Text(L("Up to 5 accounts are remembered on this device. No passwords or sign-in tokens are stored."))
                            .font(.system(size: 12))
                            .foregroundColor(t.textDim)
                    }
                }
                .scrollContentBackground(.hidden)
                .background(t.bg)
            }

            NavigationLink {
                LoginView()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle")
                    Text(L("Add another account"))
                        .font(.system(size: 16, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(t.primary)
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding(20)
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Accounts"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { vm.refresh() }
        .navigationDestination(isPresented: $vm.showLogin) {
            if let email = vm.selectedEmail {
                LoginView(prefilledEmail: email)
            }
        }
    }
}
