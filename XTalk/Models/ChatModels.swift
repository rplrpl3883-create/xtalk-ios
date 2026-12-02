import Foundation

// MARK: - Enums

public enum ConversationType: String, Codable {
    case DIRECT
    case GROUP
}

public enum MessageType: String, Codable {
    case TEXT
    case IMAGE
    case VOICE
}

// MARK: - Conversations

public struct Conversation: Codable, Hashable, Identifiable {
    public var id: String
    public var type: ConversationType?
    public var title: String?
    public var createdAt: String?
    public var updatedAt: String?
    public var members: [ConversationMember]?
    public var lastMessage: ChatMessage?
    public var unreadCount: Int?

    public init(id: String, type: ConversationType? = nil, title: String? = nil,
                createdAt: String? = nil, updatedAt: String? = nil) {
        self.id = id
        self.type = type
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// Membership row (`ConversationMember` in Prisma). Pin / mute / archive state
/// lives here, not on the conversation itself.
public struct ConversationMember: Codable, Hashable {
    public var conversationId: String?
    public var userId: String?
    public var joinedAt: String?
    public var lastReadAt: String?
    public var muted: Bool?
    public var archived: Bool?
    public var pinned: Bool?
    public var user: PublicProfile?

    public init(userId: String? = nil, joinedAt: String? = nil, lastReadAt: String? = nil,
                muted: Bool? = nil, archived: Bool? = nil, pinned: Bool? = nil) {
        self.userId = userId
        self.joinedAt = joinedAt
        self.lastReadAt = lastReadAt
        self.muted = muted
        self.archived = archived
        self.pinned = pinned
    }
}

// MARK: - Messages

public struct ChatMessage: Codable, Hashable, Identifiable {
    public var id: String
    public var conversationId: String?
    public var senderId: String?
    public var type: MessageType?
    public var body: String?
    public var replyToId: String?
    public var attachments: [MessageAttachment]?
    public var createdAt: String?
    public var editedAt: String?
    public var translations: [MessageTranslation]?
    public var corrections: [MessageCorrection]?

    public init(id: String, conversationId: String? = nil, senderId: String? = nil,
                type: MessageType? = nil, body: String? = nil, replyToId: String? = nil,
                createdAt: String? = nil) {
        self.id = id
        self.conversationId = conversationId
        self.senderId = senderId
        self.type = type
        self.body = body
        self.replyToId = replyToId
        self.createdAt = createdAt
    }
}

public struct MessageAttachment: Codable, Hashable, Identifiable {
    public var id: String
    public var messageId: String?
    public var mediaId: String
    public var kind: String?

    public init(id: String, mediaId: String, kind: String? = nil) {
        self.id = id
        self.mediaId = mediaId
        self.kind = kind
    }
}

public struct MessageTranslation: Codable, Hashable {
    public var id: String?
    public var messageId: String?
    public var targetLanguage: String?
    public var translatedText: String?
    public var createdAt: String?

    public init(targetLanguage: String? = nil, translatedText: String? = nil) {
        self.targetLanguage = targetLanguage
        self.translatedText = translatedText
    }
}

public struct MessageCorrection: Codable, Hashable {
    public var id: String?
    public var messageId: String?
    public var correctedText: String?
    public var changes: [AIChange]?
    public var score: Int?

    public init(correctedText: String? = nil, changes: [AIChange]? = nil, score: Int? = nil) {
        self.correctedText = correctedText
        self.changes = changes
        self.score = score
    }
}

// MARK: - Live stream chat

/// One live-chat line in a live stream (socket `live:message` and
/// `GET /live/:id/messages`). The server does not guarantee a stable id for
/// socket-delivered lines, so this type is Hashable, not Identifiable.
public struct LiveChatMessage: Codable, Hashable {
    public var streamId: String?
    public var userId: String?
    public var userName: String?
    public var body: String?
    public var createdAt: String?

    public init(streamId: String? = nil, userId: String? = nil,
                userName: String? = nil, body: String? = nil) {
        self.streamId = streamId
        self.userId = userId
        self.userName = userName
        self.body = body
    }
}
