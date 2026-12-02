import SwiftUI
import Speech

// MARK: - Pronunciation practice
// Phrases with on-device TTS listen + repeat. The learner records with
// SFSpeechRecognizer and self-rates; an AI grammar check is offered for
// typed attempts. +XP per completed phrase.

struct PronunciationView: View {
    @ObservedObject private var store = PhrasebookStore.shared
    @StateObject private var recognizer = SpeechRecognizer()
    @State private var lang = "ar"
    @State private var index = 0
    @State private var selfRating: Int?
    @State private var typedAttempt = ""
    @State private var correction = ""
    @State private var isCorrecting = false
    @State private var heard: String?
    @State private var micError: String?

    var phrases: [PhrasebookEntry] { store.entries }
    var current: PhrasebookEntry? { phrases.isEmpty ? nil : phrases[index % phrases.count] }

    var body: some View {
        VStack(spacing: 16) {
            Picker(L("Practice language"), selection: $lang) {
                ForEach(store.languages, id: \.code) { Text($0.name).tag($0.code) }
            }.pickerStyle(.segmented).padding(.horizontal)
            if let entry = current {
                VStack(spacing: 8) {
                    Text(entry.text(lang)).font(.title).fontWeight(.bold).multilineTextAlignment(.center)
                    Text(entry.text("en")).font(.body).foregroundStyle(.secondary)
                }.padding()
                Button { SpeechHelper.shared.speak(entry.text(lang), lang: lang) } label: {
                    Label(L("Listen"), systemImage: "speaker.wave.2.fill")
                }.buttonStyle(.borderedProminent)
                Divider().padding(.horizontal)
                Text(L("Now say it yourself:")).font(.headline)
                Button(recognizer.isRecording ? L("Stop recording") : L("Record my voice")) {
                    Task { await toggleRecording() }
                }
                .buttonStyle(.bordered)
                .foregroundStyle(recognizer.isRecording ? .red : ThemeManager.shared.theme.primary)
                if !recognizer.transcript.isEmpty {
                    Text(L("Heard: “\(recognizer.transcript)”")).font(.subheadline)
                }
                if let micError { Text(micError).font(.caption).foregroundStyle(.red) }
                Text(L("Or type what you said:")).font(.caption).foregroundStyle(.secondary)
                HStack {
                    TextField(L("Type your attempt…"), text: $typedAttempt)
                        .textFieldStyle(.roundedBorder)
                    Button(L("Check with AI")) {
                        Task { await checkAttempt() }
                    }.buttonStyle(.bordered).disabled(typedAttempt.isEmpty || isCorrecting)
                }.padding(.horizontal)
                if isCorrecting { ProgressView() }
                if !correction.isEmpty { Text(correction).font(.subheadline).padding(.horizontal) }
                if let heard { Text(heard).font(.caption).foregroundStyle(.secondary) }
                Text(L("How did you do?")).font(.headline)
                HStack(spacing: 8) {
                    ForEach(1...5, id: \.self) { star in
                        Button {
                            selfRating = star
                            if star >= 3 {
                                LearnProgressStore.shared.addXP(5, activity: "Pronunciation practice")
                                heard = L("Nice — rated \(star)/5, +5 XP")
                            } else {
                                heard = L("Keep practicing — listen again and try once more.")
                            }
                        } label: {
                            Image(systemName: (selfRating ?? 0) >= star ? "star.fill" : "star")
                                .foregroundStyle(.yellow).font(.title2)
                        }.buttonStyle(.plain)
                    }
                }
                Button(L("Next phrase")) {
                    index += 1; selfRating = nil; typedAttempt = ""; correction = ""; heard = nil
                    recognizer.transcript = ""
                }.buttonStyle(.bordered)
            }
            Spacer()
        }
        .navigationTitle(L("Pronunciation"))
        .onDisappear { recognizer.stop() }
    }

    private func toggleRecording() async {
        if recognizer.isRecording { recognizer.stop(); return }
        let ok = await recognizer.requestAuthorization()
        guard ok else {
            micError = L("Microphone / speech recognition permission was not granted. You can still type your attempt below.")
            return
        }
        micError = nil
        recognizer.start(locale: SpeechHelper.shared.locale(for: lang))
    }

    private func checkAttempt() async {
        isCorrecting = true; defer { isCorrecting = false }
        do {
            let res = try await AIService.correct(text: typedAttempt, language: lang, explainIn: "en")
            let changes = displayText(res.changes)
            correction = L("AI says: \(displayText(res.corrected))") + (changes.isEmpty ? "" : "\n" + changes)
            LearnProgressStore.shared.addXP(3, activity: "Pronunciation check")
        } catch {
            correction = L("AI correction is unavailable right now (\(error.localizedDescription)). Compare your attempt with the phrase above.")
        }
    }
}
