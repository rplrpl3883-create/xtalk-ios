import SwiftUI
import PhotosUI
import AVFoundation

// MARK: - View model

@MainActor
final class MomentsViewModel: ObservableObject {
    enum FeedTab: Int, CaseIterable {
        case recent = 0, forYou, help, nearby, trending, following

        var title: String {
            switch self {
            case .recent: return L("Recent")
            case .forYou: return L("For you")
            case .help: return L("Help others")
            case .nearby: return L("Nearby")
            case .trending: return L("Trending")
            case .following: return L("Following")
            }
        }
    }

    @Published var posts: [Post] = []
    @Published var views: [String: Int] = [:]
    @Published var translations: [String: String] = [:]
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var errorMessage: String?
    @Published var tab: FeedTab = .recent
    @Published var filter: String = "all" // all | saved | mine
    @Published var tag: String?
    @Published var nextCursor: String?
    @Published var composerText = ""
    @Published var composerImages: [Data] = []
    @Published var isPublishing = false
    @Published var publishError: String?
    @Published var showComposer = false

    private let speechSynthesizer = AVSpeechSynthesizer()

    var myId: String? { AuthService.shared.currentUser?.id }
    var myCountry: String? { AuthService.shared.currentUser?.profile?.country }
    var myLearning: [String] {
        (AuthService.shared.currentUser?.userLanguages ?? [])
            .filter { $0.type == .LEARNING }
            .map { $0.languageCode.lowercased() }
    }

    /// Tabs 1–4 filter the already-loaded feed on the device (like
    /// Android); only Following (and the filter chips) refetch from the
    /// server. "Nearby" cannot be filtered — the post shape carries no author
    /// country — so it shows the recent feed as loaded.
    var visiblePosts: [Post] {
        switch tab {
        case .recent, .following, .nearby:
            return posts
        case .forYou:
            return posts
                .filter { post in
                    guard let code = post.languageCode?.lowercased() else { return false }
                    return myLearning.contains(code)
                }
                .sorted { ($0.likesCount ?? 0) > ($1.likesCount ?? 0) }
        case .help:
            return posts.filter { ($0.body ?? "").contains("?") || ($0.body ?? "").localizedCaseInsensitiveContains("help") }
        case .trending:
            return posts.sorted { (($0.likesCount ?? 0) + ($0.commentsCount ?? 0)) > (($1.likesCount ?? 0) + ($1.commentsCount ?? 0)) }
        }
    }

    func setTab(_ newTab: FeedTab) {
        let wasFollowing = tab == .following
        tab = newTab
        if (newTab == .following) != wasFollowing {
            Task { await refresh() }
        }
    }

    func refresh() async {
        isLoading = true
        errorMessage = nil
        nextCursor = nil
        defer { isLoading = false }
        do {
            var query: [String: String] = ["limit": tab == .recent ? "20" : "50"]
            if let tag { query["tag"] = tag }
            if filter == "saved" { query["saved"] = "1" }
            if filter == "mine" { query["mine"] = "1" }
            if tab == .following { query["following"] = "1" }
            let response: CursorResponse<Post> = try await APIClient.shared.request(.get, "feed", query: query)
            posts = response.results
            nextCursor = response.nextCursor
            await loadViews(posts.map(\.id))
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func loadMore() async {
        guard let cursor = nextCursor, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            var query: [String: String] = ["limit": "20", "before": cursor]
            if let tag { query["tag"] = tag }
            if filter == "saved" { query["saved"] = "1" }
            if filter == "mine" { query["mine"] = "1" }
            if tab == .following { query["following"] = "1" }
            let response: CursorResponse<Post> = try await APIClient.shared.request(.get, "feed", query: query)
            let fresh = response.results.filter { new in !posts.contains { $0.id == new.id } }
            posts.append(contentsOf: fresh)
            nextCursor = response.nextCursor
            await loadViews(fresh.map(\.id))
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    /// POST post-views with the Android client's { ids } body (max 50).
    private func loadViews(_ ids: [String]) async {
        guard !ids.isEmpty else { return }
        struct PostViewsBody: Encodable { var ids: [String] }
        struct PostViewsResponse: Decodable { var counts: [String: Int]? }
        do {
            let response: PostViewsResponse = try await APIClient.shared.request(
                .post, "post-views", body: PostViewsBody(ids: Array(ids.prefix(50)))
            )
            if let counts = response.counts {
                views.merge(counts) { _, new in new }
            }
        } catch {
            // View counts are non-essential; ignore failures silently.
        }
    }

    func toggleLike(_ post: Post) async {
        // Optimistic update, rolled back on failure (like Android).
        guard let index = posts.firstIndex(where: { $0.id == post.id }) else { return }
        let wasLiked = posts[index].likedByMe ?? false
        let originalCount = posts[index].likesCount ?? 0
        posts[index].likedByMe = !wasLiked
        posts[index].likesCount = originalCount + (wasLiked ? -1 : 1)
        do {
            if wasLiked {
                try await APIClient.shared.requestVoid(.delete, "posts/\(post.id)/like")
            } else {
                try await APIClient.shared.requestVoid(.post, "posts/\(post.id)/like")
            }
        } catch {
            posts[index].likedByMe = wasLiked
            posts[index].likesCount = originalCount
            errorMessage = userFacingError(error)
        }
    }

    func toggleBookmark(_ post: Post) async {
        guard let index = posts.firstIndex(where: { $0.id == post.id }) else { return }
        let wasBookmarked = posts[index].bookmarkedByMe ?? false
        posts[index].bookmarkedByMe = !wasBookmarked
        do {
            try await APIClient.shared.requestVoid(.post, "posts/\(post.id)/bookmark")
        } catch {
            posts[index].bookmarkedByMe = wasBookmarked
            errorMessage = userFacingError(error)
        }
    }

    func hidePost(_ post: Post) async {
        posts.removeAll { $0.id == post.id }
        struct HideBody: Encodable { var type: String; var id: String }
        try? await APIClient.shared.requestVoid(.put, "moderation/hidden", body: HideBody(type: "POST", id: post.id))
    }

    func translate(_ post: Post) async {
        struct TranslateBody: Encodable { var text: String; var target: String }
        struct TranslateResponse: Decodable { var translatedText: String? }
        let body = post.body ?? ""
        let target = targetLanguage(for: body)
        do {
            let response: TranslateResponse = try await APIClient.shared.request(
                .post, "translate", body: TranslateBody(text: body, target: target)
            )
            if let translated = response.translatedText {
                translations[post.id] = translated
            } else {
                translations[post.id] = L("Translation unavailable")
            }
        } catch {
            translations[post.id] = L("Translation unavailable")
        }
    }

    /// Very small script-based target guess: Arabic text is translated to
    /// English and vice versa; anything else goes to English.
    private func targetLanguage(for text: String) -> String {
        let arabic = text.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
        return arabic ? "en" : "ar"
    }

    func publish() async {
        let text = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || !composerImages.isEmpty else { return }
        isPublishing = true
        publishError = nil
        defer { isPublishing = false }
        do {
            var urls: [String] = []
            for (index, data) in composerImages.prefix(9).enumerated() {
                let uploaded: MediaUploadResponse = try await APIClient.shared.upload(
                    "media", data: data, fileName: "moment-\(index).jpg", mimeType: "image/jpeg"
                )
                urls.append(uploaded.url)
            }
            struct CreatePostBody: Encodable {
                var body: String
                var languageCode: String?
                var imageUrls: [String]?
            }
            let body = text.isEmpty ? "📷" : text
            let createdPost: Post = try await APIClient.shared.request(
                .post, "posts",
                body: CreatePostBody(body: body, languageCode: nil, imageUrls: urls.isEmpty ? nil : urls)
            )
            _ = createdPost
            composerText = ""
            composerImages = []
            showComposer = false
            await refresh()
        } catch {
            publishError = userFacingError(error)
        }
    }

    func readDraftAloud() {
        let text = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: text)
        let arabic = text.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
        utterance.voice = AVSpeechSynthesisVoice(language: arabic ? "ar-EG" : "en-US")
        speechSynthesizer.speak(utterance)
    }
}

// MARK: - View

/// Moments feed + composer. Feed tabs start on Recent; cursor pagination;
/// composer with text + photos (PHPicker), emoji guide row and read-aloud.
/// Gathering posts are NOT implemented (not in v160 or the backend).
/// Mirrors Android MomentsScreen.
struct MomentsView: View {
    var startComposing: Bool = false

    @StateObject private var vm = MomentsViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var selectedPost: Post?
    @State private var showPhotoPicker = false
    @State private var showLocationNote = false

    private let emojiRow = ["😀", "😂", "❤️", "🔥", "👍", "🎉", "😮", "🙏"]

    var body: some View {
        let t = themeManager.theme
        VStack(spacing: 0) {
            // Feed tabs.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MomentsViewModel.FeedTab.allCases, id: \.self) { tab in
                        Button(action: { vm.setTab(tab) }) {
                            Text(tab.title)
                                .font(.system(size: 14, weight: .semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(vm.tab == tab ? t.primary : t.surfaceHigh)
                                .foregroundColor(vm.tab == tab ? .white : t.text)
                                .clipShape(Capsule())
                        }
                    }
                    Menu {
                        Button(L("All posts")) { vm.filter = "all"; Task { await vm.refresh() } }
                        Button(L("Saved")) { vm.filter = "saved"; Task { await vm.refresh() } }
                        Button(L("My posts")) { vm.filter = "mine"; Task { await vm.refresh() } }
                    } label: {
                        HStack(spacing: 4) {
                            Text(vm.filter == "all" ? L("All") : vm.filter == "saved" ? L("Saved") : L("Mine"))
                            Image(systemName: "chevron.down").font(.system(size: 11))
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(t.surfaceHigh)
                        .foregroundColor(t.text)
                        .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

            if vm.showComposer {
                composerCard
            } else {
                Button(action: { vm.showComposer = true }) {
                    HStack(spacing: 10) {
                        AvatarImageView(
                            photoUrl: AuthService.shared.currentUser?.profile?.photoUrl,
                            displayName: AuthService.shared.currentUser?.profile?.displayName,
                            size: 36
                        )
                        Text(L("Share a Moment…"))
                            .font(.system(size: 15))
                            .foregroundColor(t.textDim)
                        Spacer()
                        Image(systemName: "photo")
                            .foregroundColor(t.primary)
                    }
                    .padding(12)
                    .background(t.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
                .buttonStyle(.plain)
            }

            if vm.isLoading && vm.posts.isEmpty {
                Spacer()
                ProgressView(L("Loading Moments…"))
                Spacer()
            } else if let error = vm.errorMessage, vm.posts.isEmpty {
                Spacer()
                VStack(spacing: 12) {
                    Text(error)
                        .font(.system(size: 14))
                        .foregroundColor(t.error)
                        .multilineTextAlignment(.center)
                    Button(L("Retry")) { Task { await vm.refresh() } }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(t.primary)
                }
                .padding(24)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(vm.visiblePosts) { post in
                            PostCardView(
                                post: post,
                                views: vm.views[post.id],
                                translation: vm.translations[post.id],
                                onLike: { Task { await vm.toggleLike(post) } },
                                onBookmark: { Task { await vm.toggleBookmark(post) } },
                                onHide: { Task { await vm.hidePost(post) } },
                                onTranslate: { Task { await vm.translate(post) } },
                                onOpen: { selectedPost = post }
                            )
                            .onAppear {
                                if post.id == vm.visiblePosts.last?.id {
                                    Task { await vm.loadMore() }
                                }
                            }
                        }
                        if vm.isLoadingMore {
                            ProgressView().padding()
                        }
                        if vm.visiblePosts.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "photo.on.rectangle")
                                    .font(.system(size: 36))
                                    .foregroundColor(t.textDim)
                                Text(L("No Moments here yet."))
                                    .font(.system(size: 14))
                                    .foregroundColor(t.textDim)
                            }
                            .padding(.top, 32)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
                .refreshable { await vm.refresh() }
            }
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Moments"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if startComposing { vm.showComposer = true }
            await vm.refresh()
        }
        .navigationDestination(item: $selectedPost) { post in
            PostDetailView(postId: post.id)
        }
        .sheet(isPresented: $showPhotoPicker) {
            PhotoPicker(images: $vm.composerImages)
        }
        .alert(L("Location tags"), isPresented: $showLocationNote) {
            Button(L("OK"), role: .cancel) {}
        } message: {
            Text(L("Location tags are not supported by the server yet, so a place cannot be attached to a Moment."))
        }
    }

    // MARK: Composer

    private var composerCard: some View {
        let t = themeManager.theme
        return VStack(alignment: .leading, spacing: 10) {
            TextEditor(text: $vm.composerText)
                .frame(minHeight: 90)
                .font(.system(size: 15))
                .foregroundColor(t.text)
                .scrollContentBackground(.hidden)
                .background(t.surfaceHigh)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            // Guide row: location / read aloud / emoji (like Android).
            HStack(spacing: 16) {
                Button(action: { showLocationNote = true }) {
                    Label(L("Location"), systemImage: "location")
                }
                Button(action: { vm.readDraftAloud() }) {
                    Label(L("Listen"), systemImage: "speaker.wave.2")
                }
                Button(action: { showPhotoPicker = true }) {
                    Label(L("Photos"), systemImage: "photo")
                }
                Spacer()
                Text("\(vm.composerText.count)/2000")
                    .font(.system(size: 12))
                    .foregroundColor(t.textDim)
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(t.primary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(emojiRow, id: \.self) { emoji in
                        Button(emoji) { vm.composerText += emoji }
                            .font(.system(size: 22))
                    }
                }
            }

            if !vm.composerImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(vm.composerImages.enumerated()), id: \.offset) { index, data in
                            ZStack(alignment: .topTrailing) {
                                if let uiImage = UIImage(data: data) {
                                    Image(uiImage: uiImage)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 72, height: 72)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                Button(action: { vm.composerImages.remove(at: index) }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.white)
                                        .background(Circle().fill(Color.black.opacity(0.6)))
                                }
                                .offset(x: 6, y: -6)
                            }
                        }
                    }
                }
            }

            if let error = vm.publishError {
                Text(error)
                    .font(.system(size: 13))
                    .foregroundColor(t.error)
            }

            HStack(spacing: 10) {
                Button(L("Cancel")) {
                    vm.showComposer = false
                    vm.composerText = ""
                    vm.composerImages = []
                    vm.publishError = nil
                }
                .font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(t.surfaceHigh)
                .foregroundColor(t.text)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Button(action: { Task { await vm.publish() } }) {
                    HStack {
                        if vm.isPublishing { ProgressView().tint(.white) }
                        Text(L("Post"))
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(t.primary)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(vm.isPublishing || (vm.composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && vm.composerImages.isEmpty))
            }
        }
        .padding(14)
        .background(t.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
}

// MARK: - Post card

/// One Moment in the feed. Reused by PostDetailView for the header.
struct PostCardView: View {
    var post: Post
    var views: Int?
    var translation: String?
    var onLike: () -> Void
    var onBookmark: () -> Void
    var onHide: () -> Void
    var onTranslate: () -> Void
    var onOpen: () -> Void

    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var showAuthorMenu = false

    var body: some View {
        let t = themeManager.theme
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    AvatarImageView(photoUrl: post.author?.photoUrl, displayName: post.author?.displayName, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(post.author?.displayName ?? post.author?.username ?? L("User"))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(t.text)
                        Text(relativeDate(post.createdAt ?? ""))
                            .font(.system(size: 12))
                            .foregroundColor(t.textDim)
                    }
                    Spacer()
                    Button(action: { showAuthorMenu = true }) {
                        Image(systemName: "ellipsis")
                            .foregroundColor(t.textDim)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                }
            }
            .buttonStyle(.plain)

            Button(action: onOpen) {
                Text(post.body ?? "")
                    .font(.system(size: 15))
                    .foregroundColor(t.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)

            if let translation {
                Text(translation)
                    .font(.system(size: 14))
                    .foregroundColor(t.textDim)
                    .italic()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !(post.images ?? []).isEmpty {
                postImages
            }

            HStack(spacing: 20) {
                Button(action: onLike) {
                    Label("\(post.likesCount ?? 0)", systemImage: (post.likedByMe ?? false) ? "heart.fill" : "heart")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor((post.likedByMe ?? false) ? t.coral : t.textDim)
                }
                Button(action: onOpen) {
                    Label("\(post.commentsCount ?? 0)", systemImage: "bubble.right")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(t.textDim)
                }
                if let views {
                    Label("\(views)", systemImage: "eye")
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                }
                Spacer()
                Button(action: onTranslate) {
                    Image(systemName: "translate")
                        .foregroundColor(t.primary)
                }
                .buttonStyle(.plain)
                Button(action: onBookmark) {
                    Image(systemName: (post.bookmarkedByMe ?? false) ? "bookmark.fill" : "bookmark")
                        .foregroundColor((post.bookmarkedByMe ?? false) ? t.amber : t.textDim)
                }
                .buttonStyle(.plain)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(t.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .confirmationDialog(L("Post options"), isPresented: $showAuthorMenu) {
            Button(L("Hide this post"), role: .destructive) { onHide() }
            Button(L("Cancel"), role: .cancel) {}
        }
    }

    private var postImages: some View {
        let urls = (post.images ?? []).compactMap { URL(string: $0.url) }
        return Group {
            if urls.count == 1, let url = urls.first {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Rectangle().fill(themeManager.theme.surfaceHigh)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 240)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(Array(urls.enumerated()), id: \.offset) { _, url in
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Rectangle().fill(themeManager.theme.surfaceHigh)
                        }
                        .frame(height: 110)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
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

// MARK: - Photo picker

/// PHPicker wrapper returning JPEG data (max 9 photos, like the server limit).
struct PhotoPicker: UIViewControllerRepresentable {
    @Binding var images: [Data]
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.filter = .images
        config.selectionLimit = 9
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPicker
        init(_ parent: PhotoPicker) { self.parent = parent }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.dismiss()
            guard !results.isEmpty else { return }
            let group = DispatchGroup()
            var loaded: [Data] = []
            for result in results {
                group.enter()
                // Load as UIImage and re-encode as JPEG so the upload is
                // always image/jpeg regardless of the library format (HEIC…).
                result.itemProvider.loadObject(ofClass: UIImage.self) { object, _ in
                    if let image = object as? UIImage,
                       let data = image.jpegData(compressionQuality: 0.85) {
                        loaded.append(data)
                    }
                    group.leave()
                }
            }
            group.notify(queue: .main) {
                self.parent.images = Array(loaded.prefix(9))
            }
        }
    }
}
