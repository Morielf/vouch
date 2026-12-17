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
    func budgetTop10(category: String, min: Double, max: Double, sort: BudgetSort) async throws -> [ProductSummary]
    func suggestions(_ query: String) async throws -> [ProductSummary]
    /// Finds or creates the product and refreshes its comments. Can take several seconds.
    func lookup(_ request: LookupRequest) async throws -> LookupResult
    func productPage(_ id: String) async throws -> ProductPage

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
