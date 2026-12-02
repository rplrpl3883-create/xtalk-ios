import SwiftUI

// MARK: - Colour from hex
//
// Mirrors Android `Color(0xFF…)` literals. Accepts "#RRGGBB", "RRGGBB",
// "#AARRGGBB" and "#RGB".

extension Color {
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        // Expand short #RGB form.
        if value.count == 3 {
            value = value.map { "\($0)\($0)" }.joined()
        }
        var int: UInt64 = 0
        Scanner(string: value).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch value.count {
        case 8: // AARRGGBB
            a = (int >> 24) & 0xFF
            r = (int >> 16) & 0xFF
            g = (int >> 8) & 0xFF
            b = int & 0xFF
        default: // RRGGBB
            a = 0xFF
            r = (int >> 16) & 0xFF
            g = (int >> 8) & 0xFF
            b = int & 0xFF
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    /// White lerped toward `self` by `amount` (0 = white, 1 = self).
    /// Used for the light-variant surfaces, mirroring `XPalette.lightVariant()`.
    func lerpedFromWhite(_ amount: CGFloat) -> Color {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return Color(
            .sRGB,
            red: Double(1 + (r - 1) * amount),
            green: Double(1 + (g - 1) * amount),
            blue: Double(1 + (b - 1) * amount),
            opacity: Double(a)
        )
    }
}

// MARK: - Palettes
//
// Exact values from inventory §5.2 (`core/designsystem/Theme.kt`, `XPalettes`).
// Default palette is violet.

enum AppPalette: String, CaseIterable, Identifiable {
    case classic
    case violet
    case rose
    case ocean

    var id: String { rawValue }

    /// Display name, matching Android ("Classic" / "Purple" / "Rose" / "Ocean").
    var displayName: String {
        switch self {
        case .classic: return L("Classic")
        case .violet: return L("Purple")
        case .rose: return L("Rose")
        case .ocean: return L("Ocean")
        }
    }

    var bg: Color {
        switch self {
        case .classic: return Color(hex: "#09090E")
        case .violet: return Color(hex: "#0F0F13")
        case .rose: return Color(hex: "#0E060B")
        case .ocean: return Color(hex: "#050B14")
        }
    }

    var surface: Color {
        switch self {
        case .classic: return Color(hex: "#14141D")
        case .violet: return Color(hex: "#16161C")
        case .rose: return Color(hex: "#1C0F17")
        case .ocean: return Color(hex: "#0E1A2A")
        }
    }

    var surfaceHigh: Color {
        switch self {
        case .classic: return Color(hex: "#1E1E2B")
        case .violet: return Color(hex: "#211C30")
        case .rose: return Color(hex: "#2A1824")
        case .ocean: return Color(hex: "#162739")
        }
    }

    var cardIndigo: Color {
        switch self {
        case .classic: return Color(hex: "#1F2230")
        case .violet: return Color(hex: "#1A1940")
        case .rose: return Color(hex: "#3A1633")
        case .ocean: return Color(hex: "#0F2A47")
        }
    }

    var primary: Color {
        switch self {
        case .classic: return Color(hex: "#6F8CFF")
        case .violet: return Color(hex: "#7C4DFF")
        case .rose: return Color(hex: "#FF5CA8")
        case .ocean: return Color(hex: "#2E9BFF")
        }
    }

    var primaryDark: Color {
        switch self {
        case .classic: return Color(hex: "#2F3F8F")
        case .violet: return Color(hex: "#5E3BEE")
        case .rose: return Color(hex: "#8F1F5A")
        case .ocean: return Color(hex: "#14518F")
        }
    }

    var accent: Color {
        switch self {
        case .classic: return Color(hex: "#22D3B6")
        case .violet: return Color(hex: "#22D3B6")
        case .rose: return Color(hex: "#B794FF")
        case .ocean: return Color(hex: "#2EE6C5")
        }
    }

    var amber: Color {
        switch self {
        case .classic: return Color(hex: "#FFC145")
        case .violet: return Color(hex: "#F5B82E")
        case .rose: return Color(hex: "#FFD1A0")
        case .ocean: return Color(hex: "#FFD166")
        }
    }

    var coral: Color {
        switch self {
        case .classic: return Color(hex: "#FF5C7A")
        case .violet: return Color(hex: "#FF5C7A")
        case .rose: return Color(hex: "#FF8FB1")
        case .ocean: return Color(hex: "#FF6B8A")
        }
    }

    /// Voice-room colours. Deliberately NOT lightened in light mode
    /// (Android comment in `Theme.kt`: "Voice-room colours stay dark on purpose").
    var room: Color {
        switch self {
        case .classic: return Color(hex: "#232A3C")
        case .violet: return Color(hex: "#2A1B6B")
        case .rose: return Color(hex: "#55174A")
        case .ocean: return Color(hex: "#0C3566")
        }
    }

    var seat: Color {
        switch self {
        case .classic: return Color(hex: "#38425C")
        case .violet: return Color(hex: "#3C2A99")
        case .rose: return Color(hex: "#8A2B73")
        case .ocean: return Color(hex: "#1B5CA8")
        }
    }
}

// MARK: - Theme

/// Resolved colours for the selected palette + light/dark mode.
/// Mirrors `XTalkTheme` / `XPalette` in `Theme.kt`.
struct Theme {
    let palette: AppPalette
    let isDark: Bool

    // Fixed colours (same in both schemes).
    static let error = Color(hex: "#FF3B4E")
    static let success = Color(hex: "#4CCB6A")
    static let online = Color(hex: "#3DDC84")
    static let goldTextOnGradient = Color(hex: "#3A2200")

    /// Horizontal gold gradient #FFD15C → #F5B82E (a Brush on Android, not a flat colour).
    static var goldGradient: LinearGradient {
        LinearGradient(
            colors: [Color(hex: "#FFD15C"), Color(hex: "#F5B82E")],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    var bg: Color {
        isDark ? palette.bg : palette.primary.lerpedFromWhite(0.07)
    }

    var surface: Color {
        isDark ? palette.surface : .white
    }

    var surfaceHigh: Color {
        isDark ? palette.surfaceHigh : palette.primary.lerpedFromWhite(0.13)
    }

    var cardIndigo: Color {
        isDark ? palette.cardIndigo : palette.primary.lerpedFromWhite(0.20)
    }

    var primary: Color { palette.primary }
    var primaryDark: Color { palette.primaryDark }
    var accent: Color { palette.accent }
    var amber: Color { palette.amber }
    var coral: Color { palette.coral }

    /// Voice-room colours stay dark even in light mode.
    var room: Color { palette.room }
    var seat: Color { palette.seat }

    var text: Color {
        isDark ? .white : Color(hex: "#1E1236")
    }

    var textDim: Color {
        isDark ? Color(hex: "#9A9AB0") : Color(hex: "#6B6785")
    }

    var error: Color { Self.error }
    var success: Color { Self.success }
    var online: Color { Self.online }

    var goldGradient: LinearGradient { Self.goldGradient }

    /// Divider / hairline: translucent white on dark, translucent dark on light.
    var divider: Color {
        isDark ? Color.white.opacity(0.13) : Color.black.opacity(0.10)
    }

    /// Translucent overlay scrim.
    var scrim: Color { Color.black.opacity(0.6) }
}

// MARK: - Theme manager
//
// Manual dark/light toggle — the app does NOT follow the iOS system
// appearance automatically (Android has no `isSystemInDarkTheme()` logic).
// Default: violet + dark. Persisted in UserDefaults.

final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    static let paletteKey = "xtalk_theme_palette"
    static let lightKey = "xtalk_theme_light"
    static let fontScaleKey = "xtalk_theme_font_scale"

    @Published var palette: AppPalette {
        didSet { UserDefaults.standard.set(palette.rawValue, forKey: Self.paletteKey) }
    }

    @Published var isDark: Bool {
        didSet { UserDefaults.standard.set(!isDark, forKey: Self.lightKey) }
    }

    @Published var fontScale: CGFloat {
        didSet { UserDefaults.standard.set(Double(fontScale), forKey: Self.fontScaleKey) }
    }

    var theme: Theme { Theme(palette: palette, isDark: isDark) }

    private init() {
        let defaults = UserDefaults.standard
        let rawPalette = defaults.string(forKey: Self.paletteKey) ?? AppPalette.violet.rawValue
        self.palette = AppPalette(rawValue: rawPalette) ?? .violet
        // Android stores `light` (default false) → isDark is its inverse.
        if defaults.object(forKey: Self.lightKey) == nil {
            self.isDark = true
        } else {
            self.isDark = !defaults.bool(forKey: Self.lightKey)
        }
        let storedScale = defaults.double(forKey: Self.fontScaleKey)
        self.fontScale = storedScale > 0 ? CGFloat(storedScale) : 1.0
    }

    func setLight(_ light: Bool) {
        isDark = !light
    }

    /// Base size multiplied by the user's font scale
    /// (Android: `ThemeState.fontScale`, default 1.0).
    func scaled(_ base: CGFloat) -> CGFloat {
        base * fontScale
    }
}

// MARK: - Font sizes (system font only — San Francisco; no custom font)
//
// Canonical scale from `XDimens` in `Theme.kt`:
// title 18, body 14, caption 12, small 11.

enum XFontSize {
    static let title: CGFloat = 18
    static let body: CGFloat = 14
    static let caption: CGFloat = 12
    static let small: CGFloat = 11

    /// Extra sizes seen in the Android source, for screens that need them.
    static let largeTitle: CGFloat = 22
    static let headline: CGFloat = 20
    static let field: CGFloat = 16
    static let tiny: CGFloat = 10
    static let wordmark: CGFloat = 34
}

// MARK: - Shapes / spacing (`XDimens`, `Theme.kt`)

enum XDimens {
    static let cardRadius: CGFloat = 16
    static let smallRadius: CGFloat = 10
    static let pillRadius: CGFloat = 50
    static let fieldHeight: CGFloat = 56
    static let screenPadding: CGFloat = 16
    static let sectionGap: CGFloat = 12
    static let itemGap: CGFloat = 8
    static let iconButton: CGFloat = 40
    static let roomToolButton: CGFloat = 48
    static let seat: CGFloat = 68
}

// MARK: - Room themes
//
// Vertical gradients from `feature/voice/RoomThemes.kt`.
// Unknown ids fall back to beach (the first entry), matching Android.

enum RoomTheme: String, CaseIterable, Identifiable {
    case beach
    case forest
    case standard = "default"
    case sunset
    case ocean
    case night
    case rose
    case gold
    case aurora

    var id: String { rawValue }

    /// Server / stored theme id. `photo_forest` is the photo-backed id for forest.
    var themeId: String {
        switch self {
        case .beach: return "photo_beach"
        case .forest: return "forest"
        case .standard: return "default"
        case .sunset: return "sunset"
        case .ocean: return "ocean"
        case .night: return "night"
        case .rose: return "rose"
        case .gold: return "gold"
        case .aurora: return "aurora"
        }
    }

    init(themeId: String) {
        switch themeId {
        case "photo_beach", "beach": self = .beach
        case "photo_forest", "forest": self = .forest
        case "default": self = .standard
        case "sunset": self = .sunset
        case "ocean": self = .ocean
        case "night": self = .night
        case "rose": self = .rose
        case "gold": self = .gold
        case "aurora": self = .aurora
        default: self = .beach
        }
    }

    var topColor: Color {
        switch self {
        case .beach: return Color(hex: "#7A1F44")
        case .forest: return Color(hex: "#0F3D2E")
        case .standard: return Color(hex: "#1B1530")
        case .sunset: return Color(hex: "#7A1F44")
        case .ocean: return Color(hex: "#0B3C5D")
        case .night: return Color(hex: "#05060F")
        case .rose: return Color(hex: "#6B2150")
        case .gold: return Color(hex: "#3A2A06")
        case .aurora: return Color(hex: "#1B1B52")
        }
    }

    var bottomColor: Color {
        switch self {
        case .beach: return Color(hex: "#E2703A")
        case .forest: return Color(hex: "#3C8D5A")
        case .standard: return Color(hex: "#241B45")
        case .sunset: return Color(hex: "#E2703A")
        case .ocean: return Color(hex: "#1F8A9E")
        case .night: return Color(hex: "#1C2347")
        case .rose: return Color(hex: "#D9648F")
        case .gold: return Color(hex: "#C79A2B")
        case .aurora: return Color(hex: "#2BB59A")
        }
    }

    var gradient: LinearGradient {
        LinearGradient(
            colors: [topColor, bottomColor],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var label: String {
        switch self {
        case .beach: return L("Beach")
        case .forest: return L("Forest")
        case .standard: return L("Default")
        case .sunset: return L("Sunset")
        case .ocean: return L("Ocean")
        case .night: return L("Night")
        case .rose: return L("Rose")
        case .gold: return L("Gold")
        case .aurora: return L("Aurora")
        }
    }
}
