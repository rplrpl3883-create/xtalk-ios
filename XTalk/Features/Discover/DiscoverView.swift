import SwiftUI

// MARK: - Discovery partner DTO

/// One partner from GET discovery/search, discovery/recommendations, or a
/// follows list. The server shape is not pinned field-by-field by the
/// contract, so decoding is deliberately tolerant: top-level keys first,
/// then the nested `profile` object, then nothing (nil) rather than failing
/// the whole list.
struct DiscoveryPartner: Identifiable, Decodable, Hashable {
    var id: String
    var username: String?
    var displayName: String?
    var photoUrl: String?
    var country: String?
    var bio: String?
    var languages: [PartnerLanguage]?
    var interests: [String]?
    var followers: Int?
    var following: Int?
    var isFollowing: Bool?
    var lastActiveAt: String?
    var isOnline: Bool?
    var dateOfBirth: String?
    var isDemo: Bool = false

    var age: Int? {
        guard let dob = dateOfBirth else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: dob) else { return nil }
        return Calendar.current.dateComponents([.year], from: date, to: Date()).year
    }

    var isOnlineNow: Bool {
        if let online = isOnline { return online }
        guard let last = lastActiveAt else { return false }
        let formatter = ISO8601DateFormatter()
        guard let date = formatter.date(from: last) else { return false }
        return Date().timeIntervalSince(date) < 5 * 60
    }

    enum CodingKeys: String, CodingKey {
        case id, username, displayName, photoUrl, country, bio, languages, interests,
             followers, following, isFollowing, lastActiveAt, isOnline, dateOfBirth,
             profile, userLanguages
    }

    init(id: String, username: String? = nil, displayName: String? = nil, photoUrl: String? = nil,
         country: String? = nil, bio: String? = nil, languages: [PartnerLanguage]? = nil,
         interests: [String]? = nil, isDemo: Bool = false) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.photoUrl = photoUrl
        self.country = country
        self.bio = bio
        self.languages = languages
        self.interests = interests
        self.isDemo = isDemo
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        username = try c.decodeIfPresent(String.self, forKey: .username)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        photoUrl = try c.decodeIfPresent(String.self, forKey: .photoUrl)
        country = try c.decodeIfPresent(String.self, forKey: .country)
        bio = try c.decodeIfPresent(String.self, forKey: .bio)
        interests = try c.decodeIfPresent([String].self, forKey: .interests)
        followers = try c.decodeIfPresent(Int.self, forKey: .followers)
        following = try c.decodeIfPresent(Int.self, forKey: .following)
        isFollowing = try c.decodeIfPresent(Bool.self, forKey: .isFollowing)
        lastActiveAt = try c.decodeIfPresent(String.self, forKey: .lastActiveAt)
        isOnline = try c.decodeIfPresent(Bool.self, forKey: .isOnline)
        dateOfBirth = try c.decodeIfPresent(String.self, forKey: .dateOfBirth)
        languages = try c.decodeIfPresent([PartnerLanguage].self, forKey: .languages)
        if languages == nil {
            // Some shapes return userLanguages [{ languageCode, type, proficiency, language: {...} }].
            if let userLangs = try c.decodeIfPresent([UserLanguage].self, forKey: .userLanguages) {
                languages = userLangs.map {
                    PartnerLanguage(code: $0.languageCode, name: $0.language?.name, type: $0.type?.rawValue, proficiency: $0.proficiency?.rawValue)
                }
            }
        }
        if let profile = try? c.nestedContainer(keyedBy: CodingKeys.self, forKey: .profile) {
            if displayName == nil { displayName = try profile.decodeIfPresent(String.self, forKey: .displayName) }
            if photoUrl == nil { photoUrl = try profile.decodeIfPresent(String.self, forKey: .photoUrl) }
            if country == nil { country = try profile.decodeIfPresent(String.self, forKey: .country) }
            if bio == nil { bio = try profile.decodeIfPresent(String.self, forKey: .bio) }
            if interests == nil { interests = try profile.decodeIfPresent([String].self, forKey: .interests) }
        }
        isDemo = false
    }
}

struct PartnerLanguage: Decodable, Hashable {
    var code: String?
    var name: String?
    var type: String?
    var proficiency: String?

    enum CodingKeys: String, CodingKey { case code, name, type, proficiency, languageCode, language }

    init(code: String? = nil, name: String? = nil, type: String? = nil, proficiency: String? = nil) {
        self.code = code
        self.name = name
        self.type = type
        self.proficiency = proficiency
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = try c.decodeIfPresent(String.self, forKey: .code)
            ?? c.decodeIfPresent(String.self, forKey: .languageCode)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        proficiency = try c.decodeIfPresent(String.self, forKey: .proficiency)
        if name == nil, let nested = try? c.nestedContainer(keyedBy: CodingKeys.self, forKey: .language) {
            name = try nested.decodeIfPresent(String.self, forKey: .name)
            if code == nil { code = try nested.decodeIfPresent(String.self, forKey: .code) }
        }
    }
}

/// Clearly-labelled sample partners, shown ONLY when the server returns no
/// partners at all. They are never mixed in with real results.
enum DemoPartners {
    static let all: [DiscoveryPartner] = [
        DiscoveryPartner(
            id: "demo-sofia", username: "sofia_learns", displayName: "Sofia",
            country: "ES", bio: "Learning English and Arabic. I love music and travel.",
            languages: [PartnerLanguage(code: "es", name: "Spanish", type: "NATIVE", proficiency: "FLUENT"),
                        PartnerLanguage(code: "en", name: "English", type: "LEARNING", proficiency: "INTERMEDIATE")],
            isDemo: true
        ),
        DiscoveryPartner(
            id: "demo-ahmed", username: "ahmed_cairo", displayName: "Ahmed",
            country: "EG", bio: "English learner from Cairo. Let's practise together!",
            languages: [PartnerLanguage(code: "ar", name: "Arabic", type: "NATIVE", proficiency: "FLUENT"),
                        PartnerLanguage(code: "en", name: "English", type: "LEARNING", proficiency: "BEGINNER")],
            isDemo: true
        ),
        DiscoveryPartner(
            id: "demo-yuki", username: "yuki_tokyo", displayName: "Yuki",
            country: "JP", bio: "Teaching Japanese, learning Arabic.",
            languages: [PartnerLanguage(code: "ja", name: "Japanese", type: "NATIVE", proficiency: "FLUENT"),
                        PartnerLanguage(code: "ar", name: "Arabic", type: "LEARNING", proficiency: "INTERMEDIATE")],
            isDemo: true
        ),
    ]
}

// MARK: - View model

@MainActor
final class DiscoverViewModel: ObservableObject {
    enum FilterChip: String, CaseIterable {
        case all = "All"
        case serious = "Serious learners"
        case native = "Native"
        case learning = "Learning"
        case online = "Online now"
    }

    @Published var partners: [DiscoveryPartner] = []
    @Published var recommendations: [DiscoveryPartner] = []
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var errorMessage: String?
    @Published var showDemoFallback = false

    @Published var chip: FilterChip = .all
    @Published var usernameQuery = ""
    @Published var speakCode = ""
    @Published var learnCode = ""
    @Published var countryCode = ""
    @Published var gender = ""
    @Published var minAge: Int = 16
    @Published var maxAge: Int = 99
    @Published var showFilters = false
    @Published var showCountryPicker = false
    @Published var languages: [LanguageItem] = []

    private var page = 1
    private var total = 0
    private var searchTask: Task<Void, Never>?

    var myCountry: String? { AuthService.shared.currentUser?.profile?.country }
    var myLearningCodes: [String] {
        (AuthService.shared.currentUser?.userLanguages ?? [])
            .filter { $0.type == .LEARNING }
            .map { $0.languageCode.lowercased() }
    }

    func loadLanguages() async {
        guard languages.isEmpty else { return }
        languages = (try? await APIClient.shared.request(.get, "languages")) ?? []
    }

    func search(reset: Bool = true) async {
        if reset { page = 1 }
        if page == 1 { isLoading = true } else { isLoadingMore = true }
        errorMessage = nil
        showDemoFallback = false
        defer {
            isLoading = false
            isLoadingMore = false
        }
        do {
            var query: [String: String] = ["page": "\(page)", "limit": "30"]
            if !speakCode.isEmpty { query["speak"] = speakCode.lowercased() }
            if !learnCode.isEmpty { query["learn"] = learnCode.lowercased() }
            if !countryCode.isEmpty { query["country"] = countryCode.uppercased() }
            if !gender.isEmpty { query["gender"] = gender }
            let trimmed = usernameQuery.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { query["username"] = trimmed }
            if chip == .serious { query["tab"] = "match" }
            let response: PageResponse<DiscoveryPartner> = try await APIClient.shared.request(.get, "discovery/search", query: query)
            total = response.total
            let fresh = response.results
            partners = reset ? fresh : partners + fresh
            if page == 1 && partners.isEmpty {
                // Fall back to recommendations before showing demo partners.
                let recs: [DiscoveryPartner] = try await APIClient.shared.request(.get, "discovery/recommendations", query: ["limit": "20"])
                recommendations = recs
                if recs.isEmpty {
                    partners = DemoPartners.all
                    showDemoFallback = true
                } else {
                    partners = recs
                }
            }
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func searchDebounced() {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            await search()
        }
    }

    func loadMore() async {
        guard !isLoadingMore, partners.count < total else { return }
        page += 1
        await search(reset: false)
    }

    /// Client-side filters the server does not expose (age, interests,
    /// online status). Only applied where the partner data carries the field.
    var visiblePartners: [DiscoveryPartner] {
        var list = partners
        switch chip {
        case .native:
            list = list.filter { p in
                p.languages?.contains { $0.type?.uppercased() == "NATIVE" && myLearningCodes.contains($0.code?.lowercased() ?? "") } == true
            }
        case .learning:
            list = list.filter { p in
                p.languages?.contains { $0.type?.uppercased() == "LEARNING" } == true
            }
        case .online:
            list = list.filter { $0.isOnlineNow }
        case .serious, .all:
            break
        }
        if minAge > 16 || maxAge < 99 {
            list = list.filter { p in
                guard let age = p.age else { return true }
                return age >= minAge && age <= maxAge
            }
        }
        return list
    }

    func follow(_ partner: DiscoveryPartner) async {
        do {
            if partner.isFollowing == true {
                try await APIClient.shared.requestVoid(.delete, "users/\(partner.id)/follow")
            } else {
                try await APIClient.shared.requestVoid(.post, "users/\(partner.id)/follow")
            }
            if let index = partners.firstIndex(where: { $0.id == partner.id }) {
                partners[index].isFollowing?.toggle()
                if partners[index].isFollowing == nil { partners[index].isFollowing = true }
            }
        } catch {
            errorMessage = userFacingError(error)
        }
    }
}

// MARK: - View

/// Partner discovery: search + filters, recommendations, partner cards with
/// languages/level/flags, follow buttons, VIP upsell, collapsing filter
/// header. Mirrors Android DiscoverScreen.
struct DiscoverView: View {
    @StateObject private var vm = DiscoverViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var selectedPartner: DiscoveryPartner?

    var body: some View {
        let t = themeManager.theme
        ScrollView {
            VStack(spacing: 0) {
                // Collapsing filter header: the chips scroll away with the list.
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(t.textDim)
                            TextField(L("Search by username"), text: $vm.usernameQuery)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .onChange(of: vm.usernameQuery) { _, _ in vm.searchDebounced() }
                                .onSubmit { Task { await vm.search() } }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(t.surfaceHigh)
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                        Button(action: { vm.showFilters.toggle() }) {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                                .font(.system(size: 20))
                                .foregroundColor(vm.showFilters ? t.primary : t.textDim)
                                .frame(width: 44, height: 44)
                                .background(t.surfaceHigh)
                                .clipShape(Circle())
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(DiscoverViewModel.FilterChip.allCases, id: \.self) { chip in
                                Button(action: {
                                    vm.chip = chip
                                    Task { await vm.search() }
                                }) {
                                    Text(L(chip.rawValue))
                                        .font(.system(size: 13, weight: .semibold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(vm.chip == chip ? t.primary : t.surfaceHigh)
                                        .foregroundColor(vm.chip == chip ? .white : t.text)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }

                    if vm.showFilters {
                        filtersPanel
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 8)

                if vm.isLoading && vm.partners.isEmpty {
                    ProgressView(L("Finding partners…"))
                        .padding(.top, 40)
                } else if let error = vm.errorMessage, vm.partners.isEmpty {
                    VStack(spacing: 12) {
                        Text(error)
                            .font(.system(size: 14))
                            .foregroundColor(t.error)
                            .multilineTextAlignment(.center)
                        Button(L("Retry")) { Task { await vm.search() } }
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(t.primary)
                    }
                    .padding(24)
                } else {
                    if vm.showDemoFallback {
                        demoNotice
                    }
                    LazyVStack(spacing: 12) {
                        ForEach(vm.visiblePartners) { partner in
                            PartnerCardView(partner: partner) {
                                Task { await vm.follow(partner) }
                            } onOpen: {
                                selectedPartner = partner
                            }
                        }
                        if vm.isLoadingMore {
                            ProgressView().padding()
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)

                    if vm.visiblePartners.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "person.2.slash")
                                .font(.system(size: 36))
                                .foregroundColor(t.textDim)
                            Text(L("No partners match these filters."))
                                .font(.system(size: 14))
                                .foregroundColor(t.textDim)
                        }
                        .padding(.top, 32)
                    }
                }

                vipUpsell
            }
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Connect"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await vm.loadLanguages()
            await vm.search()
        }
        .refreshable { await vm.search() }
        .navigationDestination(item: $selectedPartner) { partner in
            UserProfileView(userId: partner.id)
        }
    }

    private var demoNotice: some View {
        let t = themeManager.theme
        return HStack(spacing: 8) {
            Image(systemName: "info.circle").foregroundColor(t.amber)
            Text(L("No real partners found right now — showing clearly-labelled demo partners."))
                .font(.system(size: 13))
                .foregroundColor(t.text)
        }
        .padding(12)
        .background(t.amber.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var vipUpsell: some View {
        let t = themeManager.theme
        return NavigationLink {
            PremiumView()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 22))
                    .foregroundColor(.black)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Go VIP for advanced filters"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Color(red: 0.23, green: 0.13, blue: 0.0))
                    Text(L("Unlimited translations, AI tutor and more."))
                        .font(.system(size: 12))
                        .foregroundColor(Color(red: 0.23, green: 0.13, blue: 0.0).opacity(0.75))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(Color(red: 0.23, green: 0.13, blue: 0.0))
            }
            .padding(14)
            .background(t.goldGradient)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
    }

    private var filtersPanel: some View {
        let t = themeManager.theme
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Picker(L("Speaks"), selection: $vm.speakCode) {
                    Text(L("Any language")).tag("")
                    ForEach(vm.languages) { lang in
                        Text(lang.name ?? lang.code).tag(lang.code)
                    }
                }
                .pickerStyle(.menu)
                Picker(L("Learns"), selection: $vm.learnCode) {
                    Text(L("Any language")).tag("")
                    ForEach(vm.languages) { lang in
                        Text(lang.name ?? lang.code).tag(lang.code)
                    }
                }
                .pickerStyle(.menu)
            }
            HStack(spacing: 10) {
                Button(action: { vm.showCountryPicker = true }) {
                    Text(vm.countryCode.isEmpty ? L("Any country") : "\(flagEmoji(countryCode: vm.countryCode)) \(vm.countryCode)")
                        .font(.system(size: 14))
                }
                .sheet(isPresented: $vm.showCountryPicker) {
                    CountryPickerSheet(selectedCode: $vm.countryCode)
                }
                Picker(L("Gender"), selection: $vm.gender) {
                    Text(L("Any")).tag("")
                    Text(L("Female")).tag("female")
                    Text(L("Male")).tag("male")
                }
                .pickerStyle(.menu)
            }
            HStack(spacing: 8) {
                Text(L("Age"))
                    .font(.system(size: 13))
                    .foregroundColor(t.textDim)
                Stepper("\(vm.minAge)", value: $vm.minAge, in: 16...vm.maxAge)
                Text("–")
                Stepper("\(vm.maxAge == 99 ? "99+" : "\(vm.maxAge)")", value: $vm.maxAge, in: vm.minAge...99)
            }
            .font(.system(size: 14))
            Button(L("Apply filters")) {
                Task { await vm.search() }
            }
            .font(.system(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(t.primary)
            .foregroundColor(.white)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .padding(12)
        .background(t.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - Partner card

struct PartnerCardView: View {
    var partner: DiscoveryPartner
    var onFollow: () -> Void
    var onOpen: () -> Void

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        let t = themeManager.theme
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack(alignment: .bottomTrailing) {
                        AvatarImageView(photoUrl: partner.photoUrl, displayName: partner.displayName, size: 56)
                        if partner.isOnlineNow {
                            Circle()
                                .fill(t.online)
                                .frame(width: 14, height: 14)
                                .overlay(Circle().stroke(t.bg, lineWidth: 2))
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(partner.displayName ?? partner.username ?? L("User"))
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(t.text)
                            if let country = partner.country {
                                Text(flagEmoji(countryCode: country))
                            }
                            if let age = partner.age {
                                Text("\(age)")
                                    .font(.system(size: 13))
                                    .foregroundColor(t.textDim)
                            }
                            if partner.isDemo {
                                Text(L("DEMO"))
                                    .font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(t.amber)
                                    .foregroundColor(.black)
                                    .clipShape(Capsule())
                            }
                        }
                        Text("@\(partner.username ?? "")")
                            .font(.system(size: 13))
                            .foregroundColor(t.textDim)
                    }
                    Spacer()
                    Button(action: onFollow) {
                        Text(partner.isFollowing == true ? L("Following") : L("Follow"))
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(partner.isFollowing == true ? t.surfaceHigh : t.primary)
                            .foregroundColor(partner.isFollowing == true ? t.text : .white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(partner.isDemo)
                }

                if let bio = partner.bio, !bio.isEmpty {
                    Text(bio)
                        .font(.system(size: 14))
                        .foregroundColor(t.text)
                        .lineLimit(2)
                }

                if let languages = partner.languages, !languages.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(languages.enumerated()), id: \.offset) { _, lang in
                                HStack(spacing: 4) {
                                    Text(lang.name ?? lang.code?.uppercased() ?? "")
                                    if let type = lang.type {
                                        Text(type.uppercased() == "NATIVE" ? L("Native") : L("Learning"))
                                            .foregroundColor(t.textDim)
                                    }
                                    if let level = lang.proficiency {
                                        Text("· \(proficiencyShort(level))")
                                            .foregroundColor(t.textDim)
                                    }
                                }
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(t.surfaceHigh)
                                .clipShape(Capsule())
                            }
                        }
                    }
                }

                if let interests = partner.interests, !interests.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(interests.prefix(4), id: \.self) { interest in
                            Text("#\(interest)")
                                .font(.system(size: 12))
                                .foregroundColor(t.accent)
                        }
                    }
                }
            }
            .padding(14)
            .background(t.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func proficiencyShort(_ level: String) -> String {
        switch level.uppercased() {
        case "BEGINNER": return L("Beginner")
        case "INTERMEDIATE": return L("Intermediate")
        case "ADVANCED": return L("Advanced")
        case "FLUENT": return L("Fluent")
        default: return level
        }
    }
}
