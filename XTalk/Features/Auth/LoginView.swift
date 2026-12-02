import SwiftUI
import GoogleSignIn
import AuthenticationServices

// MARK: - Shared helpers for the feature screens in this module.
//
// These live here (alphabetically first auth file) so the other feature files
// can reuse them without duplicating code. They only depend on the shared
// contracts (APIError, ThemeManager, L).

/// Turns any thrown error — in particular APIError — into an honest,
///
/// user-facing message. Server messages are shown verbatim; nothing is
/// invented.
func userFacingError(_ error: Error) -> String {
    if let api = error as? APIError {
        switch api {
        case .unauthorized:
            return L("Your session expired. Please sign in again.")
        case .forbidden(let message):
            if let message, !message.isEmpty { return message }
            return L("You are not allowed to do that.")
        case .updateRequired(let minVersion, _):
            return L("Please update X Talk to version \(minVersion) or newer to continue.")
        case .tampered:
            return L("This request was rejected by the server.")
        case .notFound:
            return L("That was not found.")
        case .validation(let message):
            return message.isEmpty ? L("Please check the details and try again.") : message
        case .server(let message):
            return message.isEmpty ? L("Something went wrong on the server. Please try again.") : message
        case .network(let underlying):
            return L("Could not reach the server. Check your connection and try again. (\(underlying.localizedDescription))")
        case .decoding:
            return L("The server sent a response we could not understand. Please try again.")
        case .unknown(let code):
            return L("Request failed (HTTP \(code)). Please try again.")
        }
    }
    return error.localizedDescription
}

/// Decodes either a bare JSON array `[T]` or a page object `{ results: [T] }`.
/// Several list endpoints are documented both ways, so the client tolerates both.
/// (Decoding is done from a single `singleValueContainer` — requesting a
/// second, different container from the same Decoder would throw.)
struct FlexibleList<T: Decodable>: Decodable {
    var results: [T]

    init(from decoder: Decoder) throws {
        let single = try decoder.singleValueContainer()
        if let arr = try? single.decode([T].self) {
            results = arr
            return
        }
        struct ResultsBox: Decodable { var results: [T]? }
        if let box = try? single.decode(ResultsBox.self) {
            results = box.results ?? []
            return
        }
        throw DecodingError.typeMismatch(
            [T].self,
            DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected an array or an object with a results array.")
        )
    }
}

/// Avatar image with an initials fallback. Never shows a fake photo.
struct AvatarImageView: View {
    var photoUrl: String?
    var displayName: String?
    var size: CGFloat

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        let t = themeManager.theme
        ZStack {
            Circle().fill(t.surfaceHigh)
            if let urlString = photoUrl, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        initials
                    }
                }
            } else {
                initials
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }

    private var initials: some View {
        let t = themeManager.theme
        let text = (displayName ?? "?").trimmingCharacters(in: .whitespaces)
        return Text(String(text.prefix(1)).uppercased())
            .font(.system(size: size * 0.38, weight: .bold))
            .foregroundColor(t.primary)
    }
}

/// Regional-indicator flag emoji is provided by the design system
/// (`flagEmoji(countryCode:)` in DesignSystem/Flags.swift).

/// A small rounded text field style used across the auth screens.
struct XTextFieldStyle: ViewModifier {
    @ObservedObject private var themeManager = ThemeManager.shared
    func body(content: Content) -> some View {
        let t = themeManager.theme
        content
            .padding(.horizontal, 14)
            .frame(height: 52)
            .background(t.surfaceHigh)
            .foregroundColor(t.text)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Google config
//
// The Google client id comes from the server via AuthService.googleClientID()
// (GET auth/google/config) — never hardcoded, and never fetched here.

private func topViewController() -> UIViewController? {
    UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
        .first { $0.isKeyWindow }?
        .rootViewController
}

// MARK: - Sign in with Apple

/// Coordinator kept alive by the view model while the Apple sheet is up.
final class AppleSignInCoordinator: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    var completion: ((Result<String, Error>) -> Void)?

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        topViewController()?.view.window ?? ASPresentationAnchor()
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = credential.identityToken,
              let token = String(data: tokenData, encoding: .utf8), !token.isEmpty else {
            completion?(.failure(NSError(domain: "XTalk", code: -1, userInfo: [NSLocalizedDescriptionKey: L("Apple did not return an identity token.")])))
            return
        }
        completion?(.success(token))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        completion?(.failure(error))
    }
}

// MARK: - View model

@MainActor
final class LoginViewModel: ObservableObject {
    @Published var email = ""
    @Published var password = ""
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var showCodeLogin = false
    @Published var code = ""
    @Published var codeSent = false
    @Published var isSendingCode = false

    private var appleCoordinator: AppleSignInCoordinator?

    var canSubmit: Bool {
        email.contains("@") && password.count >= 1 && !isLoading
    }

    func login() async {
        guard canSubmit else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await AuthService.shared.login(email: email.trimmingCharacters(in: .whitespaces), password: password)
            KnownAccountsStore.record(email: email.trimmingCharacters(in: .whitespaces))
        } catch {
            // The server message is shown verbatim — including the 15-minute
            // lockout after 5 failed attempts.
            errorMessage = userFacingError(error)
        }
    }

    func sendCode() async {
        guard email.contains("@") else {
            errorMessage = L("Enter your email address first.")
            return
        }
        isSendingCode = true
        errorMessage = nil
        defer { isSendingCode = false }
        do {
            try await AuthService.shared.sendLoginCode(email: email.trimmingCharacters(in: .whitespaces))
            codeSent = true
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func loginWithCode() async {
        guard code.count == 6 else {
            errorMessage = L("Enter the 6-digit code sent to your email.")
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await AuthService.shared.loginWithCode(email: email.trimmingCharacters(in: .whitespaces), code: code)
            KnownAccountsStore.record(email: email.trimmingCharacters(in: .whitespaces))
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func signInWithGoogle() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let clientId = try await AuthService.shared.googleClientID()
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientId)
            guard let presenter = topViewController() else {
                throw APIError.server(L("Could not open Google sign-in."))
            }
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
            guard let idToken = result.user.idToken?.tokenString else {
                throw APIError.server(L("Google did not return an ID token."))
            }
            try await AuthService.shared.googleSignIn(idToken: idToken)
            KnownAccountsStore.record(email: result.user.profile?.email ?? "")
        } catch {
            // The user cancelling the Google sheet is not an error to show.
            if (error as NSError).code == -5 { return }
            errorMessage = userFacingError(error)
        }
    }

    func signInWithApple() {
        errorMessage = nil
        let provider = ASAuthorizationAppleIDProvider()
        let request = provider.createRequest()
        request.requestedScopes = [.fullName, .email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        let coordinator = AppleSignInCoordinator()
        appleCoordinator = coordinator
        coordinator.completion = { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                self.appleCoordinator = nil
                switch result {
                case .success(let token):
                    self.isLoading = true
                    defer { self.isLoading = false }
                    do {
                        try await AuthService.shared.signInWithApple(identityToken: token)
                    } catch {
                        self.errorMessage = userFacingError(error)
                    }
                case .failure(let error as NSError) where error.code == 1001:
                    break // User cancelled the Apple sheet.
                case .failure(let error):
                    self.errorMessage = userFacingError(error)
                }
            }
        }
        controller.delegate = coordinator
        controller.presentationContextProvider = coordinator
        controller.performRequests()
    }
}

// MARK: - View

/// Email/password login, Google, Sign in with Apple, forgot password, and a
/// link to a demo chat. Mirrors Android LoginScreen.
struct LoginView: View {
    var prefilledEmail: String? = nil

    @StateObject private var vm = LoginViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var showForgotPassword = false
    @State private var showRegister = false

    var body: some View {
        let t = themeManager.theme
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("Welcome back"))
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(t.text)
                    Text(L("Sign in to continue learning with people around the world."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                }
                .padding(.top, 24)

                VStack(spacing: 12) {
                    TextField(L("Email"), text: $vm.email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .modifier(XTextFieldStyle())

                    SecureField(L("Password"), text: $vm.password)
                        .modifier(XTextFieldStyle())
                }

                if let error = vm.errorMessage {
                    Text(error)
                        .font(.system(size: 13))
                        .foregroundColor(t.error)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button(action: { Task { await vm.login() } }) {
                    HStack {
                        if vm.isLoading { ProgressView().tint(.white) }
                        Text(L("Sign in"))
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(t.primary)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(!vm.canSubmit)

                HStack {
                    Spacer()
                    Button(L("Forgot password?")) { showForgotPassword = true }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(t.primary)
                    Spacer()
                    Button(L("Email me a login code instead")) { vm.showCodeLogin.toggle() }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(t.primary)
                    Spacer()
                }

                if vm.showCodeLogin {
                    VStack(spacing: 12) {
                        Text(L("We will send a 6-digit code to your email."))
                            .font(.system(size: 13))
                            .foregroundColor(t.textDim)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button(action: { Task { await vm.sendCode() } }) {
                            Text(vm.codeSent ? L("Code sent — send again") : L("Send login code"))
                                .font(.system(size: 15, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(t.surfaceHigh)
                                .foregroundColor(t.text)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .disabled(vm.isSendingCode)
                        if vm.codeSent {
                            TextField(L("6-digit code"), text: $vm.code)
                                .keyboardType(.numberPad)
                                .onChange(of: vm.code) { _, new in
                                    vm.code = String(new.filter(\.isNumber).prefix(6))
                                }
                                .modifier(XTextFieldStyle())
                            Button(action: { Task { await vm.loginWithCode() } }) {
                                Text(L("Sign in with code"))
                                    .font(.system(size: 15, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 48)
                                    .background(t.primary)
                                    .foregroundColor(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .disabled(vm.code.count != 6 || vm.isLoading)
                        }
                    }
                }

                HStack(spacing: 12) {
                    Rectangle().fill(t.textDim.opacity(0.35)).frame(height: 1)
                    Text(L("or continue with"))
                        .font(.system(size: 12))
                        .foregroundColor(t.textDim)
                    Rectangle().fill(t.textDim.opacity(0.35)).frame(height: 1)
                }

                Button(action: { Task { await vm.signInWithGoogle() } }) {
                    HStack(spacing: 10) {
                        Text("G").font(.system(size: 18, weight: .bold)).foregroundColor(.red)
                        Text(L("Continue with Google"))
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(t.surfaceHigh)
                    .foregroundColor(t.text)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(vm.isLoading)

                // A plain button (not SignInWithAppleButton) so the tap runs
                // exactly one authorization flow — the coordinator in the
                // view model. Using the system button as well would fire a
                // second, competing Apple sheet.
                Button(action: { vm.signInWithApple() }) {
                    HStack(spacing: 10) {
                        Image(systemName: "apple.logo")
                            .font(.system(size: 18, weight: .semibold))
                        Text(L("Continue with Apple"))
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(themeManager.isDark ? Color.white : Color.black)
                    .foregroundColor(themeManager.isDark ? .black : .white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(vm.isLoading)

                HStack(spacing: 4) {
                    Text(L("New to X Talk?"))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                    NavigationLink(L("Create an account")) { RegisterView() }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(t.primary)
                }
                .frame(maxWidth: .infinity)

                NavigationLink {
                    DemoChatView(partnerId: "demo-sofia")
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "bubble.left.and.bubble.right")
                        Text(L("Try a demo chat first"))
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundColor(t.accent)
                }

                NavigationLink {
                    AccountPickerView()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "person.2")
                        Text(L("Switch account"))
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundColor(t.textDim)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Sign in"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let prefilledEmail, vm.email.isEmpty { vm.email = prefilledEmail }
        }
        .sheet(isPresented: $showForgotPassword) {
            ForgotPasswordSheet()
        }
    }
}

// MARK: - Forgot password

@MainActor
final class ForgotPasswordViewModel: ObservableObject {
    @Published var email = ""
    @Published var code = ""
    @Published var newPassword = ""
    @Published var step: Int = 1 // 1 = send code, 2 = reset
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var doneMessage: String?

    func sendResetCode() async {
        guard email.contains("@") else {
            errorMessage = L("Enter a valid email address.")
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await AuthService.shared.forgotPassword(email: email.trimmingCharacters(in: .whitespaces))
            step = 2
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func resetPassword() async {
        guard code.count == 6 else {
            errorMessage = L("Enter the 6-digit code sent to your email.")
            return
        }
        guard newPassword.count >= 8 else {
            errorMessage = L("The new password must be at least 8 characters.")
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await AuthService.shared.resetPassword(
                email: email.trimmingCharacters(in: .whitespaces),
                code: code,
                newPassword: newPassword
            )
            doneMessage = L("Your password was reset. You can sign in now.")
        } catch {
            errorMessage = userFacingError(error)
        }
    }
}

struct ForgotPasswordSheet: View {
    @StateObject private var vm = ForgotPasswordViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let t = themeManager.theme
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(L("Reset your password"))
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(t.text)
                Text(L("We will send a 6-digit reset code to your email."))
                    .font(.system(size: 14))
                    .foregroundColor(t.textDim)

                TextField(L("Email"), text: $vm.email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .modifier(XTextFieldStyle())
                    .disabled(vm.step == 2)

                if vm.step == 2 {
                    TextField(L("6-digit code"), text: $vm.code)
                        .keyboardType(.numberPad)
                        .onChange(of: vm.code) { _, new in
                            vm.code = String(new.filter(\.isNumber).prefix(6))
                        }
                        .modifier(XTextFieldStyle())
                    SecureField(L("New password"), text: $vm.newPassword)
                        .modifier(XTextFieldStyle())
                    Text(L("8–72 characters, with at least one letter and one digit."))
                        .font(.system(size: 12))
                        .foregroundColor(t.textDim)
                }

                if let error = vm.errorMessage {
                    Text(error).font(.system(size: 13)).foregroundColor(t.error)
                }
                if let done = vm.doneMessage {
                    Text(done).font(.system(size: 13)).foregroundColor(t.success)
                }

                Button(action: {
                    Task {
                        if vm.step == 1 { await vm.sendResetCode() }
                        else { await vm.resetPassword() }
                    }
                }) {
                    HStack {
                        if vm.isLoading { ProgressView().tint(.white) }
                        Text(vm.step == 1 ? L("Send reset code") : L("Reset password"))
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(t.primary)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(vm.isLoading || (vm.doneMessage != nil))

                if vm.doneMessage != nil {
                    Button(L("Back to sign in")) { dismiss() }
                        .frame(maxWidth: .infinity)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(t.primary)
                }
                Spacer()
            }
            .padding(20)
            .background(t.bg.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { dismiss() }
                }
            }
        }
    }
}
