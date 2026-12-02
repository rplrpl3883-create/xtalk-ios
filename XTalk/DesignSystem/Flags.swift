import Foundation

// MARK: - Flags
//
// Mirrors Android `feature/common/LanguageFlags.kt` / `Brand.kt` flag helpers.
// Flags are emoji regional-indicator pairs, computed — no image assets.

// Regional indicator base: 🇦 is U+1F1E6.
private let regionalIndicatorBase: UInt32 = 0x1F1E6

/// Flag emoji for an ISO 3166-1 alpha-2 country code ("EG" → 🇪🇬).
/// Returns "" for anything that is not exactly two ASCII letters.
func flagEmoji(countryCode: String) -> String {
    let code = countryCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    guard code.count == 2, code.unicodeScalars.allSatisfy({ $0.value >= 65 && $0.value <= 90 }) else {
        return ""
    }
    var flag = ""
    for scalar in code.unicodeScalars {
        let indicator = regionalIndicatorBase + (scalar.value - 65)
        if let indicatorScalar = UnicodeScalar(indicator) {
            flag.unicodeScalars.append(indicatorScalar)
        }
    }
    return flag
}

/// Flag emoji for an ISO 639-1 language code ("ar" → 🇸🇦, "en" → 🇬🇧).
/// Falls back to the globe for languages without a conventional flag mapping.
func languageFlag(languageCode: String) -> String {
    let code = languageCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if let country = languageFlagCountries[code] {
        return flagEmoji(countryCode: country)
    }
    return "🌐"
}

/// The conventional country behind each common language, matching the
/// language list in `LanguageManager.allLanguages` (from Android `AppLocale.all`).
let languageFlagCountries: [String: String] = [
    "en": "GB",
    "ar": "SA",
    "es": "ES",
    "fr": "FR",
    "de": "DE",
    "it": "IT",
    "pt": "PT",
    "ru": "RU",
    "tr": "TR",
    "zh": "CN",
    "ja": "JP",
    "ko": "KR",
    "hi": "IN",
    "id": "ID",
    "fa": "IR",
    "ur": "PK",
    "bn": "BD",
    "th": "TH",
    "vi": "VN",
    "ms": "MY",
    "nl": "NL",
    "pl": "PL",
    "uk": "UA",
    "ro": "RO",
    "el": "GR",
    "he": "IL",
    "sv": "SE",
    "da": "DK",
    "no": "NO",
    "fi": "FI",
    "cs": "CZ",
    "sk": "SK",
    "hu": "HU",
    "bg": "BG",
    "sr": "RS",
    "hr": "HR",
    "sl": "SI",
    "lt": "LT",
    "lv": "LV",
    "et": "EE",
    "ca": "ES",
    "gl": "ES",
    "eu": "ES",
    "is": "IS",
    "ga": "IE",
    "cy": "GB",
    "sq": "AL",
    "mk": "MK",
    "bs": "BA",
    "be": "BY",
    "ka": "GE",
    "hy": "AM",
    "az": "AZ",
    "kk": "KZ",
    "uz": "UZ",
    "ky": "KG",
    "tg": "TJ",
    "mn": "MN",
    "ps": "AF",
    "ku": "IQ",
    "ta": "IN",
    "te": "IN",
    "ml": "IN",
    "kn": "IN",
    "mr": "IN",
    "gu": "IN",
    "pa": "IN",
    "ne": "NP",
    "si": "LK",
    "my": "MM",
    "km": "KH",
    "lo": "LA",
    "fil": "PH",
    "sw": "KE",
    "am": "ET",
    "ha": "NG",
    "yo": "NG",
    "ig": "NG",
    "zu": "ZA",
    "xh": "ZA",
    "af": "ZA",
    "so": "SO",
    "mg": "MG",
    "mt": "MT",
    "lb": "LU",
    "la": "VA",
    // "eo" (Esperanto) has no country — intentionally unmapped, falls back to 🌐.
]
