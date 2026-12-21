import SwiftUI

enum AppTab: Hashable {
    case home, browse, saved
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

    var selectedTab: AppTab = .home
    var categories: [ProductCategory] = []
    /// Every product in the catalogue, for Home and Browse.
    var allProducts: [ProductSummary] = []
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

    /// Send anonymous product views so Compare can show "People also looked at". On by default; off in Settings.
    var shareViews: Bool {
        didSet { UserDefaults.standard.set(shareViews, forKey: "shareViews") }
    }

    /// A random id for this install, not tied to the person. Erase data makes a new one.
    var viewerId: String {
        if let id = UserDefaults.standard.string(forKey: "viewerId") { return id }
        let id = UUID().uuidString.lowercased()
        UserDefaults.standard.set(id, forKey: "viewerId")
        return id
    }

    var isDemo: Bool { service.isDemo }
    var boards: [Board] { local.boards }
    var alerts: [PriceAlert] { local.alerts }
    var compareList: [ProductSummary] { local.compare }
    var myReviewCount: Int { local.myReviews.count }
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
        shareViews = UserDefaults.standard.object(forKey: "shareViews") as? Bool ?? true
        // For screenshots and testing: launch with `-VouchTab browse` (home, browse, saved).
        switch UserDefaults.standard.string(forKey: "VouchTab") {
        case "browse": selectedTab = .browse
        case "saved": selectedTab = .saved
        default: break
        }
    }

    func start() async {
        async let cats = try? service.categories()
        async let sts = try? service.stores()
        categories = await cats ?? []
        stores = await sts ?? []
        await loadAllProducts()
    }

    /// Loads each top category and merges them, so this works the same on sample data and Supabase.
    func loadAllProducts() async {
        var seen = Set<String>()
        var out: [ProductSummary] = []
        for c in topCategories {
            for p in (try? await service.categoryProducts(c.slug)) ?? [] where !seen.contains(p.id) {
                seen.insert(p.id)
                out.append(p)
            }
        }
        allProducts = out
    }

    func topCategory(of slug: String?) -> ProductCategory? {
        guard let c = category(slug) else { return nil }
        return c.parentId.flatMap { category($0) } ?? c
    }

    func children(of slug: String) -> [ProductCategory] { categories.filter { $0.parentId == slug } }
    func category(_ slug: String?) -> ProductCategory? { categories.first { $0.slug == slug } }

    // MARK: Boards (saved products)

    func isSaved(_ id: String) -> Bool { local.boards.contains { b in b.products.contains { $0.id == id } } }

    func isOnBoard(_ productId: String, _ boardId: String) -> Bool {
        local.boards.first { $0.id == boardId }?.products.contains { $0.id == productId } ?? false
    }

    /// Bookmark button: saves to the default board, or removes from every board.
    func toggleSaved(_ product: ProductSummary) {
        if isSaved(product.id) {
            for i in local.boards.indices { local.boards[i].products.removeAll { $0.id == product.id } }
        } else {
            toggle(product, onBoard: Board.defaultId)
        }
    }

    func toggle(_ product: ProductSummary, onBoard boardId: String) {
        guard let i = local.boards.firstIndex(where: { $0.id == boardId }) else { return }
        if local.boards[i].products.contains(where: { $0.id == product.id }) {
            local.boards[i].products.removeAll { $0.id == product.id }
        } else {
            local.boards[i].products.insert(product, at: 0)
        }
    }

    @discardableResult
    func addBoard(named name: String) -> Board? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return nil }
        let b = Board(id: UUID().uuidString, name: n, products: [])
        local.boards.append(b)
        return b
    }

    func deleteBoard(_ id: String) {
        guard id != Board.defaultId else { return }
        local.boards.removeAll { $0.id == id }
    }

    func board(_ id: String) -> Board? { local.boards.first { $0.id == id } }

    // MARK: Price alerts (kept on the phone; checked against the catalogue price when the app opens)

    func alert(for id: String) -> PriceAlert? { local.alerts.first { $0.id == id } }

    func setAlert(_ product: ProductSummary, below: Double?) {
        local.alerts.removeAll { $0.id == product.id }
        if let below { local.alerts.insert(PriceAlert(product: product, below: below, createdAt: .now), at: 0) }
    }

    // MARK: Compare (up to 3)

    static let compareLimit = 3

    func isComparing(_ id: String) -> Bool { local.compare.contains { $0.id == id } }

    /// Returns false when the list is already full.
    @discardableResult
    func toggleCompare(_ product: ProductSummary) -> Bool {
        if isComparing(product.id) {
            local.compare.removeAll { $0.id == product.id }
            return true
        }
        guard local.compare.count < Self.compareLimit else { return false }
        local.compare.append(product)
        return true
    }

    func clearCompare() { local.compare = [] }

    /// Alternatives for Compare: close in price, and what other people also opened.
    func similar(to product: ProductSummary) async -> SimilarProducts {
        await service.similar(to: product, viewer: shareViews ? viewerId : nil)
    }

    // MARK: Liked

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
        if shareViews, !isDemo {
            let id = product.id, viewer = viewerId, service = service
            Task.detached { await service.logView(id, viewer: viewer) }
        }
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
        UserDefaults.standard.removeObject(forKey: "viewerId")
    }
}

struct MyReviewItem: Identifiable {
    let product: ProductSummary?
    let review: VouchReview
    var id: String { review.id }
}

extension AppStore {
    /// Your reviews with the product they belong to, newest first.
    var myReviews: [MyReviewItem] {
        local.myReviews
            .map { id, r in MyReviewItem(product: allProducts.first { $0.id == id } ?? history.first { $0.id == id }?.product, review: r) }
            .sorted { ($0.review.createdAt ?? .distantPast) > ($1.review.createdAt ?? .distantPast) }
    }
}
