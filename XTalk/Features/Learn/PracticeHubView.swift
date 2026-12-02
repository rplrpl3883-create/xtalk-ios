import SwiftUI

// MARK: - Practice Speaking Hub
// One place for: words/dictionary + AI voice-talk + AI chats.
// Mirrors Android PracticeHubScreen: speak-to-AI with mic permission handling
// + speech-recognition fallback to typing, correction display, vocabulary
// and AI chat entry points.

struct PracticeHubView: View {
    @StateObject private var recognizer = SpeechRecognizer()
    @State private var lang = "ar"
    @State private var typed = ""
    @State private var aiReply = ""
    @State private var correction = ""
    @State private var isLoading = false
    @State private var error: String?
    @State private var dictQuery = ""
    @State private var dictResults: [PhrasebookEntry] = []
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker(L("Practice"), selection: $tab) {
                Text(L("Talk to AI")).tag(0)
                Text(L("Words")).tag(1)
                Text(L("AI Chat")).tag(2)
            }.pickerStyle(.segmented).padding()
            if tab == 0 { talkTab }
            else if tab == 1 { wordsTab }
            else { chatTab }
        }
        .navigationTitle(L("Practice Speaking"))
        .onDisappear { recognizer.stop() }
    }

    // MARK: - Talk to AI (voice + typing fallback)

    private var talkTab: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker(L("Language"), selection: $lang) {
                    ForEach(PhrasebookStore.shared.languages, id: \.code) { Text($0.name).tag($0.code) }
                }.pickerStyle(.segmented)
                Text(L("Speak to the AI, or type if the microphone is not available."))
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button(recognizer.isRecording ? L("Stop listening") : L("Tap to speak")) {
                    Task {
                        if recognizer.isRecording {
                            recognizer.stop()
                            if !recognizer.transcript.isEmpty { await askAI(recognizer.transcript) }
                        } else {
                            let ok = await recognizer.requestAuthorization()
                            if ok { recognizer.start(locale: SpeechHelper.shared.locale(for: lang)) }
                            else { error = L("Microphone / speech recognition not granted — type below instead.") }
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(recognizer.isRecording ? .red : ThemeManager.shared.theme.primary)
                if !recognizer.transcript.isEmpty {
                    Text(L("Heard: “\(recognizer.transcript)”")).font(.subheadline)
                }
                HStack {
                    TextField(L("Type what you want to say…"), text: $typed)
                        .textFieldStyle(.roundedBorder)
                    Button(L("Send")) {
                        let text = typed; typed = ""
                        Task { await askAI(text) }
                    }.buttonStyle(.borderedProminent).disabled(typed.isEmpty || isLoading)
                }
                if isLoading { ProgressView() }
                if let error { Text(error).font(.caption).foregroundStyle(.red) }
                if !aiReply.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("AI says:")).font(.headline)
                        Text(aiReply).font(.body)
                        Button { SpeechHelper.shared.speak(aiReply, lang: lang) } label: {
                            Label(L("Listen"), systemImage: "speaker.wave.2.fill")
                        }.buttonStyle(.bordered)
                        if !correction.isEmpty {
                            Text(L("Correction: \(correction)")).font(.subheadline).foregroundStyle(.orange)
                        }
                    }
                    .padding().background(ThemeManager.shared.theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                NavigationLink(L("Open full-screen AI Voice")) { AiVoiceView() }
                Spacer()
            }.padding()
        }
    }

    // MARK: - Words / dictionary

    private var wordsTab: some View {
        VStack {
            TextField(L("Look up a word or phrase…"), text: $dictQuery)
                .textFieldStyle(.roundedBorder).padding(.horizontal)
                .onChange(of: dictQuery) { _, q in dictResults = PhrasebookStore.shared.search(q) }
            List(dictResults) { entry in
                PhraseRowView(entry: entry, lang: lang)
            }
            .listStyle(.plain)
            NavigationLink(L("Open Vocabulary")) { VocabularyView() }.padding(.bottom)
            NavigationLink(L("Open Phrasebook")) { PhrasebookView() }.padding(.bottom)
        }
    }

    // MARK: - AI chats

    private var chatTab: some View {
        VStack(spacing: 16) {
            Text(L("Chat with the AI tutor in writing — corrections appear inline."))
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack {
                TextField(L("Write to the AI…"), text: $typed)
                    .textFieldStyle(.roundedBorder)
                Button(L("Send")) {
                    let text = typed; typed = ""
                    Task { await askAI(text) }
                }.buttonStyle(.borderedProminent).disabled(typed.isEmpty || isLoading)
            }
            if isLoading { ProgressView() }
            if !aiReply.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(aiReply).font(.body)
                        if !correction.isEmpty {
                            Text(L("Correction: \(correction)")).font(.subheadline).foregroundStyle(.orange)
                        }
                    }
                    .padding().background(ThemeManager.shared.theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            NavigationLink(L("Open AI Tutor")) { LearnHubView() }
            NavigationLink(L("Try a demo chat")) { DemoChatView(partnerId: "demo-sofia") }
            Spacer()
        }.padding()
    }

    private func askAI(_ text: String) async {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        isLoading = true; error = nil; correction = ""; defer { isLoading = false }
        do {
            aiReply = try await AIService.assistant(history: [AITutorMessage(role: .user, text: clean)], lang: lang)
            LearnProgressStore.shared.addXP(5, activity: "Practice speaking with AI")
            // Correction of the learner's own sentence, shown inline.
            if let res = try? await AIService.correct(text: clean, language: lang, explainIn: "en"),
               displayText(res.corrected) != clean {
                correction = displayText(res.corrected)
            }
        } catch { self.error = error.localizedDescription }
    }
}
