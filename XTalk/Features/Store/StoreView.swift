import SwiftUI

/// Coin packs / top-up with redeem code; VIP activation. Mirrors Android
/// `StoreScreen.kt`. The coin-pack BUY button stays disabled with
/// "Buying coins is coming soon" — exactly like Android, because no
/// real-money payment exists server-side. Redeem codes work
/// (`POST store/redeem`).
struct StoreView: View {
    @StateObject private var viewModel = StoreViewModel()
    @State private var redeemCode = ""
    @State private var showingRedeemResult = false

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    walletHeader(theme: theme)
                    redeemCard(theme: theme)
                    coinPacksCard(theme: theme)
                    vipCard(theme: theme)
                    if let message = viewModel.message {
                        Text(message).font(.caption).foregroundColor(viewModel.isError ? theme.error : theme.success)
                    }
                    Text(L("Coins can be earned from missions and daily login. Real-money coin purchases are not available yet."))
                        .font(.caption).foregroundColor(theme.textDim)
                }
                .padding(14)
            }
            .background(theme.bg)
            .navigationTitle(L("Store"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
        }
    }

    private func walletHeader(theme: Theme) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Your balance")).font(.caption).foregroundColor(theme.textDim)
                Text("\(viewModel.wallet?.coins ?? 0) 🪙").font(.title3).bold().foregroundColor(theme.amber)
                Text("\(viewModel.wallet?.diamonds.map { Int($0) } ?? 0) 💎").font(.subheadline).foregroundColor(theme.text)
            }
            Spacer()
            NavigationLink(destination: WalletView()) {
                Label(L("Wallet"), systemImage: "wallet.pass")
                    .font(.subheadline)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(theme.surfaceHigh).foregroundColor(theme.text)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func redeemCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Redeem code")).font(.headline).foregroundColor(theme.text)
            Text(L("Enter a 12-character code to receive coins or VIP."))
                .font(.caption).foregroundColor(theme.textDim)
            HStack(spacing: 8) {
                TextField(L("Code"), text: $redeemCode)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(10).background(theme.surfaceHigh).cornerRadius(10)
                    .foregroundColor(theme.text)
                Button(L("Redeem")) {
                    Task { await viewModel.redeem(code: redeemCode) }
                }
                .disabled(redeemCode.trimmingCharacters(in: .whitespaces).isEmpty || viewModel.isRedeeming)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
            }
            if viewModel.isRedeeming { ProgressView() }
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func coinPacksCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Coin packs")).font(.headline).foregroundColor(theme.text)
            ForEach(viewModel.coinPacks) { pack in
                HStack {
                    Text("🪙 \(pack.coins ?? 0)").font(.headline).foregroundColor(theme.text)
                    Spacer()
                    Text("EGP \(pack.priceEgp ?? 0)").font(.subheadline).foregroundColor(theme.textDim)
                    Button(L("Buy")) {}
                        .font(.subheadline).bold()
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(theme.textDim.opacity(0.4)).foregroundColor(.white)
                        .clipShape(Capsule())
                        .disabled(true)
                }
                .padding(.vertical, 4)
                Divider().background(theme.surfaceHigh)
            }
            if viewModel.coinPacks.isEmpty && !viewModel.isLoading {
                Text(L("Coin packs are unavailable right now."))
                    .font(.caption).foregroundColor(theme.textDim)
            }
            Text(L("Buying coins is coming soon")).font(.caption).foregroundColor(theme.textDim)
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func vipCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("VIP")).font(.headline).foregroundColor(theme.text)
                Spacer()
                if viewModel.vipStatus?.active == true {
                    Text(L("Active")).font(.caption).bold()
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(theme.success.opacity(0.15)).foregroundColor(theme.success)
                        .clipShape(Capsule())
                }
            }
            Text(viewModel.vipStatusDescription)
                .font(.caption).foregroundColor(theme.textDim)
            NavigationLink(destination: PremiumView()) {
                Label(L("See VIP plans"), systemImage: "crown")
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                    .background(theme.goldGradient).foregroundColor(Color(red: 0.23, green: 0.13, blue: 0))
                    .cornerRadius(12)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }
}

@MainActor
final class StoreViewModel: ObservableObject {
    @Published var wallet: Wallet?
    @Published var coinPacks: [CoinPack] = []
    @Published var vipStatus: VipStatusResponse?
    @Published var isLoading = false
    @Published var isRedeeming = false
    @Published var message: String?
    @Published var isError = false

    var vipStatusDescription: String {
        guard let status = vipStatus else { return L("VIP is not active on this account.") }
        if status.active {
            if status.lifetime == true { return L("VIP+ lifetime — never expires.") }
            if let expiresAt = status.expiresAt {
                return "\(L("VIP active until")) \(expiresAt)"
            }
            return L("VIP is active.")
        }
        return L("VIP is not active on this account.")
    }

    func load() async {
        isLoading = true
        do {
            async let walletResponse: Wallet = try APIClient.shared.request(.get, "economy/me")
            async let catalog: StoreCatalogResponse = try APIClient.shared.request(.get, "store/catalog")
            async let vip: VipStatusResponse = try APIClient.shared.request(.get, "store/vip/status")
            let (loadedWallet, loadedCatalog, loadedVip) = try await (walletResponse, catalog, vip)
            wallet = loadedWallet
            coinPacks = loadedCatalog.coinPacks ?? []
            vipStatus = loadedVip
        } catch {
            message = error.localizedDescription
            isError = true
        }
        isLoading = false
    }

    func redeem(code: String) async {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isRedeeming = true
        isError = false
        message = nil
        struct Body: Encodable { let code: String }
        do {
            let response: RedeemResponse = try await APIClient.shared.request(.post, "store/redeem", body: Body(code: trimmed))
            if response.kind == "VIP" {
                message = L("VIP activated!") + (response.vipTier.map { " (\($0))" } ?? "")
            } else {
                message = "\(L("Redeemed")) \(response.coins ?? 0) \(L("coins"))"
            }
            await load()
        } catch {
            message = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            isError = true
        }
        isRedeeming = false
    }
}

// MARK: - Local DTOs
//
// `CoinPack` / `VipPlan` are the shared models (Models/StoreModels.swift);
// only the store-specific response wrappers live here.

struct StoreCatalogResponse: Decodable {
    let coinPacks: [CoinPack]?
    let vipPlans: [VipPlan]?
    let contactUrl: String?
    let contactLabel: String?
    let currency: String?
}

struct VipStatusResponse: Decodable {
    let active: Bool
    let lifetime: Bool?
    let tier: String?
    let startedAt: String?
    let expiresAt: String?
    let secondsLeft: Int?
}

struct RedeemResponse: Decodable {
    let kind: String?
    let coins: Int?
    let vipTier: String?
    let balance: Int?
    let vipExpiresAt: String?
    let vipLifetime: Bool?
}
