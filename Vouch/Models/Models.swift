import Foundation

// All models decode the camelCase JSON returned by the Supabase RPC functions
// (supabase/migrations) and by Resources/SampleData.json in demo mode.

enum Sentiment: String, Codable, CaseIterable, Identifiable, Sendable {
    case positive, negative, mixed
    var id: String { rawValue }
    var label: String {
        switch self {
        case .positive: "Positive"
        case .negative: "Negative"
        case .mixed: "Mixed"
        }
    }
}

enum Polarity: String, Codable, Sendable {
    case positive, negative
}

struct ProductCategory: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let slug: String
    let name: String
    let symbol: String
    let parentId: String?
}

struct PriceRange: Codable, Hashable, Sendable {
    let min: Double
    let max: Double
    let currency: String
    /// catalogue (sample), google_shopping, amazon
    let source: String
    let checkedAt: Date?

    var isSample: Bool { source == "catalogue" }

    var formatted: String { PriceRange.format(min: min, max: max, currency: currency) }

    static func format(min: Double, max: Double, currency: String) -> String {
        let style = FloatingPointFormatStyle<Double>.Currency(code: currency).precision(.fractionLength(0))
        if min == max { return min.formatted(style) }
        // Currency symbol once, on the side the locale puts it: "€380–450" or "380–450 €".
        let number = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0))
        let lowerWithSymbol = min.formatted(style)
        if lowerWithSymbol.first?.isNumber == true {
            return "\(min.formatted(number))–\(max.formatted(style))"
        }
        return "\(lowerWithSymbol)–\(max.formatted(number))"
    }
}

struct LikesTotals: Codable, Hashable, Sendable {
    let positive: Int
    let negative: Int
    let mixed: Int

    var total: Int { positive + negative + mixed }
    var positiveShare: Double { total == 0 ? 0 : Double(positive) / Double(total) }
    var negativeShare: Double { total == 0 ? 0 : Double(negative) / Double(total) }
    var mixedShare: Double { total == 0 ? 0 : Double(mixed) / Double(total) }

    static let zero = LikesTotals(positive: 0, negative: 0, mixed: 0)
}

struct Quote: Codable, Hashable, Sendable {
    let text: String
    let likes: Int
    let platform: Platform
}

struct ProductSummary: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let brand: String?
    let categoryId: String?
    let imageURL: URL?
    let price: PriceRange?
    let likes: LikesTotals
    let topPraise: Quote?
    let topComplaint: Quote?
}

/// Alternatives shown in Compare: products close in price in the same category, and products that
/// other people opened around the time they opened this one.
struct SimilarProducts: Codable, Hashable, Sendable {
    var closePrice: [ProductSummary]
    var alsoViewed: [ProductSummary]

    static let empty = SimilarProducts(closePrice: [], alsoViewed: [])
}

extension ProductSummary {
    /// Middle of the price range, used to find products close in price.
    var midPrice: Double? {
        guard let price, price.max > 0 else { return nil }
        return (price.min + price.max) / 2
    }
}

struct Comment: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let platform: Platform
    let author: String
    let authorURL: URL?
    let text: String
    let metric: Int
    /// likes | votes | points
    let metricKind: String
    let url: URL
    let context: String?
    let publishedAt: Date?
    let sentiment: Sentiment?
}

struct Keyword: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let label: String
    let polarity: Polarity
    let count: Int
    let likes: Int
    let commentIds: [String]
}

struct PlatformSplit: Codable, Hashable, Identifiable, Sendable {
    let platform: Platform
    let positive: Int
    let negative: Int
    let mixed: Int
    var id: String { platform.rawValue }
    var totals: LikesTotals { LikesTotals(positive: positive, negative: negative, mixed: mixed) }
}

struct LikesSplit: Codable, Hashable, Sendable {
    let total: LikesTotals
    let platforms: [PlatformSplit]
}

struct Insight: Codable, Hashable, Sendable {
    let summary: String
    let summaryCites: [Int]
    let commentsRead: Int
    let keywords: [Keyword]
    let split: LikesSplit
    let model: String
    let updatedAt: Date?

    var praised: [Keyword] { keywords.filter { $0.polarity == .positive } }
    var complaints: [Keyword] { keywords.filter { $0.polarity == .negative } }
}

enum Ownership: String, Codable, CaseIterable, Identifiable, Sendable {
    case owns, owned, tried
    var id: String { rawValue }
    var label: String {
        switch self {
        case .owns: "Owns it"
        case .owned: "Owned it"
        case .tried: "Tried it"
        }
    }
    var pickerLabel: String {
        switch self {
        case .owns: "I own it"
        case .owned: "I owned it"
        case .tried: "I tried it"
        }
    }
}

struct VouchReview: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let author: String?
    let text: String
    let ownership: Ownership
    var helpful: Int
    let sentiment: Sentiment?
    let createdAt: Date?
    let isMine: Bool
}

struct Offer: Codable, Hashable, Sendable {
    let storeId: String
    let url: URL
    let priceMin: Double?
    let priceMax: Double?
}

struct Store: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    /// Contains {q} for the product name.
    let searchURL: String
    let affiliate: Bool
}

struct ProductPage: Codable, Sendable {
    var product: ProductSummary
    var insight: Insight?
    var comments: [Comment]
    var reviews: [VouchReview]
    var offers: [Offer]

    init(product: ProductSummary, insight: Insight?, comments: [Comment], reviews: [VouchReview], offers: [Offer] = []) {
        self.product = product
        self.insight = insight
        self.comments = comments
        self.reviews = reviews
        self.offers = offers
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        product = try c.decode(ProductSummary.self, forKey: .product)
        insight = try c.decodeIfPresent(Insight.self, forKey: .insight)
        comments = try c.decodeIfPresent([Comment].self, forKey: .comments) ?? []
        reviews = try c.decodeIfPresent([VouchReview].self, forKey: .reviews) ?? []
        offers = try c.decodeIfPresent([Offer].self, forKey: .offers) ?? []
    }

    /// Platforms with ranked comments, in a fixed order.
    var platforms: [Platform] {
        Platform.ranked.filter { p in comments.contains { $0.platform == p } }
    }

    func comments(on platform: Platform) -> [Comment] {
        comments.filter { $0.platform == platform }.sorted { $0.metric > $1.metric }
    }
}


enum LookupRequest: Sendable {
    case query(String)
    case link(URL)
}

struct LookupResult: Codable, Sendable {
    let productId: String
    let name: String
}

/// Products for anything typed in search: catalogue matches first, then models found in shops.
struct FindResult: Codable, Sendable {
    let products: [ProductSummary]
    /// cache | live | catalogue | limit | error | demo
    let source: String
    /// Safe to show as is, e.g. why nothing was found.
    let message: String?
}

struct PhotoUpgrade: Codable, Sendable {
    let updated: Bool
    let product: ProductSummary?
}




/// What the server did when asked for a product's comments. `status`: fresh | updated | limit | unavailable.
struct CommentsRefresh: Codable, Sendable {
    let status: String
    let comments: Int

    var updated: Bool { status == "updated" }
}

/// The positive/negative bar: AI tags counted one comment, one vote (likes don't weigh in, so one viral comment can't swing it).
/// Shown only when it can be trusted; otherwise `reliable` is false and the page says why instead of drawing a bar.
struct Opinion: Hashable, Sendable {
    /// At least this many comments must give an opinion of the product.
    static let minimumOpinions = 10
    /// Of those, at least this many must be clearly positive or negative (not mixed).
    static let minimumClear = 8
    /// And they must come from at least this many videos or threads, so one creator's audience can't decide it.
    static let minimumSources = 2

    let counts: LikesTotals
    /// Comments the AI read, including ones with no opinion of the product (about the video, questions, jokes).
    let read: Int
    let sources: Int

    init(comments: [Comment]) {
        let tagged = comments.filter { $0.sentiment != nil }
        counts = LikesTotals(positive: tagged.filter { $0.sentiment == .positive }.count,
                             negative: tagged.filter { $0.sentiment == .negative }.count,
                             mixed: tagged.filter { $0.sentiment == .mixed }.count)
        read = comments.count
        sources = Set(tagged.map { "\($0.platform.rawValue)|\($0.context ?? $0.id)" }).count
    }

    var clear: Int { counts.positive + counts.negative }

    var reliable: Bool {
        counts.total >= Self.minimumOpinions && clear >= Self.minimumClear && sources >= Self.minimumSources
    }

    /// Share of positive among clearly positive or negative comments, 0...100.
    var positivePercent: Int { clear == 0 ? 0 : Int((Double(counts.positive) / Double(clear) * 100).rounded()) }
}
