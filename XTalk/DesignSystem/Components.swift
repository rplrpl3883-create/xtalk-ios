import SwiftUI

// MARK: - Shared components
//
// Visual identity preserved from Android: purple/dark backgrounds, gold for
// VIP, rounded cards (16), pills, 56pt fields. System font (San Francisco) only.
// Every component reads colours from `ThemeManager.shared` so a palette or
// dark/light change re-renders the whole app.

// MARK: Buttons

enum XButtonStyle {
    case primary
    case gold
    case ghost
    case danger
}

struct XButton: View {
    let title: String
    var style: XButtonStyle = .primary
    var isEnabled: Bool = true
    var isLoading: Bool = false
    var action: () -> Void

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(foregroundColor)
                }
                Text(title)
                    .font(.system(size: themeManager.scaled(XFontSize.body), weight: .semibold))
                    .foregroundColor(foregroundColor)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(background)
            .cornerRadius(XDimens.cardRadius)
            .overlay(
                RoundedRectangle(cornerRadius: XDimens.cardRadius)
                    .stroke(borderColor, lineWidth: style == .ghost ? 1 : 0)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isLoading)
        .opacity(isEnabled ? 1 : 0.5)
    }

    private var theme: Theme { themeManager.theme }

    private var background: some View {
        Group {
            switch style {
            case .primary:
                theme.primary
            case .gold:
                theme.goldGradient
            case .ghost:
                Color.clear
            case .danger:
                theme.error
            }
        }
    }

    private var foregroundColor: Color {
        switch style {
        case .primary, .danger:
            return .white
        case .gold:
            return Theme.goldTextOnGradient
        case .ghost:
            return theme.primary
        }
    }

    private var borderColor: Color {
        style == .ghost ? theme.primary : .clear
    }
}

// MARK: Card

struct XCard<Content: View>: View {
    var content: Content

    @ObservedObject private var themeManager = ThemeManager.shared

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(XDimens.screenPadding)
            .background(themeManager.theme.surface)
            .cornerRadius(XDimens.cardRadius)
    }
}

// MARK: Text field

struct XTextField: View {
    let placeholder: String
    @Binding var text: String
    var isSecure: Bool = false
    var keyboardType: UIKeyboardType = .default
    var autocapitalization: TextInputAutocapitalization = .never
    var trailing: AnyView? = nil

    @ObservedObject private var themeManager = ThemeManager.shared
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if isSecure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .keyboardType(keyboardType)
            .textInputAutocapitalization(autocapitalization)
            .autocorrectionDisabled(true)
            .font(.system(size: themeManager.scaled(XFontSize.body)))
            .foregroundColor(themeManager.theme.text)
            .focused($isFocused)

            if let trailing {
                trailing
            }
        }
        .padding(.horizontal, XDimens.screenPadding)
        .frame(height: XDimens.fieldHeight)
        .background(themeManager.theme.surfaceHigh)
        .cornerRadius(XDimens.cardRadius)
        .overlay(
            RoundedRectangle(cornerRadius: XDimens.cardRadius)
                .stroke(
                    isFocused ? themeManager.theme.primary : Color.clear,
                    lineWidth: 1.5
                )
        )
    }
}

// MARK: Pill

struct XPill: View {
    let text: String
    var background: Color? = nil
    var foreground: Color? = nil
    var icon: String? = nil

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: themeManager.scaled(XFontSize.small), weight: .bold))
            }
            Text(text)
                .font(.system(size: themeManager.scaled(XFontSize.caption), weight: .bold))
                .lineLimit(1)
        }
        .foregroundColor(foreground ?? themeManager.theme.text)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(background ?? themeManager.theme.surfaceHigh)
        .clipShape(Capsule())
    }
}

// MARK: VIP badge

/// Gold pill with crown, matching Android `VipTag` / `GoldPill`.
/// Text on gold is #3A2200.
struct VIPBadge: View {
    var tier: String? = nil

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "crown.fill")
                .font(.system(size: 10, weight: .bold))
            Text(tier ?? "VIP")
                .font(.system(size: themeManager.scaled(XFontSize.caption), weight: .bold))
                .lineLimit(1)
        }
        .foregroundColor(Theme.goldTextOnGradient)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Theme.goldGradient)
        .clipShape(Capsule())
    }
}

// MARK: Level badge

/// "Lv 12" pill. Android `LevelBadge` forces LTR.
struct LevelBadge: View {
    let level: Int

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        Text("Lv \(level)")
            .font(.system(size: themeManager.scaled(XFontSize.small), weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(themeManager.theme.primary)
            .clipShape(Capsule())
            .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: Avatar
//
// Mirrors Android `XAvatar` (`Brand.kt`): photo, optional frame ring,
// level pill, online dot and flag badge. The whole avatar is a forced-LTR
// island, so the flag/online dot never mirror in RTL.

struct XAvatar: View {
    let photoURL: URL?
    var size: CGFloat = 56
    var level: Int? = nil
    var isOnline: Bool = false
    var countryCode: String? = nil
    /// Optional frame ring colour (bought avatar frame). Nil = no ring.
    var frameColor: Color? = nil
    var frameWidth: CGFloat = 3

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            photo
                .frame(width: size, height: size)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(frameColor ?? Color.clear, lineWidth: frameColor == nil ? 0 : frameWidth)
                )

            if isOnline {
                Circle()
                    .fill(themeManager.theme.online)
                    .frame(width: max(10, size * 0.22), height: max(10, size * 0.22))
                    .overlay(Circle().stroke(themeManager.theme.bg, lineWidth: 2))
                    .offset(x: 1, y: 1)
            }

            if let countryCode, !countryCode.isEmpty {
                Text(flagEmoji(countryCode: countryCode))
                    .font(.system(size: max(12, size * 0.28)))
                    .offset(x: 2, y: size * 0.18)
            }

            if let level {
                LevelBadge(level: level)
                    .offset(y: size * 0.32)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private var photo: some View {
        if let photoURL {
            AsyncImage(url: photoURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure, .empty:
                    placeholder
                @unknown default:
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            themeManager.theme.surfaceHigh
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.45))
                .foregroundColor(themeManager.theme.textDim)
        }
    }
}

// MARK: Loading / error / empty states

struct LoadingView: View {
    var message: String? = nil

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(themeManager.theme.primary)
                .scaleEffect(1.2)
            if let message {
                Text(message)
                    .font(.system(size: themeManager.scaled(XFontSize.body)))
                    .foregroundColor(themeManager.theme.textDim)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ErrorView: View {
    let message: String
    var retry: (() -> Void)? = nil

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 32))
                .foregroundColor(themeManager.theme.error)
            Text(message)
                .font(.system(size: themeManager.scaled(XFontSize.body)))
                .foregroundColor(themeManager.theme.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            if let retry {
                XButton(title: L("Try again"), style: .ghost, action: retry)
                    .frame(width: 160)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    var message: String? = nil

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 36))
                .foregroundColor(themeManager.theme.textDim)
            Text(title)
                .font(.system(size: themeManager.scaled(XFontSize.title), weight: .semibold))
                .foregroundColor(themeManager.theme.text)
            if let message {
                Text(message)
                    .font(.system(size: themeManager.scaled(XFontSize.body)))
                    .foregroundColor(themeManager.theme.textDim)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: Section header / divider

struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: themeManager.scaled(XFontSize.title), weight: .bold))
                .foregroundColor(themeManager.theme.text)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.system(size: themeManager.scaled(XFontSize.body), weight: .semibold))
                    .foregroundColor(themeManager.theme.primary)
            }
        }
    }
}

struct XDivider: View {
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        Rectangle()
            .fill(themeManager.theme.divider)
            .frame(height: 1)
    }
}
