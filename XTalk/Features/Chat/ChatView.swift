import AVFoundation
import Combine
import PhotosUI
import SwiftUI

/// 1:1 / group chat. Mirrors Android `ChatScreen.kt`: send/receive text,
/// images and voice clips, reactions, reply, edit/delete, read receipts,
/// typing indicator (socket), per-message translate, AI grammar correction,
/// on-device reply suggestions, chat background/style picker, emoji grid,
/// share card, call buttons. RTL bubbles: own messages at the trailing edge,
/// partner messages at the leading edge. No language-exchange timer — it does
/// not exist in the v160 source.
struct ChatView: View {
    let conversationId: String

    @StateObject private var viewModel: ChatViewModel
    @StateObject private var recorder = VoiceRecorder()
    @State private var inputText = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var showingBackgroundPicker = false
    @State private var showingEmojiGrid = false
    @State private var showingShare = false
    @State private var showingGroupInfo = false
    @State private var selectedMessage: ChatMessage?
    @State private var correction: AICorrection?
    @State private var showingCorrection = false
    @State private var photoPickerPresented = false
    @FocusState private var inputFocused: Bool

    init(conversationId: String) {
        self.conversationId = conversationId
        _viewModel = StateObject(wrappedValue: ChatViewModel(conversationId: conversationId))
    }

    var body: some View {
        let theme = ThemeManager.shared.theme
        ZStack {
            chatBackground(theme: theme)
            VStack(spacing: 0) {
                if viewModel.isLoading && viewModel.messages.isEmpty {
                    ProgressView(L("Loading messages…")).padding(.top, 40)
                    Spacer()
                } else if let error = viewModel.error, viewModel.messages.isEmpty {
                    chatErrorView(error: error, theme: theme)
                } else {
                    messageList(theme: theme)
                    suggestionRow(theme: theme)
                    inputBar(theme: theme)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { headerTitle(theme: theme) }
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 16) {
                    Button { showingShare = true } label: {
                        Image(systemName: "square.and.arrow.up").foregroundColor(theme.text)
                    }
                    if let otherId = viewModel.otherUserId {
                        NavigationLink(destination: CallView(calleeId: otherId, type: .audio)) {
                            Image(systemName: "phone.fill").foregroundColor(theme.text)
                        }
                        NavigationLink(destination: CallView(calleeId: otherId, type: .video)) {
                            Image(systemName: "video.fill").foregroundColor(theme.text)
                        }
                    }
                    Menu {
                        Button { showingBackgroundPicker = true } label: {
                            Label(L("Chat background"), systemImage: "photo")
                        }
                        Button { showingEmojiGrid = true } label: {
                            Label(L("Emoji"), systemImage: "face.smiling")
                        }
                        if viewModel.isGroup {
                            Button { showingGroupInfo = true } label: {
                                Label(L("Group info"), systemImage: "person.3")
                            }
                        }
                        Button(role: .destructive) { Task { await viewModel.leave() } } label: {
                            Label(L("Leave chat"), systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } label: {
                        Image(systemName: "ellipsis").foregroundColor(theme.text)
                    }
                }
            }
        }
        .task { await viewModel.load() }
        .onDisappear { viewModel.leaveSocket() }
        .sheet(isPresented: $showingBackgroundPicker) {
            ChatBackgroundPicker(selectedId: viewModel.backgroundId) { id in
                Task { await viewModel.setBackground(id) }
            }
        }
        .sheet(isPresented: $showingEmojiGrid) {
            EmojiGridSheet { emoji in
                inputText += emoji
                showingEmojiGrid = false
            }
        }
        .sheet(isPresented: $showingShare) {
            ShareCardSheet(conversationTitle: viewModel.displayName, theme: theme)
        }
        .sheet(isPresented: $showingGroupInfo) {
            GroupInfoSheet(viewModel: viewModel)
        }
        .sheet(item: $selectedMessage) { message in
            MessageActionsSheet(
                message: message,
                isOwn: viewModel.isOwn(message),
                onDone: { selectedMessage = nil },
                onReply: { viewModel.replyTo = message; selectedMessage = nil },
                onEdit: { viewModel.editingMessage = message; inputText = message.body ?? ""; selectedMessage = nil; inputFocused = true },
                onDelete: { Task { await viewModel.delete(message); selectedMessage = nil } },
                onReact: { emoji in Task { await viewModel.react(to: message, emoji: emoji); selectedMessage = nil } },
                onTranslate: { Task { await viewModel.translate(message); selectedMessage = nil } },
                onCorrect: { Task { await viewModel.correct(message, present: { c in correction = c; showingCorrection = true }); selectedMessage = nil } },
                onSpeak: { viewModel.speak(message); selectedMessage = nil },
                onTranscribe: { Task { await viewModel.transcribe(message); selectedMessage = nil } }
            )
        }
        .alert(L("Correction"), isPresented: $showingCorrection) {
            Button(L("OK"), role: .cancel) {}
            if let correction {
                Button(L("Use corrected text")) {
                    inputText = correction.corrected
                    showingCorrection = false
                }
            }
        } message: {
            if let correction {
                Text(correctionSummary(correction))
            }
        }
        .photosPicker(isPresented: $photoPickerPresented, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { item in
            guard let item else { return }
            Task { await viewModel.sendImage(item) }
            photoItem = nil
        }
    }

    // MARK: - Background

    @ViewBuilder
    private func chatBackground(theme: Theme) -> some View {
        if let urlString = viewModel.backgroundUrl, let url = URL(string: urlString) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image): image.resizable().scaledToFill()
                default: theme.bg
                }
            }
            .ignoresSafeArea()
            Color.black.opacity(0.35).ignoresSafeArea()
        } else {
            theme.bg.ignoresSafeArea()
        }
    }

    private func headerTitle(theme: Theme) -> some View {
        VStack(spacing: 1) {
            Text(viewModel.displayName)
                .font(.headline).foregroundColor(theme.text).lineLimit(1)
            Text(viewModel.subtitle)
                .font(.caption).foregroundColor(theme.textDim).lineLimit(1)
        }
    }

    private func chatErrorView(error: String, theme: Theme) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.slash").font(.largeTitle).foregroundColor(theme.textDim)
            Text(L("Couldn't load this chat")).font(.headline).foregroundColor(theme.text)
            Text(error).font(.caption).foregroundColor(theme.textDim).multilineTextAlignment(.center)
            Button(L("Retry")) { Task { await viewModel.load() } }
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
            Spacer()
        }
        .padding(24)
    }

    // MARK: - Message list

    private func messageList(theme: Theme) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    if viewModel.hasMore {
                        Button(L("Load older messages")) { Task { await viewModel.loadOlder() } }
                            .font(.caption).foregroundColor(theme.primary)
                            .padding(.vertical, 4)
                    }
                    ForEach(viewModel.messages) { message in
                        ChatMessageRow(
                            message: message,
                            isOwn: viewModel.isOwn(message),
                            replyTo: viewModel.message(withId: message.replyToId),
                            senderName: viewModel.senderName(for: message),
                            reactions: viewModel.reactions(for: message),
                            translation: viewModel.translation(for: message),
                            theme: theme,
                            fontScale: ThemeManager.shared.fontScale,
                            onTap: { selectedMessage = message },
                            onPlayVoice: { viewModel.playVoice(message) },
                            onSpeak: { viewModel.speak(message) }
                        )
                        .id(message.id)
                    }
                    if viewModel.isTyping {
                        HStack {
                            Text(L("typing…")).font(.caption).foregroundColor(theme.textDim)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(theme.surfaceHigh).cornerRadius(14)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .id("typing")
                    }
                    if viewModel.showSeenReceipt {
                        HStack {
                            Spacer()
                            Text(L("Seen")).font(.caption2).foregroundColor(theme.textDim)
                        }
                        .padding(.horizontal, 18)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .onChange(of: viewModel.messages.count) { _ in
                if let last = viewModel.messages.last {
                    withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            .onAppear {
                if let last = viewModel.messages.last {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
    }

    // MARK: - Suggestions (on-device, labelled)

    private func suggestionRow(theme: Theme) -> some View {
        let suggestions = viewModel.replySuggestions
        if suggestions.isEmpty { return AnyView(EmptyView()) }
        return AnyView(
            VStack(alignment: .leading, spacing: 2) {
                Text(L("On-device suggestions"))
                    .font(.caption2).foregroundColor(theme.textDim)
                    .padding(.horizontal, 14)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestions, id: \.self) { suggestion in
                            Button { inputText = suggestion } label: {
                                Text(suggestion).font(.caption)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(theme.surfaceHigh).foregroundColor(theme.text)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }
            .padding(.vertical, 4)
        )
    }

    // MARK: - Input bar

    private func inputBar(theme: Theme) -> some View {
        VStack(spacing: 0) {
            if let reply = viewModel.replyTo {
                HStack {
                    Text("↪ \(reply.body ?? "")").font(.caption).foregroundColor(theme.textDim).lineLimit(1)
                    Spacer()
                    Button { viewModel.replyTo = nil } label: {
                        Image(systemName: "xmark").font(.caption).foregroundColor(theme.textDim)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(theme.surface)
            }
            HStack(spacing: 8) {
                Button { showingEmojiGrid = true } label: {
                    Image(systemName: "face.smiling").foregroundColor(theme.textDim)
                        .frame(width: 40, height: 40)
                }
                TextField(L("Type a message…"), text: $inputText, axis: .vertical)
                    .focused($inputFocused)
                    .lineLimit(1...4)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(theme.surfaceHigh).cornerRadius(20)
                    .foregroundColor(theme.text)
                    .onChange(of: inputText) { _ in viewModel.onInputChanged() }
                if recorder.isRecording {
                    Button { Task { await viewModel.sendVoice(recorder: recorder) } } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "stop.fill")
                            Text(recorder.elapsedLabel)
                        }
                        .font(.caption).bold()
                        .foregroundColor(.white)
                        .padding(.horizontal, 10).padding(.vertical, 10)
                        .background(theme.coral).clipShape(Capsule())
                    }
                } else {
                    Button {
                        Task { await recorder.start() }
                    } label: {
                        Image(systemName: "mic.fill").foregroundColor(theme.primary)
                            .frame(width: 40, height: 40)
                            .background(theme.surfaceHigh).clipShape(Circle())
                    }
                }
                Button { pickPhoto() } label: {
                    Image(systemName: "photo").foregroundColor(theme.primary)
                        .frame(width: 40, height: 40)
                        .background(theme.surfaceHigh).clipShape(Circle())
                }
                Button { send() } label: {
                    Image(systemName: "paperplane.fill").foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .background(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? theme.textDim : theme.primary)
                        .clipShape(Circle())
                }
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && viewModel.editingMessage == nil)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(theme.surface)
        }
    }

    private func pickPhoto() {
        photoPickerPresented = true
    }

    private func send() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        inputText = ""
        Task {
            if let editing = viewModel.editingMessage {
                await viewModel.edit(editing, newBody: text)
            } else {
                await viewModel.sendText(text)
            }
        }
    }

    private func correctionSummary(_ correction: AICorrection) -> String {
        var lines = [correction.corrected]
        for change in correction.changes.prefix(3) {
            lines.append("“\(change.from)” → “\(change.to)” — \(change.why)")
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - View model

@MainActor
final class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var conversation: Conversation?
    @Published var isLoading = false
    @Published var error: String?
    @Published var hasMore = false
    @Published var replyTo: ChatMessage?
    @Published var editingMessage: ChatMessage?
    @Published var isTyping = false
    @Published var showSeenReceipt = false

    private(set) var backgroundId: String = "default"
    private var translations: [String: String] = [:]
    private var reactionMap: [String: [String]] = [:]
    private var nextCursor: String?
    private var lastTypingSentAt = Date.distantPast
    private var socket = SocketService.shared
    private var cancellables: [AnyCancellable] = []
    private let synthesizer = AVSpeechSynthesizer()
    private var voicePlayer: AVAudioPlayer?

    let conversationId: String

    init(conversationId: String) {
        self.conversationId = conversationId
        self.backgroundId = UserDefaults.standard.string(forKey: "chat_bg_\(conversationId)") ?? "default"
        observeSocket()
    }

    var isGroup: Bool { conversation?.type == "GROUP" }

    var displayName: String {
        if isGroup { return conversation?.title ?? L("Group chat") }
        return otherUser?.profile?.displayName ?? otherUser?.username ?? L("Chat")
    }

    var subtitle: String {
        if isGroup {
            let count = conversation?.members.count ?? 0
            return "\(count) \(L("members"))"
        }
        guard let other = otherUser else { return "" }
        let langs = other.profile?.languages ?? []
        let native = langs.first { $0.type == "NATIVE" }?.languageCode
        let learning = langs.first { $0.type == "LEARNING" }?.languageCode
        var parts: [String] = []
        if let native { parts.append("\(L("Speaks")) \(DemoData.languageName(native))") }
        if let learning { parts.append("\(L("Learning")) \(DemoData.languageName(learning))") }
        if otherUserIsOnline { parts.append(L("Online")) }
        return parts.joined(separator: " · ")
    }

    var otherUserId: String? {
        let me = AuthService.shared.currentUser?.id
        return conversation?.members.first { $0.userId != me }?.userId
    }

    private var otherUser: User? {
        let me = AuthService.shared.currentUser?.id
        return conversation?.members.first { $0.userId != me }?.user
    }

    private var otherUserIsOnline: Bool {
        guard let lastActive = otherUser?.lastActiveAt,
              let date = ChatListViewModel.isoDate(lastActive) else { return false }
        return date > Date().addingTimeInterval(-15 * 60)
    }

    var backgroundUrl: String? { ChatBackgrounds.url(for: backgroundId) }

    /// On-device reply suggestions for the last partner message, labelled as
    /// on-device in the UI. Generated locally from topic keywords.
    var replySuggestions: [String] {
        guard let last = messages.last(where: { !isOwn($0) }), let body = last.body, !body.isEmpty else { return [] }
        let lower = body.lowercased()
        if lower.contains("?") {
            return [L("Yes, of course!"), L("Let me think…"), L("Good question!")]
        }
        if lower.contains("hello") || lower.contains("hi") || lower.contains("مرحبا") || lower.contains("أهلا") {
            return [L("Hi! How are you?"), L("Hello! Nice to hear from you"), L("Hey! What's up?")]
        }
        if lower.contains("thank") || lower.contains("شكرا") {
            return [L("You're welcome!"), L("Anytime 😊"), L("My pleasure!")]
        }
        return [L("That's interesting!"), L("Tell me more 😊"), L("Really? I didn't know that!")]
    }

    func isOwn(_ message: ChatMessage) -> Bool {
        message.senderId == AuthService.shared.currentUser?.id
    }

    func message(withId id: String?) -> ChatMessage? {
        guard let id else { return nil }
        return messages.first { $0.id == id }
    }

    func senderName(for message: ChatMessage) -> String? {
        guard isGroup, !isOwn(message) else { return nil }
        return conversation?.members.first { $0.userId == message.senderId }?.user?.profile?.displayName
            ?? conversation?.members.first { $0.userId == message.senderId }?.user?.username
    }

    func reactions(for message: ChatMessage) -> [String] { reactionMap[message.id] ?? [] }
    func translation(for message: ChatMessage) -> String? { translations[message.id] }

    // MARK: - Loading

    func load() async {
        isLoading = true
        error = nil
        do {
            async let convs: CursorResponse<Conversation> = try APIClient.shared.request(.get, "conversations", query: ["limit": "50"])
            async let history: CursorResponse<ChatMessage> = try APIClient.shared.request(.get, "conversations/\(conversationId)/messages", query: ["limit": "30"])
            async let style: ChatStyleResponse = try APIClient.shared.request(.get, "profile-extras/me/chat-style", query: ["chatId": conversationId])
            let (loadedConvs, loadedHistory, loadedStyle) = try await (convs, history, style)
            conversation = loadedConvs.results.first { $0.id == conversationId }
            messages = loadedHistory.results.sorted { ($0.createdAt) < ($1.createdAt) }
            nextCursor = loadedHistory.nextCursor
            hasMore = loadedHistory.nextCursor != nil
            if let serverBg = loadedStyle.background, !serverBg.isEmpty {
                backgroundId = serverBg
            }
            await loadReactions()
            socket.joinConversation(conversationId)
            await markRead()
        } catch {
            self.error = (error as? APIError)?.localizedDescription ?? error.localizedDescription
        }
        isLoading = false
    }

    func loadOlder() async {
        guard let cursor = nextCursor else { return }
        do {
            let page: CursorResponse<ChatMessage> = try await APIClient.shared.request(
                .get, "conversations/\(conversationId)/messages",
                query: ["before": cursor, "limit": "30"]
            )
            let older = page.results.sorted { $0.createdAt < $1.createdAt }
            messages = older + messages
            nextCursor = page.nextCursor
            hasMore = page.nextCursor != nil
        } catch { self.error = error.localizedDescription }
    }

    private func loadReactions() async {
        do {
            let response: ReactionListResponse = try await APIClient.shared.request(
                .get, "chat-extras/conversations/\(conversationId)/reactions"
            )
            var map: [String: [String]] = [:]
            for reaction in response.results {
                guard let messageId = reaction.messageId, let emoji = reaction.emoji else { continue }
                map[messageId, default: []].append(emoji)
            }
            reactionMap = map
        } catch {
            // Reactions are best-effort; a failed load must not block the chat.
            reactionMap = [:]
        }
    }

    func leaveSocket() {
        // The shared socket stays connected for the app; we just stop
        // listening for this conversation's live updates.
        cancellables.removeAll()
    }

    private func observeSocket() {
        socket.$incomingMessage
            .sink { [weak self] message in
                guard let self, let message, message.conversationId == self.conversationId else { return }
                Task { @MainActor in
                    if !self.messages.contains(where: { $0.id == message.id }) {
                        self.messages.append(message)
                    }
                    if !self.isOwn(message) {
                        await self.markRead()
                    }
                }
            }
            .store(in: &cancellables)
        socket.$typingUsers
            .sink { [weak self] typing in
                guard let self else { return }
                Task { @MainActor in
                    let typer = typing[self.conversationId]
                    self.isTyping = typer != nil && typer != AuthService.shared.currentUser?.id
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - Sending

    func sendText(_ text: String) async {
        let body = SendMessageBody(type: "TEXT", body: text, replyToId: replyTo?.id, attachments: nil)
        replyTo = nil
        do {
            let sent: ChatMessage = try await APIClient.shared.request(.post, "conversations/\(conversationId)/messages", body: body)
            messages.append(sent)
            await markRead()
        } catch { self.error = error.localizedDescription }
    }

    func sendImage(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { return }
            let uploaded: MediaUploadResponse = try await APIClient.shared.upload("media", data: data, fileName: "photo.jpg", mimeType: "image/jpeg")
            let body = SendMessageBody(type: "IMAGE", body: nil, replyToId: replyTo?.id,
                                       attachments: [SendAttachment(mediaId: uploaded.id, kind: "IMAGE")])
            replyTo = nil
            let sent: ChatMessage = try await APIClient.shared.request(.post, "conversations/\(conversationId)/messages", body: body)
            messages.append(sent)
        } catch { self.error = error.localizedDescription }
    }

    func sendVoice(recorder: VoiceRecorder) async {
        guard let data = await recorder.stopAndGetData() else { return }
        do {
            let uploaded: MediaUploadResponse = try await APIClient.shared.upload("media", data: data, fileName: "voice.m4a", mimeType: "audio/mp4")
            let body = SendMessageBody(type: "VOICE", body: nil, replyToId: nil,
                                       attachments: [SendAttachment(mediaId: uploaded.id, kind: "VOICE")])
            let sent: ChatMessage = try await APIClient.shared.request(.post, "conversations/\(conversationId)/messages", body: body)
            messages.append(sent)
        } catch { self.error = error.localizedDescription }
    }

    func onInputChanged() {
        guard Date().timeIntervalSince(lastTypingSentAt) > 3 else { return }
        lastTypingSentAt = Date()
        socket.sendTyping(conversationId: conversationId)
    }

    func markRead() async {
        do {
            try await APIClient.shared.requestVoid(.post, "conversations/\(conversationId)/read", body: EmptyBody())
            socket.markRead(conversationId: conversationId)
            updateSeenReceipt()
        } catch { /* Read receipts are best-effort. */ }
    }

    private func updateSeenReceipt() {
        guard let lastOwn = messages.last(where: { isOwn($0) }) else { return }
        let me = AuthService.shared.currentUser?.id
        let others = conversation?.members.filter { $0.userId != me } ?? []
        showSeenReceipt = others.contains { member in
            guard let lastRead = member.lastReadAt else { return false }
            return lastRead >= lastOwn.createdAt
        }
    }

    // MARK: - Message actions

    func react(to message: ChatMessage, emoji: String) async {
        do {
            struct Body: Encodable { let emoji: String }
            try await APIClient.shared.requestVoid(.post, "chat-extras/messages/\(message.id)/react", body: Body(emoji: emoji))
            var list = reactionMap[message.id] ?? []
            if !list.contains(emoji) { list.append(emoji) }
            reactionMap[message.id] = list
        } catch { self.error = error.localizedDescription }
    }

    func edit(_ message: ChatMessage, newBody: String) async {
        struct Body: Encodable { let body: String }
        do {
            let updated: ChatMessage = try await APIClient.shared.request(.patch, "messages/\(message.id)", body: Body(body: newBody))
            if let index = messages.firstIndex(where: { $0.id == message.id }) {
                messages[index] = updated
            }
            editingMessage = nil
        } catch { self.error = error.localizedDescription }
    }

    func delete(_ message: ChatMessage) async {
        do {
            try await APIClient.shared.requestVoid(.delete, "messages/\(message.id)")
            messages.removeAll { $0.id == message.id }
        } catch { self.error = error.localizedDescription }
    }

    func translate(_ message: ChatMessage) async {
        guard let body = message.body, !body.isEmpty else { return }
        do {
            let target = DemoAiEngine.isArabic(body) ? "en" : "ar"
            let translated = try await AIService.translateMessage(id: message.id, target: target)
            translations[message.id] = translated
        } catch { self.error = error.localizedDescription }
    }

    func correct(_ message: ChatMessage, present: @escaping (AICorrection) -> Void) async {
        guard let body = message.body, !body.isEmpty else { return }
        do {
            let lang = DemoAiEngine.languageOf(body)
            let result = try await AIService.correct(text: body, language: lang, explainIn: lang)
            present(result)
        } catch { self.error = error.localizedDescription }
    }

    func transcribe(_ message: ChatMessage) async {
        do {
            let response: TranscribeResponse = try await APIClient.shared.request(
                .post, "chat-extras/messages/\(message.id)/transcribe", body: EmptyBody()
            )
            translations[message.id] = "🎙️ \(response.text)"
        } catch { self.error = error.localizedDescription }
    }

    func speak(_ message: ChatMessage) {
        guard let body = message.body, !body.isEmpty else { return }
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: body)
        utterance.voice = AVSpeechSynthesisVoice(locale: DemoAiEngine.ttsLocale(for: body))
        synthesizer.speak(utterance)
    }

    func playVoice(_ message: ChatMessage) {
        guard let mediaId = message.attachments?.first(where: { $0.kind == "VOICE" })?.mediaId,
              let url = URL(string: ChatMedia.fullURL("/api/v1/media/\(mediaId)")) else { return }
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                voicePlayer = try AVAudioPlayer(data: data)
                voicePlayer?.prepareToPlay()
                voicePlayer?.play()
            } catch { self.error = error.localizedDescription }
        }
    }

    // MARK: - Chat style / background

    func setBackground(_ id: String) async {
        backgroundId = id
        UserDefaults.standard.set(id, forKey: "chat_bg_\(conversationId)")
        struct Body: Encodable { let background: String }
        do {
            try await APIClient.shared.requestVoid(.put, "profile-extras/me/chat-style", body: Body(background: id))
        } catch {
            // Server style is best-effort; the local choice still applies.
        }
    }

    func leave() async {
        do {
            try await APIClient.shared.requestVoid(.post, "conversations/\(conversationId)/leave", body: EmptyBody())
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Voice recording (AAC 32 kbps / 16 kHz, 60 s cap, like Android)

@MainActor
final class VoiceRecorder: ObservableObject {
    @Published var isRecording = false
    @Published var elapsedSeconds = 0

    private var recorder: AVAudioRecorder?
    private var fileURL: URL?
    private var timer: Timer?

    var elapsedLabel: String {
        String(format: "%d:%02d", elapsedSeconds / 60, elapsedSeconds % 60)
    }

    func start() async {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: .defaultToSpeaker)
            try session.setActive(true)
        } catch { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("voice-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 32_000,
        ]
        do {
            recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder?.record()
            fileURL = url
            isRecording = true
            elapsedSeconds = 0
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.elapsedSeconds += 1
                    if self.elapsedSeconds >= 60 { _ = await self.stopAndGetData() }
                }
            }
        } catch {
            isRecording = false
        }
    }

    func stopAndGetData() async -> Data? {
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false)
        guard let url = fileURL else { return nil }
        let data = try? Data(contentsOf: url)
        try? FileManager.default.removeItem(at: url)
        fileURL = nil
        return data
    }
}

// MARK: - Chat backgrounds (10 R2 URLs, Android ChatPhotoBackground.kt)

enum ChatBackgrounds {
    static let all: [(id: String, name: String, url: String?)] = [
        ("default", "Default", nil),
        ("photo_beach", "Beach", "https://pub-fc34ba44f98348eea53d381866f420f3.r2.dev/backgrounds/v117/photo_beach.webp"),
        ("photo_forest", "Forest", "https://pub-fc34ba44f98348eea53d381866f420f3.r2.dev/backgrounds/v117/photo_forest.webp"),
        ("photo_ocean_sunset", "Ocean sunset", "https://pub-fc34ba44f98348eea53d381866f420f3.r2.dev/backgrounds/v118/photo_ocean_sunset.webp"),
        ("photo_night_mountains", "Night mountains", "https://pub-fc34ba44f98348eea53d381866f420f3.r2.dev/backgrounds/v118/photo_night_mountains.webp"),
        ("photo_mist_forest", "Mist forest", "https://pub-fc34ba44f98348eea53d381866f420f3.r2.dev/backgrounds/v118/photo_mist_forest.webp"),
        ("photo_desert", "Desert", "https://pub-fc34ba44f98348eea53d381866f420f3.r2.dev/backgrounds/v118/photo_desert.webp"),
        ("photo_rain_window", "Rain window", "https://pub-fc34ba44f98348eea53d381866f420f3.r2.dev/backgrounds/v118/photo_rain_window.webp"),
        ("photo_aurora", "Aurora", "https://pub-fc34ba44f98348eea53d381866f420f3.r2.dev/backgrounds/v118/photo_aurora.webp"),
        ("photo_city_night", "City night", "https://pub-fc34ba44f98348eea53d381866f420f3.r2.dev/backgrounds/v118/photo_city_night.webp"),
        ("photo_sakura", "Sakura", "https://pub-fc34ba44f98348eea53d381866f420f3.r2.dev/backgrounds/v118/photo_sakura.webp"),
    ]

    static func url(for id: String) -> String? {
        all.first { $0.id == id }?.url
    }
}

enum ChatMedia {
    /// Media URLs from the API are relative ("/api/v1/media/<id>"); resolve
    /// them against the production backend base URL from the API contract.
    static let baseURL = "https://xtalk-production.up.railway.app"

    static func fullURL(_ path: String) -> String {
        if path.hasPrefix("http") { return path }
        return baseURL + path
    }
}

// MARK: - Local request/response DTOs

struct SendMessageBody: Encodable {
    let type: String
    let body: String?
    let replyToId: String?
    let attachments: [SendAttachment]?
}

struct SendAttachment: Encodable {
    let mediaId: String
    let kind: String
}

struct ChatStyleResponse: Decodable {
    let background: String?
}

struct ReactionListResponse: Decodable {
    let results: [ReactionDTO]
}

struct ReactionDTO: Decodable {
    let messageId: String?
    let emoji: String?
    let userId: String?
}

struct TranscribeResponse: Decodable {
    let text: String
}

// MARK: - Message row

struct ChatMessageRow: View {
    let message: ChatMessage
    let isOwn: Bool
    let replyTo: ChatMessage?
    let senderName: String?
    let reactions: [String]
    let translation: String?
    let theme: Theme
    let fontScale: CGFloat
    let onTap: () -> Void
    let onPlayVoice: () -> Void
    let onSpeak: () -> Void

    var body: some View {
        VStack(alignment: isOwn ? .trailing : .leading, spacing: 3) {
            if let senderName {
                Text(senderName).font(.caption).bold().foregroundColor(theme.primary)
            }
            HStack {
                if isOwn { Spacer(minLength: 48) }
                VStack(alignment: isOwn ? .trailing : .leading, spacing: 4) {
                    if let reply = replyTo {
                        Text("↪ \(reply.body ?? "")")
                            .font(.caption).foregroundColor(theme.textDim).lineLimit(1)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(theme.surfaceHigh).cornerRadius(8)
                    }
                    messageContent
                    HStack(spacing: 6) {
                        if let editedAt = message.editedAt, !editedAt.isEmpty {
                            Text(L("edited")).font(.caption2).foregroundColor(theme.textDim)
                        }
                        Text(timeLabel)
                            .font(.caption2).foregroundColor(isOwn ? .white.opacity(0.75) : theme.textDim)
                    }
                    if let translation {
                        Text(translation)
                            .font(.caption).foregroundColor(theme.textDim)
                            .padding(.horizontal, 6)
                    }
                    if !reactions.isEmpty {
                        Text(reactions.joined(separator: " "))
                            .font(.caption)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(theme.surfaceHigh).cornerRadius(10)
                    }
                }
                if !isOwn { Spacer(minLength: 48) }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }

    @ViewBuilder
    private var messageContent: some View {
        switch message.type {
        case "IMAGE":
            if let mediaId = message.attachments?.first(where: { $0.kind == "IMAGE" })?.mediaId,
               let url = URL(string: ChatMedia.fullURL("/api/v1/media/\(mediaId)")) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit()
                    case .failure:
                        Label(L("Photo unavailable"), systemImage: "photo")
                            .foregroundColor(theme.textDim)
                    default:
                        ProgressView()
                    }
                }
                .frame(maxWidth: 240, maxHeight: 240)
                .cornerRadius(14)
            } else {
                Text("📷 \(L("Photo"))").font(.body)
            }
        case "VOICE":
            Button(action: onPlayVoice) {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                    Image(systemName: "waveform").font(.caption)
                    Text(L("Voice message")).font(.subheadline)
                }
                .foregroundColor(isOwn ? .white : theme.text)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(isOwn ? theme.primary : theme.surfaceHigh)
                .cornerRadius(16, corners: isOwn ? [.topLeft, .topRight, .bottomLeft] : [.topLeft, .topRight, .bottomRight])
            }
            .buttonStyle(.plain)
        default:
            Text(message.body ?? "")
                .font(.system(size: 16 * fontScale))
                .foregroundColor(isOwn ? .white : theme.text)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(isOwn ? theme.primary : theme.surfaceHigh)
                .cornerRadius(16, corners: isOwn ? [.topLeft, .topRight, .bottomLeft] : [.topLeft, .topRight, .bottomRight])
        }
    }

    private var timeLabel: String {
        guard let date = ChatListViewModel.isoDate(message.createdAt) else { return "" }
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

// MARK: - Sheets

private struct ChatBackgroundPicker: View {
    let selectedId: String
    let onSelect: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(ChatBackgrounds.all, id: \.id) { item in
                        Button {
                            onSelect(item.id)
                            dismiss()
                        } label: {
                            ZStack(alignment: .bottomLeading) {
                                if let urlString = item.url, let url = URL(string: urlString) {
                                    AsyncImage(url: url) { phase in
                                        switch phase {
                                        case .success(let image): image.resizable().scaledToFill()
                                        default: theme.surfaceHigh
                                        }
                                    }
                                    .frame(height: 120)
                                    .clipped()
                                } else {
                                    theme.surfaceHigh.frame(height: 120)
                                }
                                Text(item.name)
                                    .font(.caption).bold().foregroundColor(.white)
                                    .padding(8)
                                    .shadow(radius: 3)
                                if item.id == selectedId {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(theme.success)
                                        .padding(8)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                                }
                            }
                            .cornerRadius(14)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(theme.bg)
            .navigationTitle(L("Chat background"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Done")) { dismiss() } } }
        }
    }
}

private struct EmojiGridSheet: View {
    let onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private let emojis = ["😀", "😂", "😊", "😍", "🥰", "😎", "🤔", "😢", "😡", "😴", "👍", "👏", "🙏", "❤️", "🔥", "🎉", "🎂", "🌹", "☕", "⚽", "🎵", "📚", "✈️", "🌙", "☀️", "🌈", "🍕", "🍵", "💪", "👋", "🙌", "💯"]

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                    ForEach(emojis, id: \.self) { emoji in
                        Button { onPick(emoji) } label: {
                            Text(emoji).font(.largeTitle)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(theme.surfaceHigh).cornerRadius(12)
                        }
                    }
                }
                .padding(16)
            }
            .background(theme.bg)
            .navigationTitle(L("Emoji"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Done")) { dismiss() } } }
        }
    }
}

private struct ShareCardSheet: View {
    let conversationTitle: String
    let theme: Theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                ZStack {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(theme.cardIndigo)
                        .frame(height: 200)
                    VStack(spacing: 8) {
                        Text("X Talk").font(.title).bold().foregroundColor(.white)
                        Text(conversationTitle).font(.headline).foregroundColor(.white.opacity(0.9))
                        Text(L("Let's learn languages together!")).font(.subheadline).foregroundColor(.white.opacity(0.7))
                    }
                }
                ShareLink(item: "X Talk — \(conversationTitle). \(L("Let's learn languages together!"))") {
                    Label(L("Share"), systemImage: "square.and.arrow.up")
                        .padding(.horizontal, 24).padding(.vertical, 12)
                        .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
                }
                Spacer()
            }
            .padding(20)
            .background(theme.bg)
            .navigationTitle(L("Share chat"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Done")) { dismiss() } } }
        }
    }
}

private struct GroupInfoSheet: View {
    @ObservedObject var viewModel: ChatViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            List {
                Section(L("Members")) {
                    ForEach(viewModel.conversation?.members ?? [], id: \.userId) { member in
                        HStack {
                            ChatAvatar(user: member.user, size: 40, theme: theme)
                            Text(member.user?.profile?.displayName ?? member.user?.username ?? member.userId)
                                .foregroundColor(theme.text)
                        }
                    }
                }
                Section {
                    Button(role: .destructive) {
                        Task { await viewModel.leave() }
                        dismiss()
                    } label: {
                        Label(L("Leave group"), systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
            }
            .navigationTitle(viewModel.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Done")) { dismiss() } } }
        }
    }
}

private struct MessageActionsSheet: View {
    let message: ChatMessage
    let isOwn: Bool
    let onDone: () -> Void
    let onReply: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onReact: (String) -> Void
    let onTranslate: () -> Void
    let onCorrect: () -> Void
    let onSpeak: () -> Void
    let onTranscribe: () -> Void

    private let quickReactions = ["❤️", "😂", "👍", "🔥", "😮", "😢"]

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    ForEach(quickReactions, id: \.self) { emoji in
                        Button { onReact(emoji) } label: {
                            Text(emoji).font(.title2)
                                .frame(width: 44, height: 44)
                                .background(theme.surfaceHigh).clipShape(Circle())
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 4) {
                    Button(action: onReply) { Label(L("Reply"), systemImage: "arrowshape.turn.up.left") }
                    Button(action: onTranslate) { Label(L("Translate"), systemImage: "translate") }
                    Button(action: onCorrect) { Label(L("Check grammar with AI"), systemImage: "sparkles") }
                    Button(action: onSpeak) { Label(L("Listen"), systemImage: "speaker.wave.2.fill") }
                    if message.type == "VOICE" {
                        Button(action: onTranscribe) { Label(L("Transcribe voice message"), systemImage: "text.bubble") }
                    }
                    if isOwn {
                        Button(action: onEdit) { Label(L("Edit"), systemImage: "pencil") }
                        Button(role: .destructive, action: onDelete) { Label(L("Delete"), systemImage: "trash") }
                    }
                }
                .font(.headline)
                .foregroundColor(theme.text)
                Spacer()
            }
            .padding(20)
            .background(theme.bg)
            .navigationTitle(L("Message"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Done"), action: onDone) } }
            .presentationDetents([.medium])
        }
    }
}

private extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(ChatRoundedCorner(radius: radius, corners: corners))
    }
}

private struct ChatRoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(roundedRect: rect, byRoundingCorners: corners, cornerRadii: CGSize(width: radius, height: radius))
        return Path(path.cgPath)
    }
}
