import Foundation

/// Values from Config/Secrets.xcconfig, passed through Info.plist.
/// With no Supabase values the app runs in demo mode on the bundled sample catalogue.
enum AppConfig {
    private static func value(_ key: String) -> String? {
        guard let v = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = v.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty || trimmed.hasPrefix("$(") ? nil : trimmed
    }

    /// e.g. "abcd1234.supabase.co" (host only: "//" starts a comment in .xcconfig files)
    static var supabaseURL: URL? {
        guard let host = value("SUPABASE_HOST") else { return nil }
        return URL(string: host.hasPrefix("http") ? host : "https://\(host)")
    }

    static var supabaseAnonKey: String? { value("SUPABASE_ANON_KEY") }

    /// Amazon Associates tracking id, e.g. "vouch-21". Added to Amazon links as `tag=`.
    static var amazonAffiliateTag: String? { value("AMAZON_AFFILIATE_TAG") }

    static var isDemo: Bool { supabaseURL == nil || supabaseAnonKey == nil }
}
