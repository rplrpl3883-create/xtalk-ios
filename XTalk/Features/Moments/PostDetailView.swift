import SwiftUI

// MARK: - View model
//
// Comments use the shared `Comment` model (Models/ContentModels.swift):
// `author` is the nested `PostAuthor` (displayName / username / photoUrl).

@MainActor
final class PostDetailViewModel: ObservableObject {
    let postId: String

    @Published var post: Post?
    @Published var comments: [Comment] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var commentDraft = ""
    @Published var replyTo: Comment?
    @Published var isPostingComment = false
    @Published var viewCount: Int?
    @Published var translation: String?
    @Published var hidden = false

    init(postId: String) {
        self.postId = postId
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let postResponse: Post = APIClient.shared.request(.get, "posts/\(postId)")
            async let commentsResponse: PageResponse<Comment> = APIClient.shared.request(
                .get, "posts/\(postId)/comments", query: ["page": "1", "limit": "30"]
            )
            let (p, c) = try await (postResponse, commentsResponse)
            post = p
            comments = c.results
            await recordView()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    private func recordView() async {
        struct PostViewsBody: Encodable { var ids: [String] }
        struct PostViewsResponse: Decodable { var counts: [String: Int]? }
        do {
            let response: PostViewsResponse = try await APIClient.shared.request(
                .post, "post-views", body: PostViewsBody(ids: [postId])
            )
            viewCount = response.counts?[postId]
        } catch {
            // View counts are non-essential.
        }
    }

    func toggleLike() async {
        guard var post else { return }
        let wasLiked = post.likedByMe ?? false
        let originalCount = post.likesCount ?? 0
        post.likedByMe = !wasLiked
        post.likesCount = originalCount + (wasLiked ? -1 : 1)
        self.post = post
        do {
            if wasLiked {
                try await APIClient.shared.requestVoid(.delete, "posts/\(postId)/like")
            } else {
                try await APIClient.shared.requestVoid(.post, "posts/\(postId)/like")
            }
        } catch {
            post.likedByMe = wasLiked
            post.likesCount = originalCount
            self.post = post
            errorMessage = userFacingError(error)
        }
    }

    func toggleBookmark() async {
        guard var post else { return }
        let wasBookmarked = post.bookmarkedByMe ?? false
        post.bookmarkedByMe = !wasBookmarked
        self.post = post
        do {
            try await APIClient.shared.requestVoid(.post, "posts/\(postId)/bookmark")
        } catch {
            post.bookmarkedByMe = wasBookmarked
            self.post = post
            errorMessage = userFacingError(error)
        }
    }

    func hidePost() async {
        struct HideBody: Encodable { var type: String; var id: String }
        do {
            try await APIClient.shared.requestVoid(.put, "moderation/hidden", body: HideBody(type: "POST", id: postId))
            hidden = true
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func translate() async {
        guard let body = post?.body, !body.isEmpty else { return }
        struct TranslateBody: Encodable { var text: String; var target: String }
        struct TranslateResponse: Decodable { var translatedText: String? }
        let arabic = body.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
        do {
            let response: TranslateResponse = try await APIClient.shared.request(
                .post, "translate", body: TranslateBody(text: body, target: arabic ? "en" : "ar")
            )
            translation = response.translatedText ?? L("Translation unavailable")
        } catch {
            translation = L("Translation unavailable")
        }
    }

    func postComment() async {
        let text = commentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 1000 else { return }
        isPostingComment = true
        errorMessage = nil
        defer { isPostingComment = false }
        struct CommentBody: Encodable {
            var body: String
            var parentId: String?
        }
        do {
            let createdComment: Comment = try await APIClient.shared.request(
                .post, "posts/\(postId)/comments",
                body: CommentBody(body: text, parentId: replyTo?.id)
            )
            _ = createdComment
            commentDraft = ""
            replyTo = nil
            // Reload the thread so the new comment (and its author) shows.
            let response: PageResponse<Comment> = try await APIClient.shared.request(
                .get, "posts/\(postId)/comments", query: ["page": "1", "limit": "30"]
            )
            comments = response.results
            if var post {
                post.commentsCount = (post.commentsCount ?? 0) + 1
                self.post = post
            }
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func deleteComment(_ comment: Comment) async {
        do {
            try await APIClient.shared.requestVoid(.delete, "comments/\(comment.id)")
            comments.removeAll { $0.id == comment.id }
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    /// Top-level comments, each with its replies nested underneath.
    var threads: [(comment: Comment, replies: [Comment])] {
        let top = comments.filter { $0.parentId == nil }
        return top.map { comment in
            (comment, comments.filter { $0.parentId == comment.id })
        }
    }

    var orphanReplies: [Comment] {
        let topIds = Set(comments.filter { $0.parentId == nil }.map(\.id))
        return comments.filter { comment in
            guard let parent = comment.parentId else { return false }
            return !topIds.contains(parent)
        }
    }
}

// MARK: - View

/// A single Moment with threaded comments, like, and view count.
/// Mirrors Android PostDetailScreen.
struct PostDetailView: View {
    var postId: String

    @StateObject private var vm: PostDetailViewModel
    @ObservedObject private var themeManager = ThemeManager.shared
    @FocusState private var commentFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(postId: String) {
        self.postId = postId
        _vm = StateObject(wrappedValue: PostDetailViewModel(postId: postId))
    }

    var body: some View {
        let t = themeManager.theme
        VStack(spacing: 0) {
            if vm.isLoading && vm.post == nil {
                Spacer()
                ProgressView(L("Loading Moment…"))
                Spacer()
            } else if let error = vm.errorMessage, vm.post == nil {
                Spacer()
                VStack(spacing: 12) {
                    Text(error)
                        .font(.system(size: 14))
                        .foregroundColor(t.error)
                        .multilineTextAlignment(.center)
                    Button(L("Retry")) { Task { await vm.load() } }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(t.primary)
                }
                .padding(24)
                Spacer()
            } else if let post = vm.post {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        PostCardView(
                            post: post,
                            views: vm.viewCount,
                            translation: vm.translation,
                            onLike: { Task { await vm.toggleLike() } },
                            onBookmark: { Task { await vm.toggleBookmark() } },
                            onHide: {
                                Task {
                                    await vm.hidePost()
                                    dismiss()
                                }
                            },
                            onTranslate: { Task { await vm.translate() } },
                            onOpen: {}
                        )

                        Text(L("Comments (\(post.commentsCount ?? 0))"))
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(t.text)
                            .padding(.horizontal, 16)

                        if vm.comments.isEmpty {
                            Text(L("No comments yet. Be the first to reply!"))
                                .font(.system(size: 14))
                                .foregroundColor(t.textDim)
                                .padding(.horizontal, 16)
                        } else {
                            LazyVStack(alignment: .leading, spacing: 12) {
                                ForEach(vm.threads, id: \.comment.id) { thread in
                                    commentRow(thread.comment, isReply: false)
                                    ForEach(thread.replies) { reply in
                                        commentRow(reply, isReply: true)
                                            .padding(.leading, 44)
                                    }
                                }
                                ForEach(vm.orphanReplies) { reply in
                                    commentRow(reply, isReply: false)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                    .padding(.bottom, 16)
                }
                .refreshable { await vm.load() }

                commentComposer
            }
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Moment"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.load() }
    }

    private func commentRow(_ comment: Comment, isReply: Bool) -> some View {
        let t = themeManager.theme
        let isMine = comment.authorId == AuthService.shared.currentUser?.id
        return HStack(alignment: .top, spacing: 10) {
            AvatarImageView(photoUrl: comment.author?.photoUrl, displayName: comment.author?.displayName ?? comment.author?.username, size: isReply ? 32 : 40)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(comment.author?.displayName ?? comment.author?.username ?? L("User"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(t.text)
                    if let created = comment.createdAt {
                        Text(relativeDate(created))
                            .font(.system(size: 12))
                            .foregroundColor(t.textDim)
                    }
                }
                Text(comment.body ?? "")
                    .font(.system(size: 15))
                    .foregroundColor(t.text)
                HStack(spacing: 14) {
                    if !isReply {
                        Button(L("Reply")) {
                            vm.replyTo = comment
                            commentFocused = true
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(t.primary)
                    }
                    if isMine {
                        Button(L("Delete"), role: .destructive) {
                            Task { await vm.deleteComment(comment) }
                        }
                        .font(.system(size: 13, weight: .semibold))
                    }
                }
            }
            Spacer()
        }
    }

    private var commentComposer: some View {
        let t = themeManager.theme
        return VStack(spacing: 8) {
            if let reply = vm.replyTo {
                HStack(spacing: 6) {
                    Image(systemName: "arrowshape.turn.up.left")
                        .font(.system(size: 12))
                    Text(L("Replying to \(reply.author?.displayName ?? reply.author?.username ?? "")"))
                        .font(.system(size: 13))
                        .foregroundColor(t.textDim)
                    Spacer()
                    Button(action: { vm.replyTo = nil }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(t.textDim)
                    }
                }
                .padding(.horizontal, 16)
            }
            if let error = vm.errorMessage {
                Text(error)
                    .font(.system(size: 13))
                    .foregroundColor(t.error)
                    .padding(.horizontal, 16)
            }
            HStack(spacing: 10) {
                TextField(L("Write a comment…"), text: $vm.commentDraft, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($commentFocused)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(t.surfaceHigh)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Button(action: { Task { await vm.postComment() } }) {
                    if vm.isPostingComment {
                        ProgressView()
                            .frame(width: 44, height: 44)
                    } else {
                        Image(systemName: "paperplane.fill")
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(vm.commentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? t.surfaceHigh : t.primary)
                            .clipShape(Circle())
                    }
                }
                .disabled(vm.commentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isPostingComment)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .padding(.top, 4)
            .background(t.bg)
        }
    }

    private func relativeDate(_ iso: String) -> String {
        let formatter = ISO8601DateFormatter()
        guard let date = formatter.date(from: iso) else { return "" }
        let relative = RelativeDateTimeFormatter()
        relative.unitsStyle = .short
        return relative.localizedString(for: date, relativeTo: Date())
    }
}
