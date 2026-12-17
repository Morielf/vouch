import Foundation

/// Links to platforms that don't allow apps to read their comments: Reddit, Amazon, TikTok.
/// Vouch opens their own search instead, so there are no counts for them.
enum Elsewhere {
    struct Link: Identifiable, Hashable {
        let id: String
        let title: String
        let subtitle: String
        let symbol: String
        let url: URL
    }

    static func links(for productName: String) -> [Link] {
        let q = productName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? productName
        var out: [Link] = []
        if let u = URL(string: "https://www.reddit.com/search/?q=\(q)%20review&sort=top&t=year") {
            out.append(Link(id: "reddit", title: "Reddit threads", subtitle: "Top threads from the past year", symbol: "bubble.left.and.bubble.right", url: u))
        }
        if let u = affiliate(URL(string: "https://www.amazon.it/s?k=\(q)")) {
            out.append(Link(id: "amazon", title: "Amazon reviews", subtitle: "Customer reviews on Amazon", symbol: "cart", url: u))
        }
        if let u = URL(string: "https://www.tiktok.com/search?q=\(q)%20review") {
            out.append(Link(id: "tiktok", title: "TikTok videos", subtitle: "Review videos on TikTok", symbol: "play.rectangle", url: u))
        }
        return out
    }

    /// Store link for the product, with the affiliate tag for Amazon.
    static func storeURL(_ store: Store, productName: String, offer: Offer?) -> URL? {
        if let offer { return affiliate(offer.url) }
        let q = productName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? productName
        return affiliate(URL(string: store.searchURL.replacingOccurrences(of: "{q}", with: q)))
    }

    /// Adds `tag=<AMAZON_AFFILIATE_TAG>` to Amazon links when a tag is configured.
    static func affiliate(_ url: URL?) -> URL? {
        guard let url, let tag = AppConfig.amazonAffiliateTag,
              url.host()?.contains("amazon.") == true,
              var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        var items = (c.queryItems ?? []).filter { $0.name != "tag" }
        items.append(URLQueryItem(name: "tag", value: tag))
        c.queryItems = items
        return c.url ?? url
    }

    /// True when the text looks like a pasted product link.
    static func link(in text: String) -> URL? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.lowercased().hasPrefix("http"), let url = URL(string: t), url.host() != nil else { return nil }
        return url
    }
}
