import SwiftUI

// MARK: - World Passport
// Identity card, level/XP bar from the wallet, stat chips (real progress
// API), country stamps from REAL friends' countries only, achievements,
// global challenges (real daily missions with Claim buttons).
// Mirrors Android PassportScreen.

@MainActor
final class PassportViewModel: ObservableObject {
    @Published var wallet: WalletSummary?
    @Published var progress: ProgressSummary?
    @Published var missions: [MissionItem] = []
    @Published var friendCountries: [String] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var message = ""

    func load() async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            wallet = try await APIClient.shared.request(.get, "economy/me")
            progress = try await APIClient.shared.request(.get, "progress/me")
            missions = (try? await APIClient.shared.request(.get, "economy/missions")) ?? []
            // Friends' countries only — stamps come from real friends.
            let friends: [FriendSummary] = (try? await APIClient.shared.request(.get, "friends")) ?? []
            friendCountries = Array(Set(friends.compactMap { $0.country }.filter { !$0.isEmpty })).sorted()
        } catch { self.error = error.localizedDescription }
    }

    func claim(mission: MissionItem) async {
        do {
            try await APIClient.shared.requestVoid(.post, "economy/missions/\(mission.id)/claim")
            message = L("Reward claimed!")
            await load()
        } catch { self.error = error.localizedDescription }
    }
}

struct WalletSummary: Decodable {
    let coins: Int?
    let diamonds: Double?
    let level: Int?
    let totalSpent: Int?
    enum CodingKeys: String, CodingKey { case coins, diamonds, level, totalSpent }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        coins = try c.decodeIfPresent(Int.self, forKey: .coins)
        diamonds = try c.decodeIfPresent(Double.self, forKey: .diamonds)
        level = try c.decodeIfPresent(Int.self, forKey: .level)
        totalSpent = try c.decodeIfPresent(Int.self, forKey: .totalSpent)
    }
}

struct MissionItem: Decodable, Identifiable {
    let id: String
    let title: String?
    let titleAr: String?
    let reward: Int?
    let progress: Int?
    let target: Int?
    let claimed: Bool?
    let claimable: Bool?
    enum CodingKeys: String, CodingKey { case id, title, titleAr, reward, progress, target, claimed, claimable }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = try c.decodeIfPresent(String.self, forKey: .title)
        titleAr = try c.decodeIfPresent(String.self, forKey: .titleAr)
        reward = try c.decodeIfPresent(Int.self, forKey: .reward)
        progress = try c.decodeIfPresent(Int.self, forKey: .progress)
        target = try c.decodeIfPresent(Int.self, forKey: .target)
        claimed = try c.decodeIfPresent(Bool.self, forKey: .claimed)
        claimable = try c.decodeIfPresent(Bool.self, forKey: .claimable)
    }
}

struct FriendSummary: Decodable {
    let id: String?
    let country: String?
    enum CodingKeys: String, CodingKey { case id, country }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id)
        country = try c.decodeIfPresent(String.self, forKey: .country)
    }
}

private let countryFlags: [String: String] = [
    "EG": "🇪🇬", "US": "🇺🇸", "GB": "🇬🇧", "FR": "🇫🇷", "DE": "🇩🇪", "ES": "🇪🇸",
    "IT": "🇮🇹", "JP": "🇯🇵", "KR": "🇰🇷", "CN": "🇨🇳", "TR": "🇹🇷", "SA": "🇸🇦",
    "IN": "🇮🇳", "BR": "🇧🇷", "RU": "🇷🇺", "CA": "🇨🇦", "AU": "🇦🇺", "NL": "🇳🇱"
]

struct PassportView: View {
    @ObservedObject private var auth = AuthService.shared
    @StateObject private var vm = PassportViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                identityCard
                statsRow
                stampsSection
                achievementsSection
                missionsSection
                if let error = vm.error {
                    Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal)
                }
                if !vm.message.isEmpty {
                    Text(vm.message).font(.subheadline).foregroundStyle(.green)
                }
            }.padding(.vertical)
        }
        .navigationTitle(L("World Passport"))
        .task { await vm.load() }
        .refreshable { await vm.load() }
    }

    private var identityCard: some View {
        VStack(spacing: 10) {
            let user = auth.currentUser
            Image(systemName: "person.circle.fill").font(.system(size: 72))
                .foregroundStyle(ThemeManager.shared.theme.primary)
            HStack(spacing: 6) {
                Text(displayText(user?.profile?.displayName).isEmpty
                     ? displayText(user?.username) : displayText(user?.profile?.displayName))
                    .font(.title2).fontWeight(.bold)
                if user?.emailVerified == true {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.blue)
                }
            }
            Text("@" + displayText(user?.username)).font(.subheadline).foregroundStyle(.secondary)
            if let country = user?.profile?.country, !country.isEmpty {
                Text("\(countryFlags[country] ?? "🌍") \(country)").font(.subheadline)
            }
            if let langs = user?.userLanguages, !langs.isEmpty {
                Text(langs.map { displayText($0.languageCode) }.joined(separator: " • "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(user?.emailVerified == true ? L("Verified account") : L("Email not verified"))
                .font(.caption).fontWeight(.semibold)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(user?.emailVerified == true ? Color.green.opacity(0.2) : Color.orange.opacity(0.2))
                .clipShape(Capsule())
            // Level / XP bar from the wallet.
            let level = vm.wallet?.level ?? LearnProgressStore.shared.level
            let xp = LearnProgressStore.shared.xpIntoLevel
            VStack(spacing: 4) {
                Text(L("Level \(level) • \(LearnProgressStore.shared.xpTotal) XP")).font(.subheadline).fontWeight(.semibold)
                ProgressView(value: Double(xp), total: 100).tint(ThemeManager.shared.theme.amber)
            }
            if let coins = vm.wallet?.coins {
                Text(L("\(coins) coins")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding().frame(maxWidth: .infinity)
        .background(ThemeManager.shared.theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
    }

    private var statsRow: some View {
        HStack(spacing: 0) {
            stat(value: "\(displayInt(vm.progress?.streakDays))", label: L("day streak"))
            stat(value: "\(vm.friendCountries.count)", label: L("countries"))
            stat(value: "\(LearnProgressStore.shared.xpTotal)", label: L("XP"))
            stat(value: "\(displayInt(vm.progress?.todayMinutes))", label: L("min today"))
        }
        .padding().background(ThemeManager.shared.theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
    }

    private func stat(value: String, label: String) -> some View {
        VStack {
            Text(value).font(.title3).fontWeight(.bold)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity)
    }

    private var stampsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Country stamps")).font(.headline)
            Text(L("Stamps come from your real friends' countries — no invented stamps."))
                .font(.caption).foregroundStyle(.secondary)
            if vm.friendCountries.isEmpty {
                Text(L("No stamps yet. Make friends around the world to collect their countries here."))
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))], spacing: 12) {
                    ForEach(vm.friendCountries, id: \.self) { code in
                        VStack {
                            Text(countryFlags[code] ?? "🌍").font(.largeTitle)
                            Text(code).font(.caption).fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(ThemeManager.shared.theme.surfaceHigh).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
        .padding().background(ThemeManager.shared.theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
    }

    private var achievementsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Achievements")).font(.headline)
            if let achievements = vm.progress?.achievements, !achievements.isEmpty {
                ForEach(achievements) { a in
                    HStack {
                        Image(systemName: (a.unlocked ?? false) ? "medal.fill" : "medal")
                            .foregroundStyle((a.unlocked ?? false) ? .yellow : .secondary)
                        Text(displayText(a.title).isEmpty ? L("Achievement") : displayText(a.title))
                        Spacer()
                        if a.unlocked ?? false {
                            Text(L("Unlocked")).font(.caption).foregroundStyle(.green)
                        }
                    }
                }
            } else {
                Text(L("No achievements yet — keep learning to unlock them."))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding().background(ThemeManager.shared.theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
    }

    private var missionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Global challenges")).font(.headline)
            if vm.missions.isEmpty {
                Text(L("No daily missions from the server right now."))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(vm.missions) { mission in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(displayText(mission.title).isEmpty ? L("Daily mission") : displayText(mission.title))
                            .fontWeight(.medium)
                        if let target = mission.target, let prog = mission.progress {
                            Text(L("\(prog) / \(target)")).font(.caption).foregroundStyle(.secondary)
                        }
                        if let reward = mission.reward {
                            Text(L("Reward: \(reward) coins")).font(.caption).foregroundStyle(.orange)
                        }
                    }
                    Spacer()
                    if mission.claimed == true {
                        Text(L("Claimed ✓")).font(.caption).foregroundStyle(.green)
                    } else if mission.claimable == true {
                        Button(L("Claim")) { Task { await vm.claim(mission: mission) } }
                            .buttonStyle(.borderedProminent)
                    } else {
                        Text(L("In progress")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .padding().background(ThemeManager.shared.theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
    }
}
