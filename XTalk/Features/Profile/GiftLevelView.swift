import SwiftUI

/// Gift level / sender ranking. Mirrors Android `GiftLevelScreen.kt`
/// (`GET economy/level-info`, `GET economy/leaderboard`).
struct GiftLevelView: View {
    @StateObject private var viewModel = GiftLevelViewModel()
    @State private var period = "week"
    @State private var kind = "spent"

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    levelCard(theme: theme)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("Top gift senders")).font(.headline).foregroundColor(theme.text)
                        Picker(L("Period"), selection: $period) {
                            Text(L("Today")).tag("day")
                            Text(L("This week")).tag("week")
                            Text(L("This month")).tag("month")
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: period) { _ in Task { await viewModel.loadLeaderboard(kind: kind, period: period) } }
                        if viewModel.isLoadingLeaderboard {
                            ProgressView().frame(maxWidth: .infinity)
                        } else if viewModel.leaderboard.isEmpty {
                            Text(L("No gift senders yet for this period."))
                                .font(.caption).foregroundColor(theme.textDim)
                        } else {
                            ForEach(Array(viewModel.leaderboard.enumerated()), id: \.element.id) { index, entry in
                                LeaderboardRow(rank: index + 1, entry: entry, theme: theme)
                            }
                        }
                    }
                    .padding(14)
                    .background(theme.surface)
                    .cornerRadius(16)
                    if let error = viewModel.error {
                        Text(error).font(.caption).foregroundColor(theme.error)
                    }
                }
                .padding(14)
            }
            .background(theme.bg)
            .navigationTitle(L("Gift level"))
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await viewModel.load()
                await viewModel.loadLeaderboard(kind: kind, period: period)
            }
            .refreshable {
                await viewModel.load()
                await viewModel.loadLeaderboard(kind: kind, period: period)
            }
        }
    }

    private func levelCard(theme: Theme) -> some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "gift.fill").foregroundColor(theme.amber)
                Text(L("Your gift level")).font(.headline).foregroundColor(theme.text)
                Spacer()
                Text("\(L("Level")) \(viewModel.levelInfo?.level ?? 1)")
                    .font(.headline).foregroundColor(theme.amber)
            }
            if let levelInfo = viewModel.levelInfo {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: progressFraction(levelInfo), total: 1)
                        .tint(theme.amber)
                    Text(levelProgressText(levelInfo))
                        .font(.caption).foregroundColor(theme.textDim)
                }
            }
            Text(L("Send gifts in voice rooms to earn XP. Gift levels go up to 50."))
                .font(.caption).foregroundColor(theme.textDim)
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func progressFraction(_ info: LevelInfoResponse) -> Double {
        guard let next = info.nextLevelAt, next > 0 else { return 0 }
        let spent = Double(info.totalSpent ?? 0)
        return min(1, spent / Double(next))
    }

    private func levelProgressText(_ info: LevelInfoResponse) -> String {
        if let next = info.nextLevelAt {
            return "\(info.totalSpent ?? 0) / \(next) \(L("coins spent to next level"))"
        }
        return "\(L("Max level")) 50"
    }
}

private struct LeaderboardRow: View {
    let rank: Int
    let entry: LeaderboardEntry
    let theme: Theme

    var body: some View {
        HStack(spacing: 12) {
            Text(medal(for: rank))
                .font(.headline)
                .frame(width: 32)
            Circle()
                .fill(Color(hue: Double(abs(entry.userId.hashValue) % 10) / 10.0, saturation: 0.55, brightness: 0.8))
                .frame(width: 40, height: 40)
                .overlay(Text(String((entry.displayName ?? entry.username ?? "?").prefix(1)).uppercased()).font(.headline).bold().foregroundColor(.white))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayName ?? entry.username ?? L("User"))
                    .font(.subheadline).bold().foregroundColor(theme.text)
                Text("@\(entry.username ?? "")").font(.caption).foregroundColor(theme.textDim)
            }
            Spacer()
            Text("\(entry.score ?? 0)").font(.headline).foregroundColor(theme.amber)
        }
        .padding(.vertical, 4)
    }

    private func medal(for rank: Int) -> String {
        switch rank {
        case 1: return "🥇"
        case 2: return "🥈"
        case 3: return "🥉"
        default: return "\(rank)"
        }
    }
}

@MainActor
final class GiftLevelViewModel: ObservableObject {
    @Published var levelInfo: LevelInfoResponse?
    @Published var leaderboard: [LeaderboardEntry] = []
    @Published var isLoadingLeaderboard = false
    @Published var error: String?

    func load() async {
        do {
            levelInfo = try await APIClient.shared.request(.get, "economy/level-info")
        } catch {
            self.error = error.localizedDescription
        }
    }

    func loadLeaderboard(kind: String, period: String) async {
        isLoadingLeaderboard = true
        do {
            struct Response: Decodable { let results: [LeaderboardEntry]?; let leaderboard: [LeaderboardEntry]? }
            let response: Response = try await APIClient.shared.request(
                .get, "economy/leaderboard", query: ["kind": kind, "period": period]
            )
            leaderboard = response.results ?? response.leaderboard ?? []
        } catch {
            self.error = error.localizedDescription
        }
        isLoadingLeaderboard = false
    }
}
