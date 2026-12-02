import SwiftUI

// MARK: - View model

@MainActor
final class CreateRoomViewModel: ObservableObject {
    @Published var title = ""
    @Published var description = ""
    @Published var languageCode = ""
    @Published var topic = ""
    @Published var mode = "chat"
    @Published var isPrivate = false
    @Published var languages: [LanguageItem] = []
    @Published var isCreating = false
    @Published var errorMessage: String?
    @Published var createdRoomId: String?

    var canCreate: Bool {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        return trimmed.count >= 3 && trimmed.count <= 80 && !isCreating
    }

    func loadLanguages() async {
        guard languages.isEmpty else { return }
        languages = (try? await APIClient.shared.request(.get, "languages")) ?? []
    }

    func create() async {
        let trimmedTitle = title.trimmingCharacters(in: .whitespaces)
        guard trimmedTitle.count >= 3 && trimmedTitle.count <= 80 else {
            errorMessage = L("The room title must be 3–80 characters.")
            return
        }
        guard topic.count <= 60 else {
            errorMessage = L("The topic must be 60 characters or less.")
            return
        }
        isCreating = true
        errorMessage = nil
        defer { isCreating = false }
        struct CreateRoomBody: Encodable {
            var title: String
            var description: String?
            var languageCode: String?
            var mode: String
            var topic: String?
            var isPrivate: Bool
        }
        do {
            let room: RoomSummary = try await APIClient.shared.request(
                .post, "voice-rooms",
                body: CreateRoomBody(
                    title: trimmedTitle,
                    description: description.trimmingCharacters(in: .whitespaces).isEmpty ? nil : description,
                    languageCode: languageCode.isEmpty ? nil : languageCode.lowercased(),
                    mode: mode,
                    topic: topic.trimmingCharacters(in: .whitespaces).isEmpty ? nil : topic,
                    isPrivate: isPrivate
                )
            )
            createdRoomId = room.id
        } catch {
            errorMessage = userFacingError(error)
        }
    }
}

// MARK: - View

/// Create-room form: title, language, topic, mode (chat/music), private.
/// On success it opens the new RoomView. Mirrors Android CreateRoomScreen.
struct CreateRoomView: View {
    @StateObject private var vm = CreateRoomViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        let t = themeManager.theme
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("Create a voice room"))
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(t.text)
                    Text(L("Host a room and talk with people learning your language."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                }
                .padding(.top, 16)

                VStack(alignment: .leading, spacing: 12) {
                    Text(L("Title"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(t.text)
                    TextField(L("Room title (3–80 characters)"), text: $vm.title)
                        .modifier(XTextFieldStyle())

                    Text(L("Description"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(t.text)
                    TextField(L("What is this room about? (optional)"), text: $vm.description, axis: .vertical)
                        .lineLimit(2...4)
                        .modifier(XTextFieldStyle())

                    Text(L("Language"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(t.text)
                    Picker(L("Language"), selection: $vm.languageCode) {
                        Text(L("Any language")).tag("")
                        ForEach(vm.languages) { lang in
                            Text(lang.name ?? lang.code).tag(lang.code)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .frame(height: 52)
                    .background(t.surfaceHigh)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    Text(L("Topic"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(t.text)
                    TextField(L("Topic (optional, up to 60 characters)"), text: $vm.topic)
                        .modifier(XTextFieldStyle())

                    Text(L("Mode"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(t.text)
                    Picker(L("Mode"), selection: $vm.mode) {
                        Text(L("Chat")).tag("chat")
                        Text(L("Music")).tag("music")
                    }
                    .pickerStyle(.segmented)

                    Toggle(L("Private room"), isOn: $vm.isPrivate)
                        .font(.system(size: 15))
                        .foregroundColor(t.text)
                        .tint(t.primary)
                }

                if let error = vm.errorMessage {
                    Text(error)
                        .font(.system(size: 13))
                        .foregroundColor(t.error)
                }

                Button(action: { Task { await vm.create() } }) {
                    HStack {
                        if vm.isCreating { ProgressView().tint(.white) }
                        Text(L("Create room"))
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(vm.canCreate ? t.primary : t.surfaceHigh)
                    .foregroundColor(vm.canCreate ? .white : t.textDim)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(!vm.canCreate)

                Text(L("You can host one open room at a time. Hosting time is limited by your host level (see Host level in a room)."))
                    .font(.system(size: 12))
                    .foregroundColor(t.textDim)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Create room"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.loadLanguages() }
        .navigationDestination(isPresented: Binding(
            get: { vm.createdRoomId != nil },
            set: { if !$0 { vm.createdRoomId = nil } }
        )) {
            if let roomId = vm.createdRoomId {
                RoomView(roomId: roomId)
            }
        }
    }
}
