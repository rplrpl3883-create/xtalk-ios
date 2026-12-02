import SwiftUI

// MARK: - Daily Challenge
// Mirrors Android DailyChallengeScreen: 3 fresh tasks a day, XP rewards,
// streak flame. Tasks are date-seeded so every user gets the same 3 tasks
// for the day; completion is stored on-device and synced as progress activity.

struct DailyChallengeView: View {
    @ObservedObject private var progress = LearnProgressStore.shared
    @State private var completed: Set<String> = []
    @State private var serverStreak: Int?
    private let dateKey: String = {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"; return f.string(from: Date())
    }()

    private var tasks: [(id: String, title: String, detail: String, xp: Int)] {
        let entries = PhrasebookStore.shared.entries
        guard !entries.isEmpty else { return [] }
        let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1
        let a = entries[day % entries.count]
        let b = entries[(day * 7 + 3) % entries.count]
        return [
            ("learn5", L("Learn 5 new phrases"), L("Open the phrasebook and listen to: \(a.text("en"))"), 10),
            ("quiz3", L("Score 3 in a quiz"), L("Take the phrase quiz and answer 3 correctly"), 15),
            ("speak", L("Say it out loud"), L("Practice saying out loud: “\(b.text("ar"))”"), 10)
        ]
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Image(systemName: "flame.fill").foregroundStyle(.orange).font(.largeTitle)
                    VStack(alignment: .leading) {
                        Text(L("\(progress.streakDays) day streak")).font(.title3).fontWeight(.bold)
                        if let serverStreak {
                            Text(L("Server streak: \(serverStreak) days")).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(L("Complete all 3 tasks to keep the flame alive.")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                ProgressView(value: Double(completed.count), total: 3)
                Text(L("\(completed.count) / 3 done today")).font(.caption)
            }
            Section(L("Today's challenges")) {
                ForEach(tasks, id: \.id) { task in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: completed.contains(task.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(completed.contains(task.id) ? .green : .secondary).font(.title3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(task.title).fontWeight(.semibold)
                            Text(task.detail).font(.subheadline).foregroundStyle(.secondary)
                            Text(L("+\(task.xp) XP")).font(.caption).foregroundStyle(.orange)
                        }
                        Spacer()
                        if !completed.contains(task.id) {
                            Button(L("Done")) { complete(task) }.buttonStyle(.borderedProminent)
                        }
                    }.padding(.vertical, 4)
                }
            }
            Section {
                NavigationLink(L("Open the phrase quiz")) { QuizView(listening: false) }
                NavigationLink(L("Open the phrasebook")) { PhrasebookView() }
                NavigationLink(L("Open pronunciation practice")) { PronunciationView() }
            }
            Section(L("How it works")) {
                Text(L("Tasks refresh every day at midnight. Tapping “Done” is an honest self-report — the app trusts you, and your XP is stored on this device and synced to the server as learning activity."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(L("Daily Challenge"))
        .onAppear {
            completed = Set(UserDefaults.standard.stringArray(forKey: "challenge_done_\(dateKey)") ?? [])
            Task {
                if let summary: ProgressSummary = try? await APIClient.shared.request(.get, "progress/me") {
                    serverStreak = summary.streakDays
                }
            }
        }
    }

    private func complete(_ task: (id: String, title: String, detail: String, xp: Int)) {
        completed.insert(task.id)
        UserDefaults.standard.set(Array(completed), forKey: "challenge_done_\(dateKey)")
        LearnProgressStore.shared.addXP(task.xp, activity: "Daily challenge: \(task.title)")
        if completed.count == 3 {
            LearnProgressStore.shared.addXP(15, activity: "Daily challenge complete — bonus")
        }
    }
}
