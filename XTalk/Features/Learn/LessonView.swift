import SwiftUI

// MARK: - Lesson player / content
// GET courses/lessons/{id}; complete (with optional score) and bookmark via
// CoursesApi. Lesson content is server text — rendered as-is.

@MainActor
final class LessonViewModel: ObservableObject {
    @Published var lesson: Lesson?
    @Published var isLoading = false
    @Published var error: String?
    @Published var completed = false
    @Published var bookmarked = false
    @Published var message = ""

    func load(lessonId: String) async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            lesson = try await APIClient.shared.request(.get, "courses/lessons/\(lessonId)")
        } catch { self.error = error.localizedDescription }
    }

    func complete(lessonId: String) async {
        struct Body: Encodable { let score: Int? }
        do {
            try await APIClient.shared.requestVoid(.post, "courses/lessons/\(lessonId)/complete", body: Body(score: 100))
            completed = true
            message = L("Lesson complete! +15 XP")
            LearnProgressStore.shared.addXP(15, activity: "Completed a lesson")
            LearnProgressStore.shared.addMinutes(10, activity: "Lesson")
        } catch { self.error = error.localizedDescription }
    }

    func toggleBookmark(lessonId: String) async {
        do {
            try await APIClient.shared.requestVoid(.post, "courses/lessons/\(lessonId)/bookmark")
            bookmarked.toggle()
            message = bookmarked ? L("Bookmarked.") : L("Bookmark removed.")
        } catch { self.error = error.localizedDescription }
    }
}

struct LessonView: View {
    let lessonId: String
    @StateObject private var vm = LessonViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if vm.isLoading { ProgressView().frame(maxWidth: .infinity) }
                if let error = vm.error { Text(error).foregroundStyle(.red).font(.caption) }
                if let lesson = vm.lesson {
                    Text(displayText(lesson.title)).font(.title2).fontWeight(.bold)
                    HStack(spacing: 8) {
                        Text(displayText(lesson.kind)).font(.caption).fontWeight(.semibold)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(ThemeManager.shared.theme.primary.opacity(0.15)).clipShape(Capsule())
                        if displayInt(lesson.durationMin) > 0 {
                            Text(L("\(displayInt(lesson.durationMin)) min")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Text(displayText(lesson.content)).font(.body)
                    Button { SpeechHelper.shared.speak(displayText(lesson.content), lang: "en") } label: {
                        Label(L("Listen to this lesson"), systemImage: "speaker.wave.2.fill")
                    }.buttonStyle(.bordered)
                    HStack(spacing: 12) {
                        Button(vm.completed ? L("Completed ✓") : L("Mark complete")) {
                            Task { await vm.complete(lessonId: lessonId) }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(vm.completed)
                        Button(vm.bookmarked ? L("Bookmarked ✓") : L("Bookmark")) {
                            Task { await vm.toggleBookmark(lessonId: lessonId) }
                        }.buttonStyle(.bordered)
                    }
                    if !vm.message.isEmpty {
                        Text(vm.message).font(.subheadline).foregroundStyle(.green)
                    }
                    NavigationLink(L("Back to courses")) { CoursesView() }
                }
            }.padding()
        }
        .navigationTitle(L("Lesson"))
        .task { await vm.load(lessonId: lessonId) }
    }
}
