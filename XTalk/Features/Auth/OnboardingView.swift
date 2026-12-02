import SwiftUI

// MARK: - View model

@MainActor
final class OnboardingViewModel: ObservableObject {
    /// In-app language choice, persisted like Android's `app_lang` pref.
    /// "" means follow the system language.
    @Published var appLanguage: String = UserDefaults.standard.string(forKey: "app_lang") ?? "" {
        didSet {
            UserDefaults.standard.set(appLanguage, forKey: "app_lang")
        }
    }

    /// Languages offered in the switcher. Arabic is the only full
    /// translation; the rest fall back to English text (as on Android).
    var offeredLanguages: [(code: String, label: String)] {
        [
            ("", L("System default")),
            ("en", "English"),
            ("ar", "العربية"),
            ("es", "Español"),
            ("fr", "Français"),
            ("de", "Deutsch"),
            ("tr", "Türkçe"),
            ("ru", "Русский"),
            ("ja", "日本語"),
            ("ko", "한국어"),
            ("zh", "中文"),
            ("hi", "हिन्दी"),
            ("pt", "Português"),
            ("it", "Italiano"),
            ("id", "Bahasa Indonesia"),
            ("vi", "Tiếng Việt"),
        ]
    }
}

// MARK: - View

/// First screen for a logged-out user: Create account / I have an account /
/// demo chat, plus the in-app language switcher. Owns the NavigationStack
/// for the whole auth flow. Mirrors Android OnboardingScreen.
struct OnboardingView: View {
    @StateObject private var vm = OnboardingViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var showLanguagePicker = false

    var body: some View {
        let t = themeManager.theme
        NavigationStack {
            VStack(spacing: 0) {
                Spacer()

                // Code-drawn logo mark: speech bubble with the four-colour X,
                // mirroring Android's XTalkLogo (no bitmap asset exists).
                ZStack {
                    RoundedRectangle(cornerRadius: 28)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.17, green: 0.14, blue: 0.41), Color(red: 0.08, green: 0.07, blue: 0.18)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 120, height: 120)
                    XMarkView(size: 64)
                }
                .padding(.bottom, 16)

                Text("X Talk")
                    .font(.system(size: 34, weight: .heavy))
                    .foregroundColor(.white)
                Text(L("Connect . Learn . Belong"))
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(t.textDim)
                    .padding(.top, 4)

                Spacer()

                VStack(spacing: 12) {
                    NavigationLink {
                        RegisterView()
                    } label: {
                        Text(L("Create account"))
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(t.primary)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    NavigationLink {
                        LoginView()
                    } label: {
                        Text(L("I have an account"))
                            .font(.system(size: 16, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(t.surfaceHigh)
                            .foregroundColor(t.text)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    NavigationLink {
                        DemoChatView(partnerId: "demo-sofia")
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "bubble.left.and.bubble.right")
                            Text(L("Try a demo chat first"))
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundColor(t.accent)
                        .padding(.vertical, 8)
                    }
                }
                .padding(.horizontal, 20)

                Button(action: { showLanguagePicker = true }) {
                    HStack(spacing: 6) {
                        Image(systemName: "globe")
                        Text(languageLabel(for: vm.appLanguage))
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 11))
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(t.textDim)
                    .padding(.vertical, 16)
                }
                .sheet(isPresented: $showLanguagePicker) {
                    languageSheet
                }
            }
            .background(t.bg.ignoresSafeArea())
        }
    }

    private func languageLabel(for code: String) -> String {
        vm.offeredLanguages.first { $0.code == code }?.label ?? L("System default")
    }

    private var languageSheet: some View {
        let t = themeManager.theme
        return NavigationStack {
            List(vm.offeredLanguages, id: \.code) { lang in
                Button(action: {
                    vm.appLanguage = lang.code
                    showLanguagePicker = false
                }) {
                    HStack {
                        Text(lang.label).foregroundColor(t.text)
                        Spacer()
                        if vm.appLanguage == lang.code {
                            Image(systemName: "checkmark").foregroundColor(t.primary)
                        }
                    }
                }
            }
            .navigationTitle(L("App language"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { showLanguagePicker = false }
                }
            }
        }
    }
}

/// The four-stroke X mark from the X Talk logo (teal / amber / coral /
/// violet), drawn in code.
struct XMarkView: View {
    var size: CGFloat

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let cx = w / 2
            let cy = h / 2
            let arm = min(w, h) * 0.30
            let stroke: CGFloat = min(w, h) * 0.11
            let colors: [Color] = [
                Color(red: 0.13, green: 0.83, blue: 0.71), // teal
                Color(red: 1.0, green: 0.76, blue: 0.27),  // amber
                Color(red: 1.0, green: 0.36, blue: 0.48),  // coral
                Color(red: 0.48, green: 0.36, blue: 1.0),  // violet
            ]
            let starts = [
                CGPoint(x: cx - arm, y: cy - arm),
                CGPoint(x: cx + arm, y: cy - arm),
                CGPoint(x: cx + arm, y: cy + arm),
                CGPoint(x: cx - arm, y: cy + arm),
            ]
            for (index, start) in starts.enumerated() {
                var path = Path()
                path.move(to: start)
                path.addLine(to: CGPoint(x: cx, y: cy))
                context.stroke(path, with: .color(colors[index]), style: StrokeStyle(lineWidth: stroke, lineCap: .round))
            }
            let dot = Path(ellipseIn: CGRect(x: cx - stroke * 0.35, y: cy - stroke * 0.35, width: stroke * 0.7, height: stroke * 0.7))
            context.fill(dot, with: .color(.white))
        }
        .frame(width: size, height: size)
    }
}
