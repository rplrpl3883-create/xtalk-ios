import Foundation

// MARK: - Enums

/// How a user relates to a language: native tongue or one being learned.
public enum LanguageType: String, Codable, CaseIterable {
    case NATIVE
    case LEARNING
}

/// Self-assessed proficiency for a learning language.
public enum Proficiency: String, Codable, CaseIterable {
    case BEGINNER
    case INTERMEDIATE
    case ADVANCED
    case FLUENT
}

public enum SubscriptionPlan: String, Codable {
    case FREE
    case PREMIUM
}

public enum SubscriptionStatus: String, Codable {
    case ACTIVE
    case CANCELLED
    case EXPIRED
}

// MARK: - Language

/// One of the 184 seeded languages (`GET /languages`).
public struct LanguageItem: Codable, Hashable, Identifiable {
    public var id: String { code }
    public var code: String
    public var name: String?
    public var nativeName: String?
    public var isRtl: Bool?

    public init(code: String, name: String? = nil, nativeName: String? = nil, isRtl: Bool? = nil) {
        self.code = code
        self.name = name
        self.nativeName = nativeName
        self.isRtl = isRtl
    }
}

/// A language attached to a user (`UserLanguage` in Prisma).
public struct UserLanguage: Codable, Hashable, Identifiable {
    public var id: String { "\(userId ?? "")-\(languageCode)" }
    public var userId: String?
    public var languageCode: String
    public var type: LanguageType?
    public var proficiency: Proficiency?
    public var dailyMinutes: Int?
    public var goal: String?
    public var language: LanguageItem?

    public init(languageCode: String, type: LanguageType? = nil, proficiency: Proficiency? = nil,
                dailyMinutes: Int? = nil, goal: String? = nil) {
        self.languageCode = languageCode
        self.type = type
        self.proficiency = proficiency
        self.dailyMinutes = dailyMinutes
        self.goal = goal
    }
}

public struct LearningGoal: Codable, Hashable, Identifiable {
    public var id: String
    public var userId: String?
    public var languageCode: String?
    public var goal: String?
    public var targetDate: String?

    public init(id: String, languageCode: String? = nil, goal: String? = nil, targetDate: String? = nil) {
        self.id = id
        self.languageCode = languageCode
        self.goal = goal
        self.targetDate = targetDate
    }
}

// MARK: - User

/// The signed-in user / auth `user` object. Same shape as `GET /users/me`,
/// minus `passwordHash` (the server never sends it).
public struct User: Codable, Hashable, Identifiable {
    public var id: String
    public var email: String?
    public var username: String?
    public var displayName: String?
    public var dateOfBirth: String?
    public var country: String?
    public var isMinor: Bool?
    public var emailVerified: Bool?
    public var lastActiveAt: String?
    public var createdAt: String?
    public var profile: Profile?
    public var settings: UserSettings?
    public var userLanguages: [UserLanguage]?
    public var learningGoals: [LearningGoal]?
    public var subscription: Subscription?

    public init(id: String, email: String? = nil, username: String? = nil,
                displayName: String? = nil, dateOfBirth: String? = nil,
                country: String? = nil, isMinor: Bool? = nil,
                emailVerified: Bool? = nil, createdAt: String? = nil) {
        self.id = id
        self.email = email
        self.username = username
        self.displayName = displayName
        self.dateOfBirth = dateOfBirth
        self.country = country
        self.isMinor = isMinor
        self.emailVerified = emailVerified
        self.createdAt = createdAt
    }
}

/// Another user's public profile (`GET /profiles/:id`).
public struct PublicProfile: Codable, Hashable, Identifiable {
    public var id: String
    public var username: String?
    public var displayName: String?
    public var bio: String?
    public var photoUrl: String?
    public var country: String?
    public var interests: [String]?
    public var createdAt: String?
    public var lastActiveAt: String?
    public var languages: [UserLanguage]?
    public var followers: Int?
    public var following: Int?
    public var isFollowing: Bool?
    public var isSelf: Bool?

    public init(id: String, username: String? = nil, displayName: String? = nil,
                photoUrl: String? = nil, country: String? = nil) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.photoUrl = photoUrl
        self.country = country
    }
}

// MARK: - Profile

/// Own profile row (`Profile` in Prisma).
public struct Profile: Codable, Hashable {
    public var userId: String?
    public var displayName: String?
    public var bio: String?
    public var country: String?
    public var photoUrl: String?
    public var interests: [String]?
    public var interfaceLanguage: String?
    public var showOnlineStatus: Bool?
    public var showLastActive: Bool?
    public var profileIsPublic: Bool?

    public init(userId: String? = nil, displayName: String? = nil, bio: String? = nil,
                country: String? = nil, photoUrl: String? = nil, interests: [String]? = nil,
                interfaceLanguage: String? = nil, showOnlineStatus: Bool? = nil,
                showLastActive: Bool? = nil, profileIsPublic: Bool? = nil) {
        self.userId = userId
        self.displayName = displayName
        self.bio = bio
        self.country = country
        self.photoUrl = photoUrl
        self.interests = interests
        self.interfaceLanguage = interfaceLanguage
        self.showOnlineStatus = showOnlineStatus
        self.showLastActive = showLastActive
        self.profileIsPublic = profileIsPublic
    }
}

/// Notification / dark-mode preferences (`UserSettings` in Prisma).
public struct UserSettings: Codable, Hashable {
    public var notifyMessages: Bool?
    public var notifyFollowers: Bool?
    public var notifyLikes: Bool?
    public var notifyComments: Bool?
    public var notifyRoomInvitations: Bool?
    public var notifyCalls: Bool?
    public var notifyAccount: Bool?
    public var darkMode: Bool?

    public init() {}
}

public struct Subscription: Codable, Hashable {
    public var plan: SubscriptionPlan?
    public var status: SubscriptionStatus?
    public var expiresAt: String?

    public init(plan: SubscriptionPlan? = nil, status: SubscriptionStatus? = nil,
                expiresAt: String? = nil) {
        self.plan = plan
        self.status = status
        self.expiresAt = expiresAt
    }
}

// MARK: - Auth session

/// Returned by login / register / code-login / Google sign-in.
/// Tokens live ONLY in the Keychain (see `AuthService`); this struct is the
/// in-memory + cached-user representation.
public struct AuthSession: Codable {
    public var accessToken: String
    public var refreshToken: String
    public var user: User

    public init(accessToken: String, refreshToken: String, user: User) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.user = user
    }
}

// MARK: - Remote config

/// `GET /app/config` — latest version info and opaque key/value pairs.
public struct AppConfig: Codable, Hashable {
    public var latestVersionCode: Int?
    public var apkUrl: String?
    public var values: [String: String]?

    public init(latestVersionCode: Int? = nil, apkUrl: String? = nil,
                values: [String: String]? = nil) {
        self.latestVersionCode = latestVersionCode
        self.apkUrl = apkUrl
        self.values = values
    }
}
