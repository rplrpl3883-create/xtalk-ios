import SwiftUI

/// VIP plans. Mirrors Android `PremiumScreen.kt`: plans 1 month / 3 months /
/// 1 year / lifetime (+ VIP+ = lifetime), status, buy with coins, diamonds
/// or a redeem code. No real-money payment exists server-side.
/// Links to `StoreView` for top-up.
struct PremiumView: View {
    @StateObject private var viewModel = PremiumViewModel()
    @State private var selectedTier: String?
    @State private var showingBuyConfirm = false
    @State private var redeemCode = ""
    @State private var showingRedeem = false

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    statusCard(theme: theme)
                    plansCard(theme: theme)
                    redeemCard(theme: theme)
                    benefitsCard(theme: theme)
                    if let message = viewModel.message {
                        Text(message).font(.caption).foregroundColor(viewModel.isError ? theme.error : theme.success)
                    }
                }
                .padding(14)
            }
            .background(theme.bg)
            .navigationTitle(L("Premium"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
            .alert(L("Buy VIP with coins?"), isPresented: $showingBuyConfirm) {
                Button(L("Cancel"), role: .cancel) {}
                Button(L("Buy")) {
                    if let tier = selectedTier {
                        Task { await viewModel.buyWithCoins(tier: tier) }
                    }
                }
            } message: {
                if let plan = viewModel.plan(for: selectedTier) {
                    Text("\(planName(plan)) — \(plan.priceCoins ?? 0) \(L("coins"))")
                }
            }
        }
    }

    private func statusCard(theme: Theme) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "crown.fill").font(.largeTitle).foregroundColor(theme.amber)
            if viewModel.vipStatus?.active == true {
                Text(L("You are VIP")).font(.title3).bold().foregroundColor(theme.text)
                Text(viewModel.vipStatusDescription).font(.subheadline).foregroundColor(theme.textDim)
            } else {
                Text(L("Go VIP")).font(.title3).bold().foregroundColor(theme.text)
                Text(L("Unlock exclusive frames, backgrounds, mic effects, unlimited translations and more."))
                    .font(.subheadline).foregroundColor(theme.textDim)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 16) {
                Text("\(viewModel.wallet?.coins ?? 0) 🪙").font(.headline).foregroundColor(theme.amber)
                Text("\(viewModel.diamonds) 💎").font(.headline).foregroundColor(theme.text)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(theme.goldGradient.opacity(0.25))
        .cornerRadius(16)
    }

    private func plansCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("VIP plans")).font(.headline).foregroundColor(theme.text)
            ForEach(viewModel.plans) { plan in
                Button {
                    selectedTier = plan.tier
                    showingBuyConfirm = true
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(planName(plan)).font(.headline).foregroundColor(theme.text)
                                if plan.lifetime == true {
                                    Text("VIP+").font(.caption2).bold()
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(theme.goldGradient).foregroundColor(Color(red: 0.23, green: 0.13, blue: 0))
                                        .clipShape(Capsule())
                                }
                            }
                            Text("\(plan.priceCoins ?? 0) \(L("coins")) · \(plan.priceEgp ?? 0) EGP")
                                .font(.caption).foregroundColor(theme.textDim)
                        }
                        Spacer()
                        if viewModel.vipStatus?.tier == plan.tier && viewModel.vipStatus?.active == true {
                            Text(L("Current")).font(.caption).bold().foregroundColor(theme.success)
                        } else {
                            Image(systemName: "chevron.right").font(.caption).foregroundColor(theme.textDim)
                        }
                    }
                    .padding(12)
                    .background(selectedTier == plan.tier ? theme.primary.opacity(0.15) : theme.surface)
                    .cornerRadius(12)
                }
                .buttonStyle(.plain)
            }
            if viewModel.plans.isEmpty && !viewModel.isLoading {
                Text(L("VIP plans are unavailable right now."))
                    .font(.caption).foregroundColor(theme.textDim)
            }
            NavigationLink(destination: StoreView()) {
                Label(L("Need more coins? Open the Store"), systemImage: "bag")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                    .background(theme.surfaceHigh).foregroundColor(theme.text).cornerRadius(12)
            }
            .buttonStyle(.plain)
            Button(L("Buy VIP with diamonds instead")) {
                if let tier = selectedTier ?? viewModel.plans.first?.tier {
                    Task { await viewModel.buyWithDiamonds(tier: tier) }
                }
            }
            .font(.subheadline).foregroundColor(theme.primary)
            .frame(maxWidth: .infinity)
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func redeemCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Have a VIP code?")).font(.headline).foregroundColor(theme.text)
            HStack(spacing: 8) {
                TextField(L("Redeem code"), text: $redeemCode)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(10).background(theme.surfaceHigh).cornerRadius(10)
                    .foregroundColor(theme.text)
                Button(L("Redeem")) {
                    Task { await viewModel.redeem(code: redeemCode) }
                }
                .disabled(redeemCode.trimmingCharacters(in: .whitespaces).isEmpty)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
            }
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func benefitsCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("VIP benefits")).font(.headline).foregroundColor(theme.text)
            ForEach([
                L("Exclusive avatar frames and room backgrounds"),
                L("Unlimited translations and grammar corrections"),
                L("AI tutor access"),
                L("VIP badge and profile styles"),
                L("Unlimited voice-room time"),
                L("See who visited your profile"),
            ], id: \.self) { benefit in
                Label(benefit, systemImage: "checkmark.circle.fill")
                    .font(.subheadline).foregroundColor(theme.text)
            }
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func planName(_ plan: VipPlan) -> String {
        switch plan.tier ?? "" {
        case "1m": return L("1 month")
        case "3m": return L("3 months")
        case "1y": return L("1 year")
        case "life": return L("Lifetime")
        default: return plan.tier ?? ""
        }
    }
}

@MainActor
final class PremiumViewModel: ObservableObject {
    @Published var wallet: Wallet?
    @Published var plans: [VipPlan] = []
    @Published var vipStatus: VipStatusResponse?
    @Published var diamondsBalance: Double = 0
    @Published var isLoading = false
    @Published var message: String?
    @Published var isError = false

    var diamonds: Int { Int(diamondsBalance) }

    var vipStatusDescription: String {
        guard let status = vipStatus else { return "" }
        if status.lifetime == true { return L("VIP+ lifetime — never expires.") }
        if let expiresAt = status.expiresAt { return "\(L("VIP active until")) \(expiresAt)" }
        return L("VIP is active.")
    }

    func plan(for tier: String?) -> VipPlan? {
        guard let tier else { return nil }
        return plans.first { $0.tier == tier }
    }

    func load() async {
        isLoading = true
        do {
            async let walletResponse: Wallet = try APIClient.shared.request(.get, "economy/me")
            async let catalog: StoreCatalogResponse = try APIClient.shared.request(.get, "store/catalog")
            async let vip: VipStatusResponse = try APIClient.shared.request(.get, "store/vip/status")
            async let diamondsResponse: DiamondsResponse = try APIClient.shared.request(.get, "economy/diamonds")
            let (loadedWallet, loadedCatalog, loadedVip, loadedDiamonds) = try await (walletResponse, catalog, vip, diamondsResponse)
            wallet = loadedWallet
            plans = loadedCatalog.vipPlans ?? []
            vipStatus = loadedVip
            diamondsBalance = loadedDiamonds.diamonds ?? 0
        } catch {
            message = error.localizedDescription
            isError = true
        }
        isLoading = false
    }

    func buyWithCoins(tier: String) async {
        struct Body: Encodable { let tier: String }
        do {
            let response: VipBuyResponse = try await APIClient.shared.request(.post, "store/vip/buy", body: Body(tier: tier))
            _ = response
            message = L("VIP activated! Welcome to Premium.")
            isError = false
            await load()
        } catch {
            message = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            isError = true
        }
    }

    func buyWithDiamonds(tier: String) async {
        struct Body: Encodable { let tier: String }
        do {
            let response: VipBuyResponse = try await APIClient.shared.request(.post, "economy/diamonds/exchange-vip", body: Body(tier: tier))
            _ = response
            message = L("VIP activated with diamonds! Welcome to Premium.")
            isError = false
            await load()
        } catch {
            message = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            isError = true
        }
    }

    func redeem(code: String) async {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        struct Body: Encodable { let code: String }
        do {
            let response: RedeemResponse = try await APIClient.shared.request(.post, "store/redeem", body: Body(code: trimmed))
            if response.kind == "VIP" {
                message = L("VIP activated from your code!")
            } else {
                message = "\(L("Redeemed")) \(response.coins ?? 0) \(L("coins"))"
            }
            isError = false
            await load()
        } catch {
            message = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            isError = true
        }
    }
}

// MARK: - Local DTOs

struct DiamondsResponse: Decodable {
    let diamonds: Double?
    let points: Int?
}

struct VipBuyResponse: Decodable {
    let balance: Int?
    let vipTier: String?
    let vipExpiresAt: String?
    let vipLifetime: Bool?
}
