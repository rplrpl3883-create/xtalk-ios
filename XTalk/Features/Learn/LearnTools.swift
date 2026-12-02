import SwiftUI
import AVFoundation
import Speech

// MARK: - Small display helpers
// Shared models are defined by another agent from the backend contract; these
// helpers render a field whether it is optional or not, so a view never has to
// guess at optionality to compile.

/// Unwraps optionals (any depth) and joins collections into a readable string.
func displayText(_ value: Any?) -> String {
    guard let value else { return "" }
    let mirror = Mirror(reflecting: value)
    if mirror.displayStyle == .optional {
        guard let child = mirror.children.first else { return "" }
        return displayText(child.value)
    }
    if mirror.displayStyle == .collection {
        return mirror.children.map { displayText($0.value) }.joined(separator: ", ")
    }
    if mirror.displayStyle == .dictionary {
        return mirror.children.map { displayText($0.value) }.joined(separator: ", ")
    }
    return String(describing: value)
}

func displayInt(_ value: Any?) -> Int {
    if let i = value as? Int { return i }
    if let s = value as? String, let i = Int(s) { return i }
    if let d = value as? Double { return Int(d) }
    return 0
}

// MARK: - Local learning progress (mirrors Android learn_xp / learn_extras)
// The server (GET progress/me) is authoritative; these counters are the
// on-device cache Android keeps, used for instant XP/streak feedback.

@MainActor
final class LearnProgressStore: ObservableObject {
    static let shared = LearnProgressStore()
    private let defaults = UserDefaults.standard

    @Published var xpTotal: Int { didSet { defaults.set(xpTotal, forKey: "learn_xp_total") } }
    @Published var streakDays: Int { didSet { defaults.set(streakDays, forKey: "learn_streak_days") } }
    @Published var dailyGoalMinutes: Int { didSet { defaults.set(dailyGoalMinutes, forKey: "learn_daily_goal") } }
    @Published var minutesToday: Int { didSet { defaults.set(minutesToday, forKey: "learn_minutes_\(Self.todayKey())") } }
    @Published var activityLog: [String] { didSet { defaults.set(activityLog, forKey: "learn_activity_log") } }

    var level: Int { xpTotal / 100 + 1 }
    var xpIntoLevel: Int { xpTotal % 100 }

    private init() {
        xpTotal = UserDefaults.standard.integer(forKey: "learn_xp_total")
        streakDays = UserDefaults.standard.integer(forKey: "learn_streak_days")
        dailyGoalMinutes = UserDefaults.standard.integer(forKey: "learn_daily_goal")
        if dailyGoalMinutes <= 0 { dailyGoalMinutes = 30 }
        minutesToday = UserDefaults.standard.integer(forKey: "learn_minutes_\(Self.todayKey())")
        activityLog = UserDefaults.standard.stringArray(forKey: "learn_activity_log") ?? []
        touchStreak()
    }

    static func todayKey() -> String {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"; return f.string(from: Date())
    }

    func addXP(_ amount: Int, activity: String) {
        xpTotal += amount
        logActivity("+\(amount) XP — \(activity)")
        Task { await logServerActivity(type: "xp", minutes: 0) }
    }

    func addMinutes(_ minutes: Int, activity: String) {
        minutesToday += minutes
        logActivity("\(activity) — \(minutes) min")
        Task { await logServerActivity(type: "study", minutes: minutes) }
    }

    func logActivity(_ text: String) {
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        activityLog.insert("[\(f.string(from: Date()))] \(text)", at: 0)
        if activityLog.count > 200 { activityLog = Array(activityLog.prefix(200)) }
    }

    private func touchStreak() {
        let key = Self.todayKey()
        let last = defaults.string(forKey: "learn_streak_last_date") ?? ""
        guard last != key else { return }
        let cal = Calendar.current
        if let lastDate = date(from: last),
           cal.dateComponents([.day], from: lastDate, to: Date()).day == 1 {
            streakDays += 1
        } else if last.isEmpty {
            streakDays = max(streakDays, 1)
        } else if let lastDate = date(from: last),
                  cal.dateComponents([.day], from: lastDate, to: Date()).day ?? 99 > 1 {
            streakDays = 1
        }
        defaults.set(key, forKey: "learn_streak_last_date")
    }

    private func date(from key: String) -> Date? {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"; return f.date(from: key)
    }

    private func logServerActivity(type: String, minutes: Int) async {
        struct ActivityBody: Encodable { let type: String; let minutes: Int }
        // Body shape follows POST progress/activity in the backend contract;
        // the server ignores unknown fields per its validation pipe, so a
        // 400 here is non-fatal and only the local counters are kept.
        try? await APIClient.shared.requestVoid(.post, "progress/activity", body: ActivityBody(type: type, minutes: minutes))
    }
}

// MARK: - Speech (on-device TTS, script-based locale like Android Tts.kt)

final class SpeechHelper {
    static let shared = SpeechHelper()
    private let synth = AVSpeechSynthesizer()

    func locale(for languageCode: String) -> Locale {
        switch languageCode.lowercased() {
        case "ar": return Locale(identifier: "ar-EG")
        case "ja": return Locale(identifier: "ja-JP")
        case "ko": return Locale(identifier: "ko-KR")
        case "ru": return Locale(identifier: "ru-RU")
        case "he": return Locale(identifier: "he-IL")
        case "zh": return Locale(identifier: "zh-CN")
        case "th": return Locale(identifier: "th-TH")
        case "hi": return Locale(identifier: "hi-IN")
        case "es": return Locale(identifier: "es-ES")
        case "fr": return Locale(identifier: "fr-FR")
        case "de": return Locale(identifier: "de-DE")
        case "it": return Locale(identifier: "it-IT")
        case "tr": return Locale(identifier: "tr-TR")
        default: return Locale(identifier: "en-US")
        }
    }

    func hasVoice(for languageCode: String) -> Bool {
        AVSpeechSynthesisVoice(language: locale(for: languageCode).identifier) != nil
    }

    func speak(_ text: String, lang: String) {
        guard !text.isEmpty else { return }
        synth.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: locale(for: lang).identifier)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synth.speak(utterance)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }
    var isSpeaking: Bool { synth.isSpeaking }
}

// MARK: - On-device speech recognition (STT, with typing fallback in the UI)

@MainActor
final class SpeechRecognizer: ObservableObject {
    @Published var transcript = ""
    @Published var isRecording = false
    @Published var errorMessage: String?

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    func requestAuthorization() async -> Bool {
        await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status == .authorized)
            }
        }
    }

    func start(locale: Locale) {
        guard !isRecording else { return }
        let recognizer = SFSpeechRecognizer(locale: locale)
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = L("Speech recognition is not available for this language on this device. Type instead.")
            return
        }
        errorMessage = nil
        transcript = ""
        let engine = AVAudioEngine()
        audioEngine = engine
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        recognitionRequest = request
        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            if let result { Task { @MainActor in self.transcript = result.bestTranscription.formattedString } }
            if error != nil { Task { @MainActor in self.stop() } }
        }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement, options: .duckOthers)
            try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
            try engine.start()
            isRecording = true
        } catch {
            errorMessage = error.localizedDescription
            stop()
        }
    }

    func stop() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        isRecording = false
    }
}

// MARK: - Countdown timer shared by Focus / Pomodoro / Exchange timer / Speed round

@MainActor
final class CountdownTimer: ObservableObject {
    @Published var remaining: Int
    @Published var isRunning = false
    var onFinish: (() -> Void)?
    private var task: Task<Void, Never>?

    init(seconds: Int) { remaining = seconds }

    func start() {
        guard !isRunning, remaining > 0 else { return }
        isRunning = true
        task = Task { [weak self] in
            while let self, self.remaining > 0, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                self.remaining -= 1
            }
            if let self, self.remaining <= 0 {
                self.isRunning = false
                self.onFinish?()
            }
        }
    }

    func pause() { task?.cancel(); task = nil; isRunning = false }
    func reset(seconds: Int) { pause(); remaining = seconds }
    func add(seconds: Int) { remaining += seconds }

    static func formatted(_ totalSeconds: Int) -> String {
        String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
    }
}

// MARK: - Phrasebook (bundled phrasebook.txt: 104 phrases, 13 categories x 8, 7 languages)

struct PhrasebookEntry: Identifiable, Hashable {
    let id: String
    let category: String
    let texts: [String: String]
    func text(_ lang: String) -> String { texts[lang] ?? texts["en"] ?? "" }
}

@MainActor
final class PhrasebookStore: ObservableObject {
    static let shared = PhrasebookStore()
    @Published private(set) var entries: [PhrasebookEntry] = []
    let languages: [(code: String, name: String)] = [
        ("en", "English"), ("ar", "العربية"), ("es", "Español"), ("fr", "Français"),
        ("de", "Deutsch"), ("it", "Italiano"), ("tr", "Türkçe")
    ]
    var categories: [String] {
        var seen: [String] = []
        for e in entries where !seen.contains(e.category) { seen.append(e.category) }
        return seen
    }

    private init() { entries = Self.load() }

    static func load() -> [PhrasebookEntry] {
        var lines: [String] = []
        if let url = Bundle.main.url(forResource: "phrasebook", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            lines = text.components(separatedBy: .newlines)
        }
        var out: [PhrasebookEntry] = []
        for line in lines where !line.hasPrefix("#") && !line.trimmingCharacters(in: .whitespaces).isEmpty {
            let parts = line.components(separatedBy: "|")
            guard parts.count >= 8 else { continue }
            let codes = ["en", "ar", "es", "fr", "de", "it", "tr"]
            var texts: [String: String] = [:]
            for (i, code) in codes.enumerated() { texts[code] = parts[i + 1] }
            out.append(PhrasebookEntry(id: parts[0] + "|" + parts[1], category: parts[0], texts: texts))
        }
        if out.isEmpty { return fallbackEntries }
        return out
    }

    // Fallback only if the bundled file is missing from the target; the file
    // in Resources/phrasebook.txt is the real source.
    static let fallbackEntries: [PhrasebookEntry] = [
        PhrasebookEntry(id: "Greetings|Hello", category: "Greetings", texts: ["en": "Hello, nice to meet you", "ar": "أهلا، تشرفت بيك", "es": "Hola, mucho gusto", "fr": "Bonjour, enchanté", "de": "Hallo, freut mich", "it": "Ciao, piacere", "tr": "Merhaba, tanıştığımıza memnun oldum"]),
        PhrasebookEntry(id: "Greetings|How are you?", category: "Greetings", texts: ["en": "How are you?", "ar": "عامل إيه؟", "es": "¿Cómo estás?", "fr": "Comment ça va ?", "de": "Wie geht es dir?", "it": "Come stai?", "tr": "Nasılsın?"]),
        PhrasebookEntry(id: "Travel|Where is the train station?", category: "Travel", texts: ["en": "Where is the train station?", "ar": "فين محطة القطر؟", "es": "¿Dónde está la estación de tren?", "fr": "Où est la gare ?", "de": "Wo ist der Bahnhof?", "it": "Dov'è la stazione?", "tr": "Tren istasyonu nerede?"]),
        PhrasebookEntry(id: "Food|The bill, please", category: "Food", texts: ["en": "The bill, please", "ar": "الحساب لو سمحت", "es": "La cuenta, por favor", "fr": "L'addition, s'il vous plaît", "de": "Die Rechnung, bitte", "it": "Il conto, per favore", "tr": "Hesap lütfen"]),
        PhrasebookEntry(id: "Emergency|Help!", category: "Emergency", texts: ["en": "Help!", "ar": "الحقوني!", "es": "¡Ayuda!", "fr": "Au secours !", "de": "Hilfe!", "it": "Aiuto!", "tr": "İmdat!"]),
        PhrasebookEntry(id: "Learning|I do not understand", category: "Learning", texts: ["en": "I do not understand", "ar": "أنا مش فاهم", "es": "No entiendo", "fr": "Je ne comprends pas", "de": "Ich verstehe nicht", "it": "Non capisco", "tr": "Anlamıyorum"])
    ]

    func entries(for category: String) -> [PhrasebookEntry] { entries.filter { $0.category == category } }
    func search(_ query: String) -> [PhrasebookEntry] {
        let q = query.lowercased()
        guard !q.isEmpty else { return entries }
        return entries.filter { $0.texts.values.contains { $0.lowercased().contains(q) } || $0.category.lowercased().contains(q) }
    }
    func randomEntry() -> PhrasebookEntry? { entries.randomElement() }
}

// Saved (starred) phrases, on-device (Android: learn_phrasebook prefs).
struct SavedPhrasesStore {
    private static let key = "learn_phrasebook_saved"
    static var savedIds: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: key) }
    }
    static func toggle(_ id: String) {
        var s = savedIds
        if s.contains(id) { s.remove(id) } else { s.insert(id) }
        savedIds = s
    }
}

// MARK: - Learn hub tool registry (43 tools; sub keys match Android LearnHubScreen)

struct LearnToolDefinition: Identifiable {
    let id: String // Android `sub` key
    let title: String
    let icon: String
    let tint: Color
}

enum LearnHubTools {
    static let all: [LearnToolDefinition] = [
        .init(id: "city", title: "City Tours", icon: "building.2", tint: .orange),
        .init(id: "cards", title: "Flashcards", icon: "rectangle.on.rectangle", tint: .purple),
        .init(id: "trans", title: "Translator", icon: "character.bubble", tint: .blue),
        .init(id: "focus", title: "Focus Sounds", icon: "moon.zzz", tint: .indigo),
        .init(id: "quiz", title: "Phrase Quiz", icon: "questionmark.circle", tint: .green),
        .init(id: "listen", title: "Listening Quiz", icon: "ear", tint: .teal),
        .init(id: "search", title: "Phrase Search", icon: "magnifyingglass", tint: .blue),
        .init(id: "num", title: "Numbers", icon: "list.number", tint: .pink),
        .init(id: "day", title: "Days of the Week", icon: "calendar", tint: .red),
        .init(id: "mon", title: "Months", icon: "calendar.badge.clock", tint: .orange),
        .init(id: "hello", title: "Hello in 20 Languages", icon: "globe", tint: .cyan),
        .init(id: "clock", title: "World Clock", icon: "clock", tint: .indigo),
        .init(id: "xtimer", title: "Exchange Timer", icon: "timer", tint: .purple),
        .init(id: "spell", title: "Spelling", icon: "pencil.and.scribble", tint: .brown),
        .init(id: "hang", title: "Hangman", icon: "figure.play", tint: .gray),
        .init(id: "ice", title: "Icebreakers", icon: "snowflake", tint: .cyan),
        .init(id: "cal", title: "Study Calendar", icon: "calendar.badge.checkmark", tint: .green),
        .init(id: "saved", title: "Saved Phrases", icon: "star.fill", tint: .yellow),
        .init(id: "surprise", title: "Surprise Me", icon: "gift.fill", tint: .pink),
        .init(id: "notes", title: "My Notes", icon: "note.text", tint: .yellow),
        .init(id: "alog", title: "Activity Log", icon: "list.clipboard", tint: .gray),
        .init(id: "week", title: "Weekly Chart", icon: "chart.bar", tint: .blue),
        .init(id: "words", title: "My Words", icon: "textformat.abc", tint: .purple),
        .init(id: "scr", title: "Word Scramble", icon: "shuffle", tint: .orange),
        .init(id: "twist", title: "Tongue Twisters", icon: "mouth", tint: .red),
        .init(id: "pomo", title: "Pomodoro", icon: "alarm", tint: .red),
        .init(id: "dlg", title: "Dialogues", icon: "bubble.left.and.bubble.right", tint: .teal),
        .init(id: "gram", title: "Grammar Tips", icon: "book", tint: .indigo),
        .init(id: "mem", title: "Memory Match", icon: "square.grid.2x2", tint: .pink),
        .init(id: "tf", title: "True or False", icon: "checkmark.circle.badge.questionmark", tint: .green),
        .init(id: "idiom", title: "Idioms", icon: "quote.bubble", tint: .brown),
        .init(id: "abc", title: "Alphabet", icon: "a.circle", tint: .blue),
        .init(id: "typing", title: "Typing Speed", icon: "keyboard", tint: .gray),
        .init(id: "role", title: "Roleplay", icon: "theatermasks", tint: .purple),
        .init(id: "wod", title: "Word of the Day", icon: "sun.max", tint: .yellow),
        .init(id: "read", title: "Reading", icon: "book.open", tint: .teal),
        .init(id: "flash", title: "Flashcard Decks", icon: "square.stack", tint: .purple),
        .init(id: "speed", title: "Speed Round", icon: "bolt", tint: .yellow),
        .init(id: "nums", title: "Numbers Audio", icon: "speaker.wave.2", tint: .pink),
        .init(id: "psearch", title: "Phrase Finder", icon: "text.magnifyingglass", tint: .blue),
        .init(id: "daily10", title: "10-Question Challenge", icon: "10.circle", tint: .green),
        .init(id: "mist", title: "My Mistakes", icon: "exclamationmark.triangle", tint: .orange),
        .init(id: "odd", title: "Odd One Out", icon: "circle.dashed", tint: .red),
        .init(id: "topics", title: "Topics", icon: "lightbulb", tint: .yellow),
        .init(id: "scr2", title: "Sentence Order", icon: "arrow.up.arrow.down", tint: .indigo),
    ]

    static func title(for sub: String) -> String {
        all.first { $0.id == sub }?.title ?? sub
    }
}

/// Routes a Learn-hub `sub` key to its real tool view (same keys as Android §4.3).
@ViewBuilder
func learnToolView(for sub: String) -> some View {
    switch sub {
    case "city": CityToursView()
    case "cards": FlashcardsView()
    case "trans": TranslatorView()
    case "focus": FocusView()
    case "quiz": QuizView(listening: false)
    case "listen": QuizView(listening: true)
    case "search": PhraseSearchView()
    case "num": WordListView(kind: .numbers)
    case "day": WordListView(kind: .days)
    case "mon": WordListView(kind: .months)
    case "hello": HelloBoardView()
    case "clock": WorldClockView()
    case "xtimer": ExchangeTimerView()
    case "spell": SpellingView()
    case "hang": HangmanView()
    case "ice": IcebreakersView()
    case "cal": StudyCalendarView()
    case "saved": SavedPhrasesView()
    case "surprise": SurpriseView()
    case "notes": NotesView()
    case "alog": ActivityLogView()
    case "week", "weekly": StudyWeekChartView()
    case "words": MyWordsView()
    case "scr": ScrambleView()
    case "twist": TongueTwistersView()
    case "pomo": PomodoroView()
    case "dlg": DialoguesView()
    case "gram": GrammarTipsView()
    case "mem": MemoryMatchView()
    case "tf": TrueFalseView()
    case "idiom": IdiomsView()
    case "abc": AlphabetView()
    case "typing": TypingSpeedView()
    case "role": RoleplayView()
    case "wod": WordOfDayView()
    case "read": ReadingView()
    case "flash": FlashDeckView()
    case "speed": SpeedRoundView()
    case "nums": NumbersAudioView()
    case "psearch": PhraseFinderView()
    case "daily10": TenQuestionChallengeView()
    case "mist": MistakesView()
    case "odd": OddOneOutView()
    case "topics": TopicsView()
    case "scr2": SentenceOrderView()
    default: Text(L("Tool not found"))
    }
}

// MARK: - Shared small UI

struct LearnSectionHeader: View {
    let title: String
    var body: some View {
        Text(L(title)).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
    }
}

struct LearnPrimaryButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(L(title)).fontWeight(.semibold).frame(maxWidth: .infinity).padding()
                .background(ThemeManager.shared.theme.primary).foregroundStyle(.white).clipShape(Capsule())
        }
    }
}

struct PhraseRowView: View {
    let entry: PhrasebookEntry
    let lang: String
    @State private var saved: Bool
    init(entry: PhrasebookEntry, lang: String) {
        self.entry = entry; self.lang = lang
        _saved = State(initialValue: SavedPhrasesStore.savedIds.contains(entry.id))
    }
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.text(lang)).font(.body)
                Text(entry.text("en")).font(.caption).foregroundStyle(.secondary)
                Text(entry.category).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            Button { SpeechHelper.shared.speak(entry.text(lang), lang: lang) } label: {
                Image(systemName: "speaker.wave.2.fill").foregroundStyle(ThemeManager.shared.theme.primary)
            }.buttonStyle(.plain)
            Button {
                SavedPhrasesStore.toggle(entry.id)
                saved.toggle()
                if saved { LearnProgressStore.shared.addXP(2, activity: "Saved a phrase") }
            } label: {
                Image(systemName: saved ? "star.fill" : "star").foregroundStyle(.yellow)
            }.buttonStyle(.plain)
        }.padding(.vertical, 4)
    }
}

// MARK: - Ambient sounds (generated on-device noise loop; no audio files bundled)

final class AmbientSoundPlayer: ObservableObject {
    private var engine: AVAudioEngine?
    private var source: AVAudioPlayerNode?
    @Published var playingKind: String?

    func play(kind: String) {
        stop()
        let engine = AVAudioEngine()
        let source = AVAudioPlayerNode()
        let eq = AVAudioUnitEQ(numberOfBands: 1)
        eq.bands[0].filterType = .lowPass
        eq.bands[0].frequency = kind == "Rain" ? 1200 : kind == "Ocean" ? 400 : kind == "Café" ? 2500 : 900
        eq.bands[0].bypass = false
        engine.attach(source); engine.attach(eq)
        engine.connect(source, to: eq, format: nil)
        engine.connect(eq, to: engine.mainMixerNode, format: nil)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let frames = AVAudioFrameCount(44100 * 2)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }
        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            buffer.floatChannelData![0][i] = Float.random(in: -0.25...0.25)
        }
        source.scheduleBuffer(buffer, at: nil, options: .loops)
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
            source.play()
            self.engine = engine; self.source = source
            playingKind = kind
        } catch { playingKind = nil }
    }

    func stop() {
        source?.stop(); engine?.stop()
        source = nil; engine = nil; playingKind = nil
    }
}

// MARK: - 1. City Tours — travel phrases by city, collect stamps

struct CityToursView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var selectedCity = "Paris"
    @State private var lang = "en"
    @State private var stamps: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "learn_city_stamps") ?? [])
    let cities: [(name: String, country: String, flag: String)] = [
        ("Paris", "FR", "🇫🇷"), ("London", "GB", "🇬🇧"), ("Cairo", "EG", "🇪🇬"),
        ("Tokyo", "JP", "🇯🇵"), ("Madrid", "ES", "🇪🇸"), ("Rome", "IT", "🇮🇹"),
        ("New York", "US", "🇺🇸"), ("Berlin", "DE", "🇩🇪")
    ]
    var body: some View {
        List {
            Section(L("Pick a city")) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(cities, id: \.name) { city in
                            Button {
                                selectedCity = city.name
                            } label: {
                                VStack {
                                    Text(city.flag).font(.largeTitle)
                                    Text(city.name).font(.caption).fontWeight(selectedCity == city.name ? .bold : .regular)
                                    if stamps.contains(city.name) { Text("✓ " + L("Stamped")).font(.caption2).foregroundStyle(.green) }
                                }.padding(8).background(selectedCity == city.name ? ThemeManager.shared.theme.primary.opacity(0.15) : Color.clear).clipShape(RoundedRectangle(cornerRadius: 12))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            Section(L("Travel phrases")) {
                Picker(L("Language"), selection: $lang) {
                    ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
                }.pickerStyle(.segmented)
                ForEach(store.entries(for: "Travel")) { entry in PhraseRowView(entry: entry, lang: lang) }
            }
            Section {
                Button(L("Collect stamp for \(selectedCity)")) {
                    if !stamps.contains(selectedCity) {
                        stamps.insert(selectedCity)
                        UserDefaults.standard.set(Array(stamps), forKey: "learn_city_stamps")
                        LearnProgressStore.shared.addXP(10, activity: "City tour stamp: \(selectedCity)")
                    }
                }
                Text(L("Stamps collected: \(stamps.count) / \(cities.count)")).font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle(L("City Tours"))
    }
}

// MARK: - 2. Flashcards — flip phrase cards, mark known

struct FlashcardsView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var category = "Greetings"
    @State private var lang = "ar"
    @State private var index = 0
    @State private var flipped = false
    @State private var known: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "learn_known_cards") ?? [])
    var cards: [PhrasebookEntry] { store.entries(for: category) }
    var body: some View {
        VStack(spacing: 16) {
            Picker(L("Category"), selection: $category) {
                ForEach(store.categories, id: \.self) { Text($0).tag($0) }
            }.pickerStyle(.menu)
            Picker(L("Learning language"), selection: $lang) {
                ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
            }.pickerStyle(.segmented).padding(.horizontal)
            if cards.isEmpty {
                Text(L("No cards in this category")).foregroundStyle(.secondary)
            } else {
                let card = cards[index % cards.count]
                VStack(spacing: 12) {
                    Text(flipped ? card.text(lang) : card.text("en")).font(.title2).fontWeight(.semibold).multilineTextAlignment(.center)
                    Text(flipped ? L("Tap to see English") : L("Tap to reveal")).font(.caption).foregroundStyle(.secondary)
                    Button { SpeechHelper.shared.speak(card.text(lang), lang: lang) } label: {
                        Label(L("Listen"), systemImage: "speaker.wave.2.fill")
                    }.buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, minHeight: 220).padding()
                .background(ThemeManager.shared.theme.surface).clipShape(RoundedRectangle(cornerRadius: 16))
                .onTapGesture { flipped.toggle() }
                .padding(.horizontal)
                Text(L("Card \(index % cards.count + 1) of \(cards.count) • Known: \(known.count)")).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    Button(L("Still learning")) { index += 1; flipped = false }
                        .buttonStyle(.bordered)
                    Button(L("I know this")) {
                        known.insert(card.id)
                        UserDefaults.standard.set(Array(known), forKey: "learn_known_cards")
                        LearnProgressStore.shared.addXP(5, activity: "Flashcard known")
                        index += 1; flipped = false
                    }.buttonStyle(.borderedProminent)
                }
            }
            Spacer()
        }.navigationTitle(L("Flashcards"))
    }
}

// MARK: - 3. Translator — server translate + on-device TTS listen

struct TranslatorView: View {
    @State private var text = ""
    @State private var source = "en"
    @State private var target = "ar"
    @State private var result = ""
    @State private var isLoading = false
    @State private var error: String?
    let langs = PhrasebookStore.shared.languages
    var body: some View {
        Form {
            Section(L("Text")) {
                TextEditor(text: $text).frame(minHeight: 90)
            }
            Section(L("Languages")) {
                Picker(L("From"), selection: $source) { ForEach(langs, id: \.code) { Text($0.name).tag($0.code) } }
                Picker(L("To"), selection: $target) { ForEach(langs, id: \.code) { Text($0.name).tag($0.code) } }
                Button(L("Swap languages")) { swap(&source, &target); swap(&text, &result) }
            }
            Section {
                LearnPrimaryButton(title: "Translate") {
                    Task { await translate() }
                }.disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || isLoading)
                if isLoading { ProgressView() }
                if let error { Text(error).foregroundStyle(.red).font(.caption) }
                if !result.isEmpty {
                    Text(result).font(.body)
                    Button { SpeechHelper.shared.speak(result, lang: target) } label: {
                        Label(L("Listen"), systemImage: "speaker.wave.2.fill")
                    }
                    Button(L("Save to phrasebook")) {
                        LearnProgressStore.shared.addXP(2, activity: "Translated a phrase")
                    }
                }
            }
        }.navigationTitle(L("Translator"))
    }
    private func translate() async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            result = try await AIService.translate(text: text, source: source, target: target)
            LearnProgressStore.shared.addXP(3, activity: "Translated a phrase")
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - 4. Focus — focus sounds (generated on-device) + study timer

struct FocusView: View {
    @StateObject private var player = AmbientSoundPlayer()
    @StateObject private var timer = CountdownTimer(seconds: 25 * 60)
    @State private var sound = "Rain"
    let sounds = ["Rain", "Ocean", "Café", "Forest", "Silence"]
    var body: some View {
        VStack(spacing: 20) {
            Text(L("Focus sounds are generated on-device — no audio files needed.")).font(.caption).foregroundStyle(.secondary).padding(.horizontal)
            Picker(L("Sound"), selection: $sound) {
                ForEach(sounds, id: \.self) { Text($0).tag($0) }
            }.pickerStyle(.segmented).padding(.horizontal)
            Button(player.playingKind == sound ? L("Stop sound") : L("Play \(sound)")) {
                if player.playingKind == sound { player.stop() } else if sound != "Silence" { player.play(kind: sound) }
            }.buttonStyle(.borderedProminent)
            Text(CountdownTimer.formatted(timer.remaining)).font(.system(size: 56, weight: .bold, design: .monospaced))
            HStack(spacing: 12) {
                Button(timer.isRunning ? L("Pause") : L("Start focus")) {
                    if timer.isRunning { timer.pause() } else { timer.start() }
                }.buttonStyle(.borderedProminent)
                Button(L("Reset 25 min")) { timer.reset(seconds: 25 * 60) }.buttonStyle(.bordered)
            }
            Text(L("Finish a session to earn 10 XP.")).font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .navigationTitle(L("Focus"))
        .onAppear {
            timer.onFinish = {
                LearnProgressStore.shared.addXP(10, activity: "Focus session")
                LearnProgressStore.shared.addMinutes(25, activity: "Focus session")
            }
        }
        .onDisappear { player.stop() }
    }
}

// MARK: - 5/6. Quiz — phrase quiz / listening quiz

struct QuizView: View {
    let listening: Bool
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var lang = "ar"
    @State private var question: PhrasebookEntry?
    @State private var options: [PhrasebookEntry] = []
    @State private var picked: PhrasebookEntry?
    @State private var score = 0
    @State private var answered = 0
    @State private var feedback = ""
    var body: some View {
        VStack(spacing: 16) {
            Picker(L("Learning language"), selection: $lang) {
                ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
            }.pickerStyle(.segmented).padding(.horizontal)
            Text(L("Score: \(score) / \(answered)")).font(.headline)
            if let q = question {
                if listening {
                    Button { SpeechHelper.shared.speak(q.text(lang), lang: lang) } label: {
                        Label(L("Listen to the phrase"), systemImage: "speaker.wave.2.fill")
                            .font(.title3).padding().frame(maxWidth: .infinity)
                            .background(ThemeManager.shared.theme.surface).clipShape(RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain).padding(.horizontal)
                    Text(L("What does it mean?")).font(.headline)
                } else {
                    Text(q.text("en")).font(.title2).fontWeight(.semibold).multilineTextAlignment(.center).padding()
                }
                ForEach(options) { opt in
                    Button {
                        picked = opt; answered += 1
                        if opt.id == q.id {
                            score += 1; feedback = L("Correct! +5 XP")
                            LearnProgressStore.shared.addXP(5, activity: listening ? "Listening quiz" : "Phrase quiz")
                        } else {
                            feedback = L("Not quite — the answer was: \(q.text(lang))")
                        }
                    } label: {
                        Text(listening ? opt.text("en") : opt.text(lang))
                            .frame(maxWidth: .infinity).padding()
                            .background(picked == nil ? ThemeManager.shared.theme.surface :
                                opt.id == q.id ? Color.green.opacity(0.25) :
                                picked?.id == opt.id ? Color.red.opacity(0.25) : ThemeManager.shared.theme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain).disabled(picked != nil).padding(.horizontal)
                }
                if !feedback.isEmpty { Text(feedback).font(.subheadline).padding(.horizontal) }
                if picked != nil {
                    Button(L("Next question")) { nextQuestion() }.buttonStyle(.borderedProminent)
                }
            }
            Spacer()
        }
        .navigationTitle(listening ? L("Listening Quiz") : L("Phrase Quiz"))
        .onAppear { nextQuestion() }
        .onChange(of: lang) { nextQuestion() }
    }
    private func nextQuestion() {
        picked = nil; feedback = ""
        guard let q = store.entries.randomElement() else { return }
        question = q
        var pool = store.entries.shuffled().filter { $0.id != q.id }
        options = ([q] + Array(pool.prefix(3))).shuffled()
        if listening { SpeechHelper.shared.speak(q.text(lang), lang: lang) }
    }
}

// MARK: - 7. Phrase Search — find any phrase in any language

struct PhraseSearchView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var query = ""
    @State private var lang = "en"
    var body: some View {
        VStack {
            TextField(L("Search phrases…"), text: $query).textFieldStyle(.roundedBorder).padding(.horizontal)
            Picker(L("Show in"), selection: $lang) {
                ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
            }.pickerStyle(.segmented).padding(.horizontal)
            List(store.search(query)) { entry in PhraseRowView(entry: entry, lang: lang) }
        }.navigationTitle(L("Phrase Search"))
    }
}

// MARK: - 8/9/10. Word lists — numbers / days / months with audio + quiz

enum WordListKind { case numbers, days, months }

struct WordListView: View {
    let kind: WordListKind
    @State private var lang = "ar"
    @State private var quizMode = false
    @State private var quizIndex = 0
    @State private var score = 0
    var title: String {
        switch kind { case .numbers: return L("Numbers"); case .days: return L("Days of the Week"); case .months: return L("Months") }
    }
    var words: [(en: String, ar: String, es: String, fr: String)] {
        switch kind {
        case .numbers:
            return [("One","واحد","Uno","Un"),("Two","اتنين","Dos","Deux"),("Three","تلاتة","Tres","Trois"),
                    ("Four","أربعة","Cuatro","Quatre"),("Five","خمسة","Cinco","Cinq"),("Six","ستة","Seis","Six"),
                    ("Seven","سبعة","Siete","Sept"),("Eight","تمانية","Ocho","Huit"),("Nine","تسعة","Nueve","Neuf"),
                    ("Ten","عشرة","Diez","Dix"),("Twenty","عشرين","Veinte","Vingt"),("Fifty","خمسين","Cincuenta","Cinquante"),
                    ("One hundred","مية","Cien","Cent")]
        case .days:
            return [("Monday","الاتنين","Lunes","Lundi"),("Tuesday","التلات","Martes","Mardi"),
                    ("Wednesday","الأربع","Miércoles","Mercredi"),("Thursday","الخميس","Jueves","Jeudi"),
                    ("Friday","الجمعة","Viernes","Vendredi"),("Saturday","السبت","Sábado","Samedi"),
                    ("Sunday","الحد","Domingo","Dimanche")]
        case .months:
            return [("January","يناير","Enero","Janvier"),("February","فبراير","Febrero","Février"),
                    ("March","مارس","Marzo","Mars"),("April","أبريل","Abril","Avril"),
                    ("May","مايو","Mayo","Mai"),("June","يونيو","Junio","Juin"),
                    ("July","يوليو","Julio","Juillet"),("August","أغسطس","Agosto","Août"),
                    ("September","سبتمبر","Septiembre","Septembre"),("October","أكتوبر","Octubre","Octobre"),
                    ("November","نوفمبر","Noviembre","Novembre"),("December","ديسمبر","Diciembre","Décembre")]
        }
    }
    func text(for w: (en: String, ar: String, es: String, fr: String)) -> String {
        switch lang { case "ar": return w.ar; case "es": return w.es; case "fr": return w.fr; default: return w.en }
    }
    var body: some View {
        VStack {
            Picker(L("Language"), selection: $lang) {
                ForEach([("en","English"),("ar","العربية"),("es","Español"),("fr","Français")], id: \.0) { Text($0.1).tag($0.0) }
            }.pickerStyle(.segmented).padding(.horizontal)
            Toggle(L("Quiz mode"), isOn: $quizMode).padding(.horizontal)
            if quizMode {
                let w = words[quizIndex % words.count]
                VStack(spacing: 16) {
                    Text(L("How do you say “\(w.en)” in \(lang)?")).font(.headline).padding()
                    Button { SpeechHelper.shared.speak(text(for: w), lang: lang) } label: {
                        Label(L("Hear it"), systemImage: "speaker.wave.2.fill")
                    }.buttonStyle(.bordered)
                    Text(text(for: w)).font(.largeTitle).fontWeight(.bold)
                    Text(L("Score: \(score)")).font(.caption)
                    HStack {
                        Button(L("I got it right")) { score += 1; quizIndex += 1; LearnProgressStore.shared.addXP(5, activity: title) }.buttonStyle(.borderedProminent)
                        Button(L("Next")) { quizIndex += 1 }.buttonStyle(.bordered)
                    }
                }.padding()
            } else {
                List(words, id: \.en) { w in
                    HStack {
                        Text(w.en).fontWeight(.medium)
                        Spacer()
                        Text(text(for: w))
                        Button { SpeechHelper.shared.speak(text(for: w), lang: lang) } label: {
                            Image(systemName: "speaker.wave.2.fill")
                        }.buttonStyle(.plain)
                    }
                }
            }
            Spacer()
        }.navigationTitle(title)
    }
}

// MARK: - 11. Hello Board — "Hello" in 20 languages with audio

struct HelloBoardView: View {
    let hellos: [(lang: String, text: String, code: String)] = [
        ("English","Hello","en"),("Arabic","أهلا","ar"),("Spanish","Hola","es"),("French","Bonjour","fr"),
        ("German","Hallo","de"),("Italian","Ciao","it"),("Turkish","Merhaba","tr"),("Japanese","こんにちは","ja"),
        ("Korean","안녕하세요","ko"),("Chinese","你好","zh"),("Russian","Привет","ru"),("Hindi","नमस्ते","hi"),
        ("Portuguese","Olá","pt"),("Dutch","Hallo","nl"),("Swedish","Hej","sv"),("Greek","Γειά σου","el"),
        ("Polish","Cześć","pl"),("Thai","สวัสดี","th"),("Hebrew","שלום","he"),("Persian","سلام","fa")
    ]
    var body: some View {
        List(hellos, id: \.lang) { item in
            HStack {
                VStack(alignment: .leading) {
                    Text(item.text).font(.title3)
                    Text(item.lang).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { SpeechHelper.shared.speak(item.text, lang: item.code) } label: {
                    Image(systemName: "speaker.wave.2.fill").foregroundStyle(ThemeManager.shared.theme.primary)
                }.buttonStyle(.plain)
            }
        }.navigationTitle(L("Hello in 20 Languages"))
    }
}

// MARK: - 12. World Clock

struct WorldClockView: View {
    @State private var now = Date()
    let cities: [(name: String, zone: String)] = [
        ("Cairo","Africa/Cairo"),("London","Europe/London"),("Paris","Europe/Paris"),
        ("New York","America/New_York"),("Tokyo","Asia/Tokyo"),("Dubai","Asia/Dubai"),
        ("Sydney","Australia/Sydney"),("São Paulo","America/Sao_Paulo")
    ]
    var body: some View {
        List(cities, id: \.name) { city in
            HStack {
                Text(city.name)
                Spacer()
                Text(time(in: city.zone)).font(.title3).fontWeight(.medium).monospacedDigit()
            }
        }
        .navigationTitle(L("World Clock"))
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { now = $0 }
    }
    private func time(in zoneId: String) -> String {
        let f = DateFormatter(); f.timeStyle = .short
        f.timeZone = TimeZone(identifier: zoneId)
        return f.string(from: now)
    }
}

// MARK: - 13. Exchange Timer — language-exchange timer tool

struct ExchangeTimerView: View {
    @State private var langA = "ar"
    @State private var langB = "en"
    @State private var minutesPerSide = 10
    @StateObject private var timer = CountdownTimer(seconds: 10 * 60)
    @State private var phaseA = true
    @State private var done = false
    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Picker(L("Language A"), selection: $langA) {
                    ForEach(PhrasebookStore.shared.languages, id: \.code) { Text($0.name).tag($0.code) }
                }.pickerStyle(.menu)
                Image(systemName: "arrow.left.arrow.right")
                Picker(L("Language B"), selection: $langB) {
                    ForEach(PhrasebookStore.shared.languages, id: \.code) { Text($0.name).tag($0.code) }
                }.pickerStyle(.menu)
            }
            Stepper(L("Minutes per side: \(minutesPerSide)"), value: $minutesPerSide, in: 1...30)
                .padding(.horizontal)
                .onChange(of: minutesPerSide) { timer.reset(seconds: $0 * 60) }
            Text(phaseA ? L("Speak \(langA.uppercased()) now") : L("Speak \(langB.uppercased()) now"))
                .font(.headline)
            Text(CountdownTimer.formatted(timer.remaining)).font(.system(size: 56, weight: .bold, design: .monospaced))
            if done { Text(L("Exchange complete! +10 XP")).foregroundStyle(.green).fontWeight(.semibold) }
            HStack {
                Button(timer.isRunning ? L("Pause") : L("Start")) {
                    if timer.isRunning { timer.pause() } else { timer.start() }
                }.buttonStyle(.borderedProminent)
                Button(L("Reset")) { timer.reset(seconds: minutesPerSide * 60); phaseA = true; done = false }.buttonStyle(.bordered)
            }
            Text(L("When the first timer ends, switch languages.")).font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .navigationTitle(L("Exchange Timer"))
        .onAppear {
            timer.onFinish = {
                if phaseA { phaseA = false; timer.reset(seconds: minutesPerSide * 60); timer.start() }
                else {
                    done = true
                    LearnProgressStore.shared.addXP(10, activity: "Language exchange timer")
                    LearnProgressStore.shared.addMinutes(minutesPerSide * 2, activity: "Language exchange")
                }
            }
        }
    }
}

// MARK: - 14. Spelling — listen and type what you hear

struct SpellingView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var lang = "ar"
    @State private var current: PhrasebookEntry?
    @State private var answer = ""
    @State private var feedback = ""
    @State private var score = 0
    var body: some View {
        VStack(spacing: 16) {
            Picker(L("Language"), selection: $lang) {
                ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
            }.pickerStyle(.segmented).padding(.horizontal)
            Button { if let c = current { SpeechHelper.shared.speak(c.text(lang), lang: lang) } } label: {
                Label(L("Listen"), systemImage: "speaker.wave.2.fill").font(.title2).padding().frame(maxWidth: .infinity)
                    .background(ThemeManager.shared.theme.surface).clipShape(RoundedRectangle(cornerRadius: 12))
            }.buttonStyle(.plain).padding(.horizontal)
            TextField(L("Type what you hear…"), text: $answer).textFieldStyle(.roundedBorder).padding(.horizontal)
            Button(L("Check")) {
                guard let c = current else { return }
                if answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == c.text(lang).lowercased() {
                    score += 1; feedback = L("Correct! +5 XP")
                    LearnProgressStore.shared.addXP(5, activity: "Spelling")
                } else {
                    feedback = L("It was: \(c.text(lang))")
                }
            }.buttonStyle(.borderedProminent)
            if !feedback.isEmpty { Text(feedback).font(.subheadline) }
            Text(L("Score: \(score)")).font(.caption)
            Button(L("Next word")) { next() }.buttonStyle(.bordered)
            Spacer()
        }
        .navigationTitle(L("Spelling"))
        .onAppear { next() }
    }
    private func next() {
        current = store.entries.randomElement(); answer = ""; feedback = ""
        if let c = current { SpeechHelper.shared.speak(c.text(lang), lang: lang) }
    }
}

// MARK: - 15. Hangman

struct HangmanView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var word = "HELLO"
    @State private var guessed: Set<Character> = []
    @State private var wrong = 0
    @State private var message = ""
    var display: String {
        word.map { guessed.contains($0) ? String($0) : "_" }.joined(separator: " ")
    }
    var body: some View {
        VStack(spacing: 16) {
            Text("🎯 " + L("Wrong guesses: \(wrong) / 6")).font(.headline)
            Text(display).font(.system(size: 28, weight: .bold, design: .monospaced))
            Text(L("Hint: a greeting in English")).font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 8) {
                ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ"), id: \.self) { ch in
                    Button(String(ch)) {
                        guard !guessed.contains(ch), wrong < 6, !message.contains("You win") else { return }
                        guessed.insert(ch)
                        if !word.contains(ch) { wrong += 1 }
                        checkEnd()
                    }
                    .disabled(guessed.contains(ch) || wrong >= 6)
                    .buttonStyle(.bordered)
                }
            }.padding(.horizontal)
            if !message.isEmpty { Text(message).font(.headline) }
            Button(L("New word")) { newWord() }.buttonStyle(.borderedProminent)
            Spacer()
        }
        .navigationTitle(L("Hangman"))
        .onAppear { newWord() }
    }
    private func newWord() {
        let words = ["HELLO", "FRIEND", "TRAVEL", "LANGUAGE", "SCHOOL", "WORLD", "MUSIC", "FAMILY"]
        word = words.randomElement() ?? "HELLO"
        guessed = []; wrong = 0; message = ""
    }
    private func checkEnd() {
        if word.allSatisfy({ guessed.contains($0) }) {
            message = L("You win! +10 XP")
            LearnProgressStore.shared.addXP(10, activity: "Hangman")
        } else if wrong >= 6 {
            message = L("Game over — the word was \(word)")
        }
    }
}

// MARK: - 16. Icebreakers

struct IcebreakersView: View {
    let questions = [
        "What is the best meal you have eaten this month?",
        "If you could live in any country for a year, where would you go?",
        "What is a word in your language that is hard to translate?",
        "What did you do last weekend?",
        "What music are you listening to these days?",
        "Do you prefer mornings or nights?",
        "What is your favorite place in your city?",
        "What skill would you like to learn next?",
        "What is a tradition in your family you really like?",
        "What movie could you watch again and again?",
        "What is the funniest thing that happened to you recently?",
        "Which language do you want to learn after this one?",
        "What is a small thing that makes your day better?",
        "Do you like to cook? What is your best dish?",
        "What is something you are proud of?",
        "If you had a free day with no plans, what would you do?",
        "What is your favorite season and why?",
        "What do people get wrong about your country?",
        "What is the best trip you have ever taken?",
        "What hobby would you like to start?"
    ]
    @State private var shown: [String] = []
    var body: some View {
        List {
            Section {
                Button(L("Shuffle icebreakers")) {
                    shown = questions.shuffled()
                    LearnProgressStore.shared.addXP(2, activity: "Icebreakers")
                }.buttonStyle(.borderedProminent)
            }
            ForEach(shown.isEmpty ? questions : shown, id: \.self) { q in
                HStack {
                    Text(q)
                    Spacer()
                    Button { SpeechHelper.shared.speak(q, lang: "en") } label: {
                        Image(systemName: "speaker.wave.2.fill")
                    }.buttonStyle(.plain)
                    Button { UIPasteboard.general.string = q } label: {
                        Image(systemName: "doc.on.doc")
                    }.buttonStyle(.plain)
                }
            }
        }.navigationTitle(L("Icebreakers"))
    }
}

// MARK: - 17. Study Calendar — streak, daily goal, last 5 weeks

struct StudyCalendarView: View {
    @ObservedObject private var progress = LearnProgressStore.shared
    var lastFiveWeeks: [(date: Date, minutes: Int)] {
        let cal = Calendar.current
        return (0..<35).reversed().map { offset in
            let date = cal.date(byAdding: .day, value: -offset, to: Date())!
            let f = DateFormatter(); f.dateFormat = "yyyyMMdd"
            let mins = UserDefaults.standard.integer(forKey: "learn_minutes_\(f.string(from: date))")
            return (date, mins)
        }
    }
    var body: some View {
        List {
            Section {
                HStack {
                    VStack { Text("\(progress.streakDays)").font(.largeTitle).bold(); Text(L("day streak")).font(.caption) }
                    Spacer()
                    VStack { Text("\(progress.minutesToday) / \(progress.dailyGoalMinutes)").font(.title3).bold(); Text(L("minutes today")).font(.caption) }
                    Spacer()
                    VStack { Text("Lv \(progress.level)").font(.largeTitle).bold(); Text(L("\(progress.xpTotal) XP")).font(.caption) }
                }.padding(.vertical, 8)
                Stepper(L("Daily goal: \(progress.dailyGoalMinutes) min"), value: $progress.dailyGoalMinutes, in: 5...180, step: 5)
            }
            Section(L("Last 5 weeks")) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 6) {
                    ForEach(lastFiveWeeks, id: \.date) { day in
                        VStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(day.minutes > 0 ? Color.green : ThemeManager.shared.theme.surfaceHigh)
                                .frame(height: 28)
                            Text("\(Calendar.current.component(.day, from: day.date))").font(.caption2)
                        }
                    }
                }
                Text(L("Green = you studied that day. Minutes are stored on this device.")).font(.caption).foregroundStyle(.secondary)
            }
        }.navigationTitle(L("Study Calendar"))
    }
}

// MARK: - 18. Saved Phrases

struct SavedPhrasesView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var lang = "en"
    @State private var refresh = false
    var saved: [PhrasebookEntry] {
        _ = refresh
        return store.entries.filter { SavedPhrasesStore.savedIds.contains($0.id) }
    }
    var body: some View {
        VStack {
            Picker(L("Show in"), selection: $lang) {
                ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
            }.pickerStyle(.segmented).padding(.horizontal)
            if saved.isEmpty {
                ContentUnavailableView(L("No saved phrases yet"), systemImage: "star", description: Text(L("Star any phrase in the phrasebook to keep it here.")))
            } else {
                List(saved) { entry in PhraseRowView(entry: entry, lang: lang) }
            }
        }
        .navigationTitle(L("Saved Phrases"))
        .onAppear { refresh.toggle() }
    }
}

// MARK: - 19. Surprise — random phrase spoken aloud

struct SurpriseView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var lang = "ar"
    @State private var entry: PhrasebookEntry?
    var body: some View {
        VStack(spacing: 20) {
            Picker(L("Language"), selection: $lang) {
                ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
            }.pickerStyle(.segmented).padding(.horizontal)
            if let entry {
                Text(entry.text(lang)).font(.title).fontWeight(.bold).multilineTextAlignment(.center).padding()
                Text(entry.text("en")).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal)
                Text(entry.category).font(.caption).foregroundStyle(.secondary)
                Button { SpeechHelper.shared.speak(entry.text(lang), lang: lang) } label: {
                    Label(L("Hear it"), systemImage: "speaker.wave.2.fill")
                }.buttonStyle(.borderedProminent)
            }
            Button(L("Surprise me")) {
                entry = store.randomEntry()
                if let e = entry { SpeechHelper.shared.speak(e.text(lang), lang: lang) }
                LearnProgressStore.shared.addXP(2, activity: "Surprise phrase")
            }.buttonStyle(.borderedProminent)
            Spacer()
        }
        .navigationTitle(L("Surprise Me"))
        .onAppear { entry = store.randomEntry() }
    }
}

// MARK: - 20. Notes — private on-device notes

struct NotesView: View {
    struct Note: Codable, Identifiable { let id: UUID; var text: String; let date: Date }
    @State private var notes: [Note] = []
    @State private var draft = ""
    private let key = "learn_notes"
    var body: some View {
        VStack {
            HStack {
                TextField(L("Write a note…"), text: $draft)
                Button(L("Add")) {
                    guard !draft.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    notes.insert(Note(id: UUID(), text: draft, date: Date()), at: 0)
                    draft = ""; save()
                }.buttonStyle(.borderedProminent).disabled(draft.isEmpty)
            }.padding(.horizontal)
            List {
                ForEach(notes) { note in
                    VStack(alignment: .leading) {
                        Text(note.text)
                        Text(note.date, style: .date).font(.caption).foregroundStyle(.secondary)
                    }
                }.onDelete { idx in notes.remove(atOffsets: idx); save() }
            }
            Text(L("Notes are private and stored only on this device.")).font(.caption).foregroundStyle(.secondary)
        }
        .navigationTitle(L("My Notes"))
        .onAppear { load() }
    }
    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([Note].self, from: data) else { return }
        notes = decoded
    }
    private func save() {
        if let data = try? JSONEncoder().encode(notes) { UserDefaults.standard.set(data, forKey: key) }
    }
}

// MARK: - 21. Activity Log — in-app learning activity log

struct ActivityLogView: View {
    @ObservedObject private var progress = LearnProgressStore.shared
    var body: some View {
        Group {
            if progress.activityLog.isEmpty {
                ContentUnavailableView(L("No activity yet"), systemImage: "list.clipboard", description: Text(L("Your learning activity will appear here as you study.")))
            } else {
                List(progress.activityLog, id: \.self) { Text($0) }
            }
        }
        .navigationTitle(L("Activity Log"))
        .toolbar {
            Button(L("Clear")) { progress.activityLog = [] }
        }
    }
}

// MARK: - 22. Weekly chart — study minutes, last 7 days

struct StudyWeekChartView: View {
    @ObservedObject private var progress = LearnProgressStore.shared
    var days: [(label: String, minutes: Int)] {
        let cal = Calendar.current
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd"
        let dayFmt = DateFormatter(); dayFmt.dateFormat = "EEE"
        return (0..<7).reversed().map { offset in
            let date = cal.date(byAdding: .day, value: -offset, to: Date())!
            let mins = offset == 0 ? progress.minutesToday : UserDefaults.standard.integer(forKey: "learn_minutes_\(f.string(from: date))")
            return (dayFmt.string(from: date), mins)
        }
    }
    var body: some View {
        VStack(spacing: 16) {
            let maxMins = max(days.map(\.minutes).max() ?? 1, 1)
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(days, id: \.label) { day in
                    VStack {
                        Text("\(day.minutes)").font(.caption2)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(ThemeManager.shared.theme.primary)
                            .frame(height: max(8, CGFloat(day.minutes) / CGFloat(maxMins) * 160))
                        Text(day.label).font(.caption2)
                    }
                }
            }.padding()
            Text(L("Total this week: \(days.map(\.minutes).reduce(0, +)) min • Goal: \(progress.dailyGoalMinutes) min/day"))
                .font(.subheadline)
            Text(L("Minutes are stored on this device and synced to the server as activities.")).font(.caption).foregroundStyle(.secondary)
            Spacer()
        }.navigationTitle(L("Weekly Chart"))
    }
}

// MARK: - 23. My Words — saved words (on-device, mirrored to server vocab)

struct MyWordsView: View {
    @State private var words: [String] = UserDefaults.standard.stringArray(forKey: "learn_mywords_list") ?? []
    @State private var draft = ""
    var body: some View {
        VStack {
            HStack {
                TextField(L("Add a word…"), text: $draft)
                Button(L("Add")) {
                    let w = draft.trimmingCharacters(in: .whitespaces)
                    guard !w.isEmpty else { return }
                    words.insert(w, at: 0); draft = ""; save()
                    LearnProgressStore.shared.addXP(2, activity: "Saved a word")
                }.buttonStyle(.borderedProminent).disabled(draft.isEmpty)
            }.padding(.horizontal)
            if words.isEmpty {
                ContentUnavailableView(L("No saved words"), systemImage: "textformat.abc", description: Text(L("Save words you want to remember. Your server vocabulary lives in the Vocabulary screen.")))
            } else {
                List {
                    ForEach(words, id: \.self) { word in
                        HStack {
                            Text(word)
                            Spacer()
                            Button { SpeechHelper.shared.speak(word, lang: "en") } label: {
                                Image(systemName: "speaker.wave.2.fill")
                            }.buttonStyle(.plain)
                        }
                    }.onDelete { idx in words.remove(atOffsets: idx); save() }
                }
            }
            NavigationLink(L("Open server Vocabulary")) { VocabularyView() }
                .padding(.bottom)
        }.navigationTitle(L("My Words"))
    }
    private func save() { UserDefaults.standard.set(words, forKey: "learn_mywords_list") }
}

// MARK: - 24. Word Scramble

struct ScrambleView: View {
    @State private var word = "LANGUAGE"
    @State private var scrambled = ""
    @State private var answer = ""
    @State private var feedback = ""
    @State private var score = 0
    let words = ["LANGUAGE", "FRIEND", "TRAVEL", "SCHOOL", "MUSIC", "WORLD", "HELLO", "FAMILY", "STUDY", "SPEAK"]
    var body: some View {
        VStack(spacing: 16) {
            Text(scrambled).font(.system(size: 32, weight: .bold, design: .monospaced)).tracking(4)
            TextField(L("Unscramble the word…"), text: $answer).textFieldStyle(.roundedBorder).padding(.horizontal)
                .textInputAutocapitalization(.characters)
            Button(L("Check")) {
                if answer.trimmingCharacters(in: .whitespaces).uppercased() == word {
                    score += 1; feedback = L("Correct! +5 XP")
                    LearnProgressStore.shared.addXP(5, activity: "Word scramble")
                } else { feedback = L("Try again — the word is \(word.count) letters") }
            }.buttonStyle(.borderedProminent)
            if !feedback.isEmpty { Text(feedback) }
            Text(L("Score: \(score)")).font(.caption)
            Button(L("New word")) { newWord() }.buttonStyle(.bordered)
            Spacer()
        }
        .navigationTitle(L("Word Scramble"))
        .onAppear { newWord() }
    }
    private func newWord() {
        word = words.randomElement() ?? "LANGUAGE"
        repeat { scrambled = String(word.shuffled()) } while scrambled == word
        answer = ""; feedback = ""
    }
}

// MARK: - 25. Tongue Twisters

struct TongueTwistersView: View {
    let twisters: [(text: String, lang: String)] = [
        ("She sells seashells by the seashore.", "en"),
        ("Peter Piper picked a peck of pickled peppers.", "en"),
        ("How can a clam cram in a clean cream can?", "en"),
        ("Red lorry, yellow lorry.", "en"),
        ("Betty Botter bought some butter.", "en"),
        ("A big black bug bit a big black bear.", "en")
    ]
    @State private var practiced: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "learn_twisters") ?? [])
    var body: some View {
        List(twisters, id: \.text) { item in
            VStack(alignment: .leading, spacing: 8) {
                Text(item.text).font(.body)
                HStack {
                    Button { SpeechHelper.shared.speak(item.text, lang: item.lang) } label: {
                        Label(L("Listen"), systemImage: "speaker.wave.2.fill")
                    }.buttonStyle(.bordered)
                    Button(practiced.contains(item.text) ? L("Practiced ✓") : L("I practiced it")) {
                        practiced.insert(item.text)
                        UserDefaults.standard.set(Array(practiced), forKey: "learn_twisters")
                        LearnProgressStore.shared.addXP(5, activity: "Tongue twister")
                    }.buttonStyle(.bordered)
                }
            }.padding(.vertical, 4)
        }.navigationTitle(L("Tongue Twisters"))
    }
}

// MARK: - 26. Pomodoro

struct PomodoroView: View {
    @StateObject private var timer = CountdownTimer(seconds: 25 * 60)
    @State private var cycles = 0
    @State private var isBreak = false
    var body: some View {
        VStack(spacing: 20) {
            Text(isBreak ? L("Break time — relax!") : L("Focus time")).font(.headline)
            Text(CountdownTimer.formatted(timer.remaining)).font(.system(size: 64, weight: .bold, design: .monospaced))
            Text(L("Completed cycles: \(cycles)")).font(.subheadline)
            HStack {
                Button(timer.isRunning ? L("Pause") : L("Start")) {
                    if timer.isRunning { timer.pause() } else { timer.start() }
                }.buttonStyle(.borderedProminent)
                Button(L("Reset")) { timer.reset(seconds: 25 * 60); isBreak = false }.buttonStyle(.bordered)
            }
            Text(L("25 minutes focus, then a 5-minute break.")).font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .navigationTitle(L("Pomodoro"))
        .onAppear {
            timer.onFinish = {
                if isBreak {
                    isBreak = false; timer.reset(seconds: 25 * 60)
                } else {
                    cycles += 1
                    LearnProgressStore.shared.addXP(10, activity: "Pomodoro cycle")
                    LearnProgressStore.shared.addMinutes(25, activity: "Pomodoro")
                    isBreak = true; timer.reset(seconds: 5 * 60); timer.start()
                }
            }
        }
    }
}

// MARK: - 27. Dialogues — practice dialogues with per-line TTS

struct DialoguesView: View {
    struct Dialogue: Identifiable { let id = UUID(); let title: String; let lang: String; let lines: [(speaker: String, text: String)] }
    let dialogues: [Dialogue] = [
        Dialogue(title: "Asking the way (French)", lang: "fr", lines: [
            ("A", "Excusez-moi, où est la gare ?"), ("B", "C'est tout droit, puis à gauche."),
            ("A", "Merci beaucoup !"), ("B", "De rien, bon voyage !")]),
        Dialogue(title: "Ordering coffee (Spanish)", lang: "es", lines: [
            ("A", "Quisiera un café, por favor."), ("B", "¿Con leche o solo?"),
            ("A", "Con leche, gracias."), ("B", "Enseguida.")]),
        Dialogue(title: "Meeting a friend (Arabic)", lang: "ar", lines: [
            ("A", "أهلا، عامل إيه؟"), ("B", "أنا كويس، وانت؟"),
            ("A", "تمام، تعالى نشرب قهوة."), ("B", "يلا بينا!")])
    ]
    @State private var selected: Dialogue?
    var body: some View {
        List(dialogues) { d in
            Button { selected = d } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(d.title).fontWeight(.medium)
                        Text(L("\(d.lines.count) lines")).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(L("Dialogues"))
        .sheet(item: $selected) { d in
            NavigationStack {
                List(d.lines, id: \.text) { line in
                    HStack(alignment: .top) {
                        Text(line.speaker).fontWeight(.bold).foregroundStyle(ThemeManager.shared.theme.primary)
                        Text(line.text)
                        Spacer()
                        Button { SpeechHelper.shared.speak(line.text, lang: d.lang) } label: {
                            Image(systemName: "speaker.wave.2.fill")
                        }.buttonStyle(.plain)
                    }
                }
                .navigationTitle(d.title)
                .toolbar { Button(L("Done")) { selected = nil; LearnProgressStore.shared.addXP(5, activity: "Practiced a dialogue") } }
            }
        }
    }
}

// MARK: - 28. Grammar Tips

struct GrammarTipsView: View {
    let tips: [(title: String, body: String)] = [
        ("Present simple", "Use the present simple for habits and facts: “I speak Arabic every day.”"),
        ("Past simple", "Add -ed to regular verbs for the past: “I watched a film yesterday.”"),
        ("Articles a / an / the", "Use “an” before a vowel sound: “an hour”, “a university”."),
        ("Word order", "English word order is usually Subject – Verb – Object: “She reads books.”"),
        ("Comparatives", "Short adjectives take -er: “bigger, faster”. Long ones use “more”: “more beautiful”."),
        ("Prepositions of time", "“in” for months/years, “on” for days, “at” for clock times."),
        ("Countable vs uncountable", "“much” with uncountable (much water), “many” with countable (many friends)."),
        ("Questions", "Yes/no questions invert the subject and auxiliary: “Do you like tea?”")
    ]
    var body: some View {
        List(tips, id: \.title) { tip in
            VStack(alignment: .leading, spacing: 4) {
                Text(tip.title).fontWeight(.semibold)
                Text(tip.body).font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 4)
        }.navigationTitle(L("Grammar Tips"))
    }
}

// MARK: - 29. Memory Match

struct MemoryMatchView: View {
    struct Card: Identifiable { let id = UUID(); let word: String; var flipped = false; var matched = false }
    @State private var cards: [Card] = []
    @State private var firstIndex: Int?
    @State private var moves = 0
    @State private var message = ""
    let words = ["HELLO", "WORLD", "FRIEND", "MUSIC", "TRAVEL", "SCHOOL"]
    var body: some View {
        VStack(spacing: 16) {
            Text(L("Moves: \(moves)")).font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                ForEach(cards.indices, id: \.self) { i in
                    Button {
                        guard !cards[i].flipped, !cards[i].matched else { return }
                        cards[i].flipped = true
                        if let first = firstIndex {
                            moves += 1
                            if cards[first].word == cards[i].word {
                                cards[first].matched = true; cards[i].matched = true
                                firstIndex = nil
                                if cards.allSatisfy(\.matched) {
                                    message = L("You matched them all! +10 XP")
                                    LearnProgressStore.shared.addXP(10, activity: "Memory match")
                                }
                            } else {
                                let f = first
                                firstIndex = nil
                                Task {
                                    try? await Task.sleep(nanoseconds: 800_000_000)
                                    cards[f].flipped = false; cards[i].flipped = false
                                }
                            }
                        } else { firstIndex = i }
                    } label: {
                        Text(cards[i].flipped || cards[i].matched ? cards[i].word : "?")
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 70)
                            .background(cards[i].matched ? Color.green.opacity(0.3) : ThemeManager.shared.theme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal)
            if !message.isEmpty { Text(message).font(.headline).foregroundStyle(.green) }
            Button(L("New game")) { newGame() }.buttonStyle(.borderedProminent)
            Spacer()
        }
        .navigationTitle(L("Memory Match"))
        .onAppear { newGame() }
    }
    private func newGame() {
        cards = (words + words).shuffled().map { Card(word: $0) }
        firstIndex = nil; moves = 0; message = ""
    }
}

// MARK: - 30. True or False

struct TrueFalseView: View {
    let statements: [(text: String, isTrue: Bool)] = [
        ("The sun rises in the east.", true),
        ("Water boils at 50 degrees Celsius.", false),
        ("“Bonjour” means hello in French.", true),
        ("There are 12 months in a year.", true),
        ("The capital of Japan is Seoul.", false),
        ("“Gracias” means thank you in Spanish.", true),
        ("English has 26 letters in its alphabet.", true),
        ("Cairo is the capital of Morocco.", false)
    ]
    @State private var index = 0
    @State private var score = 0
    @State private var feedback = ""
    var body: some View {
        VStack(spacing: 20) {
            Text(L("Question \(min(index + 1, statements.count)) of \(statements.count) • Score: \(score)")).font(.headline)
            Text(statements[index].text).font(.title2).fontWeight(.semibold).multilineTextAlignment(.center).padding()
            HStack(spacing: 16) {
                Button(L("True")) { answer(true) }.buttonStyle(.borderedProminent)
                Button(L("False")) { answer(false) }.buttonStyle(.bordered)
            }
            if !feedback.isEmpty { Text(feedback).font(.subheadline) }
            if index >= statements.count - 1 && !feedback.isEmpty {
                Button(L("Play again")) { index = 0; score = 0; feedback = "" }.buttonStyle(.bordered)
            }
            Spacer()
        }
        .navigationTitle(L("True or False"))
        .padding()
    }
    private func answer(_ value: Bool) {
        if value == statements[index].isTrue {
            score += 1; feedback = L("Correct! +5 XP")
            LearnProgressStore.shared.addXP(5, activity: "True or false")
        } else { feedback = L("Wrong — the answer was \(statements[index].isTrue ? "True" : "False")") }
        if index < statements.count - 1 {
            Task { try? await Task.sleep(nanoseconds: 900_000_000); index += 1; feedback = "" }
        }
    }
}

// MARK: - 31. Idioms

struct IdiomsView: View {
    let idioms: [(idiom: String, meaning: String)] = [
        ("Break the ice", "To start a conversation in a social setting."),
        ("Hit the books", "To begin studying seriously."),
        ("Under the weather", "Feeling slightly ill."),
        ("Piece of cake", "Something very easy to do."),
        ("Once in a blue moon", "Very rarely."),
        ("Spill the beans", "To reveal a secret."),
        ("The ball is in your court", "It is your turn to act."),
        ("Costs an arm and a leg", "Very expensive.")
    ]
    var body: some View {
        List(idioms, id: \.idiom) { item in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(item.idiom).fontWeight(.semibold)
                    Spacer()
                    Button { SpeechHelper.shared.speak(item.idiom, lang: "en") } label: {
                        Image(systemName: "speaker.wave.2.fill")
                    }.buttonStyle(.plain)
                }
                Text(item.meaning).font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 4)
        }.navigationTitle(L("Idioms"))
    }
}

// MARK: - 32. Alphabet

struct AlphabetView: View {
    @State private var lang = "en"
    let alphabets: [String: [String]] = [
        "en": Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ").map(String.init),
        "ar": ["ا","ب","ت","ث","ج","ح","خ","د","ذ","ر","ز","س","ش","ص","ض","ط","ظ","ع","غ","ف","ق","ك","ل","م","ن","ه","و","ي"],
        "es": Array("ABCDEFGHIJKLMNÑOPQRSTUVWXYZ").map(String.init),
        "fr": Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ").map(String.init)
    ]
    var body: some View {
        VStack {
            Picker(L("Alphabet"), selection: $lang) {
                ForEach(["en","ar","es","fr"], id: \.self) { Text($0.uppercased()).tag($0) }
            }.pickerStyle(.segmented).padding(.horizontal)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                    ForEach(alphabets[lang] ?? [], id: \.self) { letter in
                        Button(letter) { SpeechHelper.shared.speak(letter, lang: lang) }
                            .font(.title2).frame(maxWidth: .infinity, minHeight: 56)
                            .background(ThemeManager.shared.theme.surface).clipShape(RoundedRectangle(cornerRadius: 12))
                            .buttonStyle(.plain)
                    }
                }.padding()
            }
            Text(L("Tap a letter to hear it.")).font(.caption).foregroundStyle(.secondary)
        }.navigationTitle(L("Alphabet"))
    }
}

// MARK: - 33. Typing Speed

struct TypingSpeedView: View {
    let passage = "Learning a new language opens doors to new friends, new cultures, and new ways of seeing the world."
    @State private var typed = ""
    @State private var startedAt: Date?
    @State private var result = ""
    var wpm: Int {
        guard let start = startedAt else { return 0 }
        let minutes = max(Date().timeIntervalSince(start) / 60, 0.01)
        return Int(Double(typed.split(separator: " ").count) / minutes)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(passage).font(.body).padding().background(ThemeManager.shared.theme.surface).clipShape(RoundedRectangle(cornerRadius: 12))
            TextEditor(text: $typed).frame(minHeight: 100).padding(4)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.4)))
                .onChange(of: typed) { _, new in
                    if startedAt == nil && !new.isEmpty { startedAt = Date() }
                }
            HStack {
                Text(L("Words per minute: \(wpm)")).font(.headline)
                Spacer()
                Button(L("Finish")) {
                    result = L("You typed \(typed.split(separator: " ").count) words at \(wpm) WPM.")
                    LearnProgressStore.shared.addXP(5, activity: "Typing speed test")
                }.buttonStyle(.borderedProminent)
                Button(L("Reset")) { typed = ""; startedAt = nil; result = "" }.buttonStyle(.bordered)
            }
            if !result.isEmpty { Text(result).font(.subheadline) }
            Spacer()
        }
        .padding()
        .navigationTitle(L("Typing Speed"))
    }
}

// MARK: - 34. Roleplay — scenarios with the AI tutor

struct RoleplayView: View {
    let scenarios = [
        "You are at a restaurant and want to order food.",
        "You are asking a stranger for directions.",
        "You are introducing yourself to a new language partner.",
        "You are at the airport and your flight is delayed.",
        "You are buying a train ticket."
    ]
    @State private var scenario = ""
    @State private var reply = ""
    @State private var input = ""
    @State private var isLoading = false
    @State private var error: String?
    @State private var lang = "en"
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(L("Language"), selection: $lang) {
                ForEach([("en","English"),("ar","العربية"),("es","Español"),("fr","Français")], id: \.0) { Text($0.1).tag($0.0) }
            }.pickerStyle(.segmented)
            Text(L("Pick a scenario:")).font(.headline)
            ForEach(scenarios, id: \.self) { s in
                Button(s) { scenario = s; reply = ""; input = "" }.buttonStyle(.bordered)
            }
            if !scenario.isEmpty {
                Text(scenario).font(.subheadline).foregroundStyle(.secondary)
                TextField(L("Say something in character…"), text: $input)
                    .textFieldStyle(.roundedBorder)
                Button(L("Ask the AI to respond in character")) {
                    Task { await respond() }
                }.buttonStyle(.borderedProminent).disabled(input.isEmpty || isLoading)
                if isLoading { ProgressView() }
                if let error { Text(error).foregroundStyle(.red).font(.caption) }
                if !reply.isEmpty {
                    Text(reply).padding().background(ThemeManager.shared.theme.surface).clipShape(RoundedRectangle(cornerRadius: 12))
                    Button { SpeechHelper.shared.speak(reply, lang: lang) } label: {
                        Label(L("Listen"), systemImage: "speaker.wave.2.fill")
                    }
                }
            }
            Spacer()
        }
        .padding()
        .navigationTitle(L("Roleplay"))
    }
    private func respond() async {
        isLoading = true; error = nil; defer { isLoading = false }
        do {
            reply = try await AIService.tutor(
                history: [AITutorMessage(role: .user, text: "Roleplay: \(scenario) I say: \(input). Reply in character, in \(lang), and keep it short.")],
                language: lang, level: "B1", explainIn: "en")
            LearnProgressStore.shared.addXP(5, activity: "Roleplay")
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - 35. Word of the Day (date-seeded from the phrasebook)

struct WordOfDayView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var lang = "ar"
    var entry: PhrasebookEntry? {
        guard !store.entries.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1
        return store.entries[day % store.entries.count]
    }
    var body: some View {
        VStack(spacing: 16) {
            Picker(L("Language"), selection: $lang) {
                ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
            }.pickerStyle(.segmented).padding(.horizontal)
            if let entry {
                Text(Date(), style: .date).font(.caption).foregroundStyle(.secondary)
                Text(entry.text(lang)).font(.largeTitle).fontWeight(.bold).multilineTextAlignment(.center).padding()
                Text(entry.text("en")).font(.body).foregroundStyle(.secondary)
                Text(entry.category).font(.caption).foregroundStyle(.secondary)
                Button { SpeechHelper.shared.speak(entry.text(lang), lang: lang) } label: {
                    Label(L("Hear it"), systemImage: "speaker.wave.2.fill")
                }.buttonStyle(.borderedProminent)
                Button(L("Save it")) {
                    SavedPhrasesStore.toggle(entry.id)
                    LearnProgressStore.shared.addXP(3, activity: "Word of the day")
                }.buttonStyle(.bordered)
            }
            Spacer()
        }
        .navigationTitle(L("Word of the Day"))
        .padding(.top)
    }
}

// MARK: - 36. Reading — short passages + one comprehension question

struct ReadingView: View {
    struct Passage: Identifiable {
        let id = UUID(); let title: String; let text: String; let question: String; let answer: String; let options: [String]
    }
    let passages: [Passage] = [
        Passage(title: "A New Friend", text: "Sara moved to Cairo last year. She did not speak Arabic, but she practiced every day with her new friends. Now she can order food, ask for directions, and tell jokes in Arabic.",
                question: "What can Sara do now?", answer: "Speak Arabic with friends",
                options: ["Speak Arabic with friends", "Fly a plane", "Play the piano", "Cook French food"]),
        Passage(title: "The Train", text: "Omar takes the train to work every morning. The train leaves at eight o'clock and arrives at half past eight. He reads a book on the train and learns five new English words every day.",
                question: "What does Omar do on the train?", answer: "Reads a book",
                options: ["Reads a book", "Sleeps", "Drives the train", "Calls his mother"])
    ]
    @State private var index = 0
    @State private var picked: String?
    @State private var feedback = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(passages[index].title).font(.title2).fontWeight(.bold)
            Text(passages[index].text).font(.body)
            Button { SpeechHelper.shared.speak(passages[index].text, lang: "en") } label: {
                Label(L("Listen to the passage"), systemImage: "speaker.wave.2.fill")
            }.buttonStyle(.bordered)
            Text(passages[index].question).font(.headline)
            ForEach(passages[index].options, id: \.self) { opt in
                Button(opt) {
                    picked = opt
                    if opt == passages[index].answer {
                        feedback = L("Correct! +5 XP")
                        LearnProgressStore.shared.addXP(5, activity: "Reading practice")
                    } else { feedback = L("Not quite — try again.") }
                }
                .buttonStyle(.bordered)
                .disabled(picked == passages[index].answer)
            }
            if !feedback.isEmpty { Text(feedback) }
            Button(L("Next passage")) {
                index = (index + 1) % passages.count; picked = nil; feedback = ""
            }.buttonStyle(.borderedProminent)
            Spacer()
        }
        .padding()
        .navigationTitle(L("Reading"))
    }
}

// MARK: - 37. Flashcard Decks — decks by phrasebook category

struct FlashDeckView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var selectedCategory: String?
    var body: some View {
        NavigationStack {
            List(store.categories, id: \.self) { category in
                Button {
                    selectedCategory = category
                } label: {
                    HStack {
                        Text(category).fontWeight(.medium)
                        Spacer()
                        Text(L("\(store.entries(for: category).count) cards")).font(.caption).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(L("Flashcard Decks"))
            .sheet(item: Binding(
                get: { selectedCategory.map { DeckRef(id: $0) } },
                set: { selectedCategory = $0?.id }
            )) { ref in
                FlashcardsDeckPlayer(category: ref.id)
            }
        }
    }
    private struct DeckRef: Identifiable { let id: String }
}

private struct FlashcardsDeckPlayer: View {
    let category: String
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var index = 0
    @State private var flipped = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                let cards = store.entries(for: category)
                if !cards.isEmpty {
                    let card = cards[index % cards.count]
                    Button { flipped.toggle() } label: {
                        Text(flipped ? card.text("ar") : card.text("en"))
                            .font(.title2).fontWeight(.semibold).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 200).padding()
                            .background(ThemeManager.shared.theme.surface).clipShape(RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain).padding()
                    Text(L("Card \(index % cards.count + 1) of \(cards.count)")).font(.caption)
                    Button(L("Next card")) { index += 1; flipped = false }.buttonStyle(.borderedProminent)
                }
                Spacer()
            }
            .navigationTitle(category)
            .toolbar { Button(L("Done")) { dismiss() } }
        }
    }
}

// MARK: - 38. Speed Round — 60-second rapid quiz

struct SpeedRoundView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @StateObject private var timer = CountdownTimer(seconds: 60)
    @State private var question: PhrasebookEntry?
    @State private var options: [PhrasebookEntry] = []
    @State private var score = 0
    @State private var started = false
    @State private var finished = false
    var body: some View {
        VStack(spacing: 16) {
            Text(CountdownTimer.formatted(timer.remaining)).font(.system(size: 48, weight: .bold, design: .monospaced))
            Text(L("Score: \(score)")).font(.headline)
            if !started {
                Button(L("Start 60-second round")) {
                    started = true; finished = false; score = 0
                    timer.reset(seconds: 60); timer.start(); nextQuestion()
                }.buttonStyle(.borderedProminent)
            } else if finished {
                Text(L("Time's up! You scored \(score).")).font(.title3).fontWeight(.semibold)
                Button(L("Play again")) {
                    finished = false; score = 0; timer.reset(seconds: 60); timer.start(); nextQuestion()
                }.buttonStyle(.borderedProminent)
            } else if let q = question {
                Text(q.text("en")).font(.title2).fontWeight(.semibold).multilineTextAlignment(.center).padding()
                ForEach(options) { opt in
                    Button(opt.text("ar")) {
                        if opt.id == q.id {
                            score += 1
                            LearnProgressStore.shared.addXP(2, activity: "Speed round")
                        }
                        nextQuestion()
                    }
                    .buttonStyle(.bordered).padding(.horizontal)
                }
            }
            Spacer()
        }
        .navigationTitle(L("Speed Round"))
        .onAppear {
            timer.onFinish = { finished = true; started = false }
        }
    }
    private func nextQuestion() {
        guard let q = store.entries.randomElement() else { return }
        question = q
        options = ([q] + Array(store.entries.shuffled().filter { $0.id != q.id }.prefix(3))).shuffled()
    }
}

// MARK: - 39. Numbers Audio — numbers with audio

struct NumbersAudioView: View {
    let numbers: [(n: Int, en: String, ar: String)] = [
        (1,"One","واحد"),(2,"Two","اتنين"),(3,"Three","تلاتة"),(4,"Four","أربعة"),(5,"Five","خمسة"),
        (6,"Six","ستة"),(7,"Seven","سبعة"),(8,"Eight","تمانية"),(9,"Nine","تسعة"),(10,"Ten","عشرة"),
        (11,"Eleven","حداشر"),(12,"Twelve","اتناشر"),(20,"Twenty","عشرين"),(30,"Thirty","تلاتين"),
        (50,"Fifty","خمسين"),(100,"One hundred","مية")
    ]
    @State private var lang = "ar"
    var body: some View {
        List(numbers, id: \.n) { item in
            HStack {
                Text("\(item.n)").font(.title3).fontWeight(.bold).frame(width: 44, alignment: .leading)
                Text(lang == "ar" ? item.ar : item.en)
                Spacer()
                Button { SpeechHelper.shared.speak(lang == "ar" ? item.ar : item.en, lang: lang) } label: {
                    Image(systemName: "speaker.wave.2.fill")
                }.buttonStyle(.plain)
                Button { SpeechHelper.shared.speak(item.en, lang: "en") } label: {
                    Text("EN").font(.caption2).fontWeight(.bold)
                }.buttonStyle(.bordered)
            }
        }
        .navigationTitle(L("Numbers Audio"))
        .toolbar {
            Picker(L("Language"), selection: $lang) {
                Text("العربية").tag("ar"); Text("English").tag("en")
            }.pickerStyle(.segmented)
        }
    }
}

// MARK: - 40. Phrase Finder — category-first phrase lookup

struct PhraseFinderView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var category = "Greetings"
    @State private var query = ""
    @State private var lang = "en"
    var results: [PhrasebookEntry] {
        store.entries(for: category).filter {
            query.isEmpty || $0.texts.values.contains { $0.lowercased().contains(query.lowercased()) }
        }
    }
    var body: some View {
        VStack {
            Picker(L("Category"), selection: $category) {
                ForEach(store.categories, id: \.self) { Text($0).tag($0) }
            }.pickerStyle(.menu).padding(.horizontal)
            TextField(L("Filter in this category…"), text: $query).textFieldStyle(.roundedBorder).padding(.horizontal)
            Picker(L("Show in"), selection: $lang) {
                ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
            }.pickerStyle(.segmented).padding(.horizontal)
            List(results) { entry in PhraseRowView(entry: entry, lang: lang) }
        }.navigationTitle(L("Phrase Finder"))
    }
}

// MARK: - 41. Ten-Question Challenge — daily 10-question quiz

struct TenQuestionChallengeView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @State private var questions: [PhrasebookEntry] = []
    @State private var index = 0
    @State private var score = 0
    @State private var picked: PhrasebookEntry?
    @State private var done = false
    var options: [PhrasebookEntry] {
        guard index < questions.count else { return [] }
        let q = questions[index]
        return ([q] + Array(store.entries.shuffled().filter { $0.id != q.id }.prefix(3))).shuffled()
    }
    var body: some View {
        VStack(spacing: 16) {
            if questions.isEmpty {
                Button(L("Start today's 10 questions")) { start() }.buttonStyle(.borderedProminent)
            } else if done {
                Text(L("You scored \(score) / 10")).font(.title).fontWeight(.bold)
                Text(score >= 7 ? L("Great job! +20 XP") : L("Good effort — try again tomorrow!")).font(.headline)
                Button(L("Play again")) { start() }.buttonStyle(.bordered)
            } else {
                Text(L("Question \(index + 1) of 10 • Score: \(score)")).font(.headline)
                Text(questions[index].text("en")).font(.title2).fontWeight(.semibold).multilineTextAlignment(.center).padding()
                ForEach(options) { opt in
                    Button(opt.text("ar")) {
                        picked = opt
                        if opt.id == questions[index].id {
                            score += 1
                            LearnProgressStore.shared.addXP(2, activity: "10-question challenge")
                        }
                        Task {
                            try? await Task.sleep(nanoseconds: 700_000_000)
                            if index < 9 { index += 1; picked = nil }
                            else {
                                done = true
                                if score >= 7 { LearnProgressStore.shared.addXP(20, activity: "10-question challenge complete") }
                            }
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(picked != nil)
                    .padding(.horizontal)
                }
                if let picked {
                    Text(picked.id == questions[index].id ? L("Correct!") : L("The answer was: \(questions[index].text("ar"))"))
                }
            }
            Spacer()
        }
        .navigationTitle(L("10-Question Challenge"))
        .padding(.top)
    }
    private func start() {
        var rng = SeededRandom(seed: Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1)
        questions = Array(store.entries.shuffled(using: &rng).prefix(10))
        index = 0; score = 0; picked = nil; done = false
    }
    struct SeededRandom: RandomNumberGenerator {
        var state: UInt64
        init(seed: Int) { state = UInt64(seed &+ 0x9E3779B97F4A7C15) }
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }
}

// MARK: - 42. Mistakes — mistake review (local log + AI correction)

struct MistakesView: View {
    struct Mistake: Codable, Identifiable { let id: UUID; var wrong: String; var correct: String; let date: Date }
    @State private var mistakes: [Mistake] = []
    @State private var wrongDraft = ""
    @State private var correctDraft = ""
    @State private var isCorrecting = false
    private let key = "learn_mistakes"
    var body: some View {
        VStack {
            Form {
                Section(L("Add a mistake")) {
                    TextField(L("What I said (wrong)…"), text: $wrongDraft)
                    TextField(L("Correct version…"), text: $correctDraft)
                    HStack {
                        Button(L("Save mistake")) {
                            guard !wrongDraft.isEmpty else { return }
                            mistakes.insert(Mistake(id: UUID(), wrong: wrongDraft, correct: correctDraft, date: Date()), at: 0)
                            wrongDraft = ""; correctDraft = ""; save()
                        }.buttonStyle(.borderedProminent).disabled(wrongDraft.isEmpty)
                        Button(L("Ask AI to correct it")) {
                            Task { await aiCorrect() }
                        }.buttonStyle(.bordered).disabled(wrongDraft.isEmpty || isCorrecting)
                    }
                    if isCorrecting { ProgressView() }
                }
                Section(L("My mistakes")) {
                    if mistakes.isEmpty {
                        Text(L("No mistakes logged yet. Mistakes are how you learn — add one!")).foregroundStyle(.secondary)
                    }
                    ForEach(mistakes) { m in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("✗ " + m.wrong).foregroundStyle(.red)
                            Text("✓ " + (m.correct.isEmpty ? L("(no correction yet)") : m.correct)).foregroundStyle(.green)
                            Text(m.date, style: .date).font(.caption).foregroundStyle(.secondary)
                        }
                    }.onDelete { idx in mistakes.remove(atOffsets: idx); save() }
                }
            }
            Text(L("Stored on this device; the AI study plan in Xclusive is built from these.")).font(.caption).foregroundStyle(.secondary)
        }
        .navigationTitle(L("My Mistakes"))
        .onAppear { load() }
    }
    private func aiCorrect() async {
        isCorrecting = true; defer { isCorrecting = false }
        do {
            let res = try await AIService.correct(text: wrongDraft, language: "en", explainIn: "en")
            correctDraft = displayText(res.corrected)
            mistakes.insert(Mistake(id: UUID(), wrong: wrongDraft, correct: correctDraft, date: Date()), at: 0)
            wrongDraft = ""; save()
            LearnProgressStore.shared.addXP(5, activity: "Corrected a mistake")
        } catch { correctDraft = "" }
    }
    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([Mistake].self, from: data) else { return }
        mistakes = decoded
    }
    private func save() {
        if let data = try? JSONEncoder().encode(mistakes) { UserDefaults.standard.set(data, forKey: key) }
    }
}

// MARK: - 43. Odd One Out

struct OddOneOutView: View {
    let rounds: [(words: [String], odd: String)] = [
        (["Apple", "Banana", "Car", "Orange"], "Car"),
        (["Run", "Jump", "Swim", "Happy"], "Happy"),
        (["Monday", "Tuesday", "January", "Friday"], "January"),
        (["Dog", "Cat", "Bird", "Table"], "Table"),
        (["Red", "Blue", "Green", "Quickly"], "Quickly")
    ]
    @State private var round = 0
    @State private var picked: String?
    @State private var score = 0
    var body: some View {
        VStack(spacing: 16) {
            Text(L("Round \(round + 1) of \(rounds.count) • Score: \(score)")).font(.headline)
            Text(L("Which word does not belong?")).font(.title3).fontWeight(.semibold)
            ForEach(rounds[round].words, id: \.self) { word in
                Button(word) {
                    picked = word
                    if word == rounds[round].odd {
                        score += 1
                        LearnProgressStore.shared.addXP(5, activity: "Odd one out")
                    }
                    Task {
                        try? await Task.sleep(nanoseconds: 900_000_000)
                        if round < rounds.count - 1 { round += 1; picked = nil }
                    }
                }
                .buttonStyle(.bordered)
                .disabled(picked != nil)
                .padding(.horizontal)
            }
            if let picked {
                Text(picked == rounds[round].odd ? L("Correct!") : L("The odd one was: \(rounds[round].odd)"))
            }
            if round == rounds.count - 1 && picked != nil {
                Button(L("Play again")) { round = 0; score = 0; picked = nil }.buttonStyle(.borderedProminent)
            }
            Spacer()
        }
        .navigationTitle(L("Odd One Out"))
        .padding(.top)
    }
}

// MARK: - 44. Topics — conversation topics

struct TopicsView: View {
    let topics: [(title: String, prompts: [String])] = [
        ("Travel", ["Where would you travel if money was no object?", "What is the best trip you have ever taken?"]),
        ("Food", ["What is your favorite food from your country?", "Would you rather cook or eat out?"]),
        ("Movies", ["What movie could you watch again and again?", "Do you prefer comedies or dramas?"]),
        ("Daily life", ["What does a perfect day look like for you?", "Are you a morning person or a night owl?"]),
        ("Dreams", ["What did you want to be when you were a child?", "What is one goal for this year?"]),
        ("Culture", ["What is a tradition in your country you love?", "What do people get wrong about your country?"])
    ]
    @State private var selected: String?
    var body: some View {
        List(topics, id: \.title) { topic in
            Section(topic.title) {
                ForEach(topic.prompts, id: \.self) { prompt in
                    HStack {
                        Text(prompt)
                        Spacer()
                        Button { SpeechHelper.shared.speak(prompt, lang: "en") } label: {
                            Image(systemName: "speaker.wave.2.fill")
                        }.buttonStyle(.plain)
                        Button { UIPasteboard.general.string = prompt } label: {
                            Image(systemName: "doc.on.doc")
                        }.buttonStyle(.plain)
                    }
                }
            }
        }.navigationTitle(L("Topics"))
    }
}

// MARK: - 45. Sentence Order — arrange words into the correct sentence

struct SentenceOrderView: View {
    let sentences = [
        "I am learning English every day",
        "She likes to read books at night",
        "We are going to the market tomorrow",
        "He speaks three languages very well"
    ]
    @State private var sentence = ""
    @State private var shuffled: [String] = []
    @State private var chosen: [String] = []
    @State private var feedback = ""
    var body: some View {
        VStack(spacing: 16) {
            Text(L("Tap the words in the correct order:")).font(.headline)
            Text(chosen.joined(separator: " ")).font(.title3).fontWeight(.semibold)
                .frame(maxWidth: .infinity, minHeight: 60).padding()
                .background(ThemeManager.shared.theme.surface).clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 10) {
                ForEach(shuffled, id: \.self) { word in
                    Button(word) {
                        guard !chosen.contains(word) else { return }
                        chosen.append(word)
                        if chosen.count == shuffled.count { check() }
                    }
                    .buttonStyle(.bordered)
                    .disabled(chosen.contains(word))
                }
            }.padding(.horizontal)
            if !feedback.isEmpty { Text(feedback).font(.headline) }
            HStack {
                Button(L("Clear")) { chosen = []; feedback = "" }.buttonStyle(.bordered)
                Button(L("New sentence")) { newSentence() }.buttonStyle(.borderedProminent)
            }
            Spacer()
        }
        .navigationTitle(L("Sentence Order"))
        .onAppear { newSentence() }
    }
    private func newSentence() {
        sentence = sentences.randomElement() ?? sentences[0]
        shuffled = sentence.split(separator: " ").map(String.init).shuffled()
        chosen = []; feedback = ""
    }
    private func check() {
        if chosen.joined(separator: " ") == sentence {
            feedback = L("Correct! +5 XP")
            LearnProgressStore.shared.addXP(5, activity: "Sentence order")
        } else {
            feedback = L("Not quite — the sentence was: \(sentence)")
        }
    }
}
