import SwiftUI

// MARK: - View model
//
// Requests use the shared `FriendRequest` model (Models/LearnModels.swift):
// the requester is exposed under both `user` and `requester`, whichever the
// server sends.

@MainActor
final class FriendRequestsViewModel: ObservableObject {
    @Published var incoming: [FriendRequest] = []
    @Published var outgoing: [FriendRequest] = []
    @Published var friends: [DiscoveryPartner] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var notice: String?
    @Published var friendToRemove: DiscoveryPartner?

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let incomingResponse: FlexibleList<FriendRequest> = APIClient.shared.request(.get, "friends/requests/incoming")
            async let outgoingResponse: FlexibleList<FriendRequest> = APIClient.shared.request(.get, "friends/requests/outgoing")
            async let friendsResponse: FlexibleList<DiscoveryPartner> = APIClient.shared.request(.get, "friends")
            let (i, o, f) = try await (incomingResponse, outgoingResponse, friendsResponse)
            incoming = i.results
            outgoing = o.results
            friends = f.results
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func accept(_ request: FriendRequest) async {
        await act(request, path: "friends/requests/\(request.id)/accept", success: L("Friend request accepted."))
    }

    func decline(_ request: FriendRequest) async {
        await act(request, path: "friends/requests/\(request.id)/decline", success: L("Friend request declined."))
    }

    func cancel(_ request: FriendRequest) async {
        do {
            try await APIClient.shared.requestVoid(.delete, "friends/requests/\(request.id)")
            outgoing.removeAll { $0.id == request.id }
            notice = L("Friend request cancelled.")
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    private func act(_ request: FriendRequest, path: String, success: String) async {
        do {
            try await APIClient.shared.requestVoid(.post, path)
            incoming.removeAll { $0.id == request.id }
            notice = success
            await load()
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func removeFriend(_ friend: DiscoveryPartner) async {
        do {
            try await APIClient.shared.requestVoid(.delete, "friends/\(friend.id)")
            friends.removeAll { $0.id == friend.id }
            notice = L("Friend removed.")
        } catch {
            errorMessage = userFacingError(error)
        }
    }
}

// MARK: - View

/// Friend requests (send/accept/decline/cancel) + friends list with
/// unfriend confirmation. Mirrors Android FriendRequestsScreen.
struct FriendRequestsView: View {
    @StateObject private var vm = FriendRequestsViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var selectedPartner: DiscoveryPartner?

    var body: some View {
        let t = themeManager.theme
        List {
            if let notice = vm.notice {
                Text(notice)
                    .font(.system(size: 13))
                    .foregroundColor(t.success)
            }
            if let error = vm.errorMessage {
                Text(error)
                    .font(.system(size: 13))
                    .foregroundColor(t.error)
            }

            Section(L("Incoming requests")) {
                if vm.incoming.isEmpty {
                    Text(L("No incoming friend requests."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                }
                ForEach(vm.incoming) { request in
                    requestRow(request, isIncoming: true)
                }
            }

            Section(L("Sent requests")) {
                if vm.outgoing.isEmpty {
                    Text(L("No sent requests waiting for a reply."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                }
                ForEach(vm.outgoing) { request in
                    requestRow(request, isIncoming: false)
                }
            }

            Section(L("Friends")) {
                if vm.friends.isEmpty {
                    Text(L("No friends yet. Send a friend request from someone's profile."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                }
                ForEach(vm.friends) { friend in
                    HStack(spacing: 12) {
                        AvatarImageView(photoUrl: friend.photoUrl, displayName: friend.displayName, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(friend.displayName ?? friend.username ?? L("User"))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(t.text)
                            if let country = friend.country {
                                Text("\(flagEmoji(countryCode: country)) \(country)")
                                    .font(.system(size: 12))
                                    .foregroundColor(t.textDim)
                            }
                        }
                        Spacer()
                        Button(action: {
                            selectedPartner = friend
                        }) {
                            Image(systemName: "message")
                                .foregroundColor(t.primary)
                        }
                        .buttonStyle(.plain)
                        Button(L("Remove"), role: .destructive) {
                            vm.friendToRemove = friend
                        }
                        .font(.system(size: 13, weight: .semibold))
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Friends"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.load() }
        .refreshable { await vm.load() }
        .alert(
            L("Remove friend?"),
            isPresented: Binding(
                get: { vm.friendToRemove != nil },
                set: { if !$0 { vm.friendToRemove = nil } }
            )
        ) {
            Button(L("Remove"), role: .destructive) {
                if let friend = vm.friendToRemove {
                    Task { await vm.removeFriend(friend) }
                }
                vm.friendToRemove = nil
            }
            Button(L("Cancel"), role: .cancel) { vm.friendToRemove = nil }
        } message: {
            if let friend = vm.friendToRemove {
                Text(L("Remove \(friend.displayName ?? friend.username ?? "") from your friends?"))
            }
        }
        .navigationDestination(item: $selectedPartner) { partner in
            ChatWithUserView(userId: partner.id)
        }
    }

    private func requestRow(_ request: FriendRequest, isIncoming: Bool) -> some View {
        let t = themeManager.theme
        let partner = request.user ?? request.requester
        return HStack(spacing: 12) {
            AvatarImageView(photoUrl: partner?.photoUrl, displayName: partner?.displayName, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(partner?.displayName ?? partner?.username ?? L("User"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(t.text)
                if let created = request.createdAt {
                    Text(relativeDate(created))
                        .font(.system(size: 12))
                        .foregroundColor(t.textDim)
                }
            }
            Spacer()
            if isIncoming {
                Button(L("Accept")) { Task { await vm.accept(request) } }
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(t.primary)
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                Button(L("Decline")) { Task { await vm.decline(request) } }
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(t.surfaceHigh)
                    .foregroundColor(t.text)
                    .clipShape(Capsule())
            } else {
                Button(L("Cancel")) { Task { await vm.cancel(request) } }
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(t.surfaceHigh)
                    .foregroundColor(t.text)
                    .clipShape(Capsule())
            }
        }
        .padding(.vertical, 4)
        .buttonStyle(.plain)
    }

    private func relativeDate(_ iso: String) -> String {
        let formatter = ISO8601DateFormatter()
        guard let date = formatter.date(from: iso) else { return "" }
        let relative = RelativeDateTimeFormatter()
        relative.unitsStyle = .short
        return relative.localizedString(for: date, relativeTo: Date())
    }
}
