import SwiftUI

/// Wallet: HT Coins, Diamonds, exchange (1 diamond = 5 coins), missions,
/// leaderboards. Mirrors Android's economy screens (`EconomyApi`).
struct WalletView: View {
    @StateObject private var viewModel = WalletViewModel()
    @State private var diamondsToExchange = ""
    @State private var exchangeKind = ExchangeKind.coins

    enum ExchangeKind: String, CaseIterable {
        case coins, vip
    }

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    balancesCard(theme: theme)
                    exchangeCard(theme: theme)
                    dailyCard(theme: theme)
                    leaderboardCard(theme: theme)
                    if let message = viewModel.message {
                        Text(message).font(.caption).foregroundColor(viewModel.isError ? theme.error : theme.success)
                    }
                }
                .padding(14)
            }
            .background(theme.bg)
            .navigationTitle(L("Wallet"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
        }
    }

    private func balancesCard(theme: Theme) -> some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("HT Coins")).font(.caption).foregroundColor(theme.textDim)
                    Text("\(viewModel.wallet?.coins ?? 0)").font(.title).bold().foregroundColor(theme.amber)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(L("Diamonds")).font(.caption).foregroundColor(theme.textDim)
                    Text("\(viewModel.diamonds)").font(.title).bold().foregroundColor(theme.primary)
                }
            }
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Gift level")).font(.caption).foregroundColor(theme.textDim)
                    Text("\(L("Level")) \(viewModel.wallet?.level ?? 1)").font(.headline).foregroundColor(theme.text)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(L("Total spent")).font(.caption).foregroundColor(theme.textDim)
                    Text("\(viewModel.wallet?.totalSpent ?? 0) 🪙").font(.headline).foregroundColor(theme.text)
                }
            }
            HStack(spacing: 10) {
                NavigationLink(destination: StoreView()) {
                    Label(L("Top up"), systemImage: "plus.circle")
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(theme.primary).foregroundColor(.white).cornerRadius(12)
                }
                .buttonStyle(.plain)
                NavigationLink(destination: PremiumView()) {
                    Label(L("Go VIP"), systemImage: "crown")
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(theme.goldGradient).foregroundColor(Color(red: 0.23, green: 0.13, blue: 0)).cornerRadius(12)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func exchangeCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Exchange diamonds")).font(.headline).foregroundColor(theme.text)
            Text(L("1 diamond = 5 coins. Diamonds are earned when people send you gifts (10 gift-coins = 1 diamond)."))
                .font(.caption).foregroundColor(theme.textDim)
            HStack(spacing: 8) {
                TextField(L("Diamonds"), text: $diamondsToExchange)
                    .keyboardType(.numberPad)
                    .padding(10).background(theme.surfaceHigh).cornerRadius(10)
                    .foregroundColor(theme.text)
                Button(L("Exchange for coins")) {
                    Task { await viewModel.exchangeCoins(diamonds: Int(diamondsToExchange) ?? 0) }
                }
                .disabled((Int(diamondsToExchange) ?? 0) <= 0)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
            }
            NavigationLink(destination: PremiumView()) {
                Label(L("Or exchange diamonds for VIP"), systemImage: "crown")
                    .font(.subheadline).foregroundColor(theme.primary)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func dailyCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Daily login")).font(.headline).foregroundColor(theme.text)
            if viewModel.dailyClaimed == true {
                Text(L("Already claimed today. Come back tomorrow!"))
                    .font(.subheadline).foregroundColor(theme.textDim)
            } else {
                Text(L("Claim 10 coins every day, plus 5 more per day of your streak (up to 40)."))
                    .font(.caption).foregroundColor(theme.textDim)
                Button(L("Claim daily coins")) {
                    Task { await viewModel.claimDaily() }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(theme.goldGradient).foregroundColor(Color(red: 0.23, green: 0.13, blue: 0))
                .clipShape(Capsule())
            }
            NavigationLink(destination: MissionsView()) {
                Label(L("See today's missions"), systemImage: "target")
                    .font(.subheadline).foregroundColor(theme.primary)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func leaderboardCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Leaderboards")).font(.headline).foregroundColor(theme.text)
            Picker(L("Period"), selection: $viewModel.leaderboardPeriod) {
                Text(L("Today")).tag("day")
                Text(L("This week")).tag("week")
                Text(L("This month")).tag("month")
            }
            .pickerStyle(.segmented)
            .onChange(of: viewModel.leaderboardPeriod) { _ in
                Task { await viewModel.loadLeaderboard() }
            }
            if viewModel.leaderboard.isEmpty {
                Text(L("No rankings yet for this period."))
                    .font(.caption).foregroundColor(theme.textDim)
            } else {
                ForEach(Array(viewModel.leaderboard.prefix(10).enumerated()), id: \.element.id) { index, entry in
                    HStack {
                        Text("\(index + 1)").font(.headline).foregroundColor(theme.text).frame(width: 28)
                        Text(entry.displayName ?? entry.username ?? L("User"))
                            .font(.subheadline).foregroundColor(theme.text)
                        Spacer()
                        Text("\(entry.score ?? 0)").font(.headline).foregroundColor(theme.amber)
                    }
                }
            }
            NavigationLink(destination: GiftLevelView()) {
                Label(L("Gift level & rankings"), systemImage: "trophy")
                    .font(.subheadline).foregroundColor(theme.primary)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }
}

@MainActor
final class WalletViewModel: ObservableObject {
    @Published var wallet: Wallet?
    @Published var diamondsBalance: Double = 0
    @Published var dailyClaimed: Bool?
    @Published var leaderboard: [LeaderboardEntry] = []
    @Published var leaderboardPeriod = "week"
    @Published var message: String?
    @Published var isError = false

    var diamonds: Int { Int(diamondsBalance) }

    func load() async {
        do {
            async let walletResponse: Wallet = try APIClient.shared.request(.get, "economy/me")
            async let diamondsResponse: DiamondsResponse = try APIClient.shared.request(.get, "economy/diamonds")
            async let daily: DailyLoginResponse = try APIClient.shared.request(.get, "economy/daily")
            let (loadedWallet, loadedDiamonds, loadedDaily) = try await (walletResponse, diamondsResponse, daily)
            wallet = loadedWallet
            diamondsBalance = loadedDiamonds.diamonds ?? 0
            dailyClaimed = loadedDaily.claimed
            await loadLeaderboard()
        } catch {
            message = error.localizedDescription
            isError = true
        }
    }

    func loadLeaderboard() async {
        do {
            struct Response: Decodable { let results: [LeaderboardEntry]?; let leaderboard: [LeaderboardEntry]? }
            let response: Response = try await APIClient.shared.request(
                .get, "economy/leaderboard", query: ["kind": "spent", "period": leaderboardPeriod]
            )
            leaderboard = response.results ?? response.leaderboard ?? []
        } catch {
            leaderboard = []
        }
    }

    func exchangeCoins(diamonds: Int) async {
        guard diamonds > 0 else { return }
        struct Body: Encodable { let diamonds: Int }
        do {
            struct Response: Decodable { let coins: Int?; let balance: Int?; let diamonds: Double? }
            let response: Response = try await APIClient.shared.request(
                .post, "economy/diamonds/exchange-coins", body: Body(diamonds: diamonds)
            )
            _ = response
            message = "\(L("Exchanged")) \(diamonds) 💎 → \(diamonds * 5) 🪙"
            isError = false
            await load()
        } catch {
            message = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            isError = true
        }
    }

    func claimDaily() async {
        do {
            struct Response: Decodable { let coins: Int? }
            let response: Response = try await APIClient.shared.request(.post, "economy/daily/claim", body: EmptyBody())
            _ = response
            message = L("Daily coins claimed!")
            isError = false
            await load()
        } catch {
            message = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            isError = true
        }
    }
}

// MARK: - Local DTOs

struct DailyLoginResponse: Decodable {
    let claimed: Bool?
    let streak: Int?
    let coins: Int?
}
