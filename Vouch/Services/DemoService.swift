import Foundation

/// Runs the whole app on Resources/SampleData.json, with no network.
/// The person's own data lives in `LocalStore`, not here.
actor DemoService: VouchService {
    nonisolated let isDemo = true

    private struct DemoPage: Codable {
        var insight: Insight?
        var comments: [Comment]
        var reviews: [VouchReview]
    }

    private struct SampleFile: Codable {
        let categories: [ProductCategory]
        let products: [ProductSummary]
        let pages: [String: DemoPage]
        let stores: [Store]
    }

    private let data: SampleFile
    private let pages: [String: DemoPage]

    init() {
        let url = Bundle.main.url(forResource: "SampleData", withExtension: "json")!
        // The sample file ships with the app, so a decode failure is a programming error.
        data = try! JSON.decoder.decode(SampleFile.self, from: Data(contentsOf: url))
        pages = data.pages
    }

    // MARK: Catalogue

    func categories() async throws -> [ProductCategory] { data.categories }

    func stores() async throws -> [Store] { data.stores.sorted { $0.name < $1.name } }

    func categoryProducts(_ slug: String) async throws -> [ProductSummary] {
        let slugs = Set([slug] + data.categories.filter { $0.parentId == slug }.map(\.slug))
        return data.products
            .filter { slugs.contains($0.categoryId ?? "") }
            .sorted { $0.likes.positive > $1.likes.positive }
    }

    func budgetTop10(category: String, min: Double, max: Double, sort: BudgetSort) async throws -> [ProductSummary] {
        try await Task.sleep(for: .milliseconds(250))
        let inRange = try await categoryProducts(category).filter { p in
            guard let price = p.price else { return false }
            return price.min <= max && price.max >= min
        }
        let sorted: [ProductSummary] = switch sort {
        case .praised: inRange.sorted { $0.likes.positive > $1.likes.positive }
        case .fewestComplaints: inRange.sorted { share($0) > share($1) }
        }
        return Array(sorted.prefix(10))
    }

    private func share(_ p: ProductSummary) -> Double {
        let d = p.likes.positive + p.likes.negative
        return d == 0 ? 0 : Double(p.likes.positive) / Double(d)
    }

    func suggestions(_ query: String) async throws -> [ProductSummary] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return data.products.filter { p in
            let name = (p.name + " " + (p.brand ?? "")).lowercased()
            return words.allSatisfy { name.contains($0) }
        }.prefix(8).map { $0 }
    }

    func lookup(_ request: LookupRequest) async throws -> LookupResult {
        // Pretend to search the platforms, so the loading state can be seen.
        try await Task.sleep(for: .seconds(1.4))
        let text: String = switch request {
        case .query(let q): q
        case .link(let url): url.pathComponents.joined(separator: " ").replacingOccurrences(of: "-", with: " ")
        }
        if let match = try await suggestions(text).first ?? bestWordMatch(text) {
            return LookupResult(productId: match.id, name: match.name)
        }
        throw VouchError(message: "Demo mode only knows the \(data.products.count) sample products. Try “Sony”, “AirPods” or “Airwrap”, or browse Discover.")
    }

    private func bestWordMatch(_ text: String) -> ProductSummary? {
        let words = Set(text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count > 2 })
        return data.products.max { a, b in score(a, words) < score(b, words) }.flatMap { score($0, words) > 0 ? $0 : nil }
    }

    private func score(_ p: ProductSummary, _ words: Set<String>) -> Int {
        let name = Set(p.name.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        return name.intersection(words).count
    }

    func productPage(_ id: String) async throws -> ProductPage {
        guard let product = data.products.first(where: { $0.id == id }), let page = pages[id] else { throw VouchError.notFound }
        return ProductPage(product: product, insight: page.insight, comments: page.comments, reviews: page.reviews)
    }
}

/// Basic checks before a review is kept on the phone.
enum ReviewRules {
    static let minLength = 20
    static let maxLength = 2000

    static func problem(with text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count < minLength { return "Write at least \(minLength) characters." }
        if t.count > maxLength { return "Keep it under 2,000 characters." }
        if t.range(of: #"(https?://|www\.|\.com\b|\.it\b|\.de\b|@\w+\.\w+)"#, options: [.regularExpression, .caseInsensitive]) != nil {
            return "Reviews can’t contain links or email addresses."
        }
        if t.range(of: #"(.)\1{6,}"#, options: .regularExpression) != nil { return "Please remove the repeated characters." }
        let letters = t.filter(\.isLetter)
        if letters.count > 20, Double(letters.filter(\.isUppercase).count) / Double(letters.count) > 0.7 {
            return "Please don’t write in all capitals."
        }
        if t.range(of: #"\+?\d[\d\s().-]{8,}\d"#, options: .regularExpression) != nil { return "Reviews can’t contain phone numbers." }
        return nil
    }
}
