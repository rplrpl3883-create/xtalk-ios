import SwiftUI

// MARK: - View model

@MainActor
final class LanguageSelectionViewModel: ObservableObject {
    @Published var languages: [LanguageItem] = []
    @Published var isLoading = false
    @Published var isSaving = false
    @Published var errorMessage: String?
    @Published var saved = false

    @Published var nativeCode: String?
    @Published var learning: [String: String] = [:] // code -> proficiency
    @Published var searchQuery = ""

    var filteredLanguages: [LanguageItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return languages }
        return languages.filter {
            ($0.name ?? "").lowercased().contains(q)
                || ($0.nativeName ?? "").lowercased().contains(q)
                || $0.code.lowercased().contains(q)
        }
    }

    var canSave: Bool {
        nativeCode != nil && !learning.isEmpty && !isSaving
    }

    func load() async {
        guard languages.isEmpty else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            languages = try await APIClient.shared.request(.get, "languages")
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func toggleLearning(_ code: String) {
        if learning[code] != nil {
            learning.removeValue(forKey: code)
        } else {
            learning[code] = "BEGINNER"
        }
    }

    func save() async {
        guard let native = nativeCode else {
            errorMessage = L("Choose your native language first.")
            return
        }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            struct AddLanguage: Encodable {
                var code: String
                var type: String
                var proficiency: String
            }
            try await APIClient.shared.requestVoid(
                .post, "users/me/languages",
                body: AddLanguage(code: native, type: "NATIVE", proficiency: "FLUENT")
            )
            for (code, proficiency) in learning {
                try await APIClient.shared.requestVoid(
                    .post, "users/me/languages",
                    body: AddLanguage(code: code, type: "LEARNING", proficiency: proficiency)
                )
            }
            saved = true
        } catch {
            errorMessage = userFacingError(error)
        }
    }
}

// MARK: - View

/// Pick a native language and the languages to learn (with a proficiency
/// per language). Loads the real list from GET languages.
/// Mirrors Android LanguageSelectionScreen.
struct LanguageSelectionView: View {
    @StateObject private var vm = LanguageSelectionViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared

    private let proficiencies = ["BEGINNER", "INTERMEDIATE", "ADVANCED", "FLUENT"]

    var body: some View {
        let t = themeManager.theme
        VStack(spacing: 0) {
            if vm.isLoading && vm.languages.isEmpty {
                Spacer()
                ProgressView(L("Loading languages…"))
                    .foregroundColor(t.textDim)
                Spacer()
            } else if let error = vm.errorMessage, vm.languages.isEmpty {
                Spacer()
                VStack(spacing: 12) {
                    Text(error)
                        .font(.system(size: 14))
                        .foregroundColor(t.error)
                        .multilineTextAlignment(.center)
                    Button(L("Retry")) { Task { await vm.load() } }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(t.primary)
                }
                .padding(20)
                Spacer()
            } else {
                List {
                    Section(L("Your native language")) {
                        ForEach(vm.filteredLanguages) { language in
                            languageRow(language, selected: vm.nativeCode == language.code) {
                                vm.nativeCode = language.code
                                // A language cannot be both native and learning.
                                vm.learning.removeValue(forKey: language.code)
                            }
                        }
                    }

                    Section(L("Languages you want to learn")) {
                        ForEach(vm.filteredLanguages) { language in
                            let isLearning = vm.learning[language.code] != nil
                            VStack(alignment: .leading, spacing: 8) {
                                languageRow(language, selected: isLearning) {
                                    vm.toggleLearning(language.code)
                                }
                                if isLearning {
                                    Picker(L("Level"), selection: Binding(
                                        get: { vm.learning[language.code] ?? "BEGINNER" },
                                        set: { vm.learning[language.code] = $0 }
                                    )) {
                                        ForEach(proficiencies, id: \.self) { level in
                                            Text(proficiencyLabel(level)).tag(level)
                                        }
                                    }
                                    .pickerStyle(.segmented)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                .searchable(text: $vm.searchQuery, prompt: L("Search languages"))
                .scrollContentBackground(.hidden)
                .background(t.bg)
            }

            VStack(spacing: 8) {
                if let error = vm.errorMessage, !vm.languages.isEmpty {
                    Text(error)
                        .font(.system(size: 13))
                        .foregroundColor(t.error)
                }
                Button(action: { Task { await vm.save() } }) {
                    HStack {
                        if vm.isSaving { ProgressView().tint(.white) }
                        Text(L("Continue"))
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(vm.canSave ? t.primary : t.surfaceHigh)
                    .foregroundColor(vm.canSave ? .white : t.textDim)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(!vm.canSave)
            }
            .padding(20)
            .background(t.bg)
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Your languages"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.load() }
        .navigationDestination(isPresented: $vm.saved) {
            LearningGoalsView()
        }
    }

    private func proficiencyLabel(_ level: String) -> String {
        switch level {
        case "BEGINNER": return L("Beginner")
        case "INTERMEDIATE": return L("Intermediate")
        case "ADVANCED": return L("Advanced")
        case "FLUENT": return L("Fluent")
        default: return level
        }
    }

    private func languageRow(_ language: LanguageItem, selected: Bool, action: @escaping () -> Void) -> some View {
        let t = themeManager.theme
        return Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.name ?? language.code)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(t.text)
                    Text(language.nativeName ?? "")
                        .font(.system(size: 13))
                        .foregroundColor(t.textDim)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(t.primary)
                        .font(.system(size: 20))
                } else {
                    Image(systemName: "circle")
                        .foregroundColor(t.textDim)
                        .font(.system(size: 20))
                }
            }
        }
        .buttonStyle(.plain)
    }
}
