import Foundation

// MARK: - Courses & lessons

/// A course (`courses` endpoints). The server's `COURSE_LEVELS` enum values
/// were not listed in the backend contract, so `level` is a plain String.
public struct Course: Codable, Hashable, Identifiable {
    public var id: String
    public var title: String?
    public var description: String?
    public var languageCode: String?
    public var level: String?
    public var category: String?
    public var coverEmoji: String?
    public var published: Bool?
    public var lessons: [Lesson]?
    public var lessonsCount: Int?
    public var enrolled: Bool?
    public var enrollmentsCount: Int?

    public init(id: String, title: String? = nil, languageCode: String? = nil,
                level: String? = nil) {
        self.id = id
        self.title = title
        self.languageCode = languageCode
        self.level = level
    }
}

/// A lesson inside a course. `kind` values (`LESSON_KINDS`) were not listed
/// in the backend contract, so it is a plain String.
public struct Lesson: Codable, Hashable, Identifiable {
    public var id: String
    public var courseId: String?
    public var title: String?
    public var kind: String?
    public var content: String?
    public var position: Int?
    public var durationMin: Int?
    public var completed: Bool?
    public var score: Int?
    public var bookmarked: Bool?

    public init(id: String, title: String? = nil, kind: String? = nil,
                content: String? = nil, position: Int? = nil) {
        self.id = id
        self.title = title
        self.kind = kind
        self.content = content
        self.position = position
    }
}

// MARK: - Teachers & bookings

public struct TeacherAvailability: Codable, Hashable {
    public var weekday: Int?
    public var startMinute: Int?
    public var endMinute: Int?

    public init(weekday: Int? = nil, startMinute: Int? = nil, endMinute: Int? = nil) {
        self.weekday = weekday
        self.startMinute = startMinute
        self.endMinute = endMinute
    }
}

public struct Teacher: Codable, Hashable, Identifiable {
    public var id: String
    public var userId: String?
    public var displayName: String?
    public var photoUrl: String?
    public var bio: String?
    public var teachingLanguages: [String]?
    public var qualifications: String?
    public var experienceYears: Int?
    public var hourlyRateCents: Int?
    public var rating: Double?
    public var reviewsCount: Int?
    public var verified: Bool?
    public var availability: [TeacherAvailability]?
    public var createdAt: String?

    public init(id: String, displayName: String? = nil, bio: String? = nil) {
        self.id = id
        self.displayName = displayName
        self.bio = bio
    }
}

public struct TeacherBooking: Codable, Hashable, Identifiable {
    public var id: String
    public var teacherId: String?
    public var studentId: String?
    public var startsAt: String?
    public var durationMin: Int?
    public var note: String?
    public var status: String?
    public var teacher: Teacher?
    public var student: PublicProfile?
    public var createdAt: String?

    public init(id: String, teacherId: String? = nil, startsAt: String? = nil,
                durationMin: Int? = nil, status: String? = nil) {
        self.id = id
        self.teacherId = teacherId
        self.startsAt = startsAt
        self.durationMin = durationMin
        self.status = status
    }
}

// MARK: - Vocabulary

public enum VocabKind: String, Codable {
    case WORD
    case EXPRESSION
    case SENTENCE
}

public struct VocabCollection: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String?
    public var languageCode: String?
    public var itemsCount: Int?
    public var createdAt: String?

    public init(id: String, name: String? = nil, languageCode: String? = nil) {
        self.id = id
        self.name = name
        self.languageCode = languageCode
    }
}

public struct VocabItem: Codable, Hashable, Identifiable {
    public var id: String
    public var term: String?
    public var languageCode: String?
    public var translation: String?
    public var translationLanguageCode: String?
    public var definition: String?
    public var example: String?
    public var pronunciation: String?
    public var kind: VocabKind?
    public var collectionId: String?
    public var sourceMessageId: String?
    public var createdAt: String?
    public var nextReviewAt: String?
    public var reviewCount: Int?

    public init(id: String, term: String? = nil, languageCode: String? = nil,
                translation: String? = nil, kind: VocabKind? = nil) {
        self.id = id
        self.term = term
        self.languageCode = languageCode
        self.translation = translation
        self.kind = kind
    }
}

// MARK: - Notifications

/// A notification (`GET /notifications`). The server's `type` enum values
/// were not enumerated in the backend contract, so `type` is a plain String.
/// `data` is arbitrary JSON on the server and is intentionally not decoded
/// here — screens that need it should fetch the raw payload.
public struct NotificationItem: Codable, Hashable, Identifiable {
    public var id: String
    public var recipientId: String?
    public var actorId: String?
    public var type: String?
    public var title: String?
    public var body: String?
    public var readAt: String?
    public var createdAt: String?
    public var actor: PublicProfile?

    public init(id: String, type: String? = nil, title: String? = nil,
                body: String? = nil, createdAt: String? = nil) {
        self.id = id
        self.type = type
        self.title = title
        self.body = body
        self.createdAt = createdAt
    }
}

// MARK: - Friend requests

/// A friend request (`friends/requests/*`). The exact server shape was not
/// pinned down in the backend contract, so the requester is exposed under
/// both `user` and `requester` — whichever the server sends.
public struct FriendRequest: Codable, Hashable, Identifiable {
    public var id: String
    public var userId: String?
    public var status: String?
    public var createdAt: String?
    public var user: PublicProfile?
    public var requester: PublicProfile?

    public init(id: String, userId: String? = nil, status: String? = nil,
                createdAt: String? = nil) {
        self.id = id
        self.userId = userId
        self.status = status
        self.createdAt = createdAt
    }
}

// MARK: - Progress

/// Learning progress (`GET /progress/me`). The exact server shape was not
/// pinned down in the backend contract (see contract §10), so every field
/// is optional — verify against one live call before freezing the UI.
public struct ProgressSummary: Codable, Hashable {
    public var userId: String?
    public var level: Int?
    public var xp: Int? = nil
    public var totalXp: Int?
    public var todayXp: Int?
    public var streakDays: Int?
    public var lessonsCompleted: Int?
    public var minutesLearned: Int?
    public var todayMinutes: Int?
    public var totalMinutes: Int?
    public var dailyGoalMinutes: Int? = nil
    public var achievements: [ProgressAchievement]? = nil

    public init(userId: String? = nil, level: Int? = nil, totalXp: Int? = nil,
                streakDays: Int? = nil) {
        self.userId = userId
        self.level = level
        self.totalXp = totalXp
        self.streakDays = streakDays
    }
}

/// One unlocked/locked learning achievement (`GET /progress/me`).
public struct ProgressAchievement: Codable, Hashable, Identifiable {
    public var id: String
    public var title: String?
    public var description: String?
    public var unlocked: Bool?
    public var icon: String?

    enum CodingKeys: String, CodingKey { case id, title, description, unlocked, icon }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = try c.decodeIfPresent(String.self, forKey: .title)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        unlocked = try c.decodeIfPresent(Bool.self, forKey: .unlocked)
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
    }
}
