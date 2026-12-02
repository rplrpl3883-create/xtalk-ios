import Foundation
import SwiftUI

/// A HelloTalk-style correction shown under a message that has a mistake.
/// Mirrors `DemoData.DemoCorrection` in the Android source.
struct DemoCorrection: Identifiable, Hashable {
    let id = UUID()
    let original: String
    let corrected: String
    let note: String
}

/// One scripted line of a demo conversation.
struct DemoMessage: Identifiable, Hashable {
    let id = UUID()
    let fromPartner: Bool
    let text: String
    /// Pre-written translation shown when the user taps "Translate".
    let translation: String?
    let correction: DemoCorrection?
    /// True when the partner answered with a short voice note (played with on-device TTS).
    let isVoiceNote: Bool

    init(fromPartner: Bool, text: String, translation: String? = nil, correction: DemoCorrection? = nil, isVoiceNote: Bool = false) {
        self.fromPartner = fromPartner
        self.text = text
        self.translation = translation
        self.correction = correction
        self.isVoiceNote = isVoiceNote
    }
}

/// A built-in demo language partner. Clearly labelled DEMO content: every id
/// carries the "demo-" prefix and the UI shows a "Demo" badge next to it.
/// Mirrors `DemoData.partners` in the Android source (11 partners).
struct DemoPartner: Identifiable, Hashable {
    let id: String
    let username: String
    let name: String
    let country: String
    let bio: String
    let nativeLanguage: String
    let learningLanguage: String
    let learningLevel: String
    let interests: [String]
    let isOnline: Bool

    /// Deterministic avatar seed (the partner id) used for the programmatic avatar.
    var avatarSeed: String { id }

    /// Deterministic avatar colour derived from the id, so each partner keeps a stable colour.
    var avatarColor: Color {
        let hues: [Double] = [0.72, 0.05, 0.58, 0.95, 0.08, 0.35, 0.85, 0.5, 0.15, 0.25, 0.65]
        let index = abs(id.hashValue) % hues.count
        return Color(hue: hues[index], saturation: 0.65, brightness: 0.85)
    }

    /// Two-letter flag emoji for the partner's country.
    var flag: String {
        let base: UInt32 = 0x1F1E6
        let scalars = country.uppercased().unicodeScalars.compactMap { scalar -> UnicodeScalar(base + scalar.value - 65) }
        return scalars.map(String.init).joined()
    }

    var languageLine: String {
        "\(DemoData.languageName(nativeLanguage)) · learning \(DemoData.languageName(learningLanguage))"
    }
}

enum DemoData {

    static func languageName(_ code: String) -> String {
        switch code.lowercased() {
        case "ar": return "Arabic"
        case "en": return "English"
        case "es": return "Spanish"
        case "fr": return "French"
        case "de": return "German"
        case "it": return "Italian"
        case "ja": return "Japanese"
        case "ko": return "Korean"
        case "pt": return "Portuguese"
        case "zh": return "Chinese"
        case "tr": return "Turkish"
        case "ru": return "Russian"
        case "hi": return "Hindi"
        default: return code.uppercased()
        }
    }

    static let partners: [DemoPartner] = [
        DemoPartner(id: "demo-sofia", username: "sofia_madrid", name: "Sofia", country: "ES",
                    bio: "¡Hola! I'm Sofia from Madrid. I love music, travel and helping with Spanish. Let's talk!",
                    nativeLanguage: "es", learningLanguage: "en", learningLevel: "INTERMEDIATE",
                    interests: ["Music", "Travel", "Cooking"], isOnline: true),
        DemoPartner(id: "demo-ahmed", username: "ahmed_cairo", name: "Ahmed", country: "EG",
                    bio: "أهلاً! I'm Ahmed from Cairo. I teach Arabic and want to improve my English. Football fan!",
                    nativeLanguage: "ar", learningLanguage: "en", learningLevel: "UPPER_INTERMEDIATE",
                    interests: ["Football", "Movies", "Food"], isOnline: true),
        DemoPartner(id: "demo-emma", username: "emma_nyc", name: "Emma", country: "US",
                    bio: "Hi! I'm Emma from New York. Learning French, and I love helping with English. Coffee first, grammar second.",
                    nativeLanguage: "en", learningLanguage: "fr", learningLevel: "ELEMENTARY",
                    interests: ["Coffee", "Books", "Photography"], isOnline: true),
        DemoPartner(id: "demo-yuki", username: "yuki_tokyo", name: "Yuki", country: "JP",
                    bio: "こんにちは！ I'm Yuki from Tokyo. I want to practice English every day. I love anime and ramen.",
                    nativeLanguage: "ja", learningLanguage: "en", learningLevel: "BEGINNER",
                    interests: ["Anime", "Ramen", "Gaming"], isOnline: false),
        DemoPartner(id: "demo-luca", username: "luca_roma", name: "Luca", country: "IT",
                    bio: "Ciao! I'm Luca from Rome. I speak Italian and a little Spanish. Let's exchange languages!",
                    nativeLanguage: "it", learningLanguage: "en", learningLevel: "INTERMEDIATE",
                    interests: ["Food", "History", "Cycling"], isOnline: true),
        DemoPartner(id: "demo-minjun", username: "minjun_seoul", name: "Min-jun", country: "KR",
                    bio: "안녕하세요! Min-jun from Seoul. I love K-dramas, gaming and talking about food.",
                    nativeLanguage: "ko", learningLanguage: "en", learningLevel: "ADVANCED",
                    interests: ["K-drama", "Gaming", "Food"], isOnline: false),
        DemoPartner(id: "demo-maria", username: "maria_sp", name: "Maria", country: "BR",
                    bio: "Oi! I'm Maria from São Paulo. Learning English, love samba, dance and cooking.",
                    nativeLanguage: "pt", learningLanguage: "en", learningLevel: "ELEMENTARY",
                    interests: ["Music", "Dance", "Food"], isOnline: true),
        DemoPartner(id: "demo-chen", username: "chen_beijing", name: "Chen", country: "CN",
                    bio: "你好！ I'm Chen from Beijing. I teach Mandarin and love tea culture and calligraphy.",
                    nativeLanguage: "zh", learningLanguage: "en", learningLevel: "INTERMEDIATE",
                    interests: ["Tea", "Calligraphy", "Travel"], isOnline: true),
        DemoPartner(id: "demo-fatima", username: "fatima_casa", name: "Fatima", country: "MA",
                    bio: "Salut ! I'm Fatima from Casablanca. I speak Arabic and want to perfect my French.",
                    nativeLanguage: "ar", learningLanguage: "fr", learningLevel: "UPPER_INTERMEDIATE",
                    interests: ["Fashion", "Poetry", "Cooking"], isOnline: false),
        DemoPartner(id: "demo-omar", username: "omar_istanbul", name: "Omar", country: "TR",
                    bio: "Merhaba! I'm Omar from Istanbul. English is my passion — let's talk football!",
                    nativeLanguage: "tr", learningLanguage: "en", learningLevel: "ADVANCED",
                    interests: ["Football", "Coffee", "History"], isOnline: true),
        DemoPartner(id: "demo-anna", username: "anna_berlin", name: "Anna", country: "DE",
                    bio: "Hallo! I'm Anna from Berlin. Learning English, and I love helping with German.",
                    nativeLanguage: "de", learningLanguage: "en", learningLevel: "INTERMEDIATE",
                    interests: ["Books", "Hiking", "Baking"], isOnline: false),
    ]

    static let partnerById: [String: DemoPartner] = Dictionary(uniqueKeysWithValues: partners.map { ($0.id, $0) })

    static let cannedReplies: [String] = [
        "Nice! Tell me more 😊",
        "That's interesting! What else do you like?",
        "Haha, I agree! 🙌",
        "Really? I didn't know that!",
        "Let's practice that word together 📚",
    ]

    static func cannedReply(sentCount: Int) -> String {
        cannedReplies[sentCount % cannedReplies.count]
    }

    /// The opening scripted exchange for a partner, mirrored from Android `DemoData.scriptFor`.
    /// The last line of each script carries a HelloTalk-style correction example.
    static func scriptFor(_ partnerId: String) -> [DemoMessage] {
        switch partnerId {
        case "demo-sofia":
            return [
                DemoMessage(fromPartner: true, text: "¡Hola! ¿Cómo estás? 😊", translation: "Hello! How are you? 😊"),
                DemoMessage(fromPartner: false, text: "Hi Sofia! I'm good, thanks. I'm learning Spanish 🇪🇸"),
                DemoMessage(fromPartner: true, text: "¡Qué bien! What do you like to do in your free time?", translation: "That's great! What do you like to do in your free time?"),
                DemoMessage(fromPartner: false, text: "I like music and cooking. And you?"),
                DemoMessage(fromPartner: true, text: "I love to cook paella! 🥘", translation: "I love to cook paella!"),
                DemoMessage(fromPartner: true, text: "I am very interesting in movies", translation: "I am very interested in movies",
                            correction: DemoCorrection(original: "I am very interesting in movies", corrected: "I am very interested in movies", note: "interested = how YOU feel · interesting = how something is")),
            ]
        case "demo-ahmed":
            return [
                DemoMessage(fromPartner: true, text: "أهلاً! How are you?", translation: "Hello! How are you?"),
                DemoMessage(fromPartner: false, text: "Hi Ahmed! I'm doing great. Learning Arabic is fun!"),
                DemoMessage(fromPartner: true, text: "جميل! What do you want to learn first?", translation: "Beautiful! What do you want to learn first?"),
                DemoMessage(fromPartner: false, text: "I want to learn everyday phrases."),
                DemoMessage(fromPartner: true, text: "ممتاز! Let's practice every day 💪", translation: "Excellent! Let's practice every day"),
                DemoMessage(fromPartner: true, text: "I have 25 years old", translation: "I am 25 years old",
                            correction: DemoCorrection(original: "I have 25 years old", corrected: "I am 25 years old", note: "In English we say “I am 25 years old”")),
            ]
        case "demo-emma":
            return [
                DemoMessage(fromPartner: true, text: "Hi! I'm Emma 😊 Bonjour !", translation: "Hi! I'm Emma. Hello!"),
                DemoMessage(fromPartner: false, text: "Hi Emma! I'm learning French. Comment ça va ?"),
                DemoMessage(fromPartner: true, text: "Très bien, merci ! Your French is good!", translation: "Very well, thank you! Your French is good!"),
                DemoMessage(fromPartner: false, text: "Merci! Can you help me with pronunciation?"),
                DemoMessage(fromPartner: true, text: "Of course! Let's practice together 🇫🇷", translation: "Of course! Let's practice together"),
                DemoMessage(fromPartner: true, text: "I am agree with you", translation: "I agree with you",
                            correction: DemoCorrection(original: "I am agree with you", corrected: "I agree with you", note: "“agree” is a verb — no “am” needed")),
            ]
        case "demo-yuki":
            return [
                DemoMessage(fromPartner: true, text: "こんにちは！ I'm Yuki 👋", translation: "Hello! I'm Yuki"),
                DemoMessage(fromPartner: false, text: "Hi Yuki! Nice to meet you. I love Japan 🇯🇵"),
                DemoMessage(fromPartner: true, text: "ありがとう！ Do you like anime?", translation: "Thank you! Do you like anime?"),
                DemoMessage(fromPartner: false, text: "Yes! I watch anime every week."),
                DemoMessage(fromPartner: true, text: "すごい！ My favorite is One Piece 🏴‍☠️", translation: "Amazing! My favourite is One Piece"),
                DemoMessage(fromPartner: true, text: "I goed to Tokyo last year", translation: "I went to Tokyo last year",
                            correction: DemoCorrection(original: "I goed to Tokyo last year", corrected: "I went to Tokyo last year", note: "go → went (past tense)")),
            ]
        case "demo-luca":
            return [
                DemoMessage(fromPartner: true, text: "Ciao! Come stai?", translation: "Hi! How are you?"),
                DemoMessage(fromPartner: false, text: "Ciao Luca! Sto bene, grazie!"),
                DemoMessage(fromPartner: true, text: "Bravo! Your Italian is good 👏", translation: "Well done! Your Italian is good"),
                DemoMessage(fromPartner: false, text: "Grazie! I practice every day."),
                DemoMessage(fromPartner: true, text: "Perfetto! Let's talk about food 🍝", translation: "Perfect! Let's talk about food"),
                DemoMessage(fromPartner: true, text: "She don't like pizza", translation: "She doesn't like pizza",
                            correction: DemoCorrection(original: "She don't like pizza", corrected: "She doesn't like pizza", note: "she + doesn't (not don't)")),
            ]
        case "demo-minjun":
            return [
                DemoMessage(fromPartner: true, text: "안녕하세요! Nice to meet you 😊", translation: "Hello! Nice to meet you"),
                DemoMessage(fromPartner: false, text: "Hi Min-jun! I love Korean food."),
                DemoMessage(fromPartner: true, text: "Really? What is your favorite?"),
                DemoMessage(fromPartner: false, text: "Bibimbap! And yours?"),
                DemoMessage(fromPartner: true, text: "I love tteokbokki 🌶️", translation: "I love tteokbokki (spicy rice cakes)"),
                DemoMessage(fromPartner: true, text: "I am boring at home", translation: "I am bored at home",
                            correction: DemoCorrection(original: "I am boring at home", corrected: "I am bored at home", note: "bored = how YOU feel · boring = how something is")),
            ]
        case "demo-maria":
            return [
                DemoMessage(fromPartner: true, text: "Oi! Tudo bem? 😊", translation: "Hi! How are you?"),
                DemoMessage(fromPartner: false, text: "Hi Maria! I'm great, thanks. Learning Portuguese is fun!"),
                DemoMessage(fromPartner: true, text: "Que bom! Do you like samba?", translation: "That's great! Do you like samba?"),
                DemoMessage(fromPartner: false, text: "I love it! I dance every weekend."),
                DemoMessage(fromPartner: true, text: "Muito bem! Let's practice Portuguese together 💃", translation: "Very good! Let's practice Portuguese together"),
                DemoMessage(fromPartner: true, text: "She don't like samba", translation: "She doesn't like samba",
                            correction: DemoCorrection(original: "She don't like samba", corrected: "She doesn't like samba", note: "she + doesn't (not don't)")),
            ]
        case "demo-chen":
            return [
                DemoMessage(fromPartner: true, text: "你好！ How are you?", translation: "Hello! How are you?"),
                DemoMessage(fromPartner: false, text: "Hi Chen! I'm good. I love Chinese tea culture 🍵"),
                DemoMessage(fromPartner: true, text: "Great! Tea is a big part of our life. Do you drink tea every day?"),
                DemoMessage(fromPartner: false, text: "Yes, green tea every morning!"),
                DemoMessage(fromPartner: true, text: "很好！ Let's practice Mandarin together!", translation: "Very good! Let's practice Mandarin together!"),
                DemoMessage(fromPartner: true, text: "He don't speak Chinese", translation: "He doesn't speak Chinese",
                            correction: DemoCorrection(original: "He don't speak Chinese", corrected: "He doesn't speak Chinese", note: "he + doesn't (not don't)")),
            ]
        case "demo-fatima":
            return [
                DemoMessage(fromPartner: true, text: "Salut ! Comment ça va ?", translation: "Hi! How are you?"),
                DemoMessage(fromPartner: false, text: "Salut Fatima ! Je vais bien, merci."),
                DemoMessage(fromPartner: true, text: "Super ! Tu aimes la poésie ?", translation: "Great! Do you like poetry?"),
                DemoMessage(fromPartner: false, text: "Oui, j'adore la poésie arabe."),
                DemoMessage(fromPartner: true, text: "Moi aussi ! Parlons français ensemble 🇫🇷", translation: "Me too! Let's speak French together"),
                DemoMessage(fromPartner: true, text: "I am very interesting in poetry", translation: "I am very interested in poetry",
                            correction: DemoCorrection(original: "I am very interesting in poetry", corrected: "I am very interested in poetry", note: "interested = how YOU feel · interesting = how something is")),
            ]
        case "demo-omar":
            return [
                DemoMessage(fromPartner: true, text: "Merhaba! How are you?", translation: "Hello! How are you?"),
                DemoMessage(fromPartner: false, text: "Hi Omar! I'm great. Do you like football?"),
                DemoMessage(fromPartner: true, text: "I love it! Galatasaray is my team ⚽ Who is yours?"),
                DemoMessage(fromPartner: false, text: "I support Liverpool!"),
                DemoMessage(fromPartner: true, text: "Nice! Let's talk about the last match!"),
                DemoMessage(fromPartner: true, text: "I goed to Istanbul last year", translation: "I went to Istanbul last year",
                            correction: DemoCorrection(original: "I goed to Istanbul last year", corrected: "I went to Istanbul last year", note: "go → went (past tense)")),
            ]
        case "demo-anna":
            return [
                DemoMessage(fromPartner: true, text: "Hallo! Wie geht's?", translation: "Hello! How are you?"),
                DemoMessage(fromPartner: false, text: "Hi Anna! Mir geht es gut, danke!"),
                DemoMessage(fromPartner: true, text: "Sehr gut! Your German is good 👏", translation: "Very good! Your German is good"),
                DemoMessage(fromPartner: false, text: "Danke! I practice every day."),
                DemoMessage(fromPartner: true, text: "Perfekt! Let's read a German book together 📚", translation: "Perfect! Let's read a German book together"),
                DemoMessage(fromPartner: true, text: "I have 30 years", translation: "I am 30 years old",
                            correction: DemoCorrection(original: "I have 30 years", corrected: "I am 30 years old", note: "In English we say “I am 30 years old”")),
            ]
        default:
            return [
                DemoMessage(fromPartner: true, text: "Hi! Nice to meet you 😊", translation: "Hi! Nice to meet you"),
            ]
        }
    }
}
