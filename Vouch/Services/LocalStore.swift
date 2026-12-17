import Foundation

/// Everything that belongs to the person, kept only on this iPhone.
/// There is no account and no server copy: deleting the app deletes this data.
struct LocalData: Codable {
    /// Saved products, newest first. A copy of the summary is kept so Saved works offline.
    var savedProducts: [ProductSummary] = []
    /// Liked products (the heart), newest first.
    var likedProducts: [ProductSummary] = []
    /// Stores that come first in Where to buy.
    var savedStoreIds: [String] = ["amazon"]
    /// The person's own review per product id.
    var myReviews: [String: VouchReview] = [:]
    /// Reviews the person marked as helpful.
    var helpfulReviewIds: Set<String> = []
    /// Products the person opened, newest first.
    var history: [HistoryEntry] = []
    var recentSearches: [String] = []

    init() {}

    // Decode field by field so a new field in a later version never wipes old data.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        savedProducts = (try? c.decode([ProductSummary].self, forKey: .savedProducts)) ?? []
        likedProducts = (try? c.decode([ProductSummary].self, forKey: .likedProducts)) ?? []
        savedStoreIds = (try? c.decode([String].self, forKey: .savedStoreIds)) ?? ["amazon"]
        myReviews = (try? c.decode([String: VouchReview].self, forKey: .myReviews)) ?? [:]
        helpfulReviewIds = (try? c.decode(Set<String>.self, forKey: .helpfulReviewIds)) ?? []
        history = (try? c.decode([HistoryEntry].self, forKey: .history)) ?? []
        recentSearches = (try? c.decode([String].self, forKey: .recentSearches)) ?? []
    }
}

struct HistoryEntry: Codable, Hashable, Identifiable, Sendable {
    let product: ProductSummary
    let viewedAt: Date
    var id: String { product.id }
}

/// Reads and writes `LocalData` as one JSON file in Application Support.
enum LocalStore {
    private static var fileURL: URL {
        let dir = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "vouch-local.json")
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    static func load() -> LocalData {
        guard let data = try? Data(contentsOf: fileURL) else { return LocalData() }
        return (try? JSON.decoder.decode(LocalData.self, from: data)) ?? LocalData()
    }

    static func save(_ value: LocalData) {
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }

    static func erase() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
