import SwiftUI

// MARK: - View model

@MainActor
final class EmailVerificationViewModel: ObservableObject {
    @Published var code = ""
    @Published var isLoading = false
    @Published var isResending = false
    @Published var errorMessage: String?
    @Published var verified = false
    /// Seconds left before the resend button is enabled again
    /// (server enforces a 45 s gap).
    @Published var resendCountdown = 45

    private var countdownTask: Task<Void, Never>?

    func startCountdown() {
        countdownTask?.cancel()
        resendCountdown = 45
        countdownTask = Task {
            while resendCountdown > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { return }
                resendCountdown -= 1
            }
        }
    }

    func verify() async {
        guard code.count == 6 else {
            errorMessage = L("Enter the 6-digit code sent to your email.")
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await AuthService.shared.verifyEmail(code: code)
            verified = true
        } catch {
            errorMessage = userFacingError(error)
        }
    }

    func resend() async {
        guard resendCountdown == 0 else { return }
        isResending = true
        errorMessage = nil
        defer { isResending = false }
        do {
            try await AuthService.shared.resendVerification()
            startCountdown()
        } catch {
            errorMessage = userFacingError(error)
        }
    }
}

// MARK: - View

/// 6-digit email verification code, resend with the server's 45 s gap,
/// and "Skip for now" which continues to language selection.
/// Mirrors Android EmailVerificationScreen.
struct EmailVerificationView: View {
    @StateObject private var vm = EmailVerificationViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var goToLanguageSelection = false

    var body: some View {
        let t = themeManager.theme
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Verify your email"))
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(t.text)
                Text(L("We sent a 6-digit code to your email. It is valid for 10 minutes."))
                    .font(.system(size: 14))
                    .foregroundColor(t.textDim)
            }
            .padding(.top, 24)

            TextField(L("6-digit code"), text: $vm.code)
                .keyboardType(.numberPad)
                .font(.system(size: 24, weight: .bold))
                .multilineTextAlignment(.center)
                .onChange(of: vm.code) { _, new in
                    vm.code = String(new.filter(\.isNumber).prefix(6))
                }
                .modifier(XTextFieldStyle())
                .frame(height: 64)

            if let error = vm.errorMessage {
                Text(error)
                    .font(.system(size: 13))
                    .foregroundColor(t.error)
            }

            Button(action: { Task { await vm.verify() } }) {
                HStack {
                    if vm.isLoading { ProgressView().tint(.white) }
                    Text(L("Verify"))
                        .font(.system(size: 16, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(t.primary)
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .disabled(vm.code.count != 6 || vm.isLoading)

            HStack(spacing: 6) {
                Text(L("Didn't get the code?"))
                    .font(.system(size: 14))
                    .foregroundColor(t.textDim)
                Button(action: { Task { await vm.resend() } }) {
                    if vm.isResending {
                        ProgressView()
                    } else if vm.resendCountdown > 0 {
                        Text(L("Resend in \(vm.resendCountdown)s"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(t.textDim)
                    } else {
                        Text(L("Resend code"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(t.primary)
                    }
                }
                .disabled(vm.resendCountdown > 0 || vm.isResending)
            }
            .frame(maxWidth: .infinity)

            Button(L("Skip for now")) {
                goToLanguageSelection = true
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(t.primary)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)

            Spacer()
        }
        .padding(.horizontal, 20)
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Verify email"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { vm.startCountdown() }
        .onChange(of: vm.verified) { _, verified in
            if verified { goToLanguageSelection = true }
        }
        .navigationDestination(isPresented: $goToLanguageSelection) {
            LanguageSelectionView()
        }
    }
}
