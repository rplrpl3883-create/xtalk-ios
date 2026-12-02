import SwiftUI

/// Shopping center. Mirrors Android `ShopScreen.kt`: tabs (coins / bag /
/// room backgrounds / frames), buy/equip with the server catalogue
/// (`GET shop/catalog`, `POST shop/buy`, `POST shop/equip`). When the server
/// catalogue is empty, clearly-labelled demo prices are shown as a local
/// fallback only.
struct ShopView: View {
    @StateObject private var viewModel = ShopViewModel()
    @State private var tab = ShopTab.frames

    enum ShopTab: String, CaseIterable {
        case coins, bag, backgrounds, frames
    }

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Label("\(viewModel.wallet?.coins ?? 0) 🪙", systemImage: "circle.fill")
                        .font(.headline).foregroundColor(theme.amber)
                    Spacer()
                    NavigationLink(destination: StoreView()) {
                        Label(L("Top up"), systemImage: "plus.circle").font(.subheadline)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                Picker(L("Shop"), selection: $tab) {
                    Text(L("Coins")).tag(ShopTab.coins)
                    Text(L("My bag")).tag(ShopTab.bag)
                    Text(L("Backgrounds")).tag(ShopTab.backgrounds)
                    Text(L("Frames")).tag(ShopTab.frames)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 14)
                Group {
                    switch tab {
                    case .coins: coinsTab(theme: theme)
                    case .bag: bagTab(theme: theme)
                    case .backgrounds: itemsGrid(kind: "BACKGROUND", theme: theme)
                    case .frames: itemsGrid(kind: "FRAME", theme: theme)
                    }
                }
                if let message = viewModel.message {
                    Text(message).font(.caption).foregroundColor(viewModel.isError ? theme.error : theme.success)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                }
            }
            .background(theme.bg)
            .navigationTitle(L("Shop"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
        }
    }

    private func coinsTab(theme: Theme) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Coin packs are sold in the Store. Buying coins with real money is coming soon."))
                    .font(.subheadline).foregroundColor(theme.textDim)
                NavigationLink(destination: StoreView()) {
                    Label(L("Open the Store"), systemImage: "bag")
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(theme.primary).foregroundColor(.white).cornerRadius(12)
                }
                .buttonStyle(.plain)
                NavigationLink(destination: MissionsView()) {
                    Label(L("Earn coins with missions"), systemImage: "target")
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(theme.surfaceHigh).foregroundColor(theme.text).cornerRadius(12)
                }
                .buttonStyle(.plain)
            }
            .padding(14)
        }
    }

    private func bagTab(theme: Theme) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                if viewModel.ownedItems.isEmpty {
                    Text(L("Your bag is empty. Buy a frame or background to see it here."))
                        .font(.subheadline).foregroundColor(theme.textDim)
                        .padding(.vertical, 32)
                } else {
                    ForEach(viewModel.ownedItems) { item in
                        ShopItemRow(item: item, theme: theme, isOwned: true, isEquipped: viewModel.isEquipped(item)) {
                            Task { await viewModel.equip(item) }
                        } onBuy: {}
                    }
                }
                if viewModel.showingDemoPrices {
                    demoLabel(theme: theme)
                }
            }
            .padding(14)
        }
    }

    private func itemsGrid(kind: String, theme: Theme) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                if viewModel.showingDemoPrices {
                    demoLabel(theme: theme)
                }
                let items = viewModel.items(for: kind)
                if items.isEmpty && !viewModel.isLoading {
                    Text(L("Nothing here yet."))
                        .font(.subheadline).foregroundColor(theme.textDim)
                        .padding(.vertical, 32)
                }
                ForEach(items) { item in
                    ShopItemRow(item: item, theme: theme, isOwned: viewModel.isOwned(item), isEquipped: viewModel.isEquipped(item)) {
                        Task { await viewModel.equip(item) }
                    } onBuy: {
                        Task { await viewModel.buy(item) }
                    }
                }
            }
            .padding(14)
        }
    }

    private func demoLabel(theme: Theme) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle").foregroundColor(theme.amber)
            Text(L("Demo prices — the server shop is unavailable, so these are local demo items. They are not real purchases."))
                .font(.caption).foregroundColor(theme.textDim)
        }
        .padding(10)
        .background(theme.amber.opacity(0.12))
        .cornerRadius(10)
    }
}

private struct ShopItemRow: View {
    let item: StoreItem
    let theme: Theme
    let isOwned: Bool
    let isEquipped: Bool
    let onEquip: () -> Void
    let onBuy: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(itemGradient)
                    .frame(width: 56, height: 56)
                if item.isNew == true {
                    Text("NEW").font(.caption2).bold().foregroundColor(.white)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(theme.coral).clipShape(Capsule())
                        .offset(x: 18, y: -22)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).font(.headline).foregroundColor(theme.text)
                Text("\(item.price7 ?? 0) 🪙 / 7 \(L("days")) · \(item.price30 ?? 0) 🪙 / 30 \(L("days"))")
                    .font(.caption).foregroundColor(theme.textDim)
                if isEquipped {
                    Text(L("Equipped")).font(.caption).bold().foregroundColor(theme.success)
                }
            }
            Spacer()
            if isOwned {
                Button(isEquipped ? L("Equipped") : L("Equip")) { onEquip() }
                    .font(.subheadline).bold()
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(isEquipped ? theme.success.opacity(0.15) : theme.primary)
                    .foregroundColor(isEquipped ? theme.success : .white)
                    .clipShape(Capsule())
                    .disabled(isEquipped)
            } else {
                Button("\(L("Buy")) · \(item.price7 ?? 0) 🪙") { onBuy() }
                    .font(.subheadline).bold()
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(theme.goldGradient).foregroundColor(Color(red: 0.23, green: 0.13, blue: 0))
                    .clipShape(Capsule())
            }
        }
        .padding(12)
        .background(theme.surface)
        .cornerRadius(14)
    }

    private var itemGradient: LinearGradient {
        let colors = item.colors ?? []
        let parsed = colors.compactMap { Color(hex: $0) }
        if parsed.count >= 2 {
            return LinearGradient(colors: parsed, startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        return LinearGradient(colors: [theme.primary, theme.primaryDark], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

@MainActor
final class ShopViewModel: ObservableObject {
    @Published var wallet: Wallet?
    @Published var items: [StoreItem] = []
    @Published var ownedItemIds: Set<String> = []
    @Published var equippedItemIds: Set<String> = []
    @Published var isLoading = false
    @Published var message: String?
    @Published var isError = false
    @Published var showingDemoPrices = false

    func items(for kind: String) -> [StoreItem] {
        items.filter { $0.kind == kind }
    }

    func isOwned(_ item: StoreItem) -> Bool { ownedItemIds.contains(item.id) }
    func isEquipped(_ item: StoreItem) -> Bool { equippedItemIds.contains(item.id) }

    var ownedItems: [StoreItem] {
        items.filter { ownedItemIds.contains($0.id) }
    }

    func load() async {
        isLoading = true
        do {
            async let walletResponse: Wallet = try APIClient.shared.request(.get, "economy/me")
            async let catalog: ShopCatalogResponse = try APIClient.shared.request(.get, "shop/catalog")
            let (loadedWallet, loadedCatalog) = try await (walletResponse, catalog)
            wallet = loadedWallet
            let serverItems = loadedCatalog.items ?? []
            if serverItems.isEmpty {
                items = ShopDemoData.items
                showingDemoPrices = true
            } else {
                items = serverItems
                showingDemoPrices = false
            }
            await loadEquipped()
        } catch {
            // Server shop unavailable: clearly-labelled demo fallback.
            items = ShopDemoData.items
            showingDemoPrices = true
            message = error.localizedDescription
            isError = true
        }
        isLoading = false
    }

    private func loadEquipped() async {
        guard let me = AuthService.shared.currentUser?.id else { return }
        struct Body: Encodable { let ids: [String] }
        struct Response: Decodable { let equipped: [String]?; let items: [String]? }
        do {
            let response: Response = try await APIClient.shared.request(.post, "shop/equipped", body: Body(ids: [me]))
            equippedItemIds = Set(response.equipped ?? response.items ?? [])
        } catch {
            equippedItemIds = []
        }
    }

    func buy(_ item: StoreItem) async {
        if showingDemoPrices {
            message = L("Demo item — the server shop is unavailable, so this can't be bought for real.")
            isError = true
            return
        }
        struct Body: Encodable { let itemId: String; let days: Int }
        do {
            try await APIClient.shared.requestVoid(.post, "shop/buy", body: Body(itemId: item.id, days: 7))
            ownedItemIds.insert(item.id)
            message = L("Bought and equipped!")
            isError = false
            await load()
        } catch {
            message = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            isError = true
        }
    }

    func equip(_ item: StoreItem) async {
        if showingDemoPrices {
            message = L("Demo item — equip works once the server shop is available.")
            isError = true
            return
        }
        struct Body: Encodable { let itemId: String }
        do {
            try await APIClient.shared.requestVoid(.post, "shop/equip", body: Body(itemId: item.id))
            equippedItemIds.insert(item.id)
            message = L("Equipped!")
            isError = false
        } catch {
            message = error.localizedDescription
            isError = true
        }
    }
}

// MARK: - Local DTOs

struct ShopCatalogResponse: Decodable {
    let items: [StoreItem]?
}

enum ShopDemoData {
    /// Local demo fallback, clearly labelled in the UI. Prices mirror the
    /// Android demo catalogue: frames 169–299 / 7d, 499–899 / 30d;
    /// backgrounds 169–269 / 7d.
    static let items: [StoreItem] = [
        StoreItem(id: "demo-frame-gold", kind: "FRAME", name: "Golden Halo", nameAr: "هالة ذهبية", colors: ["#FFD15C", "#F5B82E"], style: "sparkle", price7: 199, price30: 599, isNew: true),
        StoreItem(id: "demo-frame-flake", kind: "FRAME", name: "Snowflake", nameAr: "ندفة ثلج", colors: ["#BFE8FF", "#6FB4FF"], style: "flake", price7: 169, price30: 499, isNew: false),
        StoreItem(id: "demo-frame-ears", kind: "FRAME", name: "Cat Ears", nameAr: "آذان قطة", colors: ["#FF8FB1", "#FF5CA8"], style: "ears", price7: 299, price30: 899, isNew: false),
        StoreItem(id: "demo-bg-sunset", kind: "BACKGROUND", name: "Sunset", nameAr: "غروب", colors: ["#7A1F44", "#E2703A"], style: "sunset", price7: 169, price30: nil, isNew: false),
        StoreItem(id: "demo-bg-ocean", kind: "BACKGROUND", name: "Ocean", nameAr: "محيط", colors: ["#0B3C5D", "#1F8A9E"], style: "ocean", price7: 199, price30: nil, isNew: false),
        StoreItem(id: "demo-bg-gold", kind: "BACKGROUND", name: "Gold", nameAr: "ذهبي", colors: ["#3A2A06", "#C79A2B"], style: "gold", price7: 269, price30: nil, isNew: true),
        StoreItem(id: "demo-bg-aurora", kind: "BACKGROUND", name: "Aurora", nameAr: "شفق", colors: ["#1B1B52", "#2BB59A"], style: "aurora", price7: 249, price30: nil, isNew: false),
        StoreItem(id: "demo-bg-night", kind: "BACKGROUND", name: "Night", nameAr: "ليل", colors: ["#05060F", "#1C2347"], style: "night", price7: 169, price30: nil, isNew: false),
    ]
}

private extension Color {
    init?(hex: String) {
        var hexString = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if hexString.hasPrefix("#") { hexString.removeFirst() }
        guard hexString.count == 6, let value = UInt64(hexString, radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
