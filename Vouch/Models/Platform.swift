import SwiftUI

/// Where a comment comes from. Each platform keeps its own count word and symbol,
/// because a YouTube like and a Stack Exchange vote are not the same thing.
enum Platform: String, Codable, CaseIterable, Identifiable, Sendable {
    case youtube, bluesky, stackexchange, hackernews, vouch

    /// Platforms with ranked comment lists, in display order.
    static let ranked: [Platform] = [.youtube, .bluesky, .stackexchange, .hackernews]

    var id: String { rawValue }

    var name: String {
        switch self {
        case .youtube: "YouTube"
        case .bluesky: "Bluesky"
        case .stackexchange: "Stack Exchange"
        case .hackernews: "Hacker News"
        case .vouch: "Vouch reviews"
        }
    }

    var shortName: String {
        switch self {
        case .stackexchange: "Stack Exch."
        case .hackernews: "HN"
        case .vouch: "Vouch"
        default: name
        }
    }

    var color: Color {
        switch self {
        case .youtube: Color(hex: 0xFF0033)
        case .bluesky: Color(hex: 0x1185FE)
        case .stackexchange: Color(hex: 0x3E7FCB)
        case .hackernews: Color(hex: 0xFF6600)
        case .vouch: .accentColor
        }
    }

    var metricSymbol: String {
        switch self {
        case .youtube, .vouch: "hand.thumbsup"
        case .bluesky: "heart"
        case .stackexchange: "arrowshape.up"
        case .hackernews: "arrowtriangle.up"
        }
    }

    func metricWord(_ n: Int) -> String {
        switch self {
        case .youtube, .bluesky: n == 1 ? "like" : "likes"
        case .stackexchange: n == 1 ? "vote" : "votes"
        case .hackernews: n == 1 ? "thread point" : "thread points"
        case .vouch: "found this helpful"
        }
    }

    var openLabel: String { "Open in \(name)" }

    /// Hacker News has no public comment scores, so it isn't counted in the likes split.
    var countsInSplit: Bool { self != .hackernews }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension Int {
    /// 4812 -> "4.8K", 12_400 -> "12K", 1_250_000 -> "1.3M"
    var shortCount: String {
        formatted(.number.notation(.compactName).precision(.significantDigits(1...2)))
    }
}
