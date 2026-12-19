import Foundation

/// The AI summary of web reviews for one product, written by the `review-summary` server function.
/// Every point comes with the review pages that say it.
struct WebReviews: Codable, Hashable, Sendable {
    enum Status: String, Codable, Sendable {
        /// Not enough reviews on the web; today's allowance is used up; or the service is down.
        case ok, empty, limit, unavailable
    }
    struct Line: Codable, Hashable, Sendable {
        let text: String
        let sources: [String]
    }
    struct Evidence: Codable, Hashable, Sendable {
        let source: String
        let quote: String
    }
    struct Point: Codable, Hashable, Identifiable, Sendable {
        let id: String
        let label: String
        let polarity: Polarity
        let evidence: [Evidence]
    }
    struct Source: Codable, Hashable, Identifiable, Sendable {
        let id: String
        let url: URL
        let site: String
        let title: String
    }

    static let pointsPerSide = 5

    let status: Status
    var summary: [Line]?
    var points: [Point]?
    var sources: [Source]?

    var good: [Point] { (points ?? []).filter { $0.polarity == .positive } }
    var bad: [Point] { (points ?? []).filter { $0.polarity == .negative } }

    func source(_ id: String) -> Source? { sources?.first { $0.id == id } }
}
