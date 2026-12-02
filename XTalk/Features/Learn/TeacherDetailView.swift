import SwiftUI

// MARK: - Teacher detail + booking
// GET teachers/{id}; book / cancel / complete / review via TeachersApi.
// Mirrors Android TeacherDetailScreen.

@MainActor
final class TeacherDetailViewModel: ObservableObject {
    @Published var teacher: Teacher?
    @Published var reviews: [TeacherReview] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var message = ""

    func load(teacherId: String) async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            teacher = try await APIClient.shared.request(.get, "teachers/\(teacherId)")
            reviews = (try? await APIClient.shared.request(.get, "teachers/\(teacherId)/reviews")) ?? []
        } catch { self.error = error.localizedDescription }
    }

    func book(teacherId: String, startsAt: Date, durationMin: Int, note: String) async {
        struct Body: Encodable { let startsAt: String; let durationMin: Int; let note: String? }
        let iso = ISO8601DateFormatter().string(from: startsAt)
        do {
            let _: TeacherBooking = try await APIClient.shared.request(.post, "teachers/\(teacherId)/bookings",
                body: Body(startsAt: iso, durationMin: durationMin, note: note.isEmpty ? nil : note))
            message = L("Booking requested! The teacher will confirm it.")
            LearnProgressStore.shared.addXP(5, activity: "Booked a teacher lesson")
        } catch { self.error = error.localizedDescription }
    }

    func reviewBooking(bookingId: String, rating: Int, feedback: String) async {
        struct Body: Encodable { let rating: Int; let feedback: String? }
        do {
            try await APIClient.shared.requestVoid(.post, "bookings/\(bookingId)/review",
                body: Body(rating: rating, feedback: feedback.isEmpty ? nil : feedback))
            message = L("Thanks for your review!")
        } catch { self.error = error.localizedDescription }
    }
}

struct TeacherReview: Decodable, Identifiable {
    let id: String
    let rating: Int?
    let feedback: String?
    let authorName: String?

    enum CodingKeys: String, CodingKey { case id, rating, feedback, authorName }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        rating = try c.decodeIfPresent(Int.self, forKey: .rating)
        feedback = try c.decodeIfPresent(String.self, forKey: .feedback)
        authorName = try c.decodeIfPresent(String.self, forKey: .authorName)
    }
}

struct TeacherDetailView: View {
    let teacherId: String
    @StateObject private var vm = TeacherDetailViewModel()
    @State private var showBooking = false
    @State private var startsAt = Date().addingTimeInterval(86400)
    @State private var durationMin = 60
    @State private var note = ""
    @State private var showReview = false
    @State private var reviewBookingId = ""
    @State private var rating = 5
    @State private var feedback = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if vm.isLoading { ProgressView().frame(maxWidth: .infinity) }
                if let error = vm.error { Text(error).foregroundStyle(.red).font(.caption) }
                if let teacher = vm.teacher {
                    HStack(spacing: 12) {
                        Image(systemName: "person.circle.fill").font(.system(size: 64))
                            .foregroundStyle(ThemeManager.shared.theme.primary)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(displayText(teacher.displayName).isEmpty ? L("Teacher") : displayText(teacher.displayName))
                                    .font(.title2).fontWeight(.bold)
                                if teacher.verified == true {
                                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.blue)
                                }
                            }
                            Text(L("Teaches: \(displayText(teacher.teachingLanguages))")).font(.subheadline).foregroundStyle(.secondary)
                            if displayInt(teacher.hourlyRateCents) > 0 {
                                Text(L("$\(displayInt(teacher.hourlyRateCents) / 100) per hour")).font(.subheadline).fontWeight(.semibold)
                            }
                            if displayInt(teacher.experienceYears) > 0 {
                                Text(L("\(displayInt(teacher.experienceYears)) years of experience")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if !displayText(teacher.bio).isEmpty {
                        Text(L("About")).font(.headline)
                        Text(displayText(teacher.bio)).font(.body)
                    }
                    if !displayText(teacher.qualifications).isEmpty {
                        Text(L("Qualifications")).font(.headline)
                        Text(displayText(teacher.qualifications)).font(.body)
                    }
                    if !displayText(teacher.availability).isEmpty {
                        Text(L("Availability")).font(.headline)
                        Text(displayText(teacher.availability)).font(.body).foregroundStyle(.secondary)
                    }
                    Button(L("Book a lesson")) { showBooking = true }
                        .buttonStyle(.borderedProminent).frame(maxWidth: .infinity)
                    if !vm.message.isEmpty {
                        Text(vm.message).font(.subheadline).foregroundStyle(.green)
                    }
                    Text(L("Reviews")).font(.headline)
                    if vm.reviews.isEmpty {
                        Text(L("No reviews yet.")).font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(vm.reviews) { review in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(displayText(review.authorName).isEmpty ? L("Student") : displayText(review.authorName))
                                    .fontWeight(.semibold)
                                Spacer()
                                if let rating = review.rating {
                                    Text(String(repeating: "★", count: rating)).foregroundStyle(.yellow)
                                }
                            }
                            if let fb = review.feedback { Text(fb).font(.subheadline) }
                        }
                        .padding().background(ThemeManager.shared.theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    NavigationLink(L("View my bookings")) { TeachersView() }
                }
            }.padding()
        }
        .navigationTitle(L("Teacher"))
        .task { await vm.load(teacherId: teacherId) }
        .sheet(isPresented: $showBooking) {
            NavigationStack {
                Form {
                    DatePicker(L("Lesson time"), selection: $startsAt, in: Date()...)
                    Picker(L("Duration"), selection: $durationMin) {
                        ForEach([30, 45, 60, 90, 120], id: \.self) { Text(L("\($0) min")).tag($0) }
                    }
                    TextField(L("Note for the teacher (optional)"), text: $note)
                    Text(L("Booking is a server request — the teacher confirms or declines it. Payment is not handled in the app (no real-money payments exist in x talk)."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .navigationTitle(L("Book a lesson"))
                .toolbar {
                    Button(L("Cancel")) { showBooking = false }
                    Button(L("Book")) {
                        Task { await vm.book(teacherId: teacherId, startsAt: startsAt, durationMin: durationMin, note: note) }
                        showBooking = false
                    }
                }
            }
        }
    }
}
