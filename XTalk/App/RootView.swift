import SwiftUI

// MARK: - Root view
//
// Session gate, mirroring Android `navigation/SessionViewModel.kt` +
// `XTalkNavHost`: Loading → LoggedOut → onboarding, LoggedIn → home.
// The gate is effectively token-only (the `onboardingDone` flag is read on
// Android but ignored). While the session is restoring, the splash/loading
// state is shown. Once logged in and the profile country is blank, the
// one-time `CountryPickerDialog` appears ("Pick the country you belong to.
// You can only do this once and cannot change it later.").

struct RootView: View {
    @ObservedObject private var authService = AuthService.shared
    @ObservedObject private var themeManager = ThemeManager.shared

    @State private var isRestoring = true
    @State private var showCountryPicker = false

    private static let countryPickerShownKey = "xtalk_country_picker_shown"

    var body: some View {
        ZStack {
            themeManager.theme.bg.ignoresSafeArea()
            Group {
                if isRestoring {
                    SplashView()
                } else if authService.isLoggedIn {
                NavigationStack(path: Binding(
                    get: { NavigationRouter.shared.path },
                    set: { NavigationRouter.shared.path = $0 }
                )) {
                    HomeShell()
                        .xtalkNavigationDestinations()
                }
            } else {
                OnboardingView()
            }
        }
        .task {
            // Session restore already happened synchronously in
            // `AuthService.init`; this just drops the loading state once the
            // view has appeared.
            isRestoring = false
            maybeShowCountryPicker()
        }
        .onChange(of: authService.isLoggedIn) { _, loggedIn in
            if loggedIn {
                maybeShowCountryPicker()
            }
        }
        .onChange(of: authService.currentUser?.country) { _, _ in
            maybeShowCountryPicker()
        }
        .sheet(isPresented: $showCountryPicker) {
            CountryPickerDialog(isPresented: $showCountryPicker)
        }
        }
    }

    private func maybeShowCountryPicker() {
        guard authService.isLoggedIn,
              !UserDefaults.standard.bool(forKey: Self.countryPickerShownKey),
              let country = authService.currentUser?.country,
              country.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }
        showCountryPicker = true
        UserDefaults.standard.set(true, forKey: Self.countryPickerShownKey)
    }
}
