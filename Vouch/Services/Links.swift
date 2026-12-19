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

    /// Vouch's amazon.it Associates tracking id. Public (it appears in every link), so it lives in code
    /// as a fallback for builds where AMAZON_AFFILIATE_TAG is empty.
    static let defaultAmazonItTag = "vouchapp0e-21"

    /// Affiliate tags per Amazon store. Associates tags only earn on the store they were made for,
    /// so other countries (amazon.de, .fr, .es…) get their own tag later, e.g. through OneLink.
    static var amazonTags: [String: String] {
        var tags: [String: String] = [:]
        tags["amazon.it"] = AppConfig.amazonAffiliateTag ?? defaultAmazonItTag
        return tags
    }

    /// Adds the store's `tag=` to Amazon links when that store has a tag.
    static func affiliate(_ url: URL?) -> URL? {
        guard let url, let host = url.host()?.lowercased(),
              let tag = amazonTags.first(where: { host == $0.key || host.hasSuffix("." + $0.key) })?.value,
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
