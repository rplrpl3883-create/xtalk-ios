import Foundation
import SwiftUI

// MARK: - Localised strings
//
// Android equivalent: `tr("English source")` (`core/common/Tr.kt` + `TrAr.kt`).
// English source strings ARE the keys, so `L("Save")` returns "Save" in
// English and the Arabic translation when the app language is Arabic.
// Only Arabic has a full translation table (ar.lproj/Localizable.strings);
// every other language falls back to the English key, exactly like Android.

/// Localised string for an English source key.
func L(_ key: String) -> String {
    LanguageManager.shared.string(for: key)
}

// MARK: - Language manager

/// In-app language choice, mirroring Android `AppLocale`:
/// persisted in UserDefaults under "app_lang" (Android: `xtalk_prefs` →
/// `app_lang`, "" = unset). The choice is independent of the iOS system
/// locale. Only "ar" has full translations; all other codes fall back to
/// English strings.
final class LanguageManager: ObservableObject {
    static let shared = LanguageManager()

    static let languageKey = "app_lang"

    /// BCP-47 / ISO 639-1 code, e.g. "ar" or "en".
    @Published var appLanguage: String {
        didSet {
            UserDefaults.standard.set(appLanguage, forKey: Self.languageKey)
            rebuildBundle()
        }
    }

    /// RTL layout applies when the app language is Arabic.
    /// (Android sets layout direction from the locale; only `ar` is
    /// translated here, so only `ar` flips the layout.)
    var isRTL: Bool { appLanguage == "ar" }

    private var arBundle: Bundle?

    private init() {
        let stored = UserDefaults.standard.string(forKey: Self.languageKey) ?? ""
        // "" (unset) follows the device: Arabic device → Arabic, else English.
        if stored.isEmpty {
            let devicePrefersArabic = Locale.preferredLanguages.first?
                .lowercased().hasPrefix("ar") ?? false
            self.appLanguage = devicePrefersArabic ? "ar" : "en"
        } else {
            self.appLanguage = stored
        }
        rebuildBundle()
    }

    func string(for key: String) -> String {
        guard appLanguage == "ar", let bundle = arBundle else {
            return key
        }
        return NSLocalizedString(key, tableName: nil, bundle: bundle, value: key, comment: "")
    }

    private func rebuildBundle() {
        guard appLanguage == "ar" else {
            arBundle = nil
            return
        }
        if let path = Bundle.main.path(forResource: "ar", ofType: "lproj") {
            arBundle = Bundle(path: path)
        } else {
            arBundle = nil
        }
    }

    /// Human-readable name of the current language.
    var currentLanguageName: String {
        Self.allLanguages.first(where: { $0.code == appLanguage })?.nativeName ?? appLanguage
    }
}

// MARK: - One language in the picker

struct AppLanguage: Identifiable, Hashable {
    let code: String
    let nativeName: String

    var id: String { code }

    /// True only for Arabic — the only language with a full translation.
    var isFullyTranslated: Bool { code == "ar" }
}

extension LanguageManager {
    /// The full in-app language picker, copied verbatim from Android
    /// `AppLocale.all` (`core/common/AppLocale.kt`). Only Arabic has a full
    /// translation; every other language falls back to English text.
    /// NOTE: the inventory says 91, but the v160 source file lists 87 —
    /// these 87 are exactly what the source contains.
    static let allLanguages: [AppLanguage] = [
        AppLanguage(code: "en", nativeName: "English"),
        AppLanguage(code: "ar", nativeName: "العربية"),
        AppLanguage(code: "es", nativeName: "Español"),
        AppLanguage(code: "fr", nativeName: "Français"),
        AppLanguage(code: "de", nativeName: "Deutsch"),
        AppLanguage(code: "it", nativeName: "Italiano"),
        AppLanguage(code: "pt", nativeName: "Português"),
        AppLanguage(code: "ru", nativeName: "Русский"),
        AppLanguage(code: "tr", nativeName: "Türkçe"),
        AppLanguage(code: "zh", nativeName: "中文"),
        AppLanguage(code: "ja", nativeName: "日本語"),
        AppLanguage(code: "ko", nativeName: "한국어"),
        AppLanguage(code: "hi", nativeName: "हिन्दी"),
        AppLanguage(code: "id", nativeName: "Bahasa Indonesia"),
        AppLanguage(code: "fa", nativeName: "فارسی"),
        AppLanguage(code: "ur", nativeName: "اردو"),
        AppLanguage(code: "bn", nativeName: "বাংলা"),
        AppLanguage(code: "th", nativeName: "ไทย"),
        AppLanguage(code: "vi", nativeName: "Tiếng Việt"),
        AppLanguage(code: "ms", nativeName: "Bahasa Melayu"),
        AppLanguage(code: "nl", nativeName: "Nederlands"),
        AppLanguage(code: "pl", nativeName: "Polski"),
        AppLanguage(code: "uk", nativeName: "Українська"),
        AppLanguage(code: "ro", nativeName: "Română"),
        AppLanguage(code: "el", nativeName: "Ελληνικά"),
        AppLanguage(code: "he", nativeName: "עברית"),
        AppLanguage(code: "sv", nativeName: "Svenska"),
        AppLanguage(code: "da", nativeName: "Dansk"),
        AppLanguage(code: "no", nativeName: "Norsk"),
        AppLanguage(code: "fi", nativeName: "Suomi"),
        AppLanguage(code: "cs", nativeName: "Čeština"),
        AppLanguage(code: "sk", nativeName: "Slovenčina"),
        AppLanguage(code: "hu", nativeName: "Magyar"),
        AppLanguage(code: "bg", nativeName: "Български"),
        AppLanguage(code: "sr", nativeName: "Српски"),
        AppLanguage(code: "hr", nativeName: "Hrvatski"),
        AppLanguage(code: "sl", nativeName: "Slovenščina"),
        AppLanguage(code: "lt", nativeName: "Lietuvių"),
        AppLanguage(code: "lv", nativeName: "Latviešu"),
        AppLanguage(code: "et", nativeName: "Eesti"),
        AppLanguage(code: "ca", nativeName: "Català"),
        AppLanguage(code: "gl", nativeName: "Galego"),
        AppLanguage(code: "eu", nativeName: "Euskara"),
        AppLanguage(code: "is", nativeName: "Íslenska"),
        AppLanguage(code: "ga", nativeName: "Gaeilge"),
        AppLanguage(code: "cy", nativeName: "Cymraeg"),
        AppLanguage(code: "sq", nativeName: "Shqip"),
        AppLanguage(code: "mk", nativeName: "Македонски"),
        AppLanguage(code: "bs", nativeName: "Bosanski"),
        AppLanguage(code: "be", nativeName: "Беларуская"),
        AppLanguage(code: "ka", nativeName: "ქართული"),
        AppLanguage(code: "hy", nativeName: "Հայերեն"),
        AppLanguage(code: "az", nativeName: "Azərbaycanca"),
        AppLanguage(code: "kk", nativeName: "Қазақша"),
        AppLanguage(code: "uz", nativeName: "Oʻzbekcha"),
        AppLanguage(code: "ky", nativeName: "Кыргызча"),
        AppLanguage(code: "tg", nativeName: "Тоҷикӣ"),
        AppLanguage(code: "mn", nativeName: "Монгол"),
        AppLanguage(code: "ps", nativeName: "پښتو"),
        AppLanguage(code: "ku", nativeName: "Kurdî"),
        AppLanguage(code: "ta", nativeName: "தமிழ்"),
        AppLanguage(code: "te", nativeName: "తెలుగు"),
        AppLanguage(code: "ml", nativeName: "മലയാളം"),
        AppLanguage(code: "kn", nativeName: "ಕನ್ನಡ"),
        AppLanguage(code: "mr", nativeName: "मराठी"),
        AppLanguage(code: "gu", nativeName: "ગુજરાતી"),
        AppLanguage(code: "pa", nativeName: "ਪੰਜਾਬੀ"),
        AppLanguage(code: "ne", nativeName: "नेपाली"),
        AppLanguage(code: "si", nativeName: "සිංහල"),
        AppLanguage(code: "my", nativeName: "မြန်မာ"),
        AppLanguage(code: "km", nativeName: "ខ្មែរ"),
        AppLanguage(code: "lo", nativeName: "ລາວ"),
        AppLanguage(code: "fil", nativeName: "Filipino"),
        AppLanguage(code: "sw", nativeName: "Kiswahili"),
        AppLanguage(code: "am", nativeName: "አማርኛ"),
        AppLanguage(code: "ha", nativeName: "Hausa"),
        AppLanguage(code: "yo", nativeName: "Yorùbá"),
        AppLanguage(code: "ig", nativeName: "Igbo"),
        AppLanguage(code: "zu", nativeName: "isiZulu"),
        AppLanguage(code: "xh", nativeName: "isiXhosa"),
        AppLanguage(code: "af", nativeName: "Afrikaans"),
        AppLanguage(code: "so", nativeName: "Soomaali"),
        AppLanguage(code: "mg", nativeName: "Malagasy"),
        AppLanguage(code: "mt", nativeName: "Malti"),
        AppLanguage(code: "lb", nativeName: "Lëtzebuergesch"),
        AppLanguage(code: "la", nativeName: "Latina"),
        AppLanguage(code: "eo", nativeName: "Esperanto"),    ]
}

// MARK: - RTL environment

extension View {
    /// Applies the app's layout direction at the root: RTL when the app
    /// language is Arabic, LTR otherwise. Apply once, above everything.
    func xtalkLayoutDirection() -> some View {
        self.environment(
            \.layoutDirection,
            LanguageManager.shared.isRTL ? .rightToLeft : .leftToRight
        )
    }
}
