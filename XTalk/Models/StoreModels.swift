import Foundation

// MARK: - Gifts

/// One gift from the server catalogue (`GET /economy/gifts`, 79+ gifts).
/// Gift tiers: Common <100 / Rare 100–499 / Legendary 500–1999 / Exclusive ≥2000 coins.
public struct GiftItem: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String?
    public var nameAr: String?
    public var emoji: String?
    public var price: Int?
    public var fx: String?
    public var minLevel: Int?
    public var imageUrl: String?
    public var tags: [String]?
    public var effectUrl: String?

    public init(id: String, name: String? = nil, nameAr: String? = nil,
                emoji: String? = nil, price: Int? = nil) {
        self.id = id
        self.name = name
        self.nameAr = nameAr
        self.emoji = emoji
        self.price = price
    }
}

// MARK: - Shop (frames & backgrounds)

public enum ShopItemKind: String, Codable {
    case FRAME
    case BACKGROUND
}

/// One shop catalogue item (`GET /shop/catalog`).
public struct StoreItem: Codable, Hashable, Identifiable {
    public var id: String
    public var kind: ShopItemKind?
    public var name: String?
    public var nameAr: String?
    public var colors: [String]?
    public var style: String?
    public var price7: Int?
    public var price30: Int?
    public var isNew: Bool?

    public init(id: String, kind: ShopItemKind? = nil, name: String? = nil,
                price7: Int? = nil, price30: Int? = nil) {
        self.id = id
        self.kind = kind
        self.name = name
        self.price7 = price7
        self.price30 = price30
    }
}

// MARK: - Wallet / economy

/// Own wallet (`GET /economy/me`).
public struct Wallet: Codable, Hashable {
    public var coins: Int
    public var totalSpent: Int?
    public var level: Int?
    public var diamonds: Double?
    public var nextLevelAt: Int?
    public var levelStartsAt: Int?

    public init(coins: Int, totalSpent: Int? = nil, level: Int? = nil,
                diamonds: Double? = nil, nextLevelAt: Int? = nil,
                levelStartsAt: Int? = nil) {
        self.coins = coins
        self.totalSpent = totalSpent
        self.level = level
        self.diamonds = diamonds
        self.nextLevelAt = nextLevelAt
        self.levelStartsAt = levelStartsAt
    }
}

// MARK: - Missions

/// A daily mission (`GET /economy/missions`). Daily missions pay 5 coins each
/// (×2 on Fri/Sat, Cairo time).
public struct Mission: Codable, Hashable, Identifiable {
    public var id: String
    public var key: String?
    public var kind: String?
    public var title: String?
    public var titleAr: String?
    public var target: Int?
    public var progress: Int?
    public var xp: Int?
    public var rewardCoins: Int?
    public var claimed: Bool?
    public var claimable: Bool?

    public init(id: String, key: String? = nil, title: String? = nil,
                target: Int? = nil, progress: Int? = nil) {
        self.id = id
        self.key = key
        self.title = title
        self.target = target
        self.progress = progress
    }
}

// MARK: - Lucky bag

public struct LuckyBagClaim: Codable, Hashable {
    public var userId: String?
    public var displayName: String?
    public var amount: Int?
    public var claimedAt: String?

    public init(userId: String? = nil, amount: Int? = nil) {
        self.userId = userId
        self.amount = amount
    }
}

/// A lucky bag (`lucky-bag` endpoints). Exact server shape was not pinned down
/// in the backend contract, so fields are optional.
public struct LuckyBag: Codable, Hashable, Identifiable {
    public var id: String
    public var name: String?
    public var senderId: String?
    public var roomId: String?
    public var totalCoins: Int?
    public var remainingCoins: Int?
    public var createdAt: String?
    public var expiresAt: String?
    public var claimedByMe: Bool?
    public var claims: [LuckyBagClaim]?

    public init(id: String, name: String? = nil, totalCoins: Int? = nil) {
        self.id = id
        self.name = name
        self.totalCoins = totalCoins
    }
}

// MARK: - Host level

public struct HostLevelTask: Codable, Hashable, Identifiable {
    public var id: String { key }
    public var key: String
    public var title: String?
    public var titleAr: String?
    public var target: Int?
    public var progress: Int?
    public var xp: Int?
    public var claimed: Bool?
    public var claimable: Bool?

    public init(key: String, title: String? = nil, target: Int? = nil,
                progress: Int? = nil, xp: Int? = nil) {
        self.key = key
        self.title = title
        self.target = target
        self.progress = progress
        self.xp = xp
    }
}

public struct HostLevelInfo: Codable, Hashable {
    public var level: Int?
    public var xpNeeded: Int?
    public var minutesPerDay: Int?
    public var modSlots: Int?

    public init(level: Int? = nil, xpNeeded: Int? = nil,
                minutesPerDay: Int? = nil, modSlots: Int? = nil) {
        self.level = level
        self.xpNeeded = xpNeeded
        self.minutesPerDay = minutesPerDay
        self.modSlots = modSlots
    }
}

/// Host level (`GET /host-level/me`). Level 1 → 30; hosting minutes 60/day at
/// L1 up to 300/day at L30; mod slots 3 + floor((level-1)/3).
public struct HostLevel: Codable, Hashable {
    public var level: Int?
    public var maxLevel: Int?
    public var xp: Int?
    public var levelStartXp: Int?
    public var nextLevelXp: Int?
    public var minutesPerDay: Int?
    public var nextMinutesPerDay: Int?
    public var modSlots: Int?
    public var timeRuleActive: Bool?
    public var tasks: [HostLevelTask]?
    public var levels: [HostLevelInfo]?

    public init(level: Int? = nil, xp: Int? = nil, minutesPerDay: Int? = nil) {
        self.level = level
        self.xp = xp
        self.minutesPerDay = minutesPerDay
    }
}

// MARK: - Leaderboard

public struct LeaderboardEntry: Codable, Hashable, Identifiable {
    public var id: String { userId }
    public var userId: String
    public var rank: Int?
    public var score: Int?
    public var coinsSpent: Int?
    public var displayName: String?
    public var username: String?
    public var photoUrl: String?
    public var level: Int?

    public init(userId: String, rank: Int? = nil, score: Int? = nil) {
        self.userId = userId
        self.rank = rank
        self.score = score
    }
}

// MARK: - Store catalogue (VIP / coin packs)

public struct CoinPack: Codable, Hashable, Identifiable {
    public var coins: Int?
    public var priceEgp: Int?

    public var id: Int { coins ?? 0 }

    public init(coins: Int? = nil, priceEgp: Int? = nil) {
        self.coins = coins
        self.priceEgp = priceEgp
    }
}

public struct VipPlan: Codable, Hashable, Identifiable {
    public var tier: String?
    public var months: Int?
    public var lifetime: Bool?
    public var priceCoins: Int?
    public var priceEgp: Int?

    public var id: String { tier ?? "unknown" }

    public init(tier: String? = nil, months: Int? = nil, lifetime: Bool? = nil,
                priceCoins: Int? = nil, priceEgp: Int? = nil) {
        self.tier = tier
        self.months = months
        self.lifetime = lifetime
        self.priceCoins = priceCoins
        self.priceEgp = priceEgp
    }
}

/// VIP status (`GET /store/vip/status`).
public struct VipStatus: Codable, Hashable {
    public var active: Bool?
    public var lifetime: Bool?
    public var tier: String?
    public var startedAt: String?
    public var expiresAt: String?
    public var secondsLeft: Int?
    public var serverTime: String?

    public init(active: Bool? = nil, tier: String? = nil, expiresAt: String? = nil) {
        self.active = active
        self.tier = tier
        self.expiresAt = expiresAt
    }
}
