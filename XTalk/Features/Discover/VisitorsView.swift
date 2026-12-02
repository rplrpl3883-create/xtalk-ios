import SwiftUI

// MARK: - DTOs

/// One profile visitor from GET profile-extras/visitors. The visitor's
/// user object may be nested under `user` or `visitor`.
struct ProfileVisitor: Identifiable, Decodable {
    var id: String
    var userId: String?
    var visitedAt: String?
    var user: DiscoveryPartner?

    enum CodingKeys: String, CodingKey {
        case id, userId, visitorId, visitedAt, viewedAt, user, visitor
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        userId = try c.decodeIfPresent(String.self, forKey: .userId)
            ?? c.decodeIfPresent(String.self, forKey: .visitorId)
        visitedAt = try c.decodeIfPresent(String.self, forKey: .visitedAt)
            ?? c.decodeIfPresent(String.self, forKey: .viewedAt)
        user = try c.decodeIfPresent(DiscoveryPartner.self, forKey: .user)
            ?? c.decodeIfPresent(DiscoveryPartner.self, forKey: .visitor)
        if userId == nil { userId = user?.id }
    }
}

/// GET store/vip/status uses the shared `VipStatusResponse`
/// (Features/Store/StoreView.swift): `active` is a non-optional Bool.

// MARK: - View model

@MainActor
final class VisitorsViewModel: ObservableObject {
    @Published var visitors: [ProfileVisitor] = []
    @Published var isVip: Bool?
    @Published var isLoading = false
    @Published var errorMessage: String?

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let status: VipStatusResponse = try await APIClient.shared.request(.get, "store/vip/status")
            isVip = status.active
            guard status.active else { return }
            let response: FlexibleList<ProfileVisitor> = try await APIClient.shared.request(.get, "profile-extras/visitors")
            visitors = response.results
        } catch {
            errorMessage = userFacingError(error)
        }
    }
}

// MARK: - View

/// Profile visitors. VIP-gated: non-VIP users get an honest upsell instead
/// of the list. Mirrors Android VisitorsScreen.
struct VisitorsView: View {
    @StateObject private var vm = VisitorsViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var selectedPartner: DiscoveryPartner?

    var body: some View {
        let t = themeManager.theme
        VStack(spacing: 0) {
            if vm.isLoading {
                Spacer()
                ProgressView(L("Loading visitors…"))
                Spacer()
            } else if let error = vm.errorMessage {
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
            } else if vm.isVip == false {
                Spacer()
                VStack(spacing: 14) {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 48))
                        .foregroundColor(t.amber)
                    Text(L("See who visited your profile"))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(t.text)
                    Text(L("Profile visitors is a VIP feature. Upgrade to VIP to see who checked out your profile."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    NavigationLink {
                        PremiumView()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "crown.fill")
                            Text(L("Go VIP"))
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(t.goldGradient)
                        .foregroundColor(Color(red: 0.23, green: 0.13, blue: 0.0))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .padding(.horizontal, 32)
                    .padding(.top, 8)
                }
                Spacer()
            } else if vm.visitors.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "eye")
                        .font(.system(size: 36))
                        .foregroundColor(t.textDim)
                    Text(L("No visitors yet."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                    Text(L("When someone views your profile, they will appear here."))
                        .font(.system(size: 13))
                        .foregroundColor(t.textDim)
                }
                Spacer()
            } else {
                List(vm.visitors) { visitor in
                    Button(action: {
                        if let partner = visitor.user { selectedPartner = partner }
                    }) {
                        HStack(spacing: 12) {
                            AvatarImageView(photoUrl: visitor.user?.photoUrl, displayName: visitor.user?.displayName, size: 48)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(visitor.user?.displayName ?? visitor.user?.username ?? L("User"))
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(t.text)
                                if let country = visitor.user?.country {
                                    Text("\(flagEmoji(countryCode: country)) \(country)")
                                        .font(.system(size: 12))
                                        .foregroundColor(t.textDim)
                                }
                            }
                            Spacer()
                            if let visited = visitor.visitedAt {
                                Text(relativeDate(visited))
                                    .font(.system(size: 12))
                                    .foregroundColor(t.textDim)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
                .scrollContentBackground(.hidden)
                .background(t.bg)
            }
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Visitors"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.load() }
        .refreshable { await vm.load() }
        .navigationDestination(item: $selectedPartner) { partner in
            UserProfileView(userId: partner.id)
        }
    }

    private func relativeDate(_ iso: String) -> String {
        let formatter = ISO8601DateFormatter()
        guard let date = formatter.date(from: iso) else { return "" }
        let relative = RelativeDateTimeFormatter()
        relative.unitsStyle = .short
        return relative.localizedString(for: date, relativeTo: Date())
    }
}
