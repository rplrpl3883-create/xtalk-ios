# X Talk — iOS

A SwiftUI port of the x talk Android app (source v160 / 1.3.2), built against the
same backend: **https://xtalk-production.up.railway.app/api/v1**.

- Bundle id: `com.xtalk.app` · Display name: **X Talk** · iOS 17+ · Xcode 16+
- Dark violet theme (bg `#0F0F13`, surface `#16161C`, primary `#7C4DFF`,
  primaryDark `#5E3BEE`, amber `#F5B82E`, gold gradient `#FFD15C` → `#F5B82E`),
  Arabic (RTL) + English, Sign in with Apple + Google Sign-In.
- No fake data, no dead buttons: every server-backed feature calls the real
  endpoint. Where the server or an SDK cannot do something yet, the app says so
  in place (see "Known gaps") instead of pretending.

## Open and build (needs a Mac)

1. **Requirements:** macOS with **Xcode 16+** (Swift 5.10+), iOS 17 SDK.
   This project cannot be compiled on Linux — there is no Swift toolchain there.
2. Open `XTalk.xcodeproj` in Xcode. On first open, Xcode resolves the four
   Swift Package dependencies (needs internet):
   - Socket.IO-Client-Swift 16.1+ (chat / live socket)
   - LiveKit 2.x — `livekit/client-sdk-swift` (voice rooms, calls, live video)
   - StreamVideo 1.x — `GetStream/stream-video-swift` (server-chosen room provider)
   - GoogleSignIn 8.x — `google/GoogleSignIn-iOS` (Google login)
3. Pick the **XTalk** scheme and a simulator (iPhone, iOS 17+), then **Product → Run**
   (⌘R). The app starts at onboarding / login and talks to the production
   backend above.
4. The first build downloads the packages and may take several minutes.

## Install on a real iPhone (needs an Apple Developer account)

A signed, installable IPA cannot be produced from this Linux machine — Xcode
and code signing only run on macOS, and installing on a physical iPhone needs
an Apple Developer account (free Apple ID signing works for development on your
own device; a paid Apple Developer Program membership is needed for TestFlight
or the App Store).

Steps on a Mac:
1. In Xcode, open the **XTalk** target → **Signing & Capabilities**.
2. Tick **Automatically manage signing** and pick your **Team** (your Apple ID /
   Developer account). The bundle id `com.xtalk.app` must be free in your
   account — if it is taken, change it here (and in the backend's iOS
   attestation allowance, see below).
3. Connect the iPhone, choose it as the run destination, **Product → Run**.
   The first launch asks you to trust the developer certificate in
   Settings → General → VPN & Device Management.
4. For distribution: **Product → Archive**, then Distribute App → TestFlight /
   App Store Connect (paid membership) or Ad Hoc / Development (devices
   registered in your account).

## Project layout

```
XTalk/
  App/            XTalkApp (entry), RootView, HomeShell (5 tabs), NavigationRouter, Overlays
  DesignSystem/   Theme, Components, Flags, Localization (L() + LanguageManager), LogoView
  Models/         Codable DTOs matching the backend contract (users, chat, store, learn, content)
  Services/       APIClient, AuthService (Keychain), SocketService, LiveKitService,
                  StreamVideoService, AIService, MediaService, PushService
  Features/       Auth, Discover, VoiceRooms, Moments, Chat, Profile, Store, Learn,
                  Passport, Live, (Settings/Privacy live under Profile/SettingsView)
  Resources/      Assets.xcassets (AppIcon drawn from Android Brand.kt, AccentColor),
                  en.lproj / ar.lproj Localizable.strings (136 keys each),
                  phrasebook.txt, starters.txt (same content as Android assets)
```

The five tabs are **Me · Voice · Chats · Connect · Moments** (forced LTR order,
like Android). Learn, Passport, Events, Live, Store, Wallet and Settings are
reached from inside those tabs / the profile, exactly as in the Android app.

## What is implemented

- **Auth:** email/password login + register (live username availability),
  email verification, forgot password, Google Sign-In, Sign in with Apple,
  onboarding (language selection → learning goals), account picker.
- **Discover / Connect:** partner search with filters, recommendations,
  user profiles, follow, connections (Followers / Mutual / Following),
  friend requests, visitors (VIP-gated), World view (people by country).
- **Voice rooms:** list, search, create, 8-seat grid (host = seat 1), join/leave,
  LiveKit or Stream audio (server-chosen), mic, stage requests, moderator
  mute/kick, gifts + gift effects, lucky bag, room themes, golden heart canvas,
  host level, daily room-time cap, room notice, mini-player (minimize the room
  and keep listening on another tab; the bar re-opens it).
- **Moments:** feed with cursor pagination, composer (text + photos), like /
  comment / flame, post detail with threaded comments, translate, bookmark,
  hide, view counts, Following / Trending / Recent tabs.
- **Chat:** conversation list, 1:1 chat, translate, AI demo chat (backend AI
  tutor when enabled, on-device engine otherwise), language-exchange timer
  rules, archive/pin, reply suggestions.
- **Profile / Me:** edit profile, gift level, missions, notifications, call
  history, blocked users, safety, settings & privacy (activity log, storage).
- **Store / VIP / Wallet:** coin packs (buy disabled — "coming soon", exactly
  like Android), VIP plans, redeem codes, wallet, gifts store.
- **Learn / Xclusive:** Learn hub with all 43 tools (vocabulary, courses,
  lessons, pronunciation, phrasebook, daily challenge, teachers, study rooms,
  AI voice, AI tutor, roleplay, study plan, speak & correct, accent coach,
  cultural quests, survival phrases, team challenges, tandem speed dating…),
  progress + achievements, World Passport, Global Events.
- **Live:** live-stream list, go live, viewer (LiveKit video + socket chat +
  gifts), host end-stream, minimize to the mini-player.

## Known gaps (honest limits — not hidden)

Server-side (need a backend change; the client does not fake them):

1. **App attestation (`strictApp`).** The backend can require Android
   `x-app-cert` / `x-app-sig` headers (SHA-256 of the Android signing cert +
   HMAC). iOS cannot produce the Android signature, and this client **does not
   fake it** — requests go without those headers. If `strictApp` is ever
   enabled, iOS calls will get `403 APP_TAMPERED` until the server adds an iOS
   attestation allowance (e.g. accept DeviceCheck / App Attest, or an
   iOS-specific header).
2. **Push notifications.** The server sends FCM only, with an `android`-only
   message block. The client registers for APNs and uploads its device token,
   but the server needs an `apns` payload before pushes reach iPhones.
3. **Sign in with Apple.** The client posts the Apple identity token to
   `POST auth/apple`, but that endpoint does not exist on the backend yet —
   the button shows an honest error until the server adds it. Google Sign-In
   works through the iOS SDK.
4. **Real-money payments.** There is no purchase verification server-side
   (Google Play verify is a stub returning 503). Coin-pack buying stays
   "coming soon", exactly like Android; no StoreKit flow is wired.
5. **In-room chat.** The shared LiveKit/Stream services expose no
   data-channel/custom-event API, so the room chat sheet explains this and
   sending is disabled rather than faked. (Live-stream chat works — it uses
   the socket.)
6. **Mic FX (Off/Real/Beautiful/Sweet).** Only Off is really applied; other
   selections show an honest note and revert — no voice-effect processor
   exists in the shared audio services. Stream-room mic toggle is likewise
   unavailable (the Stream SDK wrapper exposes no mic control).
7. **Post views body.** The client sends `{ids: [...]}` per the Android
   client's `PostViewsRequest`; the backend contract §4.9 says `{postId}` —
   verify against one live call.
8. **Progress endpoint shape.** `GET /progress/me` was not pinned in the
   backend contract; every field on `ProgressSummary` is optional.
9. **1:1 calls** end when you leave the call screen (no minimize-to-bar yet,
   unlike voice rooms and live streams).

Also not ported from Android (deliberately, per the source): first-run
walkthrough, Moments Gathering posts, poll voting, voice-room 18+ flag,
identity verification. No interactive map (no Maps key, matching Android).

## Verification performed on this machine (Linux, no Xcode)

- **84 Swift files, 24,923 lines** (see `find XTalk -name '*.swift' | wc -l`).
- Every file on disk is referenced by `XTalk.xcodeproj/project.pbxproj`
  (84 sources, 5 resources, 10 frameworks, 234 objects, 234 unique ids,
  braces/parens balanced) — checked with a script, not by hand.
- Reconciliation pass over the five feature agents' work: removed the 3
  duplicate type definitions (`CoinPack`, `VipPlan`, `ProgressSummary` — the
  other 3 reported duplicates were already fixed by their authors), fixed the
  undefined `AIChatTurn` and 6 tuple-history call sites to use
  `AITutorMessage`, and unified the two disconnected mini-player states into
  the single `MiniPlayerStore` (voice rooms + live streams both minimize to
  the same bar; the bar's buttons call the real mic/leave actions).
- AppIcon drawn programmatically from Android `Brand.kt` (same bubble,
  gradient, four X arms, center dot, sound arc) and verified as 1024×1024 RGB.
- `Localizable.strings` parity checked by the design-system agent: 136/136
  keys in both `en` and `ar`; `phrasebook.txt` / `starters.txt` are
  SHA-256-identical to the Android assets.
- **Not verified here:** compilation. There is no `swiftc`/`xcodebuild` on
  this machine, so the first Xcode build is the real compile check. Open
  issues to expect on first build: the `PostViewsRequest` shape above, and
  `SocketService` using `.forceWebSocket(true)` (verify the option name
  against Socket.IO-Client-Swift 16.x). No secrets are in the project
  (grep-clean for API keys / tokens / signing hashes).

## Secrets

None. The backend base URL is public. Never commit API keys, tokens,
passwords, or signing hashes into this project.
