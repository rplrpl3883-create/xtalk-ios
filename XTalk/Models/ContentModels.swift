import Foundation

// MARK: - Moments (posts)

public struct PostAuthor: Codable, Hashable, Identifiable {
    public var id: String
    public var username: String?
    public var displayName: String?
    public var photoUrl: String?

    public init(id: String, username: String? = nil, displayName: String? = nil,
                photoUrl: String? = nil) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.photoUrl = photoUrl
    }
}

public struct PostImage: Codable, Hashable {
    public var id: String?
    public var postId: String?
    public var url: String
    public var order: Int?

    public init(url: String, order: Int? = nil) {
        self.url = url
        self.order = order
    }
}

/// A Moment (`Post` in Prisma + the feed service shape).
public struct Post: Codable, Hashable, Identifiable {
    public var id: String
    public var authorId: String?
    public var body: String?
    public var languageCode: String?
    public var createdAt: String?
    public var updatedAt: String?
    public var images: [PostImage]?
    public var likesCount: Int?
    public var commentsCount: Int?
    public var viewsCount: Int?
    public var likedByMe: Bool?
    public var bookmarkedByMe: Bool?
    public var author: PostAuthor?

    public init(id: String, authorId: String? = nil, body: String? = nil,
                languageCode: String? = nil, createdAt: String? = nil) {
        self.id = id
        self.authorId = authorId
        self.body = body
        self.languageCode = languageCode
        self.createdAt = createdAt
    }
}

public struct Comment: Codable, Hashable, Identifiable {
    public var id: String
    public var postId: String?
    public var authorId: String?
    public var body: String?
    public var parentId: String?
    public var createdAt: String?
    public var author: PostAuthor?

    public init(id: String, postId: String? = nil, authorId: String? = nil,
                body: String? = nil, parentId: String? = nil, createdAt: String? = nil) {
        self.id = id
        self.postId = postId
        self.authorId = authorId
        self.body = body
        self.parentId = parentId
        self.createdAt = createdAt
    }
}

// MARK: - Voice rooms

public enum RoomRole: String, Codable {
    case HOST
    case SPEAKER
    case LISTENER
    case MODERATOR
}

public enum RoomMode: String, Codable {
    case chat
    case music
}

public enum RoomStatus: String, Codable {
    case OPEN
    case CLOSED
}

public struct VoiceRoom: Codable, Hashable, Identifiable {
    public var id: String
    public var hostId: String?
    public var title: String?
    public var description: String?
    public var languageCode: String?
    public var mode: RoomMode?
    public var topic: String?
    public var isPrivate: Bool?
    public var theme: String?
    public var notice: String?
    public var status: RoomStatus?
    public var listenersCount: Int?
    public var speakers: [RoomParticipant]?
    public var host: PublicProfile?
    public var createdAt: String?
    public var closedAt: String?

    public init(id: String, hostId: String? = nil, title: String? = nil,
                createdAt: String? = nil) {
        self.id = id
        self.hostId = hostId
        self.title = title
        self.createdAt = createdAt
    }
}

/// Server-side seat/participant row (`VoiceRoomParticipant` in Prisma).
public struct RoomParticipant: Codable, Hashable {
    public var roomId: String?
    public var userId: String?
    public var role: RoomRole?
    public var isMuted: Bool?
    public var joinedAt: String?
    public var user: PublicProfile?

    public init(userId: String? = nil, role: RoomRole? = nil, isMuted: Bool? = nil,
                joinedAt: String? = nil) {
        self.userId = userId
        self.role = role
        self.isMuted = isMuted
        self.joinedAt = joinedAt
    }
}

// MARK: - Live streams

public struct LiveStream: Codable, Hashable, Identifiable {
    public var id: String
    public var hostId: String?
    public var title: String?
    public var description: String?
    public var category: String?
    public var languageCode: String?
    public var language: String?
    public var unlisted: Bool?
    public var status: String?
    public var viewers: Int?
    public var createdAt: String?
    public var host: PublicProfile?

    public init(id: String, title: String? = nil, createdAt: String? = nil) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
    }
}

// MARK: - Media-plane participant view

/// Shared participant shape for both media providers (`LiveKitService` and
/// `StreamVideoService`). The media SDKs only know identity / speaking /
/// mic state; `photoUrl` and the authoritative `role` come from the REST
/// room/stream detail and are filled in by the owning screen when available.
public struct RoomParticipantView: Hashable, Identifiable {
    public var id: String { userId }
    public var userId: String
    public var displayName: String
    public var photoUrl: String?
    public var isSpeaking: Bool
    public var isMuted: Bool
    public var isLocal: Bool
    public var role: String

    public init(userId: String, displayName: String, photoUrl: String? = nil,
                isSpeaking: Bool = false, isMuted: Bool = false,
                isLocal: Bool = false, role: String = "LISTENER") {
        self.userId = userId
        self.displayName = displayName
        self.photoUrl = photoUrl
        self.isSpeaking = isSpeaking
        self.isMuted = isMuted
        self.isLocal = isLocal
        self.role = role
    }
}

// MARK: - Gift banner

/// Socket `banner:gift` payload (sender, gift, room/stream). The exact field
/// names were not pinned down in the backend contract, so every field is
/// optional — decode leniently and never crash on a new gift payload.
public struct GiftBannerEvent: Codable, Hashable {
    public var senderId: String?
    public var senderName: String?
    public var senderPhotoUrl: String?
    public var receiverId: String?
    public var giftId: String?
    public var giftName: String?
    public var giftEmoji: String?
    public var roomId: String?
    public var streamId: String?
    public var count: Int?
    public var totalCoins: Int?

    public init(senderId: String? = nil, senderName: String? = nil,
                giftId: String? = nil, giftName: String? = nil,
                roomId: String? = nil) {
        self.senderId = senderId
        self.senderName = senderName
        self.giftId = giftId
        self.giftName = giftName
        self.roomId = roomId
    }
}
