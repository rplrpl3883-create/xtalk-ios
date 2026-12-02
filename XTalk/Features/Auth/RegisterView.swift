import SwiftUI

// MARK: - View model

@MainActor
final class RegisterViewModel: ObservableObject {
    @Published var username = ""
    @Published var displayName = ""
    @Published var dateOfBirth = Calendar.current.date(byAdding: .year, value: -20, to: Date()) ?? Date()
    @Published var email = ""
    @Published var password = ""
    @Published var countryCode = ""
    @Published var showCountryPicker = false
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var registered = false
    @Published var usernameAvailable: Bool?

    private var usernameCheckTask: Task<Void, Never>?

    var age: Int {
        Calendar.current.dateComponents([.year], from: dateOfBirth, to: Date()).year ?? 0
    }

    var usernameValid: Bool {
        let pattern = "^[a-z0-9_]{3,20}$"
        return username.range(of: pattern, options: .regularExpression) != nil
    }

    var passwordValid: Bool {
        guard password.count >= 8, password.count <= 72 else { return false }
        let hasLetter = password.range(of: "[A-Za-z]", options: .regularExpression) != nil
        let hasDigit = password.range(of: "[0-9]", options: .regularExpression) != nil
        return hasLetter && hasDigit
    }

    var canSubmit: Bool {
        usernameValid && !displayName.trimmingCharacters(in: .whitespaces).isEmpty
            && age >= 16 && email.contains("@") && passwordValid && !isLoading
    }

    func checkUsername() {
        usernameCheckTask?.cancel()
        guard usernameValid else {
            usernameAvailable = nil
            return
        }
        let name = username
        usernameCheckTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            do {
                struct Availability: Decodable { var available: Bool }
                let result: Availability = try await APIClient.shared.request(
                    .get, "users/check-username", query: ["username": name]
                )
                if !Task.isCancelled {
                    usernameAvailable = result.available
                }
            } catch {
                // Availability is advisory only; a failed check never blocks
                // registration — the server validates on submit.
                if !Task.isCancelled { usernameAvailable = nil }
            }
        }
    }

    func register() async {
        guard canSubmit else {
            if !usernameValid {
                errorMessage = L("Username must be 3–20 lowercase letters, digits or _.")
            } else if age < 16 {
                errorMessage = L("You must be at least 16 years old to create an account.")
            } else if !passwordValid {
                errorMessage = L("Password must be 8–72 characters with at least one letter and one digit.")
            } else {
                errorMessage = L("Please fill in all fields correctly.")
            }
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        do {
            try await AuthService.shared.register(
                email: email.trimmingCharacters(in: .whitespaces),
                username: username,
                password: password,
                displayName: displayName.trimmingCharacters(in: .whitespaces),
                dateOfBirth: formatter.string(from: dateOfBirth),
                country: countryCode.isEmpty ? nil : countryCode
            )
            KnownAccountsStore.record(email: email.trimmingCharacters(in: .whitespaces))
            registered = true
        } catch {
            errorMessage = userFacingError(error)
        }
    }
}

// MARK: - View

/// Registration: username, display name, date of birth (16+), email,
/// password, optional country. On success it goes to EmailVerificationView.
/// Mirrors Android RegisterScreen.
struct RegisterView: View {
    @StateObject private var vm = RegisterViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        let t = themeManager.theme
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("Create your account"))
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(t.text)
                    Text(L("Pick a username and tell us a little about you."))
                        .font(.system(size: 14))
                        .foregroundColor(t.textDim)
                }
                .padding(.top, 16)

                VStack(alignment: .leading, spacing: 12) {
                    TextField(L("Username"), text: $vm.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: vm.username) { _, new in
                            vm.username = new.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "_" }
                            vm.checkUsername()
                        }
                        .modifier(XTextFieldStyle())
                    Text(L("3–20 lowercase letters, digits or _."))
                        .font(.system(size: 12))
                        .foregroundColor(t.textDim)
                    if let available = vm.usernameAvailable {
                        Text(available ? L("Username is available") : L("Username is taken"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(available ? t.success : t.error)
                    }

                    TextField(L("Display name"), text: $vm.displayName)
                        .modifier(XTextFieldStyle())

                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("Date of birth"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(t.text)
                        DatePicker("", selection: $vm.dateOfBirth, in: ...Date(), displayedComponents: .date)
                            .datePickerStyle(.compact)
                            .labelsHidden()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if vm.age < 16 {
                            Text(L("You must be at least 16 years old."))
                                .font(.system(size: 12))
                                .foregroundColor(t.error)
                        }
                    }

                    TextField(L("Email"), text: $vm.email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .modifier(XTextFieldStyle())

                    SecureField(L("Password"), text: $vm.password)
                        .modifier(XTextFieldStyle())
                    Text(L("8–72 characters, with at least one letter and one digit."))
                        .font(.system(size: 12))
                        .foregroundColor(t.textDim)

                    Button(action: { vm.showCountryPicker = true }) {
                        HStack {
                            Text(vm.countryCode.isEmpty
                                ? L("Country (optional)")
                                : "\(flagEmoji(countryCode: vm.countryCode)) \(Locale.current.localizedString(forRegionCode: vm.countryCode) ?? vm.countryCode)")
                            Spacer()
                            Image(systemName: "chevron.down").font(.system(size: 13))
                        }
                        .font(.system(size: 15))
                        .foregroundColor(vm.countryCode.isEmpty ? t.textDim : t.text)
                        .padding(.horizontal, 14)
                        .frame(height: 52)
                        .background(t.surfaceHigh)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    Text(L("Your country cannot be changed later."))
                        .font(.system(size: 12))
                        .foregroundColor(t.textDim)
                }

                if let error = vm.errorMessage {
                    Text(error)
                        .font(.system(size: 13))
                        .foregroundColor(t.error)
                }

                Button(action: { Task { await vm.register() } }) {
                    HStack {
                        if vm.isLoading { ProgressView().tint(.white) }
                        Text(L("Create account"))
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(t.primary)
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(!vm.canSubmit)

                Text(L("By creating an account you agree to the Terms of Service and Privacy Policy."))
                    .font(.system(size: 12))
                    .foregroundColor(t.textDim)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Create account"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $vm.showCountryPicker) {
            CountryPickerSheet(selectedCode: $vm.countryCode)
        }
        .navigationDestination(isPresented: $vm.registered) {
            EmailVerificationView()
        }
    }
}

// MARK: - Country picker

/// Searchable country list (ISO alpha-2 codes). Used by registration; the
/// same picker is reused wherever a country is needed.
struct CountryPickerSheet: View {
    @Binding var selectedCode: String
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var regions: [Locale.Region] {
        Locale.Region.isoRegions.filter { $0.identifier.count == 2 }
    }

    private var filtered: [Locale.Region] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return regions }
        return regions.filter {
            (Locale.current.localizedString(forRegionCode: $0.identifier) ?? "")
                .lowercased().contains(q) || $0.identifier.lowercased().contains(q)
        }
    }

    var body: some View {
        let t = themeManager.theme
        NavigationStack {
            List(filtered, id: \.identifier) { region in
                Button(action: {
                    selectedCode = region.identifier
                    dismiss()
                }) {
                    HStack {
                        Text(flagEmoji(countryCode: region.identifier))
                        Text(Locale.current.localizedString(forRegionCode: region.identifier) ?? region.identifier)
                            .foregroundColor(t.text)
                        Spacer()
                        if selectedCode == region.identifier {
                            Image(systemName: "checkmark").foregroundColor(t.primary)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: L("Search countries"))
            .navigationTitle(L("Country"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) { dismiss() }
                }
            }
        }
    }
}
