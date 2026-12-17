import SwiftUI

enum AppTab: Hashable {
    case discover, saved, search
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: "Match iPhone"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// App-wide state: the catalogue from the backend, and the person's own data from `LocalStore`.
/// There is no sign-in. Saves, likes, reviews and history never leave the phone.
@Observable
@MainActor
final class AppStore {
    let service: any VouchService

    var selectedTab: AppTab = .discover
    var categories: [ProductCategory] = []
    var stores: [Store] = []
    var showSettings = false
    var lastError: String?

    /// The person's data. Every change is written to disk straight away.
    private(set) var local: LocalData {
        didSet { LocalStore.save(local) }
    }

    var appearance: Appearance {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "appearance") }
    }

    var isDemo: Bool { service.isDemo }
    var savedProducts: [ProductSummary] { local.savedProducts }
    var likedProducts: [ProductSummary] { local.likedProducts }
    var savedStoreIds: Set<String> { Set(local.savedStoreIds) }
    var recentSearches: [String] { local.recentSearches }
    var history: [HistoryEntry] { local.history }
    var topCategories: [ProductCategory] { categories.filter { $0.parentId == nil } }

    init() {
        if let url = AppConfig.supabaseURL, let key = AppConfig.supabaseAnonKey {
            service = SupabaseService(url: url, anonKey: key)
        } else {
            service = DemoService()
        }
        local = LocalStore.load()
        appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .system
    }

    func start() async {
        async let cats = try? service.categories()
        async let sts = try? service.stores()
        categories = await cats ?? []
        stores = await sts ?? []
    }

    func children(of slug: String) -> [ProductCategory] { categories.filter { $0.parentId == slug } }
    func category(_ slug: String?) -> ProductCategory? { categories.first { $0.slug == slug } }

    // MARK: Saved and liked

    func isSaved(_ id: String) -> Bool { local.savedProducts.contains { $0.id == id } }

    func toggleSaved(_ product: ProductSummary) {
        if isSaved(product.id) {
            local.savedProducts.removeAll { $0.id == product.id }
        } else {
            local.savedProducts.insert(product, at: 0)
        }
    }

    func isLiked(_ id: String) -> Bool { local.likedProducts.contains { $0.id == id } }

    func toggleLiked(_ product: ProductSummary) {
        if isLiked(product.id) {
            local.likedProducts.removeAll { $0.id == product.id }
        } else {
            local.likedProducts.insert(product, at: 0)
        }
    }

    func toggleStore(_ storeId: String) {
        if local.savedStoreIds.contains(storeId) {
            local.savedStoreIds.removeAll { $0 == storeId }
        } else {
            local.savedStoreIds.append(storeId)
        }
    }

    // MARK: Own reviews (kept on this phone only)

    func myReview(for productId: String) -> VouchReview? { local.myReviews[productId] }

    func saveReview(productId: String, text: String, ownership: Ownership) throws {
        if let problem = ReviewRules.problem(with: text) { throw VouchError(message: problem) }
        local.myReviews[productId] = VouchReview(
            id: "mine-\(productId)", author: nil, text: text, ownership: ownership,
            helpful: 0, sentiment: nil, createdAt: .now, isMine: true)
    }

    func deleteReview(productId: String) {
        local.myReviews[productId] = nil
    }

    func isHelpful(_ reviewId: String) -> Bool { local.helpfulReviewIds.contains(reviewId) }

    func toggleHelpful(_ reviewId: String) {
        if local.helpfulReviewIds.contains(reviewId) {
            local.helpfulReviewIds.remove(reviewId)
        } else {
            local.helpfulReviewIds.insert(reviewId)
        }
    }

    // MARK: History

    func recordView(_ product: ProductSummary) {
        local.history.removeAll { $0.product.id == product.id }
        local.history.insert(HistoryEntry(product: product, viewedAt: .now), at: 0)
        if local.history.count > 100 { local.history.removeLast(local.history.count - 100) }
    }

    func clearHistory() { local.history = [] }

    // MARK: Recent searches

    func addRecent(_ query: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, Elsewhere.link(in: q) == nil else { return }
        var recents = local.recentSearches
        recents.removeAll { $0.caseInsensitiveCompare(q) == .orderedSame }
        recents.insert(q, at: 0)
        local.recentSearches = Array(recents.prefix(8))
    }

    func removeRecent(_ query: String) {
        local.recentSearches.removeAll { $0 == query }
    }

    func clearRecent() { local.recentSearches = [] }

    // MARK: Erase

    /// Deletes everything Vouch keeps on this phone.
    func eraseLocalData() {
        LocalStore.erase()
        local = LocalData()
    }
}
