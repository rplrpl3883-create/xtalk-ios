import AVFoundation
import Speech
import SwiftUI

/// AI demo chat with one of the 11 built-in demo partners. Mirrors Android
/// `DemoChatScreen.kt`: the opening scripted exchange, then free conversation
/// with the on-device rule-based engine (`DemoAiEngine`), or the real backend
/// AI tutor when `AIService.status()` reports it enabled. The header badge
/// honestly shows "AI · online" or "AI · on-device".
struct DemoChatView: View {
    let partnerId: String

    @StateObject private var viewModel: DemoChatViewModel
    @State private var inputText = ""
    @State private var showingPartnerSheet = false
    @State private var showingVoiceHelp = false
    @FocusState private var inputFocused: Bool

    init(partnerId: String) {
        self.partnerId = partnerId
        _viewModel = StateObject(wrappedValue: DemoChatViewModel(partnerId: partnerId))
    }

    var body: some View {
        let theme = ThemeManager.shared.theme
        VStack(spacing: 0) {
            header(theme: theme)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        demoNotice(theme: theme)
                        ForEach(viewModel.messages) { message in
                            DemoMessageRow(
                                message: message,
                                showTranslation: viewModel.isTranslationShown(for: message),
                                partner: viewModel.partner,
                                theme: theme,
                                onSpeak: { DemoAiEngine.speak(message.text) },
                                onTranslate: { viewModel.toggleTranslation(for: message) }
                            )
                            .id(message.id)
                        }
                        if viewModel.isTyping {
                            typingRow(theme: theme)
                                .id("typing")
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
                .onChange(of: viewModel.messages.count) { _ in
                    if let last = viewModel.messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
                .onChange(of: viewModel.isTyping) { typing in
                    if typing {
                        withAnimation { proxy.scrollTo("typing", anchor: .bottom) }
                    }
                }
            }
            suggestionRow(theme: theme)
            inputBar(theme: theme)
        }
        .background(theme.bg)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { headerTitle(theme: theme) }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showingPartnerSheet = true } label: {
                    Image(systemName: "info.circle")
                        .foregroundColor(theme.text)
                }
            }
        }
        .sheet(isPresented: $showingPartnerSheet) {
            partnerSheet(theme: theme)
        }
        .alert(L("Speech recognition is not available"), isPresented: $showingVoiceHelp) {
            Button(L("OK"), role: .cancel) {}
        } message: {
            Text(L("Voice input needs speech recognition. You can type your message instead."))
        }
        .onDisappear { DemoAiEngine.stopSpeaking() }
    }

    // MARK: - Header

    private func headerTitle(theme: Theme) -> some View {
        HStack(spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(viewModel.partner.avatarColor)
                    .frame(width: 34, height: 34)
                    .overlay(Text(String(viewModel.partner.name.prefix(1))).font(.headline).bold().foregroundColor(.white))
                if viewModel.partner.isOnline {
                    Circle().fill(theme.online).frame(width: 10, height: 10)
                        .overlay(Circle().stroke(theme.bg, lineWidth: 2))
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(viewModel.partner.name).font(.headline).foregroundColor(theme.text)
                    Text("Demo").font(.caption2).bold()
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(theme.amber.opacity(0.25)).foregroundColor(theme.amber)
                        .clipShape(Capsule())
                }
                Text(viewModel.aiBadgeText).font(.caption).foregroundColor(theme.textDim)
            }
        }
    }

    private func header(theme: Theme) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .foregroundColor(theme.accent)
            Text(viewModel.aiBadgeText == "AI · online"
                 ? L("Chatting with the AI tutor")
                 : L("Chatting with the on-device AI"))
                .font(.caption)
                .foregroundColor(theme.textDim)
            Spacer()
            Text(viewModel.partner.flag)
            Text(viewModel.partner.languageLine)
                .font(.caption)
                .foregroundColor(theme.textDim)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(theme.surface)
    }

    private func demoNotice(theme: Theme) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle").foregroundColor(theme.accent)
            Text(L("This is a demo chat with an AI partner. It is not a real person, and nothing you write here is sent to anyone."))
                .font(.caption)
                .foregroundColor(theme.textDim)
        }
        .padding(10)
        .background(theme.surfaceHigh)
        .cornerRadius(12)
    }

    private func typingRow(theme: Theme) -> some View {
        HStack {
            HStack(spacing: 4) {
                ForEach(0..<3) { i in
                    Circle().fill(theme.textDim).frame(width: 7, height: 7)
                        .opacity(0.4 + 0.3 * Double((i + 1) % 3))
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(theme.surfaceHigh)
            .cornerRadius(16, corners: [.topLeft, .topRight, .bottomRight])
            Spacer()
        }
    }

    // MARK: - Suggestions + input

    private func suggestionRow(theme: Theme) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(viewModel.suggestions, id: \.self) { suggestion in
                    Button {
                        inputText = suggestion
                        inputFocused = true
                    } label: {
                        Text(suggestion)
                            .font(.caption)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(theme.surfaceHigh)
                            .foregroundColor(theme.text)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(.horizontal, 14)
        }
        .padding(.vertical, 6)
    }

    private func inputBar(theme: Theme) -> some View {
        HStack(spacing: 8) {
            Button {
                Task { await viewModel.dictate(into: $inputText, onUnavailable: { showingVoiceHelp = true }) }
            } label: {
                Image(systemName: "mic.fill")
                    .foregroundColor(theme.primary)
                    .frame(width: 40, height: 40)
                    .background(theme.surfaceHigh)
                    .clipShape(Circle())
            }
            TextField(L("Type a message…"), text: $inputText, axis: .vertical)
                .focused($inputFocused)
                .lineLimit(1...4)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(theme.surfaceHigh)
                .cornerRadius(20)
                .foregroundColor(theme.text)
            Button { send() } label: {
                Image(systemName: "paperplane.fill")
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
                    .background(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? theme.textDim : theme.primary)
                    .clipShape(Circle())
            }
            .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(theme.surface)
    }

    private func send() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        inputText = ""
        Task { await viewModel.send(text) }
    }

    private func partnerSheet(theme: Theme) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Circle()
                        .fill(viewModel.partner.avatarColor)
                        .frame(width: 72, height: 72)
                        .overlay(Text(String(viewModel.partner.name.prefix(1))).font(.largeTitle).bold().foregroundColor(.white))
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(viewModel.partner.name).font(.title3).bold().foregroundColor(theme.text)
                            Text(viewModel.partner.flag)
                        }
                        Text("@\(viewModel.partner.username)").font(.subheadline).foregroundColor(theme.textDim)
                        Text(viewModel.partner.isOnline ? L("Online") : L("Offline")).font(.caption).foregroundColor(viewModel.partner.isOnline ? theme.online : theme.textDim)
                    }
                }
                Text(viewModel.partner.bio).font(.body).foregroundColor(theme.text)
                VStack(alignment: .leading, spacing: 6) {
                    Label(viewModel.partner.languageLine, systemImage: "globe").font(.subheadline).foregroundColor(theme.text)
                    Label("\(L("Level")): \(viewModel.partner.learningLevel)", systemImage: "chart.bar").font(.subheadline).foregroundColor(theme.text)
                    Label(viewModel.partner.interests.joined(separator: " · "), systemImage: "heart").font(.subheadline).foregroundColor(theme.text)
                }
                Text(L("This partner is a built-in demo. Switch partners from the chat list to try another language."))
                    .font(.caption).foregroundColor(theme.textDim)
                Spacer()
            }
            .padding(20)
            .background(theme.bg)
            .navigationTitle(L("About this partner"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("Done")) { showingPartnerSheet = false }
                }
            }
        }
    }
}

// MARK: - View model

@MainActor
final class DemoChatViewModel: ObservableObject {
    @Published var messages: [DemoMessage] = []
    @Published var isTyping = false
    @Published var aiEnabled = false
    @Published var aiChecked = false

    let partner: DemoPartner
    private var userTurn = 0
    private var partnerHistory: [String] = []
    private var shownTranslations: Set<UUID> = []
    private var transcript: [(role: String, text: String)] = []

    var aiBadgeText: String {
        aiChecked ? (aiEnabled ? "AI · online" : "AI · on-device") : "AI"
    }

    var suggestions: [String] {
        let lang = DemoAiEngine.languageOf(messages.last(where: { !$0.fromPartner })?.text ?? "")
        if lang == "ar" {
            return ["أهلاً! كيف حالك؟", "ما هي هواياتك؟", "صحّح جملتي من فضلك", "حدّثني عن بلدك"]
        }
        return ["Hi! How are you?", "What are your hobbies?", "Correct my sentence please", "Tell me about your country"]
    }

    init(partnerId: String) {
        self.partner = DemoData.partnerById[partnerId] ?? DemoData.partners[0]
        self.messages = DemoData.scriptFor(partner.id)
        Task { await checkAi() }
    }

    private func checkAi() async {
        do {
            let status = try await AIService.status()
            aiEnabled = status.enabled
        } catch {
            aiEnabled = false
        }
        aiChecked = true
    }

    func send(_ text: String) async {
        messages.append(DemoMessage(fromPartner: false, text: text))
        transcript.append((role: "user", text: text))
        userTurn += 1
        isTyping = true
        // Typing indicator: the partner "types" for a beat before replying.
        try? await Task.sleep(nanoseconds: 700_000_000)
        let reply = await DemoAiEngine.replyWithBackend(
            userText: text, turn: userTurn, partner: partner,
            history: partnerHistory, transcript: transcript
        )
        isTyping = false
        partnerHistory.append(reply.text)
        transcript.append((role: "model", text: reply.text))
        messages.append(DemoMessage(fromPartner: true, text: reply.text, translation: reply.translation, correction: reply.correction, isVoiceNote: reply.isVoiceNote))
        if reply.isVoiceNote {
            DemoAiEngine.speak(reply.text)
        }
    }

    func toggleTranslation(for message: DemoMessage) {
        if shownTranslations.contains(message.id) {
            shownTranslations.remove(message.id)
        } else {
            shownTranslations.insert(message.id)
        }
        // Trigger a refresh by re-assigning the array.
        messages = messages
    }

    func isTranslationShown(for message: DemoMessage) -> Bool {
        shownTranslations.contains(message.id)
    }

    /// Real one-shot speech-to-text dictation via SFSpeechRecognizer
    /// (AVAudioEngine, 10 s max). Falls back to typing when recognition is
    /// unavailable or not authorized — the caller shows the honest message.
    func dictate(into text: Binding<String>, onUnavailable: @escaping () -> Void) async {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")), recognizer.isAvailable else {
            onUnavailable()
            return
        }
        let status = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard status == .authorized else { onUnavailable(); return }
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            onUnavailable()
            return
        }
        let engine = AVAudioEngine()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        let transcribed: String? = await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            var finished = false
            let task = recognizer.recognitionTask(with: request) { result, error in
                if let result {
                    if result.isFinal {
                        guard !finished else { return }
                        finished = true
                        continuation.resume(returning: result.bestTranscription.formattedString)
                    }
                } else if error != nil {
                    guard !finished else { return }
                    finished = true
                    continuation.resume(returning: nil)
                }
            }
            engine.prepare()
            do { try engine.start() } catch { continuation.resume(returning: nil); return }
            Task {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard !finished else { return }
                finished = true
                request.endAudio()
                engine.stop()
                inputNode.removeTap(onBus: 0)
                task.cancel()
                continuation.resume(returning: nil)
            }
        }
        engine.stop()
        inputNode.removeTap(onBus: 0)
        try? audioSession.setActive(false)
        if let transcribed, !transcribed.isEmpty {
            text.wrappedValue = transcribed
        } else {
            onUnavailable()
        }
    }
}

// MARK: - Message row

private struct DemoMessageRow: View {
    let message: DemoMessage
    let showTranslation: Bool
    let partner: DemoPartner
    let theme: Theme
    let onSpeak: () -> Void
    let onTranslate: () -> Void

    var body: some View {
        VStack(alignment: message.fromPartner ? .leading : .trailing, spacing: 4) {
            HStack {
                if !message.fromPartner { Spacer(minLength: 40) }
                VStack(alignment: message.fromPartner ? .leading : .trailing, spacing: 4) {
                    HStack(spacing: 6) {
                        if message.isVoiceNote {
                            Image(systemName: "waveform").font(.caption).foregroundColor(theme.accent)
                        }
                        Text(message.text)
                            .font(.body)
                            .foregroundColor(message.fromPartner ? theme.text : .white)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(message.fromPartner ? theme.surfaceHigh : theme.primary)
                    .demoCornerRadius(16, corners: message.fromPartner
                                  ? [.topLeft, .topRight, .bottomRight]
                                  : [.topLeft, .topRight, .bottomLeft])
                    if showTranslation, let translation = message.translation {
                        Text(translation)
                            .font(.caption)
                            .foregroundColor(theme.textDim)
                            .padding(.horizontal, 6)
                    }
                    if let correction = message.correction {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("✏️ \(correction.corrected)").font(.caption).foregroundColor(theme.success)
                            Text(correction.note).font(.caption2).foregroundColor(theme.textDim)
                        }
                        .padding(8)
                        .background(theme.success.opacity(0.12))
                        .cornerRadius(10)
                    }
                }
                if message.fromPartner { Spacer(minLength: 40) }
            }
            HStack(spacing: 12) {
                Button(action: onSpeak) {
                    Label(L("Listen"), systemImage: "speaker.wave.2.fill").font(.caption)
                }
                if message.translation != nil {
                    Button(action: onTranslate) {
                        Label(showTranslation ? L("Hide translation") : L("Translate"), systemImage: "translate").font(.caption)
                    }
                }
            }
            .foregroundColor(theme.textDim)
            .padding(.horizontal, 6)
        }
    }
}

private extension View {
    func demoCornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

private struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(roundedRect: rect, byRoundingCorners: corners, cornerRadii: CGSize(width: radius, height: radius))
        return Path(path.cgPath)
    }
}
