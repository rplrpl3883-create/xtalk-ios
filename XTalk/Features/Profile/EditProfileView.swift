import PhotosUI
import SwiftUI

/// Edit profile. Mirrors Android `EditProfileScreen.kt`: edit photo
/// (PHPicker + upload), display name, bio, languages, cover, wishlist;
/// preview → `UserProfileView`; VIP upsell.
struct EditProfileView: View {
    @StateObject private var viewModel = EditProfileViewModel()
    @State private var photoItem: PhotosPickerItem?
    @State private var coverItem: PhotosPickerItem?
    @State private var showingPreview = false
    @State private var showingVipUpsell = false

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            Form {
                Section(L("Photo")) {
                    HStack(spacing: 16) {
                        ChatAvatar(user: viewModel.user, photoUrl: viewModel.photoUrl, name: viewModel.displayName, size: 72, theme: theme)
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label(L("Change photo"), systemImage: "photo")
                        }
                        .onChange(of: photoItem) { item in
                            guard let item else { return }
                            Task { await viewModel.uploadPhoto(item) }
                            photoItem = nil
                        }
                        if viewModel.isUploadingPhoto { ProgressView() }
                    }
                    HStack(spacing: 16) {
                        coverPreview(theme: theme)
                        PhotosPicker(selection: $coverItem, matching: .images) {
                            Label(L("Change cover"), systemImage: "rectangle.on.rectangle")
                        }
                        .onChange(of: coverItem) { item in
                            guard let item else { return }
                            Task { await viewModel.uploadCover(item) }
                            coverItem = nil
                        }
                    }
                }
                Section(L("About")) {
                    TextField(L("Display name"), text: $viewModel.displayName)
                    TextField(L("Bio"), text: $viewModel.bio, axis: .vertical)
                        .lineLimit(3...6)
                    TextField(L("Interests (comma separated, up to 10)"), text: $viewModel.interestsText)
                }
                Section(L("Languages")) {
                    ForEach(viewModel.languages, id: \.languageCode) { language in
                        HStack {
                            Text(DemoData.languageName(language.languageCode))
                            Spacer()
                            Text(language.type).font(.caption).foregroundColor(theme.textDim)
                            Text(language.proficiency).font(.caption).foregroundColor(theme.textDim)
                            Button(role: .destructive) {
                                Task { await viewModel.removeLanguage(language.languageCode) }
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack {
                        Picker(L("Language"), selection: $viewModel.newLanguageCode) {
                            ForEach(viewModel.languageOptions, id: \.self) { code in
                                Text(DemoData.languageName(code)).tag(code)
                            }
                        }
                        Picker(L("Type"), selection: $viewModel.newLanguageType) {
                            Text(L("Native")).tag("NATIVE")
                            Text(L("Learning")).tag("LEARNING")
                        }
                        Button(L("Add")) { Task { await viewModel.addLanguage() } }
                            .disabled(viewModel.newLanguageCode.isEmpty)
                    }
                }
                Section(L("Wishlist")) {
                    TextField(L("What gifts would you like? (comma separated)"), text: $viewModel.wishlistText)
                    Text(L("Shown on your profile so friends know what to send you."))
                        .font(.caption).foregroundColor(theme.textDim)
                }
                Section {
                    Button(L("Save changes")) { Task { await viewModel.save() } }
                        .disabled(viewModel.isSaving)
                    if viewModel.isSaving { ProgressView() }
                    Button(L("Preview my profile")) { showingPreview = true }
                    Button(L("Get VIP for exclusive frames & styles")) { showingVipUpsell = true }
                        .foregroundColor(theme.amber)
                }
                if let message = viewModel.message {
                    Section {
                        Text(message).font(.caption).foregroundColor(viewModel.isError ? theme.error : theme.success)
                    }
                }
            }
            .navigationTitle(L("Edit profile"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.load() }
            .navigationDestination(isPresented: $showingPreview) {
                if let id = AuthService.shared.currentUser?.id {
                    UserProfileView(userId: id)
                }
            }
            .navigationDestination(isPresented: $showingVipUpsell) {
                PremiumView()
            }
        }
    }

    private func coverPreview(theme: Theme) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(theme.surfaceHigh)
                .frame(width: 96, height: 54)
            if let coverUrl = viewModel.coverUrl, let url = URL(string: coverUrl) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image): image.resizable().scaledToFill()
                    default: EmptyView()
                    }
                }
                .frame(width: 96, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                Image(systemName: "photo").foregroundColor(theme.textDim)
            }
        }
    }
}

@MainActor
final class EditProfileViewModel: ObservableObject {
    @Published var user: User?
    @Published var displayName = ""
    @Published var bio = ""
    @Published var interestsText = ""
    @Published var photoUrl: String?
    @Published var coverUrl: String?
    @Published var wishlistText = ""
    @Published var languages: [EditableUserLanguage] = []
    @Published var languageOptions: [String] = []
    @Published var newLanguageCode = "en"
    @Published var newLanguageType = "LEARNING"
    @Published var isSaving = false
    @Published var isUploadingPhoto = false
    @Published var message: String?
    @Published var isError = false

    func load() async {
        do {
            async let me: User = try APIClient.shared.request(.get, "users/me")
            async let myLanguages: [EditableUserLanguage] = try APIClient.shared.request(.get, "users/me/languages")
            async let extras: ProfileExtrasResponse = try APIClient.shared.request(.get, "profile-extras/me")
            async let langs: [LanguageOption] = try APIClient.shared.request(.get, "languages")
            let (loadedUser, loadedLanguages, loadedExtras, loadedOptions) = try await (me, myLanguages, extras, langs)
            user = loadedUser
            displayName = loadedUser.profile?.displayName ?? ""
            bio = loadedUser.profile?.bio ?? ""
            interestsText = (loadedUser.profile?.interests ?? []).joined(separator: ", ")
            photoUrl = loadedUser.profile?.photoUrl
            coverUrl = loadedExtras.coverUrl
            wishlistText = (loadedExtras.wishlist ?? []).joined(separator: ", ")
            languages = loadedLanguages
            languageOptions = loadedOptions.map(\.code)
        } catch {
            message = error.localizedDescription
            isError = true
        }
    }

    func save() async {
        isSaving = true
        isError = false
        message = nil
        do {
            struct Body: Encodable {
                let displayName: String
                let bio: String
                let photoUrl: String?
                let interests: [String]
            }
            let interests = interestsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let updated: User = try await APIClient.shared.request(
                .patch, "profiles/me",
                body: Body(displayName: displayName, bio: bio, photoUrl: photoUrl, interests: Array(interests.prefix(10)))
            )
            user = updated
            struct WishlistBody: Encodable { let wishlist: [String] }
            let wishes = wishlistText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            try await APIClient.shared.requestVoid(.put, "profile-extras/me/wishlist", body: WishlistBody(wishlist: wishes))
            AuthService.shared.currentUser = updated
            message = L("Profile saved")
        } catch {
            message = (error as? APIError)?.localizedDescription ?? error.localizedDescription
            isError = true
        }
        isSaving = false
    }

    func uploadPhoto(_ item: PhotosPickerItem) async {
        isUploadingPhoto = true
        defer { isUploadingPhoto = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { return }
            let uploaded: MediaUploadResponse = try await APIClient.shared.upload("media", data: data, fileName: "avatar.jpg", mimeType: "image/jpeg")
            photoUrl = ChatMedia.fullURL(uploaded.url)
        } catch {
            message = error.localizedDescription
            isError = true
        }
    }

    func uploadCover(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { return }
            let uploaded: MediaUploadResponse = try await APIClient.shared.upload("media", data: data, fileName: "cover.jpg", mimeType: "image/jpeg")
            struct Body: Encodable { let coverUrl: String }
            try await APIClient.shared.requestVoid(.put, "profile-extras/me/cover", body: Body(coverUrl: ChatMedia.fullURL(uploaded.url)))
            coverUrl = ChatMedia.fullURL(uploaded.url)
            message = L("Cover updated")
            isError = false
        } catch {
            message = error.localizedDescription
            isError = true
        }
    }

    func addLanguage() async {
        struct Body: Encodable {
            let code: String
            let type: String
            let proficiency: String
        }
        do {
            let added: EditableUserLanguage = try await APIClient.shared.request(
                .post, "users/me/languages",
                body: Body(code: newLanguageCode, type: newLanguageType, proficiency: "BEGINNER")
            )
            languages.append(added)
        } catch {
            message = error.localizedDescription
            isError = true
        }
    }

    func removeLanguage(_ code: String) async {
        do {
            try await APIClient.shared.requestVoid(.delete, "users/me/languages/\(code)")
            languages.removeAll { $0.languageCode == code }
        } catch {
            message = error.localizedDescription
            isError = true
        }
    }
}

// MARK: - Local DTOs

struct ProfileExtrasResponse: Decodable {
    let coverUrl: String?
    let wishlist: [String]?
}

struct LanguageOption: Decodable {
    let code: String
    let name: String?
    let nativeName: String?
    let isRtl: Bool?
}

/// A language entry on the signed-in user's profile. (The shared `User`
/// model carries these as `userLanguages`; this is the element shape from
/// `GET /users/me/languages`.)
struct EditableUserLanguage: Decodable, Identifiable {
    let languageCode: String
    let type: String
    let proficiency: String
    var id: String { languageCode }
}
