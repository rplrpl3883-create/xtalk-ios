import SwiftUI

/// Gift catalog. Mirrors Android `GiftsStoreScreen.kt`: tabs
/// All / Common / Rare / Legendary / Exclusive; send-gift flow
/// (`POST economy/gifts/send`); links to Store/Shop.
struct GiftsStoreView: View {
    @StateObject private var viewModel = GiftsStoreViewModel()
    @State private var tab = GiftTab.all
    @State private var giftToSend: GiftItem?
    @State private var searchText = ""

    enum GiftTab: String, CaseIterable {
        case all, common, rare, legendary, exclusive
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
                Picker(L("Gifts"), selection: $tab) {
                    Text(L("All")).tag(GiftTab.all)
                    Text(L("Common")).tag(GiftTab.common)
                    Text(L("Rare")).tag(GiftTab.rare)
                    Text(L("Legendary")).tag(GiftTab.legendary)
                    Text(L("Exclusive")).tag(GiftTab.exclusive)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 14)
                if viewModel.isLoading && viewModel.gifts.isEmpty {
                    ProgressView(L("Loading gifts…")).padding(.top, 40)
                    Spacer()
                } else if let error = viewModel.error, viewModel.gifts.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "wifi.slash").font(.largeTitle).foregroundColor(theme.textDim)
                        Text(error).font(.caption).foregroundColor(theme.textDim)
                        Button(L("Retry")) { Task { await viewModel.load() } }
                            .padding(.horizontal, 20).padding(.vertical, 10)
                            .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
                    }
                    .padding(24)
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                            ForEach(viewModel.filteredGifts(tab: tab, search: searchText)) { gift in
                                GiftCell(gift: gift, theme: theme) {
                                    giftToSend = gift
                                }
                            }
                        }
                        .padding(14)
                        if let message = viewModel.message {
                            Text(message).font(.caption).foregroundColor(viewModel.isError ? theme.error : theme.success)
                                .padding(.horizontal, 14)
                        }
                    }
                    .searchable(text: $searchText, prompt: L("Search gifts"))
                }
            }
            .background(theme.bg)
            .navigationTitle(L("Gifts store"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
            .sheet(item: $giftToSend) { gift in
                SendGiftSheet(gift: gift, viewModel: viewModel)
            }
        }
    }
}

private struct GiftCell: View {
    let gift: GiftItem
    let theme: Theme
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(theme.surface)
                    if let imageUrl = gift.imageUrl, let url = URL(string: imageUrl) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image): image.resizable().scaledToFit().padding(10)
                            default: Text(gift.emoji ?? "🎁").font(.largeTitle)
                            }
                        }
                    } else {
                        Text(gift.emoji ?? "🎁").font(.largeTitle)
                    }
                }
                .frame(height: 84)
                Text(gift.name).font(.caption).bold().foregroundColor(theme.text).lineLimit(1)
                Text("\(gift.price) 🪙").font(.caption).foregroundColor(theme.amber)
                Text(tierName).font(.caption2).foregroundColor(tierColor)
            }
            .padding(8)
            .background(theme.surface)
            .cornerRadius(14)
        }
        .buttonStyle(.plain)
    }

    private var tierName: String {
        switch gift.price {
        case 0..<100: return L("Common")
        case 100..<500: return L("Rare")
        case 500..<2000: return L("Legendary")
        default: return L("Exclusive")
        }
    }

    private var tierColor: Color {
        switch gift.price {
        case 0..<100: return theme.textDim
        case 100..<500: return theme.accent
        case 500..<2000: return theme.primary
        default: return theme.amber
        }
    }
}

private struct SendGiftSheet: View {
    let gift: GiftItem
    @ObservedObject var viewModel: GiftsStoreViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedRoomId: String?
    @State private var selectedFriendId: String?
    @State private var rooms: [VoiceRoom] = []
    @State private var friends: [User] = []
    @State private var isLoading = false
    @State private var error: String?

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            Form {
                Section(L("Gift")) {
                    HStack(spacing: 12) {
                        Text(gift.emoji ?? "🎁").font(.largeTitle)
                        VStack(alignment: .leading) {
                            Text(gift.name).font(.headline).foregroundColor(theme.text)
                            Text("\(gift.price) 🪙").font(.subheadline).foregroundColor(theme.amber)
                        }
                    }
                }
                Section(L("Send in a voice room")) {
                    if isLoading { ProgressView() }
                    if rooms.isEmpty && !isLoading {
                        Text(L("No live voice rooms right now. Open a voice room first — gifts are sent inside rooms."))
                            .font(.caption).foregroundColor(theme.textDim)
                        NavigationLink(destination: VoiceRoomsView()) {
                            Label(L("Open voice rooms"), systemImage: "waveform")
                        }
                    } else {
                        Picker(L("Room"), selection: $selectedRoomId) {
                            Text(L("Choose a room")).tag(String?.none)
                            ForEach(rooms) { room in
                                Text(room.title ?? L("Voice room")).tag(String?.some(room.id))
                            }
                        }
                    }
                }
                Section(L("Send to")) {
                    if friends.isEmpty && !isLoading {
                        Text(L("No friends found. Add a friend first, or send the gift to someone in the room."))
                            .font(.caption).foregroundColor(theme.textDim)
                    } else {
                        Picker(L("Friend"), selection: $selectedFriendId) {
                            Text(L("Choose a friend")).tag(String?.none)
                            ForEach(friends) { friend in
                                Text(friend.profile?.displayName ?? friend.username).tag(String?.some(friend.id))
                            }
                        }
                    }
                }
                Section {
                    Button(L("Send gift")) {
                        Task {
                            await viewModel.send(gift: gift, roomId: selectedRoomId, receiverId: selectedFriendId)
                            if viewModel.lastSendSucceeded { dismiss() }
                        }
                    }
                    .disabled(selectedRoomId == nil || selectedFriendId == nil)
                    if let error {
                        Text(error).font(.caption).foregroundColor(theme.error)
                    }
                }
            }
            .navigationTitle(L("Send gift"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Cancel")) { dismiss() } } }
            .task { await loadTargets() }
        }
    }

    private func loadTargets() async {
        isLoading = true
        do {
            async let roomsResponse: [VoiceRoom] = try APIClient.shared.request(.get, "voice-rooms", query: ["live": "true"])
            async let friendsResponse: PageResponse<User> = try APIClient.shared.request(.get, "friends", query: ["page": "1", "limit": "50"])
            let (loadedRooms, loadedFriends) = try await (roomsResponse, friendsResponse)
            rooms = loadedRooms
            friends = loadedFriends.results
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }
}

@MainActor
final class GiftsStoreViewModel: ObservableObject {
    @Published var gifts: [GiftItem] = []
    @Published var wallet: Wallet?
    @Published var isLoading = false
    @Published var error: String?
    @Published var message: String?
    @Published var isError = false
    @Published var lastSendSucceeded = false

    func filteredGifts(tab: GiftsStoreView.GiftTab, search: String) -> [GiftItem] {
        var list = gifts
        switch tab {
        case .all: break
        case .common: list = list.filter { $0.price < 100 }
        case .rare: list = list.filter { $0.price >= 100 && $0.price < 500 }
        case .legendary: list = list.filter { $0.price >= 500 && $0.price < 2000 }
        case .exclusive: list = list.filter { $0.price >= 2000 }
        }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !query.isEmpty {
            list = list.filter { $0.name.lowercased().contains(query) || ($0.nameAr ?? "").contains(query) }
        }
        return list
    }

    func load() async {
        isLoading = true
        error = nil
        do {
            async let walletResponse: Wallet = try APIClient.shared.request(.get, "economy/me")
            async let giftsResponse: GiftCatalogResponse = try APIClient.shared.request(.get, "economy/gifts")
            let (loadedWallet, loadedGifts) = try await (walletResponse, giftsResponse)
            wallet = loadedWallet
            gifts = loadedGifts.results ?? loadedGifts.gifts ?? []
        } catch {
            self.error = (error as? APIError)?.localizedDescription ?? error.localizedDescription
        }
        isLoading = false
    }

    func send(gift: GiftItem, roomId: String?, receiverId: String?) async {
        guard let roomId, let receiverId else { return }
        lastSendSucceeded = false
        struct Body: Encodable {
            let roomId: String
            let receiverId: String
            let giftId: String
        }
        do {
            try await APIClient.shared.requestVoid(.post, "economy/gifts/send", body: Body(roomId: roomId, receiverId: receiverId, giftId: gift.id))
            lastSendSucceeded = true
            message = "\(L("Sent")) \(gift.name) 🎁"
            isError = false
            await load()
        } catch {
            message = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            isError = true
        }
    }
}

// MARK: - Local DTOs

struct GiftCatalogResponse: Decodable {
    let results: [GiftItem]?
    let gifts: [GiftItem]?
}
