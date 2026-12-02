import SwiftUI

/// Safety center. Mirrors Android `SafetyScreen.kt` (ModerationApi):
/// notices, penalties, appeals, mutes, report/block flows, and the
/// signed-out appeal flow.
struct SafetyView: View {
    @StateObject private var viewModel = SafetyViewModel()
    @State private var showingReport = false
    @State private var showingAppeal = false
    @State private var showingSignedOutAppeal = false
    @State private var appealText = ""
    @State private var reportTargetId = ""
    @State private var reportReason = ""
    @State private var reportDetails = ""

    var body: some View {
        let theme = ThemeManager.shared.theme
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    statusCard(theme: theme)
                    noticesCard(theme: theme)
                    mutesCard(theme: theme)
                    actionsCard(theme: theme)
                    if let message = viewModel.message {
                        Text(message).font(.caption).foregroundColor(theme.success)
                    }
                    if let error = viewModel.error {
                        Text(error).font(.caption).foregroundColor(theme.error)
                    }
                }
                .padding(14)
            }
            .background(theme.bg)
            .navigationTitle(L("Safety center"))
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
            .sheet(isPresented: $showingReport) {
                reportSheet(theme: theme)
            }
            .sheet(isPresented: $showingAppeal) {
                appealSheet(theme: theme)
            }
            .sheet(isPresented: $showingSignedOutAppeal) {
                signedOutAppealSheet(theme: theme)
            }
        }
    }

    // MARK: - Cards

    private func statusCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Your account status")).font(.headline).foregroundColor(theme.text)
            if viewModel.isLoadingStatus {
                ProgressView()
            } else if let status = viewModel.statusText {
                Text(status).font(.subheadline).foregroundColor(theme.text)
            } else {
                Text(L("No penalties on your account.")).font(.subheadline).foregroundColor(theme.success)
            }
            Text(L("If you were penalised by mistake, you can appeal below."))
                .font(.caption).foregroundColor(theme.textDim)
            Button(L("Submit an appeal")) { showingAppeal = true }
                .font(.subheadline).bold()
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(theme.primary).foregroundColor(.white).clipShape(Capsule())
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func noticesCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L("Notices")).font(.headline).foregroundColor(theme.text)
                Spacer()
                if !viewModel.notices.isEmpty {
                    Button(L("Mark all read")) { Task { await viewModel.markNoticesRead() } }
                        .font(.caption).foregroundColor(theme.primary)
                }
            }
            if viewModel.notices.isEmpty {
                Text(L("No safety notices.")).font(.caption).foregroundColor(theme.textDim)
            } else {
                ForEach(viewModel.notices, id: \.id) { notice in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(notice.title ?? L("Safety notice")).font(.subheadline).bold().foregroundColor(theme.text)
                        if let body = notice.body {
                            Text(body).font(.caption).foregroundColor(theme.textDim)
                        }
                    }
                    .padding(.vertical, 4)
                    Divider().background(theme.surfaceHigh)
                }
            }
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func mutesCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Muted users")).font(.headline).foregroundColor(theme.text)
            if viewModel.mutedUsers.isEmpty {
                Text(L("You haven't muted anyone. Muted users can't send you messages in rooms you host."))
                    .font(.caption).foregroundColor(theme.textDim)
            } else {
                ForEach(viewModel.mutedUsers, id: \.id) { user in
                    HStack {
                        ChatAvatar(user: user, size: 36, theme: theme)
                        Text(user.profile?.displayName ?? user.username)
                            .font(.subheadline).foregroundColor(theme.text)
                        Spacer()
                        Button(L("Unmute")) { Task { await viewModel.unmute(user) } }
                            .font(.caption).foregroundColor(theme.primary)
                    }
                }
            }
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    private func actionsCard(theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Report & block")).font(.headline).foregroundColor(theme.text)
            Button(L("Report a user or content")) { showingReport = true }
                .font(.subheadline).foregroundColor(theme.primary)
            NavigationLink(destination: BlockedView()) {
                Label(L("Blocked users"), systemImage: "nosign").font(.subheadline)
            }
            Button(L("Appeal while signed out")) { showingSignedOutAppeal = true }
                .font(.subheadline).foregroundColor(theme.primary)
            Text(L("If you can't sign in, you can still submit an appeal with your email."))
                .font(.caption).foregroundColor(theme.textDim)
        }
        .padding(14)
        .background(theme.surface)
        .cornerRadius(16)
    }

    // MARK: - Sheets

    private func reportSheet(theme: Theme) -> some View {
        NavigationStack {
            Form {
                Section(L("What do you want to report?")) {
                    TextField(L("User ID, message ID or post ID"), text: $reportTargetId)
                    TextField(L("Reason (3–100 characters)"), text: $reportReason)
                    TextField(L("Details (optional)"), text: $reportDetails, axis: .vertical)
                        .lineLimit(3...6)
                }
                Section {
                    Button(L("Submit report")) {
                        Task {
                            await viewModel.report(targetId: reportTargetId, reason: reportReason, details: reportDetails)
                            showingReport = false
                        }
                    }
                    .disabled(reportTargetId.trimmingCharacters(in: .whitespaces).isEmpty || reportReason.count < 3)
                }
                Section {
                    Text(L("Reports are reviewed by moderators. False reports may lead to penalties on your own account."))
                        .font(.caption).foregroundColor(theme.textDim)
                }
            }
            .navigationTitle(L("Report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Cancel")) { showingReport = false } } }
        }
    }

    private func appealSheet(theme: Theme) -> some View {
        NavigationStack {
            Form {
                Section(L("Appeal a penalty")) {
                    TextField(L("Tell us why the penalty was a mistake…"), text: $appealText, axis: .vertical)
                        .lineLimit(4...10)
                }
                Section {
                    Button(L("Submit appeal")) {
                        Task {
                            await viewModel.appeal(text: appealText)
                            showingAppeal = false
                        }
                    }
                    .disabled(appealText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle(L("Appeal"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Cancel")) { showingAppeal = false } } }
        }
    }

    private func signedOutAppealSheet(theme: Theme) -> some View {
        NavigationStack {
            Form {
                Section(L("Appeal while signed out")) {
                    TextField(L("Your email"), text: $viewModel.signedOutEmail)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                    SecureField(L("Your password"), text: $viewModel.signedOutPassword)
                    TextField(L("What happened?"), text: $viewModel.signedOutText, axis: .vertical)
                        .lineLimit(4...10)
                }
                Section {
                    Button(L("Submit appeal")) {
                        Task {
                            await viewModel.signedOutAppeal()
                            showingSignedOutAppeal = false
                        }
                    }
                    .disabled(viewModel.signedOutText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Section {
                    Text(L("Only use this if you cannot sign in. Your email and password are sent to the moderation team for this appeal only."))
                        .font(.caption).foregroundColor(theme.textDim)
                }
            }
            .navigationTitle(L("Signed-out appeal"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button(L("Cancel")) { showingSignedOutAppeal = false } } }
        }
    }
}

@MainActor
final class SafetyViewModel: ObservableObject {
    @Published var statusText: String?
    @Published var isLoadingStatus = false
    @Published var notices: [SafetyNotice] = []
    @Published var mutedUsers: [User] = []
    @Published var message: String?
    @Published var error: String?
    @Published var signedOutEmail = ""
    @Published var signedOutPassword = ""
    @Published var signedOutText = ""

    func load() async {
        isLoadingStatus = true
        do {
            async let status: ModerationStatusResponse = try APIClient.shared.request(.get, "moderation/status")
            async let noticesResponse: SafetyNoticesResponse = try APIClient.shared.request(.get, "moderation/notices")
            async let mutes: MutedUsersResponse = try APIClient.shared.request(.get, "moderation/mutes")
            let (loadedStatus, loadedNotices, loadedMutes) = try await (status, noticesResponse, mutes)
            statusText = loadedStatus.summary
            notices = loadedNotices.results ?? []
            mutedUsers = loadedMutes.results ?? []
        } catch {
            self.error = error.localizedDescription
        }
        isLoadingStatus = false
    }

    func markNoticesRead() async {
        do {
            try await APIClient.shared.requestVoid(.post, "moderation/notices/read", body: EmptyBody())
            notices = []
        } catch { self.error = error.localizedDescription }
    }

    func unmute(_ user: User) async {
        do {
            try await APIClient.shared.requestVoid(.delete, "moderation/mutes/\(user.id)")
            mutedUsers.removeAll { $0.id == user.id }
        } catch { self.error = error.localizedDescription }
    }

    func report(targetId: String, reason: String, details: String) async {
        struct Body: Encodable {
            let targetType: String
            let targetId: String
            let reason: String
            let details: String?
        }
        do {
            try await APIClient.shared.requestVoid(.post, "reports", body: Body(
                targetType: "USER", targetId: targetId, reason: reason,
                details: details.isEmpty ? nil : details
            ))
            message = L("Report submitted. Thank you.")
        } catch { self.error = error.localizedDescription }
    }

    func appeal(text: String) async {
        struct Body: Encodable { let text: String }
        do {
            try await APIClient.shared.requestVoid(.post, "moderation/appeals", body: Body(text: text))
            message = L("Appeal submitted. The moderation team will review it.")
        } catch { self.error = error.localizedDescription }
    }

    func signedOutAppeal() async {
        struct Body: Encodable {
            let email: String?
            let password: String?
            let text: String
        }
        do {
            try await APIClient.shared.requestVoid(.post, "moderation/appeals/signed-out", body: Body(
                email: signedOutEmail.isEmpty ? nil : signedOutEmail,
                password: signedOutPassword.isEmpty ? nil : signedOutPassword,
                text: signedOutText
            ))
            message = L("Appeal submitted. The moderation team will review it.")
            signedOutEmail = ""
            signedOutPassword = ""
            signedOutText = ""
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Local DTOs

struct ModerationStatusResponse: Decodable {
    let summary: String?
    let penalties: [ModerationPenalty]?
}

struct ModerationPenalty: Decodable {
    let kind: String?
    let reason: String?
    let endsAt: String?
}

struct SafetyNoticesResponse: Decodable {
    let results: [SafetyNotice]?
}

struct SafetyNotice: Decodable, Identifiable {
    let id: String
    let title: String?
    let body: String?
    let createdAt: String?
}

struct MutedUsersResponse: Decodable {
    let results: [User]?
}
