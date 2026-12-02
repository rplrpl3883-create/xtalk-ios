import SwiftUI

// MARK: - Global overlays
//
// Mirrors the overlays mounted above the Android NavHost in
// `XTalkNavHost` (`LiveMiniBar`, `IncomingCallOverlay`, `GlobalGiftBanner`,
// `EmailGateOverlay`, `UpdateRequiredOverlay`, `LocationGateOverlay`) plus
// the first-run `SafetyNoticePopup` and the one-time `CountryPickerDialog`.
//
// The small `*Store` singletons below are the integration points for the
// agents that own the underlying services: the voice agent drives
// `MiniPlayerStore`, the calls agent drives `IncomingCallStore`, the
// network layer drives `EmailGateStore` / `UpdateGateStore`, and the
// location/profile agent drives `LocationGateStore`. The socket agent
// drives `SocketService.shared.giftBanner` directly (see `GlobalGiftBanner`).

/// Renders every global overlay that is currently active. Place once, above
/// the shell (e.g. `.overlay(GlobalOverlays())` on `HomeShell`).
struct GlobalOverlays: View {
    var body: some View {
        ZStack {
            IncomingCallOverlay()
            GlobalGiftBanner()
            EmailGateOverlay()
            UpdateRequiredOverlay()
            LocationGateOverlay()
        }
    }
}

// MARK: - Mini-player store + LiveMiniBar
//
// Android `FloatingSquare` / `LiveMiniBar`: when the user is in a voice
// room (or live stream) but on another tab, a floating bar shows the room
// title + host + mute/leave; tapping it re-opens the room on the Voice tab.

/// Single source of truth for the floating mini-player (Android
/// `FloatingSquare` / `LiveMiniBar`). A voice room or a live stream writes
/// here when it becomes active; `HomeShell` reads it. Only one session is
/// active at a time: `roomId` for a voice room, `streamId` for a live stream.
final class MiniPlayerStore: ObservableObject {
    static let shared = MiniPlayerStore()

    @Published var isInRoom = false
    /// Voice-room id when a room is active, nil otherwise.
    @Published var roomId: String? = nil
    /// Live-stream id when a stream is active, nil otherwise.
    @Published var streamId: String? = nil
    @Published var roomTitle: String = ""
    @Published var hostName: String = ""
    @Published var hostAvatarURL: URL? = nil
    @Published var isMuted = false
    /// True while the room/stream view itself is on screen (the bar hides then).
    @Published var isRoomVisible = false
    /// False for a live-stream viewer (no mic to mute); true for voice rooms
    /// and for a stream host.
    @Published var showsMuteButton = true

    /// Wired by the active room/stream to its real actions (mic toggle /
    /// leave). Never a no-op while `isInRoom` is true.
    var onToggleMute: () -> Void = {}
    var onLeave: () -> Void = {}

    private init() {}

    /// Clears every field (called when the active session ends).
    func clear() {
        isInRoom = false
        roomId = nil
        streamId = nil
        roomTitle = ""
        hostName = ""
        hostAvatarURL = nil
        isMuted = false
        isRoomVisible = false
        showsMuteButton = true
        onToggleMute = {}
        onLeave = {}
    }

    /// Clears only if this store currently describes the given voice room
    /// (a live stream that took over afterwards is left alone).
    func clearIfRoom(_ id: String) {
        if roomId == id { clear() }
    }

    /// Clears only if this store currently describes the given live stream.
    func clearIfStream(_ id: String) {
        if streamId == id { clear() }
    }
}

/// Floating mini-player for the active voice room. `onOpenRoom` re-opens the
/// room (the shell switches to the Voice tab).
struct LiveMiniBar: View {
    var onOpenRoom: () -> Void

    @ObservedObject private var store = MiniPlayerStore.shared
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        Button(action: onOpenRoom) {
            HStack(spacing: 10) {
                XAvatar(photoURL: store.hostAvatarURL, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.roomTitle)
                        .font(.system(size: themeManager.scaled(XFontSize.body), weight: .semibold))
                        .foregroundColor(themeManager.theme.text)
                        .lineLimit(1)
                    Text(store.hostName)
                        .font(.system(size: themeManager.scaled(XFontSize.caption)))
                        .foregroundColor(themeManager.theme.textDim)
                        .lineLimit(1)
                }
                Spacer()
                if store.showsMuteButton {
                    Button {
                        store.onToggleMute()
                    } label: {
                        Image(systemName: store.isMuted ? "mic.slash.fill" : "mic.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(themeManager.theme.primary)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    store.onLeave()
                } label: {
                    Image(systemName: "phone.down.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(themeManager.theme.error)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(10)
            .background(themeManager.theme.surfaceHigh)
            .cornerRadius(XDimens.cardRadius)
            .shadow(radius: 8)
        }
        .buttonStyle(.plain)
        // Forced-LTR island, like the bottom bar and the voice-room canvas.
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Incoming call

struct IncomingCallInfo: Identifiable, Equatable {
    let id: String // callId
    let callerId: String
    let callerName: String
    let callerAvatarURL: URL?
    let type: CallType
}

/// Driven by the calls agent (FCM/APNs `data.type == "call"` or the call
/// signalling layer). Accept navigates to `CallView`; decline clears the
/// banner and runs `onDecline` (the calls agent wires the reject call).
final class IncomingCallStore: ObservableObject {
    static let shared = IncomingCallStore()

    @Published var incomingCall: IncomingCallInfo? = nil

    var onDecline: (IncomingCallInfo) -> Void = { _ in }

    private init() {}
}

struct IncomingCallOverlay: View {
    @ObservedObject private var store = IncomingCallStore.shared
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        if let call = store.incomingCall {
            VStack {
                HStack(spacing: 12) {
                    XAvatar(photoURL: call.callerAvatarURL, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(call.callerName)
                            .font(.system(size: themeManager.scaled(XFontSize.title), weight: .semibold))
                            .foregroundColor(themeManager.theme.text)
                            .lineLimit(1)
                        Text(call.type == .video ? L("Incoming video call") : L("Incoming voice call"))
                            .font(.system(size: themeManager.scaled(XFontSize.caption)))
                            .foregroundColor(themeManager.theme.textDim)
                    }
                    Spacer()
                    Button {
                        store.onDecline(call)
                        store.incomingCall = nil
                    } label: {
                        Image(systemName: "phone.down.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.white)
                            .frame(width: 48, height: 48)
                            .background(themeManager.theme.error)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    Button {
                        store.incomingCall = nil
                        NavigationRouter.shared.navigate(to: .call(callId: call.id, calleeId: call.callerId, type: call.type))
                    } label: {
                        Image(systemName: "phone.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.white)
                            .frame(width: 48, height: 48)
                            .background(themeManager.theme.success)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(XDimens.screenPadding)
                .background(themeManager.theme.surfaceHigh)
                .cornerRadius(XDimens.cardRadius)
                .shadow(radius: 10)
                .padding(.horizontal, XDimens.screenPadding)
                Spacer()
            }
            .padding(.top, 8)
        }
    }
}

// MARK: - Global gift banner
//
// `GiftBannerEvent` is defined in `Models/ContentModels.swift` (all fields
// optional — the socket payload shape was not pinned in the backend
// contract). The socket agent publishes on
// `SocketService.shared.giftBanner`; this view only renders and clears it.
struct GlobalGiftBanner: View {
    @ObservedObject private var socket = SocketService.shared
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        if let banner = socket.giftBanner {
            VStack {
                HStack(spacing: 10) {
                    Text(banner.giftEmoji ?? "🎁")
                        .font(.system(size: 28))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(banner.senderName ?? L("Someone")) \(L("sent")) \(banner.giftName ?? L("a gift"))")
                            .font(.system(size: themeManager.scaled(XFontSize.body), weight: .semibold))
                            .foregroundColor(themeManager.theme.text)
                            .lineLimit(2)
                        if banner.roomId != nil {
                            Text(L("in a voice room"))
                                .font(.system(size: themeManager.scaled(XFontSize.caption)))
                                .foregroundColor(themeManager.theme.textDim)
                                .lineLimit(1)
                        } else if banner.streamId != nil {
                            Text(L("in a live stream"))
                                .font(.system(size: themeManager.scaled(XFontSize.caption)))
                                .foregroundColor(themeManager.theme.textDim)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Button {
                        SocketService.shared.giftBanner = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(themeManager.theme.textDim)
                    }
                    .buttonStyle(.plain)
                }
                .padding(XDimens.screenPadding)
                .background(themeManager.theme.surfaceHigh)
                .cornerRadius(XDimens.cardRadius)
                .shadow(radius: 10)
                .padding(.horizontal, XDimens.screenPadding)
                Spacer()
            }
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
            .animation(.spring(), value: banner)
        }
    }
}

// MARK: - Email gate
//
// Android: a 403 whose body contains `EMAIL_NOT_VERIFIED` triggers
// `EmailGate.require()`. The network layer sets
// `EmailGateStore.shared.isEmailUnverified = true`; this overlay blocks the
// app until the user verifies (or skips for this session).

final class EmailGateStore: ObservableObject {
    static let shared = EmailGateStore()

    @Published var isEmailUnverified = false

    private init() {}
}

struct EmailGateOverlay: View {
    @ObservedObject private var store = EmailGateStore.shared
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        if store.isEmailUnverified {
            ZStack {
                themeManager.theme.scrim.ignoresSafeArea()
                VStack(spacing: 16) {
                    Image(systemName: "envelope.badge")
                        .font(.system(size: 44))
                        .foregroundColor(themeManager.theme.amber)
                    Text(L("Please verify your email"))
                        .font(.system(size: themeManager.scaled(XFontSize.title), weight: .bold))
                        .foregroundColor(themeManager.theme.text)
                        .multilineTextAlignment(.center)
                    Text(L("Some features are locked until you verify your email address."))
                        .font(.system(size: themeManager.scaled(XFontSize.body)))
                        .foregroundColor(themeManager.theme.textDim)
                        .multilineTextAlignment(.center)
                    XButton(title: L("Verify email"), style: .primary) {
                        store.isEmailUnverified = false
                        NavigationRouter.shared.navigate(to: .verifyEmail)
                    }
                    Button(L("Skip for now")) {
                        store.isEmailUnverified = false
                    }
                    .font(.system(size: themeManager.scaled(XFontSize.body), weight: .semibold))
                    .foregroundColor(themeManager.theme.primary)
                }
                .padding(24)
                .background(themeManager.theme.surface)
                .cornerRadius(XDimens.cardRadius)
                .padding(.horizontal, 32)
            }
        }
    }
}

// MARK: - Forced update
//
// Android: HTTP 426 `UPDATE_REQUIRED` (+ `minVersionCode`, `updateUrl`)
// triggers `UpdateGate.require(message, link)`. On iOS `APIClient` throws
// `APIError.updateRequired(minVersion: Int, url: String?)`; the caller maps
// it to `UpdateGateStore.shared.require(minVersion:url:)`.
// Blocking: there is no dismiss.

struct UpdateInfo: Equatable {
    let minVersion: Int
    let updateUrl: String?
}

final class UpdateGateStore: ObservableObject {
    static let shared = UpdateGateStore()

    @Published var required: UpdateInfo? = nil

    private init() {}

    func require(minVersion: Int, updateUrl: String?) {
        required = UpdateInfo(minVersion: minVersion, updateUrl: updateUrl)
    }
}

struct UpdateRequiredOverlay: View {
    @ObservedObject private var store = UpdateGateStore.shared
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let info = store.required {
            ZStack {
                themeManager.theme.scrim.ignoresSafeArea()
                VStack(spacing: 16) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 44))
                        .foregroundColor(themeManager.theme.primary)
                    Text(L("Update required"))
                        .font(.system(size: themeManager.scaled(XFontSize.title), weight: .bold))
                        .foregroundColor(themeManager.theme.text)
                    Text(L("Please update X Talk to continue."))
                        .font(.system(size: themeManager.scaled(XFontSize.body)))
                        .foregroundColor(themeManager.theme.textDim)
                        .multilineTextAlignment(.center)
                    if info.minVersion > 0 {
                        Text("\(L("Minimum version")): \(info.minVersion)")
                            .font(.system(size: themeManager.scaled(XFontSize.caption)))
                            .foregroundColor(themeManager.theme.textDim)
                    }
                    if let updateUrl = info.updateUrl, let url = URL(string: updateUrl) {
                        XButton(title: L("Update"), style: .gold) {
                            openURL(url)
                        }
                    }
                }
                .padding(24)
                .background(themeManager.theme.surface)
                .cornerRadius(XDimens.cardRadius)
                .padding(.horizontal, 32)
            }
        }
    }
}

// MARK: - Location gate
//
// Android `LocationGateOverlay`: the app needs a country before full use.
// The profile/location agent sets `LocationGateStore.shared.isPresented`.

final class LocationGateStore: ObservableObject {
    static let shared = LocationGateStore()

    @Published var isPresented = false

    private init() {}
}

struct LocationGateOverlay: View {
    @ObservedObject private var store = LocationGateStore.shared
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var showCountryPicker = false

    var body: some View {
        if store.isPresented {
            ZStack {
                themeManager.theme.scrim.ignoresSafeArea()
                VStack(spacing: 16) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 44))
                        .foregroundColor(themeManager.theme.primary)
                    Text(L("Choose your country"))
                        .font(.system(size: themeManager.scaled(XFontSize.title), weight: .bold))
                        .foregroundColor(themeManager.theme.text)
                    Text(L("Pick the country you belong to. You can only do this once and cannot change it later."))
                        .font(.system(size: themeManager.scaled(XFontSize.body)))
                        .foregroundColor(themeManager.theme.textDim)
                        .multilineTextAlignment(.center)
                    XButton(title: L("Choose country"), style: .primary) {
                        showCountryPicker = true
                    }
                    Button(L("Not now")) {
                        store.isPresented = false
                    }
                    .font(.system(size: themeManager.scaled(XFontSize.body), weight: .semibold))
                    .foregroundColor(themeManager.theme.primary)
                }
                .padding(24)
                .background(themeManager.theme.surface)
                .cornerRadius(XDimens.cardRadius)
                .padding(.horizontal, 32)
            }
            .sheet(isPresented: $showCountryPicker) {
                CountryPickerDialog(isPresented: $showCountryPicker)
            }
        }
    }
}

// MARK: - Safety notice (first run)
//
// Shown from `HomeShell` on first run. The full safety text lives in
// Localizable.strings (`safety_notice_body`).

struct SafetyNoticePopup: View {
    @Binding var isPresented: Bool

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "shield.fill")
                .font(.system(size: 44))
                .foregroundColor(themeManager.theme.success)
            Text(L("Stay safe on X Talk"))
                .font(.system(size: themeManager.scaled(XFontSize.title), weight: .bold))
                .foregroundColor(themeManager.theme.text)
                .multilineTextAlignment(.center)
            ScrollView {
                Text(L("safety_notice_body"))
                    .font(.system(size: themeManager.scaled(XFontSize.body)))
                    .foregroundColor(themeManager.theme.textDim)
                    .multilineTextAlignment(.center)
            }
            XButton(title: L("I understand"), style: .primary) {
                isPresented = false
            }
            Button(L("Safety center")) {
                isPresented = false
                NavigationRouter.shared.navigate(to: .safety)
            }
            .font(.system(size: themeManager.scaled(XFontSize.body), weight: .semibold))
            .foregroundColor(themeManager.theme.primary)
        }
        .padding(24)
        .background(themeManager.theme.bg)
    }
}

// MARK: - Country picker (one-time)
//
// Android `CountryPickerDialog`: "Pick the country you belong to. You can
// only do this once and cannot change it later." The chosen code is handed
// to `onCountryPicked`; the profile agent must send it to the server
// (`PATCH profiles/me`, country cannot be changed once set — backend §2.8).
// When `onCountryPicked` is nil, the choice is only stored locally under
// `xtalk_pending_country` for the profile agent to pick up.

struct CountryPickerDialog: View {
    @Binding var isPresented: Bool
    var onCountryPicked: ((String) -> Void)? = nil

    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var searchText = ""

    static let pendingCountryKey = "xtalk_pending_country"

    var body: some View {
        NavigationStack {
            List(filteredCountries, id: \.code) { country in
                Button {
                    onCountryPicked?(country.code)
                    UserDefaults.standard.set(country.code, forKey: Self.pendingCountryKey)
                    isPresented = false
                } label: {
                    HStack(spacing: 12) {
                        Text(flagEmoji(countryCode: country.code))
                            .font(.system(size: 22))
                        Text(country.name)
                            .font(.system(size: themeManager.scaled(XFontSize.body)))
                            .foregroundColor(themeManager.theme.text)
                        Spacer()
                    }
                }
                .listRowBackground(themeManager.theme.surface)
            }
            .listStyle(.plain)
            .background(themeManager.theme.bg)
            .searchable(text: $searchText, prompt: L("Search countries"))
            .navigationTitle(L("Choose your country"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Cancel")) { isPresented = false }
                }
            }
        }
    }

    private var filteredCountries: [CountryOption] {
        guard !searchText.isEmpty else { return Self.countries }
        let query = searchText.lowercased()
        return Self.countries.filter {
            $0.name.lowercased().contains(query) || $0.code.lowercased() == query
        }
    }

    struct CountryOption {
        let code: String
        let name: String
    }

    /// Common countries, ordered with Egypt first (the app's home audience).
    static let countries: [CountryOption] = [
        CountryOption(code: "EG", name: "Egypt"),
        CountryOption(code: "SA", name: "Saudi Arabia"),
        CountryOption(code: "AE", name: "United Arab Emirates"),
        CountryOption(code: "KW", name: "Kuwait"),
        CountryOption(code: "QA", name: "Qatar"),
        CountryOption(code: "BH", name: "Bahrain"),
        CountryOption(code: "OM", name: "Oman"),
        CountryOption(code: "JO", name: "Jordan"),
        CountryOption(code: "LB", name: "Lebanon"),
        CountryOption(code: "IQ", name: "Iraq"),
        CountryOption(code: "SY", name: "Syria"),
        CountryOption(code: "YE", name: "Yemen"),
        CountryOption(code: "MA", name: "Morocco"),
        CountryOption(code: "DZ", name: "Algeria"),
        CountryOption(code: "TN", name: "Tunisia"),
        CountryOption(code: "LY", name: "Libya"),
        CountryOption(code: "SD", name: "Sudan"),
        CountryOption(code: "PS", name: "Palestine"),
        CountryOption(code: "TR", name: "Turkey"),
        CountryOption(code: "IR", name: "Iran"),
        CountryOption(code: "GB", name: "United Kingdom"),
        CountryOption(code: "US", name: "United States"),
        CountryOption(code: "CA", name: "Canada"),
        CountryOption(code: "DE", name: "Germany"),
        CountryOption(code: "FR", name: "France"),
        CountryOption(code: "ES", name: "Spain"),
        CountryOption(code: "IT", name: "Italy"),
        CountryOption(code: "NL", name: "Netherlands"),
        CountryOption(code: "SE", name: "Sweden"),
        CountryOption(code: "NO", name: "Norway"),
        CountryOption(code: "DK", name: "Denmark"),
        CountryOption(code: "FI", name: "Finland"),
        CountryOption(code: "PL", name: "Poland"),
        CountryOption(code: "UA", name: "Ukraine"),
        CountryOption(code: "RU", name: "Russia"),
        CountryOption(code: "GR", name: "Greece"),
        CountryOption(code: "PT", name: "Portugal"),
        CountryOption(code: "CH", name: "Switzerland"),
        CountryOption(code: "AT", name: "Austria"),
        CountryOption(code: "BE", name: "Belgium"),
        CountryOption(code: "IE", name: "Ireland"),
        CountryOption(code: "IN", name: "India"),
        CountryOption(code: "PK", name: "Pakistan"),
        CountryOption(code: "BD", name: "Bangladesh"),
        CountryOption(code: "ID", name: "Indonesia"),
        CountryOption(code: "MY", name: "Malaysia"),
        CountryOption(code: "PH", name: "Philippines"),
        CountryOption(code: "TH", name: "Thailand"),
        CountryOption(code: "VN", name: "Vietnam"),
        CountryOption(code: "JP", name: "Japan"),
        CountryOption(code: "KR", name: "South Korea"),
        CountryOption(code: "CN", name: "China"),
        CountryOption(code: "TW", name: "Taiwan"),
        CountryOption(code: "AU", name: "Australia"),
        CountryOption(code: "NZ", name: "New Zealand"),
        CountryOption(code: "BR", name: "Brazil"),
        CountryOption(code: "MX", name: "Mexico"),
        CountryOption(code: "AR", name: "Argentina"),
        CountryOption(code: "CO", name: "Colombia"),
        CountryOption(code: "CL", name: "Chile"),
        CountryOption(code: "PE", name: "Peru"),
        CountryOption(code: "NG", name: "Nigeria"),
        CountryOption(code: "KE", name: "Kenya"),
        CountryOption(code: "ZA", name: "South Africa"),
        CountryOption(code: "ET", name: "Ethiopia"),
        CountryOption(code: "GH", name: "Ghana"),
    ]
}
