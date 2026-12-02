import SwiftUI

// MARK: - DTOs
//
// The public profile itself is the shared `PublicProfile` model
// (Models/UserModels.swift, GET profiles/{id}). Only the extras bundle
// needs a local DTO.

/// GET profile-extras/{id} — the extras bundle (wishlist, cover, honor).
/// Only the fields this screen shows are decoded.
struct ProfileExtras: Decodable {
    var coverUrl: String?
    var wishlist: [String]?
    var honor: [String]?

    enum CodingKeys: String, CodingKey {
        case coverUrl, cover, wishlist, honor, badges
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        coverUrl = try c.decodeIfPresent(String.self, forKey: .coverUrl)
            ?? c.decodeIfPresent(String.self, forKey: .cover)
        wishlist = try c.decodeIfPresent([String].self, forKey: .wishlist)
        honor = try c.decodeIfPresent([String].self, forKey: .honor)
            ?? c.decodeIfPresent([String].self, forKey: .badges)
    }
}

// MARK: - View model

@MainActor
final class UserProfileViewModel: ObservableObject {
    let userId: String

    @Published var profile: PublicProfile?
    @Published var extras: ProfileExtras?
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var actionMessage: String?
    @Published var showReport = false
    @Published var reportReason = ""
    @Published var reportDetails = ""
    @Published var showBlockConfirm = false
    @Published var showMoments = false

    init(userId: String) {
        self.userId = userId
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            // Loading the profile also records a profile view on the server
            // (feeds the owner's VIP "Visitors" list).
            profile = try await APIClient.shared.request(.get, "profiles/\(userId)")
            extras = try? await APIClient.shared.request(.get, "profile-extras/\(userId)")
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func toggleFollow() async {
        guard var profile else { return }
        do {
            if profile.isFollowing == true {
                try await APIClient.shared.requestVoid(.delete, "users/\(userId)/follow")
                profile.isFollowing = false
                profile.followers = (profile.followers ?? 1) - 1
            } else {
                try await APIClient.shared.requestVoid(.post, "users/\(userId)/follow")
                profile.isFollowing = true
                profile.followers = (profile.followers ?? 0) + 1
            }
            self.profile = profile
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func sendFriendRequest() async {
        struct FriendRequestBody: Encodable { var userId: String }
        do {
            try await APIClient.shared.requestVoid(.post, "friends/requests", body: FriendRequestBody(userId: userId))
            actionMessage = L("Friend request sent.")
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func block() async {
        do {
            try await APIClient.shared.requestVoid(.post, "users/\(userId)/block")
            actionMessage = L("User blocked.")
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func report() async {
        guard reportReason.count >= 3 else {
            errorMessage = L("Please write a reason of at least 3 characters.")
            return
        }
        struct ReportBody: Encodable {
            var targetType: String
            var targetId: String
            var reason: String
            var details: String?
        }
        do {
            try await APIClient.shared.requestVoid(
                .post, "reports",
                body: ReportBody(
                    targetType: "USER", targetId: userId, reason: reportReason,
                    details: reportDetails.isEmpty ? nil : reportDetails
                )
            )
            showReport = false
            actionMessage = L("Thanks — your report was sent for review.")
        } catch {
            errorMessage = userFacingError(error)
        }
    }
}

// MARK: - View

/// Another user's public profile: languages, follow/unfollow, message,
/// friend request, block/report, connections, moments.
/// Mirrors Android UserProfileScreen.
struct UserProfileView: View {
    var userId: String

    @StateObject private var vm: UserProfileViewModel
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var showActions = false

    init(userId: String) {
        self.userId = userId
        _vm = StateObject(wrappedValue: UserProfileViewModel(userId: userId))
    }

    var body: some View {
        let t = themeManager.theme
        ScrollView {
            if vm.isLoading && vm.profile == nil {
                ProgressView(L("Loading profile…"))
                    .padding(.top, 60)
            } else if let error = vm.errorMessage, vm.profile == nil {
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
            } else if let profile = vm.profile {
                VStack(alignment: .leading, spacing: 16) {
                    if let cover = vm.extras?.coverUrl, let url = URL(string: cover) {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Rectangle().fill(t.surfaceHigh)
                        }
                        .frame(height: 140)
                        .clipped()
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 14) {
                            AvatarImageView(photoUrl: profile.photoUrl, displayName: profile.displayName, size: 76)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(profile.displayName ?? profile.username ?? L("User"))
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundColor(t.text)
                                    if let country = profile.country {
                                        Text(flagEmoji(countryCode: country))
                                    }
                                }
                                Text("@\(profile.username ?? "")")
                                    .font(.system(size: 14))
                                    .foregroundColor(t.textDim)
                                if let last = profile.lastActiveAt {
                                    Text(L("Last active \(relativeDate(last))"))
                                        .font(.system(size: 12))
                                        .foregroundColor(t.textDim)
                                }
                            }
                        }

                        if let bio = profile.bio, !bio.isEmpty {
                            Text(bio)
                                .font(.system(size: 15))
                                .foregroundColor(t.text)
                        }

                        if let languages = profile.languages, !languages.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(Array(languages.enumerated()), id: \.offset) { _, lang in
                                        Text("\(lang.language?.name ?? lang.languageCode.uppercased()) · \(lang.type == .NATIVE ? L("Native") : L("Learning"))")
                                            .font(.system(size: 12, weight: .medium))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(t.surfaceHigh)
                                            .foregroundColor(t.text)
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }

                        if let interests = profile.interests, !interests.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(interests.prefix(6), id: \.self) { interest in
                                    Text("#\(interest)")
                                        .font(.system(size: 12))
                                        .foregroundColor(t.accent)
                                }
                            }
                        }

                        // Connections counts.
                        HStack(spacing: 24) {
                            NavigationLink {
                                ConnectionsView(kind: .followers, uid: profile.id)
                            } label: {
                                countColumn(value: profile.followers ?? 0, label: L("Followers"))
                            }
                            NavigationLink {
                                ConnectionsView(kind: .following, uid: profile.id)
                            } label: {
                                countColumn(value: profile.following ?? 0, label: L("Following"))
                            }
                        }

                        if let message = vm.actionMessage {
                            Text(message)
                                .font(.system(size: 13))
                                .foregroundColor(t.success)
                        }
                        if let error = vm.errorMessage {
                            Text(error)
                                .font(.system(size: 13))
                                .foregroundColor(t.error)
                        }

                        if profile.isSelf != true {
                            HStack(spacing: 10) {
                                NavigationLink {
                                    ChatWithUserView(userId: profile.id)
                                } label: {
                                    Label(L("Message"), systemImage: "message")
                                        .font(.system(size: 15, weight: .semibold))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 48)
                                        .background(t.primary)
                                        .foregroundColor(.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                Button(action: { Task { await vm.toggleFollow() } }) {
                                    Text(profile.isFollowing == true ? L("Following") : L("Follow"))
                                        .font(.system(size: 15, weight: .semibold))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 48)
                                        .background(profile.isFollowing == true ? t.surfaceHigh : t.surfaceHigh)
                                        .foregroundColor(t.text)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(t.primary, lineWidth: profile.isFollowing == true ? 0 : 1.5)
                                        )
                                }
                                Button(action: { showActions = true }) {
                                    Image(systemName: "ellipsis")
                                        .frame(width: 48, height: 48)
                                        .background(t.surfaceHigh)
                                        .foregroundColor(t.text)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                            }

                            Button(action: { Task { await vm.sendFriendRequest() } }) {
                                Label(L("Send friend request"), systemImage: "person.badge.plus")
                                    .font(.system(size: 15, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 48)
                                    .background(t.surfaceHigh)
                                    .foregroundColor(t.text)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }

                        NavigationLink {
                            MomentsView(startComposing: true)
                        } label: {
                            HStack {
                                Image(systemName: "plus.circle")
                                Text(L("Post a Moment"))
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 13))
                            }
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(t.text)
                            .padding(14)
                            .background(t.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        if let wishlist = vm.extras?.wishlist, !wishlist.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L("Gift wishlist"))
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(t.text)
                                Text(wishlist.joined(separator: " · "))
                                    .font(.system(size: 14))
                                    .foregroundColor(t.textDim)
                            }
                        }

                        if let honor = vm.extras?.honor, !honor.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L("Honours"))
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(t.text)
                                ForEach(honor, id: \.self) { item in
                                    Label(item, systemImage: "medal")
                                        .font(.system(size: 14))
                                        .foregroundColor(t.textDim)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
            }
        }
        .background(themeManager.theme.bg.ignoresSafeArea())
        .navigationTitle(L("Profile"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.load() }
        .refreshable { await vm.load() }
        .confirmationDialog(L("More actions"), isPresented: $showActions) {
            Button(L("Report user"), role: .destructive) { vm.showReport = true }
            Button(L("Block user"), role: .destructive) { vm.showBlockConfirm = true }
            Button(L("Cancel"), role: .cancel) {}
        }
        .alert(L("Block this user?"), isPresented: $vm.showBlockConfirm) {
            Button(L("Block"), role: .destructive) { Task { await vm.block() } }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("They will not be able to see your profile or message you."))
        }
        .sheet(isPresented: $vm.showReport) {
            reportSheet
        }
    }

    private func countColumn(value: Int, label: String) -> some View {
        let t = themeManager.theme
        return VStack(spacing: 2) {
            Text("\(value)")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(t.text)
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(t.textDim)
        }
    }

    private var reportSheet: some View {
        let t = themeManager.theme
        return NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Report this user"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(t.text)
                TextField(L("Reason (at least 3 characters)"), text: $vm.reportReason)
                    .modifier(XTextFieldStyle())
                TextField(L("Details (optional)"), text: $vm.reportDetails, axis: .vertical)
                    .lineLimit(3...6)
                    .modifier(XTextFieldStyle())
                if let error = vm.errorMessage {
                    Text(error).font(.system(size: 13)).foregroundColor(t.error)
                }
                Button(action: { Task { await vm.report() } }) {
                    Text(L("Send report"))
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(t.primary)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Spacer()
            }
            .padding(20)
            .background(t.bg.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { vm.showReport = false }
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
