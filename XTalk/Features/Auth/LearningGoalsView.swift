import SwiftUI

// MARK: - View model

@MainActor
final class LearningGoalsViewModel: ObservableObject {
    /// Daily study goal in minutes (server allows 5–600).
    @Published var dailyMinutes = 30
    @Published var isSaving = false
    @Published var errorMessage: String?
    @Published var finished = false

    func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            // Apply the daily goal to every language the user is learning.
            // A language with no server record yet simply skips the PATCH.
            let me: FlexibleList<UserLanguage> = try await APIClient.shared.request(.get, "users/me/languages")
            struct PatchLanguage: Encodable {
                var dailyMinutes: Int
            }
            for entry in me.results where entry.type == .LEARNING {
                try await APIClient.shared.requestVoid(
                    .patch, "users/me/languages/\(entry.languageCode)",
                    body: PatchLanguage(dailyMinutes: dailyMinutes)
                )
            }
            UserDefaults.standard.set(true, forKey: "onboarding_done")
            NotificationCenter.default.post(name: .xTalkOnboardingFinished, object: nil)
            finished = true
        } catch {
            errorMessage = userFacingError(error)
        }
    }
}

extension Notification.Name {
    /// Posted when onboarding finishes, so the app root can switch to home.
    static let xTalkOnboardingFinished = Notification.Name("XTalkOnboardingFinished")
}

// MARK: - View

/// Daily-minutes learning goal — the last onboarding step.
/// Mirrors Android LearningGoalsScreen.
struct LearningGoalsView: View {
    var onFinished: (() -> Void)? = nil

    @StateObject private var vm = LearningGoalsViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared

    private let presets = [10, 20, 30, 45, 60]

    var body: some View {
        let t = themeManager.theme
        VStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Set your daily goal"))
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(t.text)
                Text(L("How many minutes a day do you want to practise? You can change this later."))
                    .font(.system(size: 14))
                    .foregroundColor(t.textDim)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 24)

            VStack(spacing: 8) {
                Text("\(vm.dailyMinutes)")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundColor(t.primary)
                Text(L("minutes per day"))
                    .font(.system(size: 15))
                    .foregroundColor(t.textDim)
                Stepper("", value: $vm.dailyMinutes, in: 5...600, step: 5)
                    .labelsHidden()
                    .padding(.top, 8)
            }

            HStack(spacing: 10) {
                ForEach(presets, id: \.self) { minutes in
                    Button("\(minutes)") {
                        vm.dailyMinutes = minutes
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 56, height: 40)
                    .background(vm.dailyMinutes == minutes ? t.primary : t.surfaceHigh)
                    .foregroundColor(vm.dailyMinutes == minutes ? .white : t.text)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }

            if let error = vm.errorMessage {
                Text(error)
                    .font(.system(size: 13))
                    .foregroundColor(t.error)
            }

            Spacer()

            Button(action: { Task { await vm.save() } }) {
                HStack {
                    if vm.isSaving { ProgressView().tint(.white) }
                    Text(vm.finished ? L("You're all set!") : L("Start using X Talk"))
                        .font(.system(size: 16, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(t.primary)
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .disabled(vm.isSaving)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 32)
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Learning goals"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(vm.finished)
        .onChange(of: vm.finished) { _, finished in
            if finished { onFinished?() }
        }
    }
}
