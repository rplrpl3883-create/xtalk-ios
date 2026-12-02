import SwiftUI

// MARK: - Course detail
// GET courses/{id} -> lessons. Enroll / unenroll via CoursesApi.

@MainActor
final class CourseDetailViewModel: ObservableObject {
    @Published var detail: CourseDetail?
    @Published var isEnrolled = false
    @Published var isLoading = false
    @Published var error: String?
    @Published var actionMessage = ""

    func load(courseId: String) async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            detail = try await APIClient.shared.request(.get, "courses/\(courseId)")
            let mine: PageResponse<Course> = try await APIClient.shared.request(.get, "courses/me/enrollments")
            isEnrolled = mine.results.contains { displayText($0.id) == courseId }
        } catch { self.error = error.localizedDescription }
    }

    func enroll(courseId: String) async {
        do {
            try await APIClient.shared.requestVoid(.post, "courses/\(courseId)/enroll")
            isEnrolled = true
            actionMessage = L("Enrolled! +10 XP")
            LearnProgressStore.shared.addXP(10, activity: "Enrolled in a course")
        } catch { self.error = error.localizedDescription }
    }

    func unenroll(courseId: String) async {
        do {
            try await APIClient.shared.requestVoid(.delete, "courses/\(courseId)/enroll")
            isEnrolled = false
            actionMessage = L("Unenrolled.")
        } catch { self.error = error.localizedDescription }
    }
}

/// Course detail as returned by GET courses/{id}, including its lessons when
/// the server embeds them. Field names follow backend contract §4.11.
struct CourseDetail: Decodable {
    let id: String
    let title: String
    let description: String?
    let languageCode: String?
    let level: String?
    let category: String?
    let coverEmoji: String?
    let lessons: [Lesson]?

    enum CodingKeys: String, CodingKey {
        case id, title, description, languageCode, level, category, coverEmoji, lessons
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        description = try c.decodeIfPresent(String.self, forKey: .description)
        languageCode = try c.decodeIfPresent(String.self, forKey: .languageCode)
        level = try c.decodeIfPresent(String.self, forKey: .level)
        category = try c.decodeIfPresent(String.self, forKey: .category)
        coverEmoji = try c.decodeIfPresent(String.self, forKey: .coverEmoji)
        lessons = try c.decodeIfPresent([Lesson].self, forKey: .lessons)
    }
}

struct CourseDetailView: View {
    let courseId: String
    @StateObject private var vm = CourseDetailViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if vm.isLoading { ProgressView().frame(maxWidth: .infinity) }
                if let error = vm.error {
                    Text(error).foregroundStyle(.red).font(.caption)
                }
                if let detail = vm.detail {
                    HStack(spacing: 12) {
                        Text(detail.coverEmoji ?? "📚").font(.system(size: 48))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(detail.title).font(.title2).fontWeight(.bold)
                            if let lang = detail.languageCode {
                                Text(lang.uppercased() + (detail.level.map { " • \($0)" } ?? "")).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if let desc = detail.description { Text(desc).font(.body) }
                    Button(vm.isEnrolled ? L("Unenroll") : L("Enroll in this course")) {
                        Task {
                            if vm.isEnrolled { await vm.unenroll(courseId: courseId) }
                            else { await vm.enroll(courseId: courseId) }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    if !vm.actionMessage.isEmpty {
                        Text(vm.actionMessage).font(.subheadline).foregroundStyle(.green)
                    }
                    Text(L("Lessons")).font(.headline)
                    if let lessons = detail.lessons, !lessons.isEmpty {
                        ForEach(lessons, id: \.id) { lesson in
                            NavigationLink { LessonView(lessonId: displayText(lesson.id)) } label: {
                                HStack {
                                    Image(systemName: "play.circle.fill").foregroundStyle(ThemeManager.shared.theme.primary)
                                    VStack(alignment: .leading) {
                                        Text(displayText(lesson.title)).fontWeight(.medium)
                                        Text(displayText(lesson.kind)
                                            + (displayInt(lesson.durationMin) > 0 ? " • \(displayInt(lesson.durationMin)) min" : ""))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                                }
                                .padding().background(ThemeManager.shared.theme.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }.buttonStyle(.plain)
                        }
                    } else {
                        Text(L("This course has no published lessons yet."))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }.padding()
        }
        .navigationTitle(L("Course"))
        .task { await vm.load(courseId: courseId) }
    }
}
