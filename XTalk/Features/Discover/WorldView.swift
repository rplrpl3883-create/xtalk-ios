import SwiftUI

// MARK: - View model

@MainActor
final class WorldViewModel: ObservableObject {
    struct CountryRow: Identifiable {
        var id: String { code }
        var code: String
        var name: String
    }

    @Published var selectedCountry: String?
    @Published var partners: [DiscoveryPartner] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    /// Countries offered for browsing. Names are resolved from the locale.
    var countries: [CountryRow] {
        let codes = [
            "EG", "SA", "AE", "JO", "LB", "IQ", "MA", "DZ", "TN", "LY",
            "US", "GB", "CA", "FR", "DE", "ES", "IT", "PT", "NL", "SE",
            "TR", "RU", "UA", "JP", "KR", "CN", "IN", "ID", "TH", "VN",
            "BR", "MX", "AR", "NG", "KE", "ZA", "AU", "PL", "GR", "IR",
        ]
        return codes.map {
            CountryRow(code: $0, name: Locale.current.localizedString(forRegionCode: $0) ?? $0)
        }.sorted { $0.name < $1.name }
    }

    func follow(_ partner: DiscoveryPartner) async {
        do {
            if partner.isFollowing == true {
                try await APIClient.shared.requestVoid(.delete, "users/\(partner.id)/follow")
            } else {
                try await APIClient.shared.requestVoid(.post, "users/\(partner.id)/follow")
            }
            if let index = partners.firstIndex(where: { $0.id == partner.id }) {
                if partners[index].isFollowing == nil {
                    partners[index].isFollowing = true
                } else {
                    partners[index].isFollowing?.toggle()
                }
            }
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func load(country: String) async {
        selectedCountry = country
        isLoading = true
        errorMessage = nil
        partners = []
        defer { isLoading = false }
        do {
            let response: PageResponse<DiscoveryPartner> = try await APIClient.shared.request(
                .get, "discovery/search",
                query: ["country": country.uppercased(), "page": "1", "limit": "30"]
            )
            partners = response.results
        } catch {
            errorMessage = userFacingError(error)
        }
    }
}

// MARK: - View

/// World explorer: people grouped by country. There is deliberately NO
/// interactive map — X Talk has no Maps key configured (Android's
/// WorldScreen is a people-by-country list too), and the screen says so.
/// Mirrors Android WorldScreen.
struct WorldView: View {
    @StateObject private var vm = WorldViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var selectedPartner: DiscoveryPartner?

    var body: some View {
        let t = themeManager.theme
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "map")
                    .foregroundColor(t.textDim)
                Text(L("There is no interactive map in X Talk — browse people by country below."))
                    .font(.system(size: 13))
                    .foregroundColor(t.textDim)
            }
            .padding(12)
            .background(t.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(16)

            if let selected = vm.selectedCountry {
                HStack {
                    Button(action: {
                        vm.selectedCountry = nil
                        vm.partners = []
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold))
                            Text(L("All countries"))
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(t.primary)
                    }
                    Spacer()
                    Text("\(flagEmoji(countryCode: selected)) \(Locale.current.localizedString(forRegionCode: selected) ?? selected)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(t.text)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

                if vm.isLoading {
                    ProgressView(L("Loading people…"))
                        .padding(.top, 40)
                } else if let error = vm.errorMessage {
                    VStack(spacing: 12) {
                        Text(error)
                            .font(.system(size: 14))
                            .foregroundColor(t.error)
                            .multilineTextAlignment(.center)
                        Button(L("Retry")) { Task { await vm.load(country: selected) } }
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(t.primary)
                    }
                    .padding(24)
                } else if vm.partners.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "person.2.slash")
                            .font(.system(size: 36))
                            .foregroundColor(t.textDim)
                        Text(L("No people found in this country yet."))
                            .font(.system(size: 14))
                            .foregroundColor(t.textDim)
                    }
                    .padding(.top, 32)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(vm.partners) { partner in
                                PartnerCardView(partner: partner) {
                                    Task { await vm.follow(partner) }
                                } onOpen: {
                                    selectedPartner = partner
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                    }
                }
            } else {
                List(vm.countries) { country in
                    Button(action: { Task { await vm.load(country: country.code) } }) {
                        HStack {
                            Text(flagEmoji(countryCode: country.code))
                                .font(.system(size: 20))
                            Text(country.name)
                                .font(.system(size: 16))
                                .foregroundColor(t.text)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13))
                                .foregroundColor(t.textDim)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .scrollContentBackground(.hidden)
                .background(t.bg)
            }
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("World"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selectedPartner) { partner in
            UserProfileView(userId: partner.id)
        }
    }
}
