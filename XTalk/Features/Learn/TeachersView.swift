import SwiftUI

// MARK: - Teachers
// Teacher list (Browse / My bookings) via TeachersApi. Mirrors Android
// TeachersScreen.

@MainActor
final class TeachersViewModel: ObservableObject {
    @Published var teachers: [Teacher] = []
    @Published var bookings: [TeacherBooking] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var languageFilter = ""
    @Published var verifiedOnly = false

    func load() async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            var query: [String: String] = [:]
            if !languageFilter.isEmpty { query["language"] = languageFilter }
            if verifiedOnly { query["verified"] = "true" }
            let page: PageResponse<Teacher> = try await APIClient.shared.request(.get, "teachers", query: query.isEmpty ? nil : query)
            teachers = page.results
            let mine: PageResponse<TeacherBooking> = try await APIClient.shared.request(.get, "bookings/me")
            bookings = mine.results
        } catch { self.error = error.localizedDescription }
    }

    func cancelBooking(_ booking: TeacherBooking) async {
        do {
            try await APIClient.shared.requestVoid(.post, "bookings/\(displayText(booking.id))/cancel")
            await load()
        } catch { self.error = error.localizedDescription }
    }

    func completeBooking(_ booking: TeacherBooking) async {
        do {
            try await APIClient.shared.requestVoid(.post, "bookings/\(displayText(booking.id))/complete")
            LearnProgressStore.shared.addXP(10, activity: "Completed a teacher lesson")
            await load()
        } catch { self.error = error.localizedDescription }
    }
}

struct TeachersView: View {
    @StateObject private var vm = TeachersViewModel()
    @State private var tab = 0

    var body: some View {
        VStack {
            Picker(L("Teachers"), selection: $tab) {
                Text(L("Browse")).tag(0)
                Text(L("My bookings")).tag(1)
            }.pickerStyle(.segmented).padding(.horizontal)
            if tab == 0 {
                HStack {
                    TextField(L("Language code, e.g. en"), text: $vm.languageFilter)
                        .textFieldStyle(.roundedBorder)
                    Toggle(L("Verified only"), isOn: $vm.verifiedOnly)
                    Button(L("Search")) { Task { await vm.load() } }.buttonStyle(.bordered)
                }.padding(.horizontal)
            }
            if vm.isLoading { ProgressView().padding() }
            if let error = vm.error {
                Text(error).foregroundStyle(.red).font(.caption).padding(.horizontal)
            }
            if tab == 0 {
                if vm.teachers.isEmpty && !vm.isLoading {
                    ContentUnavailableView(L("No teachers found"), systemImage: "person.2",
                        description: Text(L("Try a different language filter.")))
                } else {
                    List(vm.teachers, id: \.id) { teacher in
                        NavigationLink { TeacherDetailView(teacherId: displayText(teacher.id)) } label: {
                            TeacherRow(teacher: teacher)
                        }
                    }.listStyle(.plain)
                }
            } else {
                if vm.bookings.isEmpty && !vm.isLoading {
                    ContentUnavailableView(L("No bookings yet"), systemImage: "calendar",
                        description: Text(L("Book a teacher to see your lessons here.")))
                } else {
                    List(vm.bookings, id: \.id) { booking in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L("Booking \(displayText(booking.id).prefix(8))")).fontWeight(.semibold)
                            Text(L("Status: \(displayText(booking.status))")).font(.subheadline)
                            if !displayText(booking.startsAt).isEmpty {
                                Text(displayText(booking.startsAt)).font(.caption).foregroundStyle(.secondary)
                            }
                            if displayInt(booking.durationMin) > 0 {
                                Text(L("\(displayInt(booking.durationMin)) minutes")).font(.caption).foregroundStyle(.secondary)
                            }
                            HStack {
                                Button(L("Cancel")) { Task { await vm.cancelBooking(booking) } }
                                    .buttonStyle(.bordered)
                                Button(L("Mark complete")) { Task { await vm.completeBooking(booking) } }
                                    .buttonStyle(.borderedProminent)
                            }
                        }.padding(.vertical, 4)
                    }.listStyle(.plain)
                }
            }
            Spacer()
        }
        .navigationTitle(L("Teachers"))
        .task { await vm.load() }
        .refreshable { await vm.load() }
    }
}

struct TeacherRow: View {
    let teacher: Teacher
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.circle.fill").font(.largeTitle)
                .foregroundStyle(ThemeManager.shared.theme.primary)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(displayText(teacher.displayName).isEmpty ? L("Teacher") : displayText(teacher.displayName))
                        .fontWeight(.semibold)
                    if teacher.verified == true {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(.blue).font(.caption)
                    }
                }
                if !displayText(teacher.bio).isEmpty {
                    Text(displayText(teacher.bio)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Text(displayText(teacher.teachingLanguages)).font(.caption).foregroundStyle(.secondary)
                if displayInt(teacher.hourlyRateCents) > 0 {
                    Text(L("$\(displayInt(teacher.hourlyRateCents) / 100)/hour")).font(.caption).fontWeight(.semibold)
                }
            }
        }.padding(.vertical, 4)
    }
}
