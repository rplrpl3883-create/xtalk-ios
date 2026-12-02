import SwiftUI

// MARK: - App entry point
//
// Mirrors Android `MainActivity` + `XTalkApp`: splash (min 300 ms), session
// restore, push registration, deep-link room handling. Manual theme /
// language — the app never follows the iOS system appearance or locale.

@main
struct XTalkApp: App {
    @StateObject private var themeManager = ThemeManager.shared
    @StateObject private var languageManager = LanguageManager.shared
    @StateObject private var authService = AuthService.shared
    @StateObject private var router = NavigationRouter.shared
    @StateObject private var deepLinkStore = DeepLinkStore.shared

    @State private var splashDone = false

    var body: some Scene {
        WindowGroup {
            Group {
                if splashDone {
                    RootView()
                } else {
                    SplashView()
                }
            }
            .environmentObject(themeManager)
            .environmentObject(languageManager)
            .environmentObject(authService)
            .environmentObject(router)
            .environmentObject(deepLinkStore)
            .xtalkLayoutDirection()
            .preferredColorScheme(themeManager.isDark ? .dark : .light)
            .onAppear {
                Task {
                    let started = Date()
                    // Session restore is synchronous in `AuthService.init`
                    // (Keychain tokens) — nothing async to await here.
                    // Register for push: ask permission, then register with
                    // APNs; the token is sent to the server by PushService.
                    _ = await PushService.shared.requestAuthorization()
                    PushService.shared.registerForRemoteNotifications()
                    // Splash stays up at least 300 ms (Android SplashScreen).
                    let elapsed = Date().timeIntervalSince(started)
                    if elapsed < 0.3 {
                        try? await Task.sleep(nanoseconds: UInt64((0.3 - elapsed) * 1_000_000_000))
                    }
                    splashDone = true
                }
            }
            .onOpenURL { url in
                // xtalk://room/<roomId> — stored, consumed once home is reached.
                DeepLinkStore.shared.handle(url: url)
            }
        }
    }
}

// MARK: - Splash
//
// Animated logo (scale/spring + pulsing ring, purple→orange gradient),
// tagline "Connect . Learn . Belong", gold progress bar — mirroring Android
// `feature/onboarding/SplashScreen.kt`.

struct SplashView: View {
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var logoScale: CGFloat = 0.85
    @State private var ringOpacity: Double = 0.9

    var body: some View {
        ZStack {
            Color(hex: "#09090E").ignoresSafeArea()
            VStack(spacing: 20) {
                ZStack {
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [themeManager.theme.primary, Color(hex: "#FF7A45")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 3
                        )
                        .frame(width: 168, height: 168)
                        .opacity(ringOpacity)
                    XTalkLogoView(size: 120)
                        .scaleEffect(logoScale)
                }
                XTalkWordmark()
                Text("Connect . Learn . Belong")
                    .font(.system(size: themeManager.scaled(XFontSize.body), weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                // Gold progress bar.
                GeometryReader { proxy in
                    Theme.goldGradient
                        .frame(width: proxy.size.width * 0.6, height: 4)
                        .cornerRadius(2)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .frame(width: 220, height: 4)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) {
                logoScale = 1.0
            }
            withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                ringOpacity = 0.25
            }
        }
    }
}
