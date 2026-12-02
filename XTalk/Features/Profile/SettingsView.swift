import SwiftUI

/// Settings. Mirrors Android `SettingsScreen.kt`: theme (palette + dark/light
/// + font scale), language, notifications, privacy, blocked users/countries,
/// safety, call history, delete account (two-step confirm), crash log in
/// About, storage page (real cache sizes), activity log (local).
struct SettingsView: View {
    @ObservedObject private var themeManager = ThemeManager.shared
    @StateObject private var viewModel = SettingsViewModel()
    @State private var showingDeleteConfirm = false
    @State private var showingDeleteFinal = false
    @State private var showingAbout = false
    @State private var showingStorage = false
    @State private var showingActivityLog = false
    @State private var showingLanguagePicker = false

    var body: some View {
        let theme = themeManager.theme
        NavigationStack {
            Form {
                Section(L("Appearance")) {
                    Picker(L("Colour palette"), selection: $themeManager.palette) {
                        Text(L("Classic")).tag("classic")
                        Text(L("Purple")).tag("violet")
                        Text(L("Rose")).tag("rose")
                        Text(L("Ocean")).tag("ocean")
                    }
                    Toggle(L("Dark mode"), isOn: $themeManager.isDark)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(L("Text size")): \(Int(themeManager.fontScale * 100))%")
                        Slider(value: $themeManager.fontScale, in: 0.8...1.3, step: 0.05)
                    }
                }
                Section(L("Language")) {
                    Button {
                        showingLanguagePicker = true
                    } label: {
                        HStack {
                            Text(L("App language"))
                            Spacer()
                            Text(viewModel.appLanguageName).foregroundColor(theme.textDim)
                            Image(systemName: "chevron.right").font(.caption).foregroundColor(theme.textDim)
                        }
                    }
                    .buttonStyle(.plain)
                }
                Section(L("Notifications")) {
                    Toggle(L("Messages"), isOn: $viewModel.notifyMessages)
                    Toggle(L("New followers"), isOn: $viewModel.notifyFollowers)
                    Toggle(L("Likes"), isOn: $viewModel.notifyLikes)
                    Toggle(L("Comments"), isOn: $viewModel.notifyComments)
                    Toggle(L("Room invitations"), isOn: $viewModel.notifyRoomInvitations)
                    Toggle(L("Calls"), isOn: $viewModel.notifyCalls)
                    Toggle(L("Account alerts"), isOn: $viewModel.notifyAccount)
                    Button(L("Save notification settings")) { Task { await viewModel.saveNotificationSettings() } }
                    if let message = viewModel.saveMessage {
                        Text(message).font(.caption).foregroundColor(theme.textDim)
                    }
                }
                Section(L("Privacy")) {
                    Toggle(L("Show my country"), isOn: $viewModel.showCountry)
                    Toggle(L("Show follow lists"), isOn: $viewModel.showFollowLists)
                    Toggle(L("Discoverable by others"), isOn: $viewModel.discoverable)
                    Toggle(L("Hide my Moments"), isOn: $viewModel.hideMoments)
                    Toggle(L("Hide profile visitors"), isOn: $viewModel.hideVisitors)
                    Button(L("Save privacy settings")) { Task { await viewModel.savePrivacy() } }
                    NavigationLink(destination: BlockedView()) {
                        Label(L("Blocked users"), systemImage: "nosign")
                    }
                    NavigationLink(destination: BlockedCountriesView()) {
                        Label(L("Blocked countries"), systemImage: "globe")
                    }
                }
                Section(L("Account")) {
                    NavigationLink(destination: SafetyView()) {
                        Label(L("Safety center"), systemImage: "shield")
                    }
                    NavigationLink(destination: CallHistoryView()) {
                        Label(L("Call history"), systemImage: "phone")
                    }
                    NavigationLink(destination: NotificationsView()) {
                        Label(L("Notifications"), systemImage: "bell")
                    }
                    Button(L("Activity log")) { showingActivityLog = true }
                    Button(L("Storage")) { showingStorage = true }
                    Button(L("About")) { showingAbout = true }
                }
                Section {
                    Button(role: .destructive, action: { showingDeleteConfirm = true }) {
                        Label(L("Delete account"), systemImage: "trash")
                    }
                }
            }
            .navigationTitle(L("Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.load() }
            .sheet(isPresented: $showingLanguagePicker) {
                LanguagePickerSheet(selectedTag: viewModel.appLanguageTag) { tag in
                    viewModel.setAppLanguage(tag)
                    showingLanguagePicker = false
                }
            }
            .sheet(isPresented: $showingAbout) { AboutSheet() }
            .sheet(isPresented: $showingStorage) { StorageSheet() }
            .sheet(isPresented: $showingActivityLog) { ActivityLogSheet() }
            .alert(L("Delete your account?"), isPresented: $showingDeleteConfirm) {
                Button(L("Cancel"), role: .cancel) {}
                Button(L("Delete account"), role: .destructive) { showingDeleteFinal = true }
            } message: {
                Text(L("This will permanently delete your account, profile, messages and moments. This cannot be undone."))
            }
            .alert(L("Are you sure?"), isPresented: $showingDeleteFinal) {
                Button(L("Cancel"), role: .cancel) {}
                Button(L("Yes, delete my account"), role: .destructive) {
                    Task { await viewModel.deleteAccount() }
                }
            } message: {
                Text(L("This is the final step. Your account will be deleted right away."))
            }
            .alert(L("Account deleted"), isPresented: Binding(
                get: { viewModel.accountDeleted },
                set: { _ in }
            )) {
                Button(L("OK"), role: .cancel) {
                    AuthService.shared.logout()
                }
            } message: {
                Text(L("Your account has been deleted."))
            }
        }
    }
}

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var notifyMessages = true
    @Published var notifyFollowers = true
    @Published var notifyLikes = true
    @Published var notifyComments = true
    @Published var notifyRoomInvitations = true
    @Published var notifyCalls = true
    @Published var notifyAccount = true
    @Published var showCountry = true
    @Published var showFollowLists = true
    @Published var discoverable = true
    @Published var hideMoments = false
    @Published var hideVisitors = false
    @Published var saveMessage: String?
    @Published var accountDeleted = false
    @Published var appLanguageTag: String = UserDefaults.standard.string(forKey: "app_lang") ?? ""

    var appLanguageName: String {
        switch appLanguageTag {
        case "ar": return "العربية"
        case "": return L("System default")
        default: return appLanguageTag.uppercased()
        }
    }

    func load() async {
        do {
            // Notification settings live inside GET users/me (there is no
            // GET users/me/settings endpoint on the server).
            async let me: User = try APIClient.shared.request(.get, "users/me")
            async let privacy: PrivacyResponse = try APIClient.shared.request(.get, "privacy/me")
            let (loadedUser, loadedPrivacy) = try await (me, privacy)
            let settings = loadedUser.settings
            notifyMessages = settings?.notifyMessages ?? true
            notifyFollowers = settings?.notifyFollowers ?? true
            notifyLikes = settings?.notifyLikes ?? true
            notifyComments = settings?.notifyComments ?? true
            notifyRoomInvitations = settings?.notifyRoomInvitations ?? true
            notifyCalls = settings?.notifyCalls ?? true
            notifyAccount = settings?.notifyAccount ?? true
            showCountry = loadedPrivacy.showCountry ?? true
            showFollowLists = loadedPrivacy.showFollowLists ?? true
            discoverable = loadedPrivacy.discoverable ?? true
            hideMoments = loadedPrivacy.hideMoments ?? false
            hideVisitors = loadedPrivacy.hideVisitors ?? false
        } catch {
            // Settings are best-effort; defaults stay in place on failure.
            saveMessage = error.localizedDescription
        }
    }

    func saveNotificationSettings() async {
        struct Body: Encodable {
            let notifyMessages: Bool
            let notifyFollowers: Bool
            let notifyLikes: Bool
            let notifyComments: Bool
            let notifyRoomInvitations: Bool
            let notifyCalls: Bool
            let notifyAccount: Bool
        }
        do {
            try await APIClient.shared.requestVoid(.patch, "users/me/settings", body: Body(
                notifyMessages: notifyMessages, notifyFollowers: notifyFollowers,
                notifyLikes: notifyLikes, notifyComments: notifyComments,
                notifyRoomInvitations: notifyRoomInvitations, notifyCalls: notifyCalls,
                notifyAccount: notifyAccount
            ))
            saveMessage = L("Notification settings saved")
        } catch {
            saveMessage = error.localizedDescription
        }
    }

    func savePrivacy() async {
        struct Body: Encodable {
            let showCountry: Bool
            let showFollowLists: Bool
            let discoverable: Bool
            let hideMoments: Bool
            let hideVisitors: Bool
        }
        do {
            try await APIClient.shared.requestVoid(.patch, "privacy/me", body: Body(
                showCountry: showCountry, showFollowLists: showFollowLists,
                discoverable: discoverable, hideMoments: hideMoments, hideVisitors: hideVisitors
            ))
            saveMessage = L("Privacy settings saved")
        } catch {
            saveMessage = error.localizedDescription
        }
    }

    func setAppLanguage(_ tag: String) {
        appLanguageTag = tag
        UserDefaults.standard.set(tag, forKey: "app_lang")
        saveMessage = tag.isEmpty
            ? L("Language set to system default. Restart the app to apply it.")
            : L("Language saved. Restart the app to apply it.")
    }

    func deleteAccount() async {
        do {
            try await APIClient.shared.requestVoid(.delete, "users/me")
            accountDeleted = true
        } catch {
            saveMessage = error.localizedDescription
        }
    }
}

// MARK: - Local DTOs

struct PrivacyResponse: Decodable {
    let showCountry: Bool?
    let showFollowLists: Bool?
    let discoverable: Bool?
    let hideMoments: Bool?
    let hideVisitors: Bool?
    let vip: Bool?
}

// MARK: - Language picker

private struct LanguagePickerSheet: View {
    let selectedTag: String
    let onSelect: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private let options: [(tag: String, name: String)] = [
        ("", "System default"),
        ("en", "English"),
        ("ar", "العربية"),
        ("es", "Español"),
        ("fr", "Français"),
        ("de", "Deutsch"),
        ("it", "Italiano"),
        ("pt", "Português"),
        ("ru", "Русский"),
        ("ja", "日本語"),
        ("ko", "한국어"),
        ("zh", "中文"),
        ("tr", "Türkçe"),
        ("hi", "हिन्दी"),
    ]

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            List(options, id: \.tag) { option in
                Button {
                    onSelect(option.tag)
                } label: {
                    HStack {
                        Text(option.name).foregroundColor(theme.text)
                        Spacer()
                        if option.tag == selectedTag {
                            Image(systemName: "checkmark").foregroundColor(theme.primary)
                        }
                    }
                }
            }
            .navigationTitle(L("App language"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Done")) { dismiss() } } }
            Text(L("Only English and Arabic are fully translated. Other languages fall back to English text."))
                .font(.caption).foregroundColor(theme.textDim)
                .padding(.horizontal, 16).padding(.bottom, 16)
        }
    }
}

// MARK: - About (with crash log)

private struct AboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var crashLog: String?

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("X Talk").font(.title).bold().foregroundColor(theme.text)
                    Text("\(L("Version")) 1.3.2 (160)").font(.subheadline).foregroundColor(theme.textDim)
                    Text(L("Connect. Learn. Belong.")).font(.subheadline).foregroundColor(theme.text)
                    Divider()
                    Text(L("Crash log")).font(.headline).foregroundColor(theme.text)
                    if let crashLog {
                        Text(crashLog)
                            .font(.caption).foregroundColor(theme.textDim)
                            .padding(10).background(theme.surfaceHigh).cornerRadius(10)
                        ShareLink(item: crashLog) {
                            Label(L("Share crash report"), systemImage: "square.and.arrow.up")
                        }
                    } else {
                        Text(L("No crash recorded.")).font(.caption).foregroundColor(theme.textDim)
                    }
                    Link(L("Privacy policy"), destination: URL(string: "https://xtalk-production.up.railway.app/api/v1/legal/privacy")!)
                    Link(L("Terms of service"), destination: URL(string: "https://xtalk-production.up.railway.app/api/v1/legal/terms")!)
                }
                .padding(20)
            }
            .background(theme.bg)
            .navigationTitle(L("About"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Done")) { dismiss() } } }
            .task { crashLog = SettingsViewModel.readCrashLog() }
        }
    }
}

// MARK: - Storage (real cache sizes)

private struct StorageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var cacheSize: String = "…"
    @State private var documentsSize: String = "…"

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            List {
                HStack {
                    Text(L("Image cache")).foregroundColor(theme.text)
                    Spacer()
                    Text(cacheSize).foregroundColor(theme.textDim)
                }
                HStack {
                    Text(L("Documents & data")).foregroundColor(theme.text)
                    Spacer()
                    Text(documentsSize).foregroundColor(theme.textDim)
                }
                Button(L("Clear image cache")) {
                    clearCaches()
                }
                .foregroundColor(theme.error)
            }
            .navigationTitle(L("Storage"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Done")) { dismiss() } } }
            .task {
                cacheSize = SettingsViewModel.directorySizeString(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first)
                documentsSize = SettingsViewModel.directorySizeString(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first)
            }
        }
    }

    private func clearCaches() {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let contents = (try? FileManager.default.contentsOfDirectory(at: caches, includingPropertiesForKeys: nil)) ?? []
        for item in contents {
            try? FileManager.default.removeItem(at: item)
        }
        cacheSize = SettingsViewModel.directorySizeString(caches)
    }
}

// MARK: - Activity log (local)

private struct ActivityLogSheet: View {
    @Environment(\.dismiss) private var dismiss

    private var entries: [String] {
        let stored = UserDefaults.standard.stringArray(forKey: "activity_log_v2") ?? []
        return stored.reversed()
    }

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            Group {
                if entries.isEmpty {
                    Text(L("No activity recorded yet."))
                        .font(.subheadline).foregroundColor(theme.textDim)
                        .padding()
                } else {
                    List(entries, id: \.self) { entry in
                        Text(entry).font(.caption).foregroundColor(theme.text)
                    }
                }
            }
            .background(theme.bg)
            .navigationTitle(L("Activity log"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("Done")) { dismiss() }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L("Clear")) {
                        UserDefaults.standard.removeObject(forKey: "activity_log_v2")
                        dismiss()
                    }
                }
            }
        }
    }
}

extension SettingsViewModel {
    /// Reads the last crash file if present (mirrors Android `last_crash.txt`).
    static func readCrashLog() -> String? {
        let urls = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        guard let file = urls.first?.appendingPathComponent("last_crash.txt") else { return nil }
        return try? String(contentsOf: file, encoding: .utf8)
    }

    static func directorySizeString(_ url: URL?) -> String {
        guard let url else { return "—" }
        let size = directorySize(url)
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    static func directorySize(_ url: URL) -> UInt64 {
        var total: UInt64 = 0
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey], options: [], errorHandler: nil)
        while let file = enumerator?.nextObject() as? URL {
            if let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += UInt64(size)
            }
        }
        return total
    }
}

// MARK: - Blocked countries

struct BlockedCountriesView: View {
    @State private var countries: [String] = []
    @State private var isLoading = false
    @State private var error: String?
    @State private var showingPicker = false
    @State private var pickedCountry = "EG"

    private let countryOptions: [(code: String, name: String)] = [
        ("EG", "Egypt"), ("SA", "Saudi Arabia"), ("AE", "United Arab Emirates"),
        ("US", "United States"), ("GB", "United Kingdom"), ("DE", "Germany"),
        ("FR", "France"), ("ES", "Spain"), ("IT", "Italy"), ("TR", "Türkiye"),
        ("IN", "India"), ("CN", "China"), ("JP", "Japan"), ("KR", "South Korea"),
        ("BR", "Brazil"), ("RU", "Russia"), ("MA", "Morocco"), ("DZ", "Algeria"),
    ]

    var body: some View {
        let theme = ThemeManager.shared.theme
        List {
            if isLoading { ProgressView() }
            if let error { Text(error).font(.caption).foregroundColor(theme.error) }
            ForEach(countries, id: \.self) { code in
                HStack {
                    Text(countryName(for: code)).foregroundColor(theme.text)
                    Spacer()
                    Text(code).font(.caption).foregroundColor(theme.textDim)
                }
            }
            .onDelete { offsets in
                countries.remove(atOffsets: offsets)
                Task { await save() }
            }
            Button(L("Block a country")) { showingPicker = true }
        }
        .navigationTitle(L("Blocked countries"))
        .task { await load() }
        .sheet(isPresented: $showingPicker) {
            NavigationStack {
                Form {
                    Picker(L("Country"), selection: $pickedCountry) {
                        ForEach(countryOptions, id: \.code) { option in
                            Text(option.name).tag(option.code)
                        }
                    }
                    Button(L("Block")) {
                        if !countries.contains(pickedCountry) {
                            countries.append(pickedCountry)
                        }
                        showingPicker = false
                        Task { await save() }
                    }
                }
                .navigationTitle(L("Block a country"))
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private func countryName(for code: String) -> String {
        countryOptions.first { $0.code == code }?.name ?? code
    }

    private func load() async {
        isLoading = true
        do {
            struct Response: Decodable { let countries: [String]? }
            let response: Response = try await APIClient.shared.request(.get, "users/me/blocked-countries")
            countries = response.countries ?? []
        } catch { self.error = error.localizedDescription }
        isLoading = false
    }

    private func save() async {
        struct Body: Encodable { let countries: [String] }
        do {
            try await APIClient.shared.requestVoid(.put, "users/me/blocked-countries", body: Body(countries: countries))
        } catch { self.error = error.localizedDescription }
    }
}
