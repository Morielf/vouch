import Foundation

/// Specialist review sites per category. None of them share reviews with apps,
/// so Vouch opens a search for the exact product on that site and never copies their text.
struct SpecialistSite: Identifiable, Hashable {
    let name: String
    let domain: String
    let what: String
    var id: String { domain }

    func url(for productName: String) -> URL? {
        var c = URLComponents(string: "https://www.google.com/search")
        c?.queryItems = [URLQueryItem(name: "q", value: "site:\(domain) \(productName)")]
        return c?.url
    }

    static func sites(for category: String?) -> [SpecialistSite] {
        switch category {
        case "headphones", "earbuds":
            [.init(name: "RTINGS", domain: "rtings.com", what: "Lab tests: sound, noise cancelling, battery"),
             .init(name: "What Hi-Fi?", domain: "whathifi.com", what: "Expert reviews and awards")]
        case "phones":
            [.init(name: "GSMArena", domain: "gsmarena.com", what: "Specs, tests and user opinions"),
             .init(name: "DXOMARK", domain: "dxomark.com", what: "Camera, battery and screen scores")]
        case "tablets":
            [.init(name: "GSMArena", domain: "gsmarena.com", what: "Specs, tests and user opinions")]
        case "vacuums":
            [.init(name: "RTINGS", domain: "rtings.com", what: "Lab tests: suction, pet hair, mapping"),
             .init(name: "Vacuum Wars", domain: "vacuumwars.com", what: "Hands-on tests and rankings")]
        case "coffee":
            [.init(name: "Home-Barista", domain: "home-barista.com", what: "Owners’ forum, long-term use"),
             .init(name: "CoffeeGeek", domain: "coffeegeek.com", what: "Machine and grinder reviews")]
        case "fragrance":
            [.init(name: "Fragrantica", domain: "fragrantica.com", what: "Notes, longevity and sillage votes"),
             .init(name: "Parfumo", domain: "parfumo.com", what: "Ratings and reviews by collectors"),
             .init(name: "Basenotes", domain: "basenotes.com", what: "Reviews and forum")]
        case "hair-tools":
            [.init(name: "Sephora", domain: "sephora.com", what: "Beauty reviews with photos"),
             .init(name: "Cult Beauty", domain: "cultbeauty.co.uk", what: "Beauty reviews")]
        default: []
        }
    }
}

/// A video review. In this version the picks are samples: tapping opens a YouTube search for the title.
/// Later the server picks them with the YouTube Data API (max 3, ranked, sponsored flagged).
struct VideoPick: Identifiable, Hashable {
    let id: String
    let title: String
    let channel: String
    let minutes: Int
    let views: Int
    let sponsored: Bool

    var url: URL? {
        var c = URLComponents(string: "https://www.youtube.com/results")
        c?.queryItems = [URLQueryItem(name: "search_query", value: title)]
        return c?.url
    }

    static func samples(for product: ProductSummary) -> [VideoPick] {
        let channels = ["Daily Gadget Notes", "Honest Unboxed", "Long-Term Lab", "Budget Picks EU", "The Slow Review", "Real Home Tests"]
        let h = product.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        var model = product.name
        if let brand = product.brand, model.hasPrefix(brand + " ") { model = String(model.dropFirst(brand.count + 1)) }
        let rows: [(String, Int, Int, Bool)] = [
            ("\(model): honest review after 3 months", 14, 21, false),
            ("\(model) vs the competition", 11, 9, false),
            ("Don’t buy the \(model) before watching", 8, 4, true),
        ]
        return rows.enumerated().map { i, r in
            VideoPick(id: "\(product.id)-v\(i)", title: r.0, channel: channels[(h + i * 2) % channels.count],
                      minutes: r.1 + h % 5, views: (r.2 * 10 + h % 90) * 1000 * (i == 0 ? 3 : 1), sponsored: r.3)
        }
    }
}
