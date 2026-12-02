import SwiftUI

/// Resolver for `chat_user/{userId}` — not a screen itself. Shows a loading
/// spinner, creates (or fetches) the 1:1 conversation with
/// `POST conversations { userId }`, then replaces itself with
/// `ChatView(conversationId:)`. On failure it shows an honest error and a
/// back button. Mirrors Android `ChatWithUserResolver` / `ChatResolverViewModel`.
struct ChatWithUserView: View {
    let userId: String

    @StateObject private var viewModel: ChatWithUserViewModel
    @Environment(\.dismiss) private var dismiss

    init(userId: String) {
        self.userId = userId
        _viewModel = StateObject(wrappedValue: ChatWithUserViewModel(userId: userId))
    }

    var body: some View {
        let theme = ThemeManager.shared.theme
        Group {
            if let conversationId = viewModel.conversationId {
                ChatView(conversationId: conversationId)
            } else if let error = viewModel.error {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle).foregroundColor(theme.error)
                    Text(L("Couldn't open this chat")).font(.headline).foregroundColor(theme.text)
                    Text(error).font(.caption).foregroundColor(theme.textDim)
                        .multilineTextAlignment(.center)
                    Button(L("Try again")) { Task { await viewModel.resolve() } }
                        .padding(.horizontal, 20).padding(.vertical, 10)
                        .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
                    Button(L("Go back")) { dismiss() }
                        .foregroundColor(theme.primary)
                }
                .padding(24)
                .background(theme.bg)
            } else {
                VStack(spacing: 16) {
                    ProgressView()
                    Text(L("Opening chat…")).font(.subheadline).foregroundColor(theme.textDim)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.bg)
            }
        }
        .task { await viewModel.resolve() }
    }
}

@MainActor
final class ChatWithUserViewModel: ObservableObject {
    @Published var conversationId: String?
    @Published var error: String?

    let userId: String

    init(userId: String) {
        self.userId = userId
    }

    func resolve() async {
        error = nil
        struct Body: Encodable { let userId: String }
        do {
            let conversation: Conversation = try await APIClient.shared.request(
                .post, "conversations", body: Body(userId: userId)
            )
            conversationId = conversation.id
        } catch {
            self.error = (error as? APIError)?.localizedDescription ?? error.localizedDescription
        }
    }
}
