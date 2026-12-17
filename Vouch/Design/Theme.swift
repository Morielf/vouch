import SwiftUI

// Design v3 rules:
// - People's words (platform comments, Vouch reviews) are serif (New York). Vouch and the AI are sans (SF Pro).
// - AI text always sits under the sparkle and the "AI summary" label.
// - Positive #1D7A4A, negative #B01E4F (raspberry, kept away from the coral accent), mixed is grey.
//   Always paired with a plus/minus symbol or a word, never colour alone.
// - Accent: AccentColor asset (#C8361A light, #FF6E4F dark).

extension Color {
    static let positive = Color(light: 0x1D7A4A, dark: 0x4CD787)
    static let negative = Color(light: 0xB01E4F, dark: 0xFF6B8E)
    static let mixed = Color.secondary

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
}

extension Font {
    /// For people's words: comments and Vouch reviews.
    static func quote(_ style: Font.TextStyle = .body) -> Font {
        .system(style, design: .serif)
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
