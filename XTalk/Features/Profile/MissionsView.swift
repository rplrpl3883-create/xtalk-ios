import SwiftUI

/// Daily missions with claim buttons. Mirrors Android `MissionsScreen.kt`
/// (`GET economy/missions`, `POST economy/missions/{id}/claim`).
struct MissionsView: View {
    @StateObject private var viewModel = MissionsViewModel()

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            Group {
                if viewModel.isLoading && viewModel.missions.isEmpty {
                    ProgressView(L("Loading missions…"))
                } else if let error = viewModel.error, viewModel.missions.isEmpty {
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
                        VStack(spacing: 12) {
                            HStack(spacing: 8) {
                                Image(systemName: "target").foregroundColor(theme.amber)
                                Text(L("Complete a mission to earn coins. Rewards double on Friday and Saturday."))
                                    .font(.caption).foregroundColor(theme.textDim)
                            }
                            .padding(12)
                            .background(theme.surface)
                            .cornerRadius(12)
                            ForEach(viewModel.missions) { mission in
                                MissionRow(mission: mission, theme: theme) {
                                    Task { await viewModel.claim(mission) }
                                }
                            }
                            if viewModel.missions.isEmpty {
                                Text(L("No missions today — check back tomorrow!"))
                                    .font(.subheadline).foregroundColor(theme.textDim)
                                    .padding(.vertical, 32)
                            }
                            if let message = viewModel.message {
                                Text(message).font(.caption).foregroundColor(theme.success)
                            }
                        }
                        .padding(14)
                    }
                }
            }
            .background(theme.bg)
            .navigationTitle(L("Missions"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
        }
    }
}

private struct MissionRow: View {
    let mission: Mission
    let theme: Theme
    let onClaim: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(theme.primary.opacity(0.15)).frame(width: 48, height: 48)
                Image(systemName: iconName).foregroundColor(theme.primary)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(mission.title).font(.headline).foregroundColor(theme.text)
                if let description = mission.description, !description.isEmpty {
                    Text(description).font(.caption).foregroundColor(theme.textDim)
                }
                if let target = mission.target, target > 0 {
                    ProgressView(value: Double(min(mission.progress ?? 0, target)), total: Double(target))
                        .tint(theme.primary)
                    Text("\(mission.progress ?? 0)/\(target)").font(.caption2).foregroundColor(theme.textDim)
                }
            }
            Spacer()
            if mission.claimed == true {
                Text(L("Claimed")).font(.caption).bold()
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(theme.success.opacity(0.15)).foregroundColor(theme.success)
                    .clipShape(Capsule())
            } else if mission.completed == true {
                Button(L("Claim +\(mission.reward)")) { onClaim() }
                    .font(.caption).bold()
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(theme.goldGradient).foregroundColor(Color(red: 0.23, green: 0.13, blue: 0))
                    .clipShape(Capsule())
            } else {
                Text("+\(mission.reward) 🪙").font(.caption).foregroundColor(theme.amber)
            }
        }
        .padding(12)
        .background(theme.surface)
        .cornerRadius(14)
    }

    private var iconName: String {
        let key = mission.id.lowercased()
        if key.contains("gift") { return "gift.fill" }
        if key.contains("room") { return "waveform" }
        if key.contains("moment") || key.contains("post") { return "photo.on.rectangle" }
        if key.contains("login") || key.contains("daily") { return "calendar" }
        return "star.fill"
    }
}

@MainActor
final class MissionsViewModel: ObservableObject {
    @Published var missions: [Mission] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var message: String?

    func load() async {
        isLoading = true
        error = nil
        do {
            let response: MissionsResponse = try await APIClient.shared.request(.get, "economy/missions")
            missions = response.results ?? response.missions ?? []
        } catch {
            self.error = (error as? APIError)?.localizedDescription ?? error.localizedDescription
        }
        isLoading = false
    }

    func claim(_ mission: Mission) async {
        do {
            struct Response: Decodable { let coins: Int?; let balance: Int? }
            let response: Response = try await APIClient.shared.request(.post, "economy/missions/\(mission.id)/claim", body: EmptyBody())
            _ = response
            message = L("Reward claimed!")
            await load()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
