import AVFoundation
import Foundation

/// Local "demo AI" conversation engine for demo chats, ported from Android
/// `DemoAiChat.kt`. This is NOT a live LLM: everything runs on this phone,
/// with no network. It makes a demo partner feel like a real language-exchange
/// partner:
/// - replies in the same language the user wrote (Arabic or English) and
///   switches naturally when the user switches
/// - notices the topic (greeting, hobbies, food, travel, music, movies,
///   football, work, study, weather, family, books, games) and asks a
///   follow-up question about it
/// - gently corrects the most common English mistakes, HelloTalk-style,
///   only when the user actually made one
/// - varies its replies so it never repeats the same line twice in a row
/// - sometimes answers with a short voice note (spoken with on-device TTS)
/// - drops in a phrase in the partner's own native language, with a
///   translation, so the user learns something every few turns
///
/// When the real backend AI is available (`AIService.status()` says enabled),
/// `replyWithBackend` tries the backend tutor first and only falls back to
/// this engine.
enum DemoAiEngine {

    struct AiReply {
        let text: String
        let translation: String?
        let correction: DemoCorrection?
        let isVoiceNote: Bool
    }

    // MARK: - Language detection (script-based, like Android)

    static func isArabic(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x0600...0x06FF).contains(scalar.value)
                || (0x0750...0x077F).contains(scalar.value)
                || (0xFB50...0xFDFF).contains(scalar.value)
                || (0xFE70...0xFEFF).contains(scalar.value)
        }
    }

    static func languageOf(_ text: String) -> String {
        isArabic(text) ? "ar" : "en"
    }

    /// BCP-47 locale for on-device TTS, script-based like Android `Tts.kt`.
    static func ttsLocale(for text: String) -> Locale {
        let scalars = text.unicodeScalars
        func contains(_ range: ClosedRange<UInt32>) -> Bool {
            scalars.contains { range.contains($0.value) }
        }
        if contains(0x0600...0x06FF) || contains(0xFB50...0xFDFF) { return Locale(identifier: "ar-EG") }
        if contains(0x3040...0x30FF) { return Locale(identifier: "ja-JP") }
        if contains(0xAC00...0xD7AF) { return Locale(identifier: "ko-KR") }
        if contains(0x0400...0x04FF) { return Locale(identifier: "ru-RU") }
        if contains(0x0590...0x05FF) { return Locale(identifier: "he-IL") }
        if contains(0x4E00...0x9FFF) { return Locale(identifier: "zh-CN") }
        if contains(0x0E00...0x0E7F) { return Locale(identifier: "th-TH") }
        if contains(0x0900...0x097F) { return Locale(identifier: "hi-IN") }
        return Locale(identifier: "en-US")
    }

    // MARK: - Corrections

    private struct Fix {
        let pattern: NSRegularExpression
        /// (match, fullText) -> replacement text for the matched range.
        let corrected: (NSTextCheckingResult, String) -> String
        let noteEn: String
        let noteAr: String
    }

    private static func fix(_ pattern: String, corrected: @escaping (NSTextCheckingResult, String) -> String, noteEn: String, noteAr: String) -> Fix {
        // swiftlint:disable:next force_try
        Fix(pattern: try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
            corrected: corrected, noteEn: noteEn, noteAr: noteAr)
    }

    /// Capture group `index` (1-based) of `match` in `text`, or "" when unmatched.
    private static func group(_ index: Int, of match: NSTextCheckingResult, in text: String) -> String {
        guard index < match.numberOfRanges else { return "" }
        let range = match.range(at: index)
        guard range.location != NSNotFound, let swiftRange = Range(range, in: text) else { return "" }
        return String(text[swiftRange])
    }

    /// The most common mistakes English learners make, with gentle fixes.
    private static let fixes: [Fix] = [
        fix(#"\bI have (\d+) years? old\b"#,
            corrected: { m, text in "I am \(group(1, of: m, in: text)) years old" },
            noteEn: "In English we say “I am … years old”", noteAr: "بالإنجليزي بنقول I am مش I have"),
        fix(#"\bI am agree\b"#,
            corrected: { _, _ in "I agree" },
            noteEn: "“agree” is a verb — no “am” needed", noteAr: "agree فعل، مش محتاجة am"),
        fix(#"\b(she|he|it) don'?t\b"#,
            corrected: { m, text in "\(group(1, of: m, in: text)) doesn't" },
            noteEn: "he / she / it + doesn't (not don't)", noteAr: "مع he و she و it بنقول doesn't"),
        fix(#"\bI goed\b"#,
            corrected: { _, _ in "I went" },
            noteEn: "go → went (past tense)", noteAr: "الماضي من go هو went"),
        fix(#"\bI am (very )?interesting in\b"#,
            corrected: { m, text in "I am \(group(1, of: m, in: text).isEmpty ? "" : "very ")interested in" },
            noteEn: "interested = how YOU feel · interesting = how something is",
            noteAr: "interested يعني إنت حاسس بإيه، interesting يعني الحاجة نفسها ممتعة"),
        fix(#"\bI am boring\b"#,
            corrected: { _, _ in "I am bored" },
            noteEn: "bored = how YOU feel · boring = how something is",
            noteAr: "bored يعني إنت زهقان، boring يعني الحاجة مملة"),
        fix(#"\bmore better\b"#,
            corrected: { _, _ in "better" },
            noteEn: "“better” already means “more good”", noteAr: "better لوحدها كفاية، مش محتاجة more"),
        fix(#"\bI like very much (it|this|that|them)\b"#,
            corrected: { m, text in "I like \(group(1, of: m, in: text)) very much" },
            noteEn: "“very much” goes at the end", noteAr: "very much بتيجي في الآخر"),
        fix(#"\bI didn'?t went\b"#,
            corrected: { _, _ in "I didn't go" },
            noteEn: "after “didn't” use the base verb: go", noteAr: "بعد didn't الفعل بيرجع لأصله: go"),
        fix(#"\bI am (\d+) years(?! old)\b"#,
            corrected: { m, text in "I am \(group(1, of: m, in: text)) years old" },
            noteEn: "add “old” at the end", noteAr: "بنضيف old في الآخر"),
        fix(#"\bI have (\d+) years\b"#,
            corrected: { m, text in "I am \(group(1, of: m, in: text)) years old" },
            noteEn: "In English we say “I am … years old”", noteAr: "بالإنجليزي بنقول I am مش I have"),
        fix(#"\b(she|he) have\b"#,
            corrected: { m, text in "\(group(1, of: m, in: text)) has" },
            noteEn: "he / she + has (not have)", noteAr: "مع he و she بنقول has مش have"),
        fix(#"\b informations\b"#,
            corrected: { _, _ in " information" },
            noteEn: "“information” has no plural in English", noteAr: "information ملهاش جمع في الإنجليزي"),
    ]

    static func findCorrection(_ text: String) -> DemoCorrection? {
        let lang = languageOf(text)
        let range = NSRange(text.startIndex..., in: text)
        for fix in fixes {
            guard let match = fix.pattern.firstMatch(in: text, options: [], range: range) else { continue }
            let original = (text as NSString).substring(with: match.range)
            // Build the corrected sentence by replacing just the matched range.
            let replacement = fix.corrected(match, text)
            var fixed = text
            if let swiftRange = Range(match.range, in: text) {
                fixed.replaceSubrange(swiftRange, with: replacement)
            }
            guard fixed != text else { continue }
            return DemoCorrection(original: original, corrected: fixed, note: lang == "ar" ? fix.noteAr : fix.noteEn)
        }
        return nil
    }

    // MARK: - Reply generation

    private static func pick(_ pool: [String], turn: Int, history: [String]) -> String {
        let shuffled = pool.sorted { ($0.hashValue + turn * 31) % 997 < ($1.hashValue + turn * 31) % 997 }
        return shuffled.first { !history.contains($0) } ?? pool[turn % pool.count]
    }

    private static func nativeWord(for partner: DemoPartner) -> (String, String)? {
        switch partner.nativeLanguage {
        case "es": return ("¡Genial!", "Awesome! / Great!")
        case "ar": return ("رائع!", "Wonderful!")
        case "fr": return ("Génial !", "Great!")
        case "ja": return ("すごい！", "Amazing!")
        case "it": return ("Fantastico!", "Fantastic!")
        case "ko": return ("대박!", "Amazing!")
        case "pt": return ("Que legal!", "How cool!")
        case "zh": return ("太棒了！", "Wonderful!")
        case "tr": return ("Harika!", "Wonderful!")
        case "de": return ("Toll!", "Great!")
        default: return nil
        }
    }

    /// Build a reply to `userText`. `turn` counts the user's messages so far,
    /// `history` holds the partner's previous replies (to avoid repeats).
    static func reply(userText: String, turn: Int, partner: DemoPartner, history: [String]) -> AiReply {
        let lang = languageOf(userText)
        let lower = userText.lowercased()
        let correction = findCorrection(userText)
        let voiceNote = turn > 0 && turn % 4 == 3
        let hobby = partner.interests.first ?? "music"

        // A native-language treat every few turns, with a translation.
        if turn > 0 && turn % 5 == 4, let (word, translation) = nativeWord(for: partner) {
            let text = lang == "ar"
                ? "\(word) 😊 دي كلمة بنقولها كتير بلغتي! إنت بتقول إيه بلغتك؟"
                : "\(word) 😊 That's how we say it in my language! How do you say it in yours?"
            return AiReply(text: text, translation: translation, correction: correction, isVoiceNote: voiceNote)
        }

        func ar(_ pool: [String]) -> String { pick(pool, turn: turn, history: history) }
        func en(_ pool: [String]) -> String { pick(pool, turn: turn, history: history) }

        let text: String
        if lower.contains("bye") || lower.contains("goodbye") || lower.contains("good night") || lower.contains("مع السلام") || lower.contains("باي") || lower.contains("تصبح") {
            text = lang == "ar"
                ? ar(["مع السلامة! اتبسطت بالكلام معاك 😊 نتكلم تاني قريب!", "باي باي! متنساش تراجع الكلمات الجديدة النهاردة 👋", "تصبح على خير! بكرة نكمل كلامنا 🌙"])
                : en(["Bye! I really enjoyed talking with you 😊 Let's chat again soon!", "See you! Don't forget to review today's new words 👋", "Good night! Let's continue tomorrow 🌙"])
        } else if lower.contains("thank") || lower.contains("شكرا") || lower.contains("شكراً") {
            text = lang == "ar"
                ? ar(["العفو! 😊 أي وقت، أنا هنا عشان أساعدك", "على الرحب! إنت بتتعلم بسرعة بجد 👏", "العفو! تحب نتعلم كلمة جديدة دلوقتي؟"])
                : en(["You're welcome! 😊 Anytime — that's what I'm here for", "My pleasure! You're learning really fast 👏", "Anytime! Want to learn a new word now?"])
        } else if lower.contains("hello") || lower.contains("hi") || lower.contains("hey") || lower.contains("morning") || lower.contains("مرحبا") || lower.contains("أهلا") || lower.contains("اهلا") || lower.contains("السلام") || lower.contains("صباح") || lower.contains("مساء") {
            text = lang == "ar"
                ? ar(["أهلاً بيك! 😊 عامل إيه النهاردة؟", "هلا! إزيك؟ عملت إيه النهاردة؟", "أهلاً! فرحانة إنك كتبتلي، بتتعلم إيه اليومين دول؟"])
                : en(["Hey! 😊 How's your day going?", "Hi there! What did you do today?", "Hello! Great to hear from you — what are you learning these days?"])
        } else if lower.contains("correct") || lower.contains("teach") || lower.contains("help me") || lower.contains("صحح") || lower.contains("علمني") || lower.contains("ساعدني") {
            text = lang == "ar"
                ? ar(["أكيد! اكتبلي جملة بالإنجليزي وأنا أصححها لك وأشرح لك الغلط 😊", "طبعاً! ابعتلي أي جملة، وهقولك الصح وليه. جرب تكتب جملة عن يومك!", "ماشي! أنا معلمتك النهاردة 😄 اكتب جملة وأنا أصححها"])
                : en(["Of course! Write me a sentence in English and I'll correct it and explain why 😊", "Sure! Send me any sentence and I'll show you the correct version. Try one about your day!", "Let's do it! 😄 Write a sentence and I'll fix it for you"])
        } else if lower.contains("hobb") || lower.contains("هواي") {
            text = lang == "ar"
                ? ar(["هواياتك إيه؟ أنا بحب \(hobby)، وإنت؟", "حلو! أنا هوايتي المفضلة \(hobby). إنت بتحب تعمل إيه في وقت فراغك؟"])
                : en(["What are your hobbies? I love \(hobby) — what about you?", "Nice! My favourite hobby is \(hobby). What do you like to do in your free time?"])
        } else if lower.contains("music") || lower.contains("song") || lower.contains("موسيق") || lower.contains("أغنية") || lower.contains("اغنية") {
            text = lang == "ar"
                ? ar(["بتسمع إيه؟ أنا بحب أسمع أغاني وأنا بذاكر 🎵", "الموسيقى أحسن طريقة تتعلم بيها لغة! إيه أغنيتك المفضلة؟", "حلو! جرب تسمع أغنية بلغتي وتقولي فهمت منها إيه 🎧"])
                : en(["What do you listen to? I love listening to music while I study 🎵", "Music is the best way to learn a language! What's your favourite song?", "Nice! Try listening to a song in my language and tell me what you understood 🎧"])
        } else if lower.contains("food") || lower.contains("eat") || lower.contains("cook") || lower.contains("أكل") || lower.contains("اكل") || lower.contains("طبخ") {
            text = lang == "ar"
                ? ar(["بتحب الأكل؟ 😋 أنا بحب أطبخ! إيه أكتر أكلة بتحبها؟", "الأكل أحسن موضوع للكلام! جربت أكل من بلدي قبل كده؟", "حلو! علمني اسم أكلة من بلدك بلغتك 🍜"])
                : en(["Do you like food? 😋 I love cooking! What's your favourite dish?", "Food is the best topic! Have you ever tried food from my country?", "Nice! Teach me the name of a dish from your country 🍜"])
        } else if lower.contains("travel") || lower.contains("trip") || lower.contains("visit") || lower.contains("سفر") || lower.contains("رحلة") {
            text = lang == "ar"
                ? ar(["بتحب السفر؟ ✈️ إيه أكتر بلد نفسك تزورها؟", "السفر بيعلّم لغة بسرعة! أنا نفسي أزور بلدك يوماً ما 🌍", "حلو! قولي، إيه أجمل مكان زرته في حياتك؟"])
                : en(["Do you like travelling? ✈️ Which country do you most want to visit?", "Travelling teaches a language so fast! I'd love to visit your country one day 🌍", "Nice! Tell me, what's the most beautiful place you've ever been?"])
        } else if lower.contains("movie") || lower.contains("film") || lower.contains("series") || lower.contains("فيلم") || lower.contains("مسلسل") {
            text = lang == "ar"
                ? ar(["بتتفرج على إيه؟ الأفلام طريقة ممتازة تتعلم لغة 🎬", "حلو! إيه آخر فيلم عجبك؟", "جرب تتفرج على فيلم بلغتي بترجمة إنجليزي، هتتعلم كلمات كتير! 🍿"])
                : en(["What are you watching? Movies are a great way to learn a language 🎬", "Nice! What's the last movie you loved?", "Try watching a movie in my language with English subtitles — you'll learn so many words! 🍿"])
        } else if lower.contains("football") || lower.contains("soccer") || lower.contains("sport") || lower.contains("كورة") || lower.contains("كرة") || lower.contains("رياض") {
            text = lang == "ar"
                ? ar(["بتحب الكورة؟ ⚽ إيه فريقك المفضل؟", "الرياضة بتجمع الناس! بتلعب رياضة ولا بتتفرج بس؟", "حلو! قولي نتيجة آخر ماتش شفته 😄"])
                : en(["Do you like football? ⚽ Who's your favourite team?", "Sports bring people together! Do you play, or just watch?", "Nice! What was the score of the last match you watched? 😄"])
        } else if lower.contains("weather") || lower.contains("طقس") || lower.contains("الجو") {
            text = lang == "ar"
                ? ar(["الجو عندك عامل إيه النهاردة؟ 🌤️", "الجو موضوع حلو للكلام! بتحب الصيف ولا الشتا أكتر؟"])
                : en(["How's the weather where you are today? It's nice here 🌤️", "Weather is a great small-talk topic! Do you prefer summer or winter?"])
        } else if lower.contains("work") || lower.contains("job") || lower.contains("study") || lower.contains("school") || lower.contains("شغل") || lower.contains("دراسة") || lower.contains("مدرسة") || lower.contains("جامعة") {
            text = lang == "ar"
                ? ar(["بتشتغل إيه؟ أو بتدرس إيه؟ 📚", "الدراسة صعبة بس بتستاهل! بتتعلم اللغة ليه؟", "حلو! إيه هدفك من تعلم اللغة دي؟"])
                : en(["What do you do? Work or study? 📚", "Studying is hard but worth it! Why are you learning this language?", "Nice! What's your goal with this language?"])
        } else if lower.contains("family") || lower.contains("brother") || lower.contains("sister") || lower.contains("عائلة") || lower.contains("عيلة") || lower.contains("أخ") || lower.contains("أخت") {
            text = lang == "ar"
                ? ar(["عيلتك كبيرة؟ أنا بحب أقضي وقت مع عيلتي 👨‍👩‍👧", "حلو! إخواتك بيتعلموا لغات برضه؟"])
                : en(["Is your family big? I love spending time with mine 👨‍👩‍👧", "Nice! Do your siblings learn languages too?"])
        } else if lower.contains("book") || lower.contains("read") || lower.contains("كتاب") || lower.contains("قراءة") || lower.contains("اقرا") {
            text = lang == "ar"
                ? ar(["بتقرا إيه دلوقتي؟ 📖 القراءة بتقوّي اللغة جداً!", "حلو! إيه آخر كتاب قريته وعجبك؟"])
                : en(["What are you reading now? 📖 Reading really strengthens a language!", "Nice! What's the last book you read and loved?"])
        } else if lower.contains("game") || lower.contains("play") || lower.contains("لعبة") || lower.contains("العب") {
            text = lang == "ar"
                ? ar(["بتلعب إيه؟ 🎮 أنا بحب الألعاب! نلعب لعبة كلمات؟", "حلو! الألعاب بتعلّم لغة وانت مش حاسس 😄"])
                : en(["What do you play? 🎮 I love games! Want to play a word game?", "Nice! Games teach you a language without you noticing 😄"])
        } else {
            if correction != nil {
                text = lang == "ar"
                    ? "أيوه فهمت عليك! 👍 بس خد بالك من الجملة دي — الصح بتاعها تحت. جرب تقولها تاني بالصح؟"
                    : "Got it! 👍 Just a small fix — the correct version is below. Can you say it again the right way?"
            } else if lang == "ar" {
                text = pick(["جميل! 😊 قولي أكتر عن كده…", "حلو أوي! وإيه رأيك في الموضوع ده؟", "فهمت عليك! طب إنت بتتعلم اللغة دي من إمتى؟", "ممتاز! 👏 جرب تقول الجملة دي تاني بكلمات مختلفة؟", "أيوه! وأنا كمان. إيه أكتر حاجة بتحبها في تعلم اللغات؟", "جميل! تحب نتدرب على محادثة عن موضوع تاني؟"], turn: turn, history: history)
            } else {
                text = pick(["Nice! 😊 Tell me more about that…", "That's cool! What do you think about it?", "I see! How long have you been learning this language?", "Great! 👏 Can you say that again with different words?", "Same here! What's your favourite thing about learning languages?", "Lovely! Want to practice a conversation about something else?"], turn: turn, history: history)
            }
        }
        return AiReply(text: text, translation: nil, correction: correction, isVoiceNote: voiceNote)
    }

    // MARK: - Backend-backed reply (with local fallback)

    /// Tries the real backend AI tutor first when it reports enabled, and
    /// falls back to the on-device engine on any failure. The returned reply
    /// always carries the local correction (if any) for the user's message.
    static func replyWithBackend(userText: String, turn: Int, partner: DemoPartner, history: [String], transcript: [(role: String, text: String)]) async -> AiReply {
        let local = reply(userText: userText, turn: turn, partner: partner, history: history)
        do {
            let status = try await AIService.status()
            guard status.enabled else { return local }
            let lang = languageOf(userText)
            let level = partner.learningLevel
            let turns: [AITutorMessage] = transcript.suffix(16).map {
                AITutorMessage(role: AITutorRole(rawValue: $0.role) ?? .user, text: $0.text)
            }
            let backendReply = try await AIService.tutor(history: turns, language: lang, level: level, explainIn: lang)
            let trimmed = backendReply.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return local }
            return AiReply(text: trimmed, translation: nil, correction: local.correction, isVoiceNote: local.isVoiceNote)
        } catch {
            return local
        }
    }

    // MARK: - Voice notes (on-device TTS)

    private static let synthesizer = AVSpeechSynthesizer()

    /// Speaks a partner voice-note reply with on-device TTS, using the
    /// script-based locale of the text (Arabic → ar-EG, etc.).
    static func speak(_ text: String) {
        guard !synthesizer.isSpeaking else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(locale: ttsLocale(for: text))
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.speak(utterance)
    }

    static func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
    }
}
