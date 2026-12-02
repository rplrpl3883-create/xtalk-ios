import SwiftUI
import AVFoundation
import Speech

// MARK: - AI Voice conversation (full-screen)
// Speak via SFSpeechRecognizer, replies via AIService.assistant + AI TTS
// (AIService.speak returns WAV). Daily AI limit from AIService.status.
// Falls back to typing when speech recognition is unavailable.

@MainActor
final class AiVoiceViewModel: ObservableObject {
    @Published var messages: [(role: String, text: String)] = []
    @Published var isListening = false
    @Published var isThinking = false
    @Published var isSpeaking = false
    @Published var aiEnabled: Bool?
    @Published var dailyLimit = 0
    @Published var dailyUsed = 0
    @Published var error: String?
    @Published var autoSpeak: Bool {
        didSet { UserDefaults.standard.set(autoSpeak, forKey: "ai_voice_auto_speak") }
    }
    @Published var lang: String {
        didSet { UserDefaults.standard.set(lang, forKey: "ai_voice_lang") }
    }

    private var audioPlayer: AVAudioPlayer?
    private let recognizer = SpeechRecognizer()

    var recognizerState: SpeechRecognizer { recognizer }

    init() {
        autoSpeak = UserDefaults.standard.bool(forKey: "ai_voice_auto_speak")
        lang = UserDefaults.standard.string(forKey: "ai_voice_lang") ?? "ar"
        if lang.isEmpty { lang = "ar" }
    }

    func loadStatus() async {
        do {
            let status = try await AIService.status()
            aiEnabled = status.enabled
            dailyLimit = status.dailyLimit
            dailyUsed = status.used
        } catch { aiEnabled = nil }
    }

    func send(_ text: String) async {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        messages.append((role: "user", text: clean))
        isThinking = true; error = nil; defer { isThinking = false }
        do {
            let reply = try await AIService.assistant(
                history: messages.map { AITutorMessage(role: AITutorRole(rawValue: $0.role) ?? .user, text: $0.text) }, lang: lang)
            messages.append((role: "model", text: reply))
            dailyUsed += 1
            LearnProgressStore.shared.addXP(5, activity: "AI voice conversation")
            if autoSpeak { await speak(reply) }
        } catch { self.error = error.localizedDescription }
    }

    func speak(_ text: String) async {
        do {
            let data = try await AIService.speak(text: text, lang: lang)
            isSpeaking = true
            audioPlayer = try AVAudioPlayer(data: data)
            audioPlayer?.play()
            // On-device TTS as a fallback if the AI voice bytes cannot play.
            if audioPlayer == nil { SpeechHelper.shared.speak(text, lang: lang) }
        } catch {
            // Server TTS unavailable — fall back to on-device speech.
            if SpeechHelper.shared.hasVoice(for: lang) {
                SpeechHelper.shared.speak(text, lang: lang)
            } else {
                self.error = L("Voice not available for this language on this device, and server TTS failed.")
            }
        }
        isSpeaking = false
    }

    func startListening() async {
        let ok = await recognizer.requestAuthorization()
        guard ok else {
            error = L("Speech recognition permission was not granted. Type your message instead.")
            return
        }
        recognizer.start(locale: SpeechHelper.shared.locale(for: lang))
        isListening = true
    }

    func stopListeningAndSend() async {
        recognizer.stop()
        isListening = false
        let text = recognizer.transcript
        if !text.isEmpty { await send(text) }
    }
}

struct AiVoiceView: View {
    @StateObject private var vm = AiVoiceViewModel()
    @State private var typed = ""
    @State private var showMissingVoice = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if vm.aiEnabled == false {
                ContentUnavailableView(L("AI is not available"), systemImage: "brain",
                    description: Text(L("The server reports AI as disabled (no API key configured). Voice chat needs the server AI; the on-device tools in the Learn hub still work.")))
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(vm.messages.indices, id: \.self) { i in
                                HStack {
                                    if vm.messages[i].role == "user" { Spacer() }
                                    Text(vm.messages[i].text).padding(12)
                                        .background(vm.messages[i].role == "user" ? ThemeManager.shared.theme.primary : ThemeManager.shared.theme.surface)
                                        .foregroundStyle(vm.messages[i].role == "user" ? .white : ThemeManager.shared.theme.text)
                                        .clipShape(RoundedRectangle(cornerRadius: 14))
                                    if vm.messages[i].role != "user" { Spacer() }
                                }.id(i)
                            }
                            if vm.isThinking { ProgressView(L("AI is thinking…")).padding() }
                        }.padding()
                    }
                    .onChange(of: vm.messages.count) { _, _ in
                        if let last = vm.messages.indices.last {
                            proxy.scrollTo(last, anchor: .bottom)
                        }
                    }
                }
                if let error = vm.error {
                    Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal)
                }
                inputRow
            }
            Spacer(minLength: 0)
        }
        .navigationTitle(L("AI Voice"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.loadStatus() }
        .onDisappear { vm.recognizerState.stop() }
        .alert(L("Voice not available"), isPresented: $showMissingVoice) {
            Button(L("OK"), role: .cancel) {}
        } message: {
            Text(L("There is no on-device voice for this language. The AI voice reply will be shown as text instead."))
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack {
                Picker(L("Language"), selection: $vm.lang) {
                    Text("العربية").tag("ar")
                    Text("English").tag("en")
                }.pickerStyle(.segmented)
                Toggle(L("Auto-speak"), isOn: $vm.autoSpeak)
            }
            HStack {
                if vm.dailyLimit > 0 {
                    Text(L("AI today: \(vm.dailyUsed) / \(vm.dailyLimit) used"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if !SpeechHelper.shared.hasVoice(for: vm.lang) {
                    Button(L("No on-device voice for this language")) { showMissingVoice = true }
                        .font(.caption).foregroundStyle(.orange)
                }
            }
        }.padding(.horizontal)
    }

    private var inputRow: some View {
        HStack(spacing: 10) {
            TextField(L("Type a message…"), text: $typed)
                .textFieldStyle(.roundedBorder)
            Button {
                Task {
                    if vm.isListening { await vm.stopListeningAndSend() }
                    else { await vm.startListening() }
                }
            } label: {
                Image(systemName: vm.isListening ? "stop.circle.fill" : "mic.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(vm.isListening ? .red : ThemeManager.shared.theme.primary)
            }.buttonStyle(.plain)
            .accessibilityLabel(vm.isListening ? L("Stop listening") : L("Speak"))
            Button(L("Send")) {
                let text = typed; typed = ""
                Task { await vm.send(text) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty || vm.isThinking)
        }
        .padding()
        .overlay(alignment: .top) {
            if vm.isListening {
                Text(vm.recognizerState.transcript.isEmpty ? L("Listening… speak now") : vm.recognizerState.transcript)
                    .font(.caption).padding(6).background(.ultraThinMaterial).clipShape(Capsule())
                    .offset(y: -28)
            }
        }
    }
}
