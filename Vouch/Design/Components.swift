import SwiftUI

/// "Positive" / "Negative" / "Mixed" tag the AI puts on each comment.
struct SentimentTag: View {
    let sentiment: Sentiment

    var body: some View {
        Text(sentiment.label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.sentiment(sentiment))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.sentiment(sentiment).opacity(0.12), in: .rect(cornerRadius: 6))
            .accessibilityLabel("AI tag: \(sentiment.label)")
    }
}

/// "Known for" chip: plus or minus symbol, topic, number of comments.
struct KeywordChip: View {
    let keyword: Keyword
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: keyword.polarity.symbol)
                Text(keyword.label)
                Text("\(keyword.count)").opacity(0.7).monospacedDigit()
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(keyword.polarity.color)
            .padding(.leading, 8)
            .padding(.trailing, 11)
            .frame(minHeight: 32)
            .background(keyword.polarity.color.opacity(0.1), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(keyword.polarity == .positive ? "Praised" : "Complaint"): \(keyword.label), \(keyword.count) comments")
    }
}

/// Stacked bar: share of likes on positive, negative and mixed comments.
struct LikesSplitBar: View {
    let totals: LikesTotals
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width - 4, 0)
            HStack(spacing: 2) {
                segment(.positive, totals.positiveShare * w)
                segment(.negative, totals.negativeShare * w)
                segment(.mixed.opacity(0.5), totals.mixedShare * w)
            }
        }
        .frame(height: height)
        .clipShape(.capsule)
        .background(Color(.tertiarySystemFill), in: .capsule)
        .accessibilityElement()
        .accessibilityLabel("Positive \(Int((totals.positiveShare * 100).rounded())) percent, negative \(Int((totals.negativeShare * 100).rounded())) percent, mixed \(Int((totals.mixedShare * 100).rounded())) percent of likes")
    }

    private func segment(_ color: Color, _ width: CGFloat) -> some View {
        Rectangle().fill(color).frame(width: max(width, 0))
    }
}

struct LikesLegend: View {
    let totals: LikesTotals

    var body: some View {
        HStack(spacing: 14) {
            item(.positive, "Positive", totals.positive)
            item(.negative, "Negative", totals.negative)
            item(.mixed.opacity(0.5), "Mixed", totals.mixed)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.secondary)
        .monospacedDigit()
    }

    private func item(_ color: Color, _ label: String, _ n: Int) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
            Text("\(label) \(n.shortCount)")
        }
    }
}

/// Platform's own symbol and count, e.g. thumbs up 4.8K.
struct MetricLabel: View {
    let platform: Platform
    let value: Int

    var body: some View {
        Label {
            Text(value.shortCount).monospacedDigit()
        } icon: {
            Image(systemName: platform.metricSymbol)
        }
        .labelStyle(.titleAndIcon)
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.secondary)
        .accessibilityLabel("\(value.formatted()) \(platform.metricWord(value)) on \(platform.name)")
    }
}

struct PlatformDot: View {
    let platform: Platform
    var body: some View {
        Circle().fill(platform.color).frame(width: 8, height: 8).accessibilityHidden(true)
    }
}

/// Initials in a coloured circle (platform avatars aren't fetched).
struct Avatar: View {
    let name: String
    var size: CGFloat = 32
    private static let palette: [UInt32] = [0x5E5CE6, 0xFF6482, 0x30B0C7, 0xFF9F0A, 0x34C759, 0xBF5AF2, 0x64D2FF, 0xAC8E68]

    var body: some View {
        let clean = name.trimmingCharacters(in: CharacterSet(charactersIn: "@ "))
        let initials = clean.split(whereSeparator: { !$0.isLetter }).prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        // Stable across launches (String.hashValue isn't).
        let color = Self.palette[clean.unicodeScalars.reduce(0) { $0 &+ Int($1.value) } % Self.palette.count]
        Text(initials.isEmpty ? "?" : initials)
            .font(.system(size: size * 0.39, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color(hex: color), in: .circle)
            .accessibilityHidden(true)
    }
}

/// The sparkle + "AI summary" label that every piece of AI text sits under.
struct AILabel: View {
    let detail: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkle")
            Text("AI summary").fontWeight(.semibold).foregroundStyle(.primary)
            Text(detail).foregroundStyle(.secondary)
        }
        .font(.footnote)
    }
}

struct PriceTag: View {
    let price: PriceRange

    var body: some View {
        Text(price.formatted)
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color(.tertiarySystemFill), in: .capsule)
            .accessibilityLabel("Price range \(price.formatted)\(price.isSample ? ", sample price" : "")")
    }
}

/// Shown on every screen in demo mode.
struct SampleDataBanner: View {
    var body: some View {
        Label("Sample data. Add your Supabase keys to see live comments.", systemImage: "info.circle")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
    }
}

/// One praise or complaint line: symbol, quote in serif, platform count.
struct QuoteLine: View {
    let quote: Quote
    let polarity: Polarity
    var lineLimit = 2

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: polarity.symbol)
                .foregroundStyle(polarity.color)
                .font(.subheadline)
                .accessibilityLabel(polarity == .positive ? "Top praise" : "Top complaint")
            VStack(alignment: .leading, spacing: 3) {
                Text(quote.text)
                    .font(.quote(.subheadline))
                    .lineLimit(lineLimit)
                MetricLabel(platform: quote.platform, value: quote.likes)
            }
        }
    }
}

/// Product row used in Discover, categories and Saved.
struct ProductRow: View {
    let product: ProductSummary
    var rank: Int? = nil
    var showQuotes = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let rank {
                Text("\(rank)")
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(rank <= 3 ? Color.accentColor : .secondary)
                    .frame(width: 26, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(product.name).font(.headline).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if let price = product.price {
                        Text(price.formatted).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                }
                if product.likes.total > 0 {
                    HStack(spacing: 8) {
                        LikesSplitBar(totals: product.likes, height: 6).frame(maxWidth: 120)
                        Text("\(Int((product.likes.positiveShare * 100).rounded()))% of likes positive")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if showQuotes {
                    if let praise = product.topPraise { QuoteLine(quote: praise, polarity: .positive) }
                    if let complaint = product.topComplaint { QuoteLine(quote: complaint, polarity: .negative) }
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }
}

extension View {
    /// Grouped card background used for the summary and budget cards.
    func card() -> some View {
        padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
    }
}
