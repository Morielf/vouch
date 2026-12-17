import SwiftUI

// Design B "Shop window" (prototype v4):
// - Image-first product cards on soft category-tinted plates, big verdict number.
// - Display headings in Bricolage Grotesque Bold (bundled, SIL OFL). Vouch's UI in SF Pro.
// - People's words (platform comments, Vouch reviews) in serif (New York).
// - Positive #1D7A4A, negative #B01E4F (raspberry, kept away from the coral accent), mixed is grey.
//   Always paired with a symbol or a word, never colour alone.
// - Accent: AccentColor asset (#C8361A light, #FF6E4F dark).
// - Dark mode: near-black page, raised surfaces, inverted (light) primary buttons, plates dimmed a little.

extension Color {
    static let positive = Color(light: 0x1D7A4A, dark: 0x3DD68C)
    static let negative = Color(light: 0xB01E4F, dark: 0xFF7AA5)
    static let mixed = Color(light: 0xAEAEB2, dark: 0x636366)

    /// Page background behind cards.
    static let page = Color(light: 0xF4F5F7, dark: 0x0F1014)
    /// Cards, rows and sheets.
    static let surface = Color(light: 0xFFFFFF, dark: 0x1B1D23)
    /// Strong fill for selected chips, the Buy bar and primary buttons: ink in light mode, near-white in dark.
    static let ink = Color(light: 0x15171C, dark: 0xF2F3F5)
    /// Drawings and text on top of a category plate.
    static let onPlate = Color(light: 0x1F2229, dark: 0xE6E8EC)
    /// Text on top of `ink`.
    static let onInk = Color(light: 0xFFFFFF, dark: 0x15171C)

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }

    static func sentiment(_ s: Sentiment?) -> Color {
        switch s {
        case .positive: .positive
        case .negative: .negative
        default: .mixed
        }
    }

    /// Soft plate colour behind a product drawing or photo, per category.
    static func plate(_ category: String?) -> Color {
        switch category {
        case "headphones", "audio": Color(light: 0xDDE5F0, dark: 0x27303C)
        case "earbuds": Color(light: 0xE6EAEE, dark: 0x2B3036)
        case "phones", "phones-tablets": Color(light: 0xE3EADF, dark: 0x29322A)
        case "tablets": Color(light: 0xE1E6EC, dark: 0x2A3038)
        case "vacuums": Color(light: 0xE4E2EC, dark: 0x2E2C38)
        case "coffee", "home": Color(light: 0xEDE3D6, dark: 0x362E25)
        case "fragrance", "beauty": Color(light: 0xF2E0D9, dark: 0x3A2B27)
        case "hair-tools": Color(light: 0xE9DDE9, dark: 0x352A35)
        default: Color(light: 0xE6E7EB, dark: 0x2C2E33)
        }
    }
}

extension Font {
    /// For people's words: comments and Vouch reviews.
    static func quote(_ style: Font.TextStyle = .body) -> Font {
        .system(style, design: .serif)
    }

    /// Bricolage Grotesque Bold for big headings. Scales with Dynamic Type.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        .custom("BricolageGrotesque-Bold", size: size, relativeTo: style)
    }
}

extension Sentiment {
    var symbol: String {
        switch self {
        case .positive: "plus.circle"
        case .negative: "minus.circle"
        case .mixed: "plusminus.circle"
        }
    }
}

extension Polarity {
    var color: Color { self == .positive ? .positive : .negative }
    var symbol: String { self == .positive ? "plus.circle" : "minus.circle" }
}

extension LikesTotals {
    /// Whole-number percent of likes on positive comments.
    var positivePercent: Int { Int((positiveShare * 100).rounded()) }
}
