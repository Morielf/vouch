import Foundation

/// Everything the screens need from a backend. Two implementations:
/// - `SupabaseService`: read-only catalogue, live comments and AI analysis. No accounts.
/// - `DemoService`: bundled sample catalogue, used when no Supabase keys are configured.
/// Anything that belongs to the person (saves, likes, own reviews, history) lives in `LocalStore`.
protocol VouchService: Sendable {
    var isDemo: Bool { get }

    func categories() async throws -> [ProductCategory]
    func stores() async throws -> [Store]
    func categoryProducts(_ slug: String) async throws -> [ProductSummary]
    func suggestions(_ query: String) async throws -> [ProductSummary]
    /// Anything a person types: products already in Vouch, else models found in shops (with photos and prices).
    /// Answers are saved on the server per query, so repeat searches are instant and free.
    func find(_ query: String) async throws -> FindResult
    /// For products found in shops: swaps the small search photo for a big one, once. Nil when nothing changed.
    func upgradePhoto(_ id: String) async -> ProductSummary?
    /// The AI summary of web reviews. The first time for a product it takes several seconds. Never throws: says why it's missing instead.
    func webReviews(_ id: String) async -> WebReviews
    /// Real comments for a product page: the server fetches them (YouTube first) and has AI tag them, at most every 3 days.
    /// Nil when the server couldn't be reached. Never throws.
    func refreshComments(_ id: String) async -> CommentsRefresh?
    /// Finds or creates the product and refreshes its comments. Can take several seconds.
    func lookup(_ request: LookupRequest) async throws -> LookupResult
    func productPage(_ id: String) async throws -> ProductPage
    /// Alternatives for Compare. Never throws: an empty list means nothing close enough was found.
    /// `viewer` is this install's random id, so its own views are left out of "people also looked at".
    func similar(to product: ProductSummary, viewer: String?) async -> SimilarProducts
    /// Notes that this install opened a product, for "people also looked at". Anonymous, best effort.
    func logView(_ id: String, viewer: String) async
}

/// How close a price has to be. Within 25% first; widened to 40% when that finds fewer than 3.
enum SimilarRules {
    static let closeGap = 0.25
    static let wideGap = 0.40
    static let minimum = 3
    static let limit = 6

    /// Same matching as the server's `similar_products`, for sample mode.
    static func closePrice(to anchor: ProductSummary, in products: [ProductSummary], topCategory: (String?) -> String?) -> [ProductSummary] {
        guard let mid = anchor.midPrice else { return [] }
        let anchorTop = topCategory(anchor.categoryId)
        let candidates: [(p: ProductSummary, gap: Double, sameCategory: Bool)] = products.compactMap { p in
            guard p.id != anchor.id, let m = p.midPrice else { return nil }
            let same = anchor.categoryId != nil && p.categoryId == anchor.categoryId
            guard same || (anchorTop != nil && topCategory(p.categoryId) == anchorTop) else { return nil }
            return (p, abs(m - mid) / mid, same)
        }
        func pick(_ gap: Double) -> [ProductSummary] {
            candidates.filter { $0.gap <= gap }
                .sorted { ($0.sameCategory ? 0 : 1, $0.gap) < ($1.sameCategory ? 0 : 1, $1.gap) }
                .prefix(limit).map(\.p)
        }
        let close = pick(closeGap)
        return close.count >= minimum ? close : pick(wideGap)
    }
}

/// An error with a message that is safe to show as is.
struct VouchError: LocalizedError {
    let message: String
    var errorDescription: String? { message }

    static let notFound = VouchError(message: "That product isn’t in Vouch yet.")
}

enum JSON {
    /// Accepts ISO 8601 dates with or without fractional seconds, as Postgres and the sample file write them.
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let raw = try decoder.singleValueContainer().decode(String.self)
            if let date = parseDate(raw) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(raw)"))
        }
        return d
    }()

    static func parseDate(_ raw: String) -> Date? {
        // Drop fractional seconds ("…:04.231207+00:00" -> "…:04+00:00"), then parse.
        let trimmed = raw.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: trimmed) { return d }
        // Postgres can also write "2026-12-16 15:59:04+00"
        let alt = DateFormatter()
        alt.locale = Locale(identifier: "en_US_POSIX")
        alt.dateFormat = "yyyy-MM-dd HH:mm:ssX"
        return alt.date(from: trimmed)
    }
}
