import SwiftUI

// MARK: - Learning progress
// GET progress/me (Today / All time), achievements. Mirrors Android
// ProgressScreen. Server data is authoritative; local counters are shown
// alongside for instant feedback.

struct ProgressView: View {
    @ObservedObject private var local = LearnProgressStore.shared
    @State private var summary: ProgressSummary?
    @State private var tab = 0
    @State private var isLoading = false
    @State private var error: String?
    @State private var logMessage = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker(L("Period"), selection: $tab) {
                    Text(L("Today")).tag(0)
                    Text(L("All time")).tag(1)
                }.pickerStyle(.segmented).padding(.horizontal)
                if isLoading { ProgressView() }
                if let error { Text(error).foregroundStyle(.red).font(.caption).padding(.horizontal) }
                statsCard
                achievementsCard
                logCard
            }.padding(.vertical)
        }
        .navigationTitle(L("My Progress"))
        .task { await load() }
        .refreshable { await load() }
    }

    private var statsCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 20) {
                stat(value: tab == 0 ? "\(local.minutesToday)" : "\(displayInt(summary?.totalXp))",
                     label: tab == 0 ? L("minutes today") : L("total XP (server)"))
                stat(value: tab == 0 ? "\(local.xpTotal)" : "\(displayInt(summary?.level))",
                     label: tab == 0 ? L("total XP (local)") : L("level (server)"))
                stat(value: "\(tab == 0 ? local.streakDays : displayInt(summary?.streakDays))",
                     label: L("day streak"))
            }
            if tab == 0 {
                ProgressView(value: Double(min(local.minutesToday, local.dailyGoalMinutes)),
                             total: Double(local.dailyGoalMinutes))
                    .tint(ThemeManager.shared.theme.amber)
                Text(L("Daily goal: \(local.minutesToday) / \(local.dailyGoalMinutes) min"))
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text(L("Server totals come from GET progress/me; local XP is this device's counter and can differ."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding().background(ThemeManager.shared.theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
    }

    private func stat(value: String, label: String) -> some View {
        VStack {
            Text(value).font(.title2).fontWeight(.bold)
            Text(label).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity)
    }

    private var achievementsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Achievements")).font(.headline)
            if let achievements = summary?.achievements, !achievements.isEmpty {
                ForEach(achievements) { a in
                    HStack {
                        Image(systemName: (a.unlocked ?? false) ? "medal.fill" : "medal")
                            .foregroundStyle((a.unlocked ?? false) ? .yellow : .secondary)
                        VStack(alignment: .leading) {
                            Text(displayText(a.title).isEmpty ? L("Achievement") : displayText(a.title))
                                .fontWeight(.medium)
                            if !displayText(a.description).isEmpty {
                                Text(displayText(a.description)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if a.unlocked ?? false {
                            Text(L("Unlocked")).font(.caption).foregroundStyle(.green)
                        }
                    }
                }
            } else {
                Text(L("No achievements from the server yet. Keep studying — achievements are evaluated by the server (POST progress/check-achievements)."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding().background(ThemeManager.shared.theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
    }

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Log activity")).font(.headline)
            HStack {
                Button(L("Log 10 min of study")) { Task { await log(minutes: 10) } }.buttonStyle(.bordered)
                Button(L("Log 30 min of study")) { Task { await log(minutes: 30) } }.buttonStyle(.bordered)
            }
            if !logMessage.isEmpty { Text(logMessage).font(.caption).foregroundStyle(.green) }
            Text(L("Recent local activity")).font(.headline)
            if local.activityLog.isEmpty {
                Text(L("Nothing yet.")).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(local.activityLog.prefix(5), id: \.self) { Text($0).font(.caption) }
        }
        .padding().background(ThemeManager.shared.theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
    }

    private func load() async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            summary = try await APIClient.shared.request(.get, "progress/me")
        } catch { self.error = error.localizedDescription }
    }

    private func log(minutes: Int) async {
        struct Body: Encodable { let type: String; let minutes: Int }
        do {
            try await APIClient.shared.requestVoid(.post, "progress/activity", body: Body(type: "study", minutes: minutes))
            local.addMinutes(minutes, activity: "Study session")
            logMessage = L("Logged \(minutes) minutes on the server.")
            await load()
        } catch {
            // Local counters still count; the server call is best-effort.
            local.addMinutes(minutes, activity: "Study session (offline log)")
            logMessage = L("Saved on this device — the server could not be reached (\(error.localizedDescription)).")
        }
    }
}
