import SwiftUI

// MARK: - Study Rooms
// 8 weekly study groups. There is no server endpoint for study rooms in the
// backend contract, so groups and joins are fully on-device (the app says so
// in-app); joining earns XP and is remembered locally.

struct StudyRoomsView: View {
    struct StudyGroup: Identifiable {
        let id: String
        let name: String
        let language: String
        let level: String
        let day: String
        let time: String
        let topic: String
        let icon: String
    }

    let groups: [StudyGroup] = [
        .init(id: "g1", name: "English Morning Club", language: "English", level: "B1", day: "Monday", time: "09:00", topic: "Small talk & daily life", icon: "sun.max.fill"),
        .init(id: "g2", name: "Arabic Evening Circle", language: "Arabic", level: "A2", day: "Tuesday", time: "19:00", topic: "Egyptian dialect basics", icon: "moon.fill"),
        .init(id: "g3", name: "Spanish Café", language: "Spanish", level: "B1", day: "Wednesday", time: "18:00", topic: "Ordering food & travel", icon: "cup.and.saucer.fill"),
        .init(id: "g4", name: "French Conversation", language: "French", level: "B2", day: "Thursday", time: "20:00", topic: "Debate & opinions", icon: "bubble.left.and.bubble.right.fill"),
        .init(id: "g5", name: "German Grammar Lab", language: "German", level: "A2", day: "Friday", time: "17:00", topic: "Cases & word order", icon: "book.fill"),
        .init(id: "g6", name: "Japanese Study Room", language: "Japanese", level: "A1", day: "Saturday", time: "10:00", topic: "Hiragana & greetings", icon: "leaf.fill"),
        .init(id: "g7", name: "Turkish Tea Time", language: "Turkish", level: "B1", day: "Saturday", time: "16:00", topic: "Stories & culture", icon: "mug.fill"),
        .init(id: "g8", name: "Sunday Polyglot Mix", language: "Mixed", level: "All levels", day: "Sunday", time: "15:00", topic: "Free conversation", icon: "globe")
    ]

    @State private var joined: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "learn_study_rooms_joined") ?? [])
    @State private var joinedMessage = ""

    var body: some View {
        List {
            Section {
                Text(L("Study rooms are on-device groups — there is no server study-room service yet, so your joins are saved on this phone."))
                    .font(.caption).foregroundStyle(.secondary)
                if !joinedMessage.isEmpty {
                    Text(joinedMessage).font(.subheadline).foregroundStyle(.green)
                }
            }
            Section(L("Weekly groups")) {
                ForEach(groups) { group in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: group.icon).font(.title2)
                            .foregroundStyle(ThemeManager.shared.theme.primary)
                            .frame(width: 44, height: 44)
                            .background(ThemeManager.shared.theme.surfaceHigh).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            Text(group.name).fontWeight(.semibold)
                            Text("\(group.language) • \(group.level)").font(.caption).foregroundStyle(.secondary)
                            Text("\(group.day) • \(group.time) — \(group.topic)").font(.caption).foregroundStyle(.secondary)
                            if joined.contains(group.id) {
                                Label(L("Joined"), systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(.green)
                            }
                        }
                        Spacer()
                        Button(joined.contains(group.id) ? L("Leave") : L("Join")) {
                            toggle(group)
                        }.buttonStyle(.bordered)
                    }.padding(.vertical, 4)
                }
            }
            Section {
                NavigationLink(L("Open live voice rooms instead")) { VoiceRoomsView() }
                NavigationLink(L("Open the Learn hub")) { LearnHubView() }
            }
        }
        .navigationTitle(L("Study Rooms"))
    }

    private func toggle(_ group: StudyGroup) {
        if joined.contains(group.id) {
            joined.remove(group.id)
            joinedMessage = L("Left \(group.name).")
        } else {
            joined.insert(group.id)
            joinedMessage = L("Joined \(group.name)! +5 XP")
            LearnProgressStore.shared.addXP(5, activity: "Joined study room: \(group.name)")
        }
        UserDefaults.standard.set(Array(joined), forKey: "learn_study_rooms_joined")
    }
}
