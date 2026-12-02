import SwiftUI

// MARK: - Learn Hub
// Mirrors Android LearnHubScreen: searchable grid of ~40 learning tools,
// AI Tutor dialog, AI Voice entry, and sub-screens switched by a `sub`
// string state (same keys as Android inventory §4.3).

struct LearnHubView: View {
    @ObservedObject private var progress = LearnProgressStore.shared
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var query = ""
    @State private var selectedSub: String?
    @State private var showTutor = false
    @State private var serverProgress: ProgressSummary?
    @State private var error: String?

    private var filteredTools: [LearnToolDefinition] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return LearnHubTools.all }
        return LearnHubTools.all.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    searchField
                    aiRow
                    toolsGrid
                    coursesRow
                }.padding(.vertical)
            }
            .background(themeManager.theme.bg)
            .navigationTitle(L("Learn"))
            .navigationDestination(item: $selectedSub) { sub in
                learnToolView(for: sub)
                    .navigationTitle(LearnHubTools.title(for: sub))
            }
            .sheet(isPresented: $showTutor) { AiTutorSheet() }
            .task { await loadServerProgress() }
            .refreshable { await loadServerProgress() }
        }
    }

    // MARK: - Header: XP / level / streak / daily goal
    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 16) {
                VStack(alignment: .leading) {
                    Text(L("Level \(progress.level)")).font(.title2).fontWeight(.bold)
                    Text(L("\(progress.xpTotal) XP total")).font(.caption).foregroundStyle(themeManager.theme.textDim)
                }
                Spacer()
                Label(L("\(progress.streakDays) day streak"), systemImage: "flame.fill")
                    .foregroundStyle(.orange).fontWeight(.semibold)
            }
            ProgressView(value: Double(progress.xpIntoLevel), total: 100)
                .tint(themeManager.theme.amber)
            HStack {
                Text(L("Daily goal: \(progress.minutesToday) / \(progress.dailyGoalMinutes) min"))
                    .font(.caption).foregroundStyle(themeManager.theme.textDim)
                Spacer()
                if let server = serverProgress {
                    Text(L("Server: Lv \(displayInt(server.level)) • \(displayInt(server.streakDays)) day streak"))
                        .font(.caption).foregroundStyle(themeManager.theme.textDim)
                }
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
        .padding()
        .background(themeManager.theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    private var searchField: some View {
        TextField(L("Search learning tools…"), text: $query)
            .textFieldStyle(.roundedBorder)
            .padding(.horizontal)
    }

    private var aiRow: some View {
        HStack(spacing: 12) {
            NavigationLink { AiVoiceView() } label: {
                Label(L("AI Voice"), systemImage: "mic.fill")
                    .fontWeight(.semibold).frame(maxWidth: .infinity).padding()
                    .background(themeManager.theme.primary).foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            Button { showTutor = true } label: {
                Label(L("AI Tutor"), systemImage: "bubble.left.and.text.bubble.right.fill")
                    .fontWeight(.semibold).frame(maxWidth: .infinity).padding()
                    .background(themeManager.theme.surface).foregroundStyle(themeManager.theme.text)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }.padding(.horizontal)
    }

    private var toolsGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12) {
            ForEach(filteredTools) { tool in
                Button { selectedSub = tool.id } label: {
                    VStack(spacing: 8) {
                        Image(systemName: tool.icon).font(.title2).foregroundStyle(tool.tint)
                        Text(tool.title).font(.caption).fontWeight(.medium)
                            .foregroundStyle(themeManager.theme.text)
                            .multilineTextAlignment(.center).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 88)
                    .background(themeManager.theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal)
    }

    private var coursesRow: some View {
        VStack(spacing: 12) {
            NavigationLink { CoursesView() } label: {
                LearnHubRow(icon: "graduationcap.fill", title: L("Courses"), subtitle: L("Structured lessons"))
            }
            NavigationLink { TeachersView() } label: {
                LearnHubRow(icon: "person.2.fill", title: L("Teachers"), subtitle: L("Book a 1:1 lesson"))
            }
            NavigationLink { VocabularyView() } label: {
                LearnHubRow(icon: "textformat.abc", title: L("Vocabulary"), subtitle: L("Your words, collections and quizzes"))
            }
            NavigationLink { ProgressView() } label: {
                LearnHubRow(icon: "chart.line.uptrend.xyaxis", title: L("My Progress"), subtitle: L("Today and all time"))
            }
            NavigationLink { PracticeHubView() } label: {
                LearnHubRow(icon: "mic.badge.plus", title: L("Practice Speaking"), subtitle: L("Words, AI voice talk and AI chats in one place"))
            }
        }.padding(.horizontal)
    }

    private func loadServerProgress() async {
        do {
            serverProgress = try await APIClient.shared.request(.get, "progress/me")
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct LearnHubRow: View {
    let icon: String
    let title: String
    let subtitle: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(ThemeManager.shared.theme.primary)
                .frame(width: 40, height: 40).background(ThemeManager.shared.theme.surfaceHigh).clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold).foregroundStyle(ThemeManager.shared.theme.text)
                Text(subtitle).font(.caption).foregroundStyle(ThemeManager.shared.theme.textDim)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(ThemeManager.shared.theme.textDim)
        }
        .padding().background(ThemeManager.shared.theme.surface).clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - AI Tutor dialog (server AI; falls back to an honest message)

struct AiTutorSheet: View {
    @State private var history: [(role: String, text: String)] = []
    @State private var input = ""
    @State private var lang = "en"
    @State private var isLoading = false
    @State private var error: String?
    @State private var aiEnabled: Bool?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack {
                Picker(L("Language"), selection: $lang) {
                    ForEach([("en", "English"), ("ar", "العربية")], id: \.0) { Text($0.1).tag($0.0) }
                }.pickerStyle(.segmented).padding(.horizontal)
                if aiEnabled == false {
                    ContentUnavailableView(L("AI is not available"), systemImage: "brain",
                        description: Text(L("The AI tutor is not configured on the server right now. Try the on-device tools in the Learn hub instead.")))
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(history.indices, id: \.self) { i in
                                HStack {
                                    if history[i].role == "user" { Spacer() }
                                    Text(history[i].text).padding(10)
                                        .background(history[i].role == "user" ? ThemeManager.shared.theme.primary : ThemeManager.shared.theme.surface)
                                        .foregroundStyle(history[i].role == "user" ? .white : ThemeManager.shared.theme.text)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                    if history[i].role != "user" { Spacer() }
                                }
                            }
                        }.padding()
                    }
                }
                HStack {
                    TextField(L("Ask the tutor…"), text: $input)
                        .textFieldStyle(.roundedBorder)
                    Button(L("Send")) { Task { await ask() } }
                        .buttonStyle(.borderedProminent)
                        .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || isLoading)
                }.padding()
            }
            .navigationTitle(L("AI Tutor"))
            .toolbar { Button(L("Close")) { dismiss() } }
            .task { await checkStatus() }
        }
    }

    private func checkStatus() async {
        do {
            let status = try await AIService.status()
            aiEnabled = status.enabled
        } catch { aiEnabled = nil }
    }

    private func ask() async {
        let text = input.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        input = ""
        history.append((role: "user", text: text))
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            let reply = try await AIService.tutor(
                history: history.map { AITutorMessage(role: AITutorRole(rawValue: $0.role) ?? .user, text: $0.text) },
                language: lang, level: "B1", explainIn: lang)
            history.append((role: "model", text: reply))
            LearnProgressStore.shared.addXP(3, activity: "AI tutor chat")
        } catch { self.error = error.localizedDescription }
    }
}

// NOTE: `ProgressSummary` / `ProgressAchievement` are the shared models in
// Models/LearnModels.swift (`GET /progress/me`).
