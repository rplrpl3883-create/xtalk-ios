import SwiftUI

// MARK: - Global Events
// Live now (GET live), Voice rooms now (GET voice-rooms), weekly study
// groups, per-event reminders saved on-device. There is no server events API
// for scheduled cultural events/meetups, so none are invented — the app says
// so honestly in-app.

@MainActor
final class EventsViewModel: ObservableObject {
    @Published var liveStreams: [LiveStream] = []
    @Published var voiceRooms: [VoiceRoom] = []
    @Published var isLoading = false
    @Published var error: String?

    func load() async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            let livePage: PageResponse<LiveStream> = try await APIClient.shared.request(.get, "live", query: ["page": "1", "limit": "20"])
            liveStreams = livePage.results
            voiceRooms = try await APIClient.shared.request(.get, "voice-rooms", query: ["live": "true"])
        } catch { self.error = error.localizedDescription }
    }
}

struct EventsView: View {
    @StateObject private var vm = EventsViewModel()
    @State private var reminders: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "events_reminded") ?? [])

    private var weeklyGroups: [(id: String, title: String, day: String, time: String)] {
        [
            ("study-mon", "English Morning Club", "Monday", "09:00"),
            ("study-tue", "Arabic Evening Circle", "Tuesday", "19:00"),
            ("study-wed", "Spanish Café", "Wednesday", "18:00"),
            ("study-sun", "Sunday Polyglot Mix", "Sunday", "15:00")
        ]
    }

    var body: some View {
        List {
            Section {
                Text(L("Scheduled cultural events and meetups need a server events API that does not exist yet — so this screen only shows what is really happening now, plus the weekly study groups. No events are invented here."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if vm.isLoading { ProgressView() }
            if let error = vm.error {
                Text(error).foregroundStyle(.red).font(.caption)
            }
            Section(L("Live now")) {
                if vm.liveStreams.isEmpty {
                    Text(L("Nobody is live right now.")).foregroundStyle(.secondary)
                }
                ForEach(vm.liveStreams, id: \.id) { stream in
                    NavigationLink { LiveStreamView(streamId: displayText(stream.id)) } label: {
                        HStack {
                            Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.red)
                            VStack(alignment: .leading) {
                                Text(displayText(stream.title)).fontWeight(.medium)
                                if !displayText(stream.languageCode).isEmpty {
                                    Text(displayText(stream.languageCode).uppercased()).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            reminderButton(id: "live-\(displayText(stream.id))")
                        }
                    }
                }
            }
            Section(L("Voice rooms now")) {
                if vm.voiceRooms.isEmpty {
                    Text(L("No voice rooms are open right now.")).foregroundStyle(.secondary)
                }
                ForEach(vm.voiceRooms, id: \.id) { room in
                    NavigationLink { VoiceRoomsView(joinRoomId: displayText(room.id)) } label: {
                        HStack {
                            Image(systemName: "waveform").foregroundStyle(ThemeManager.shared.theme.primary)
                            VStack(alignment: .leading) {
                                Text(displayText(room.title)).fontWeight(.medium)
                                Text(L("\(displayInt(room.listenersCount)) listeners")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            reminderButton(id: "room-\(displayText(room.id))")
                        }
                    }
                }
            }
            Section(L("Weekly study groups")) {
                ForEach(weeklyGroups, id: \.id) { group in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(group.title).fontWeight(.medium)
                            Text("\(group.day) • \(group.time)").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        reminderButton(id: group.id)
                    }
                }
                NavigationLink(L("See all study rooms")) { StudyRoomsView() }
            }
        }
        .navigationTitle(L("Events"))
        .task { await vm.load() }
        .refreshable { await vm.load() }
    }

    private func reminderButton(id: String) -> some View {
        Button(reminders.contains(id) ? L("Reminder ✓") : L("Remind me")) {
            if reminders.contains(id) {
                reminders.remove(id)
            } else {
                reminders.insert(id)
                LearnProgressStore.shared.logActivity("Set a reminder for \(id)")
            }
            UserDefaults.standard.set(Array(reminders), forKey: "events_reminded")
        }
        .buttonStyle(.bordered)
    }
}
