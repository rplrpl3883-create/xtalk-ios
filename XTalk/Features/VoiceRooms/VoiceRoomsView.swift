import SwiftUI

// MARK: - DTOs

/// One voice room from GET voice-rooms / voice-feed/following. The contract
/// pins the room fields; `host` and `speakers` shapes vary, so decoding is
/// tolerant (host name/photo from a nested object, speakers as a count or a
/// list — only the count is needed here).
struct RoomSummary: Identifiable, Decodable, Hashable {
    var id: String
    var hostId: String?
    var title: String?
    var description: String?
    var languageCode: String?
    var mode: String?
    var topic: String?
    var isPrivate: Bool?
    var theme: String?
    var notice: String?
    var status: String?
    var listenersCount: Int?
    var speakersCount: Int?
    var hostName: String?
    var hostPhotoUrl: String?

    enum CodingKeys: String, CodingKey {
        case id, hostId, title, description, languageCode, mode, topic,
             isPrivate, theme, notice, status, listenersCount, speakers,
             host, hostName, hostPhotoUrl
    }

    enum HostKeys: String, CodingKey {
        case id, displayName, username, photoUrl
    }

    init(id: String) {
        self.id = id
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        hostId = try c.decodeIfPresent(String.self, forKey: .hostId)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        languageCode = try c.decodeIfPresent(String.self, forKey: .languageCode)
        mode = try c.decodeIfPresent(String.self, forKey: .mode)
        topic = try c.decodeIfPresent(String.self, forKey: .topic)
        isPrivate = try c.decodeIfPresent(Bool.self, forKey: .isPrivate)
        theme = try c.decodeIfPresent(String.self, forKey: .theme)
        notice = try c.decodeIfPresent(String.self, forKey: .notice)
        status = try c.decodeIfPresent(String.self, forKey: .status)
        listenersCount = try c.decodeIfPresent(Int.self, forKey: .listenersCount)
        if let count = try? c.decode(Int.self, forKey: .speakers) {
            speakersCount = count
        } else if let list = try? c.decode([RoomSeatParticipant].self, forKey: .speakers) {
            speakersCount = list.count
        }
        hostName = try c.decodeIfPresent(String.self, forKey: .hostName)
        hostPhotoUrl = try c.decodeIfPresent(String.self, forKey: .hostPhotoUrl)
        if let host = try? c.nestedContainer(keyedBy: HostKeys.self, forKey: .host) {
            if hostName == nil {
                hostName = try host.decodeIfPresent(String.self, forKey: .displayName)
                    ?? host.decodeIfPresent(String.self, forKey: .username)
            }
            if hostPhotoUrl == nil {
                hostPhotoUrl = try host.decodeIfPresent(String.self, forKey: .photoUrl)
            }
            if hostId == nil {
                hostId = try host.decodeIfPresent(String.self, forKey: .id)
            }
        }
    }
}

/// One live stream from GET live (list item shape is not pinned, so all
/// fields are optional).
struct LiveSummary: Identifiable, Decodable, Hashable {
    var id: String
    var title: String?
    var hostName: String?
    var hostPhotoUrl: String?
    var viewers: Int?
    var languageCode: String?

    enum CodingKeys: String, CodingKey {
        case id, title, viewers, languageCode, host, hostName
    }

    enum HostKeys: String, CodingKey {
        case displayName, username, photoUrl
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        viewers = try c.decodeIfPresent(Int.self, forKey: .viewers)
        languageCode = try c.decodeIfPresent(String.self, forKey: .languageCode)
        hostName = try c.decodeIfPresent(String.self, forKey: .hostName)
        if let host = try? c.nestedContainer(keyedBy: HostKeys.self, forKey: .host) {
            if hostName == nil {
                hostName = try host.decodeIfPresent(String.self, forKey: .displayName)
                    ?? host.decodeIfPresent(String.self, forKey: .username)
            }
            hostPhotoUrl = try host.decodeIfPresent(String.self, forKey: .photoUrl)
        }
    }
}

/// Server remote config banner (GET config). Absent fields simply mean
/// there is no banner to show.
struct RemoteBanner: Decodable {
    var text: String?
    var link: String?

    enum CodingKeys: String, CodingKey { case banner_text, banner_link, text, link }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decodeIfPresent(String.self, forKey: .banner_text)
            ?? c.decodeIfPresent(String.self, forKey: .text)
        link = try c.decodeIfPresent(String.self, forKey: .banner_link)
            ?? c.decodeIfPresent(String.self, forKey: .link)
    }
}

// MARK: - View model

@MainActor
final class VoiceRoomsViewModel: ObservableObject {
    @Published var rooms: [RoomSummary] = []
    @Published var followingRooms: [RoomSummary] = []
    @Published var liveStreams: [LiveSummary] = []
    @Published var banner: RemoteBanner?
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var searchQuery = ""

    var filteredRooms: [RoomSummary] {
        let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return rooms }
        return rooms.filter {
            ($0.title ?? "").lowercased().contains(q)
                || ($0.topic ?? "").lowercased().contains(q)
                || ($0.hostName ?? "").lowercased().contains(q)
        }
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let roomsResponse: FlexibleList<RoomSummary> = APIClient.shared.request(.get, "voice-rooms", query: ["live": "true"])
            async let followingResponse: FlexibleList<RoomSummary> = APIClient.shared.request(.get, "voice-feed/following")
            async let liveResponse: FlexibleList<LiveSummary> = APIClient.shared.request(.get, "live", query: ["page": "1", "limit": "20"])
            let (r, f, l) = try await (roomsResponse, followingResponse, liveResponse)
            rooms = r.results
            followingRooms = f.results
            liveStreams = l.results
            // The banner is optional and must never break the room list.
            banner = try? await APIClient.shared.request(.get, "config")
        } catch {
            if rooms.isEmpty {
                errorMessage = userFacingError(error)
            }
        }
    }
}

// MARK: - View

/// Voice-room browser: banner, room list with search, following feed,
/// live streams, create-room entry. Tapping a room opens RoomView.
/// Mirrors Android VoiceRoomsScreen (list part).
struct VoiceRoomsView: View {
    var joinRoomId: String? = nil
    /// Called once after a pending `joinRoomId` is consumed, so the parent
    /// clears it and the room is not re-opened on the next appearance.
    var onJoinConsumed: (() -> Void)? = nil

    @StateObject private var vm = VoiceRoomsViewModel()
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var selectedRoom: RoomSummary?
    @State private var selectedStream: LiveSummary?
    @State private var showCreateRoom = false

    var body: some View {
        let t = themeManager.theme
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundColor(t.textDim)
                        TextField(L("Search rooms"), text: $vm.searchQuery)
                            .autocorrectionDisabled()
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(t.surfaceHigh)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    NavigationLink {
                        CreateRoomView()
                    } label: {
                        Label(L("Create"), systemImage: "plus")
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 14)
                            .frame(height: 44)
                            .background(t.primary)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                if let banner = vm.banner, let text = banner.text, !text.isEmpty {
                    Text(text)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(t.text)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            LinearGradient(colors: [t.primary.opacity(0.35), t.accent.opacity(0.25)],
                                           startPoint: .leading, endPoint: .trailing)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal, 16)
                }

                if vm.isLoading && vm.rooms.isEmpty {
                    ProgressView(L("Loading rooms…"))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                } else if let error = vm.errorMessage, vm.rooms.isEmpty {
                    VStack(spacing: 12) {
                        Text(error)
                            .font(.system(size: 14))
                            .foregroundColor(t.error)
                            .multilineTextAlignment(.center)
                        Button(L("Retry")) { Task { await vm.load() } }
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(t.primary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(24)
                } else {
                    if !vm.followingRooms.isEmpty {
                        roomSection(title: L("From people you follow"), rooms: vm.followingRooms)
                    }
                    roomSection(title: L("Voice rooms"), rooms: vm.filteredRooms)
                    if vm.filteredRooms.isEmpty && !vm.searchQuery.isEmpty {
                        Text(L("No rooms match your search."))
                            .font(.system(size: 14))
                            .foregroundColor(t.textDim)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    if !vm.liveStreams.isEmpty {
                        liveSection
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .background(t.bg.ignoresSafeArea())
        .navigationTitle(L("Voice"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await vm.load() }
        .refreshable { await vm.load() }
        .navigationDestination(item: $selectedRoom) { room in
            RoomView(roomId: room.id)
        }
        .navigationDestination(item: $selectedStream) { stream in
            LiveStreamView(streamId: stream.id)
        }
        .onAppear {
            // Deep link / push target: open the requested room once.
            if let join = joinRoomId, selectedRoom == nil {
                selectedRoom = RoomSummary(id: join)
                onJoinConsumed?()
            }
        }
        .onChange(of: joinRoomId) { _, join in
            // Mini-player tap while this list is already visible: open the room.
            if let join, selectedRoom == nil {
                selectedRoom = RoomSummary(id: join)
                onJoinConsumed?()
            }
        }
    }

    private func roomSection(title: String, rooms: [RoomSummary]) -> some View {
        let t = themeManager.theme
        return VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(t.text)
                .padding(.horizontal, 16)
            ForEach(rooms) { room in
                Button(action: { selectedRoom = room }) {
                    RoomCardView(room: room)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
            }
        }
    }

    private var liveSection: some View {
        let t = themeManager.theme
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("Live now"))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(t.text)
                Spacer()
                NavigationLink {
                    LiveHomeView()
                } label: {
                    Text(L("See all"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(t.primary)
                }
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(vm.liveStreams) { stream in
                        Button(action: { selectedStream = stream }) {
                            VStack(alignment: .leading, spacing: 6) {
                                ZStack(alignment: .topLeading) {
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(t.room)
                                        .frame(width: 180, height: 100)
                                    Text(L("LIVE"))
                                        .font(.system(size: 11, weight: .bold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.red)
                                        .foregroundColor(.white)
                                        .clipShape(Capsule())
                                        .padding(8)
                                }
                                Text(stream.title ?? L("Live stream"))
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(t.text)
                                    .lineLimit(1)
                                HStack(spacing: 4) {
                                    Image(systemName: "eye")
                                    Text("\(stream.viewers ?? 0)")
                                    if let host = stream.hostName {
                                        Text("· \(host)").lineLimit(1)
                                    }
                                }
                                .font(.system(size: 12))
                                .foregroundColor(t.textDim)
                            }
                            .frame(width: 180, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

// MARK: - Room card

struct RoomCardView: View {
    var room: RoomSummary

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        let t = themeManager.theme
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(RoomTheme(themeId: room.theme ?? "default").gradient)
                    .frame(width: 64, height: 64)
                Image(systemName: "waveform")
                    .font(.system(size: 24))
                    .foregroundColor(.white)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(room.title ?? L("Voice room"))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(t.text)
                    .lineLimit(1)
                if let topic = room.topic, !topic.isEmpty {
                    Text(topic)
                        .font(.system(size: 13))
                        .foregroundColor(t.textDim)
                        .lineLimit(1)
                }
                HStack(spacing: 10) {
                    if let host = room.hostName {
                        Label(host, systemImage: "person.fill")
                    }
                    Label("\(room.listenersCount ?? 0)", systemImage: "headphones")
                    if let lang = room.languageCode {
                        Text(lang.uppercased())
                    }
                    if let mode = room.mode {
                        Text(mode == "music" ? L("Music") : L("Chat"))
                    }
                }
                .font(.system(size: 12))
                .foregroundColor(t.textDim)
            }
            Spacer()
            if room.isPrivate == true {
                Image(systemName: "lock.fill")
                    .font(.system(size: 13))
                    .foregroundColor(t.textDim)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(t.textDim)
        }
        .padding(12)
        .background(t.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
