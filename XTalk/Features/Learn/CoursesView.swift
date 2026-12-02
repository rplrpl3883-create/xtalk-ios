import SwiftUI

// MARK: - Courses
// Course list (Browse / My courses) via CoursesApi. Mirrors Android
// CoursesScreen (Browse / My courses tabs).

@MainActor
final class CoursesViewModel: ObservableObject {
    @Published var courses: [Course] = []
    @Published var myCourses: [Course] = []
    @Published var isLoading = false
    @Published var error: String?

    func load() async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            let page: PageResponse<Course> = try await APIClient.shared.request(.get, "courses", query: ["page": "1", "limit": "30"])
            courses = page.results
            let mine: PageResponse<Course> = try await APIClient.shared.request(.get, "courses/me/enrollments")
            myCourses = mine.results
        } catch { self.error = error.localizedDescription }
    }
}

struct CoursesView: View {
    @StateObject private var vm = CoursesViewModel()
    @State private var tab = 0

    var body: some View {
        VStack {
            Picker(L("Courses"), selection: $tab) {
                Text(L("Browse")).tag(0)
                Text(L("My courses")).tag(1)
            }.pickerStyle(.segmented).padding(.horizontal)
            if vm.isLoading { ProgressView().padding() }
            if let error = vm.error {
                Text(error).foregroundStyle(.red).font(.caption).padding(.horizontal)
            }
            let list = tab == 0 ? vm.courses : vm.myCourses
            if list.isEmpty && !vm.isLoading {
                ContentUnavailableView(
                    tab == 0 ? L("No courses yet") : L("You are not enrolled in any course"),
                    systemImage: "graduationcap",
                    description: Text(tab == 0
                        ? L("Courses are published by the server. Check back soon.")
                        : L("Browse courses and enroll to see them here.")))
            } else {
                List(list, id: \.id) { course in
                    NavigationLink { CourseDetailView(courseId: displayText(course.id)) } label: {
                        CourseRow(course: course)
                    }
                }.listStyle(.plain)
            }
            Spacer()
        }
        .navigationTitle(L("Courses"))
        .task { await vm.load() }
        .refreshable { await vm.load() }
    }
}

struct CourseRow: View {
    let course: Course
    var body: some View {
        HStack(spacing: 12) {
            Text(displayText(course.coverEmoji).isEmpty ? "📚" : displayText(course.coverEmoji))
                .font(.largeTitle).frame(width: 52, height: 52)
                .background(ThemeManager.shared.theme.surfaceHigh).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(displayText(course.title)).fontWeight(.semibold).lineLimit(2)
                if !displayText(course.description).isEmpty {
                    Text(displayText(course.description)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                HStack(spacing: 8) {
                    Text(displayText(course.languageCode).uppercased()).font(.caption2).fontWeight(.bold)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(ThemeManager.shared.theme.primary.opacity(0.15)).clipShape(Capsule())
                    Text(displayText(course.level)).font(.caption).foregroundStyle(.secondary)
                    if !displayText(course.category).isEmpty {
                        Text(displayText(course.category)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }.padding(.vertical, 4)
    }
}
