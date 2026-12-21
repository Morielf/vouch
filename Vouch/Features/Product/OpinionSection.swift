import SwiftUI

/// Green/red bar of what commenters think, under the product name. Drawn only when `Opinion.reliable`;
/// otherwise one quiet line says why there's no bar, so a handful of comments never looks like a verdict.
struct OpinionSection: View {
    let opinion: Opinion
    /// True while the server is fetching and tagging comments for the first time.
    let loading: Bool

    var body: some View {
        if opinion.reliable {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    Text("\(opinion.positivePercent)%")
                        .font(.display(54))
                        .foregroundStyle(Color.positive)
                        .monospacedDigit()
                    Text("of \(opinion.clear) commenters with a clear opinion are positive")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                OpinionBar(positive: opinion.counts.positive, negative: opinion.counts.negative)
                    .padding(.top, 4)
                HStack(spacing: 14) {
                    legend(.positive, "\(opinion.counts.positive) positive", "hand.thumbsup.fill")
                    legend(.negative, "\(opinion.counts.negative) negative", "hand.thumbsdown.fill")
                    if opinion.counts.mixed > 0 { legend(.secondary, "\(opinion.counts.mixed) mixed", "circle.lefthalf.filled") }
                }
                .font(.footnote.weight(.medium))
                .padding(.top, 8)
                Text("AI read \(opinion.read) real comments and tagged each one. Comments about the video rather than the product, and mixed ones, aren’t in the bar.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
            }
        } else if loading {
            HStack(spacing: 10) {
                ProgressView()
                Text("Reading comments on YouTube…").font(.subheadline).foregroundStyle(.secondary)
            }
        } else if opinion.read > 0 {
            Label {
                Text("No positive/negative bar yet. Only \(opinion.counts.total) of \(opinion.read) comments give a clear opinion of this product; Vouch waits for \(Opinion.minimumOpinions), from at least \(Opinion.minimumSources) videos, so the bar isn’t misleading.")
            } icon: {
                Image(systemName: "chart.bar.xaxis")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    private func legend(_ color: Color, _ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .foregroundStyle(color)
            .monospacedDigit()
    }
}

/// Two-part bar: green share positive, red share negative. Mixed comments are left out.
struct OpinionBar: View {
    let positive: Int
    let negative: Int
    var height: CGFloat = 10

    var body: some View {
        let total = max(positive + negative, 1)
        GeometryReader { geo in
            let w = max(geo.size.width - 2, 0)
            HStack(spacing: 2) {
                Rectangle().fill(Color.positive).frame(width: w * CGFloat(positive) / CGFloat(total))
                Rectangle().fill(Color.negative).frame(width: w * CGFloat(negative) / CGFloat(total))
            }
        }
        .frame(height: height)
        .clipShape(.capsule)
        .background(Color(.tertiarySystemFill), in: .capsule)
        .accessibilityElement()
        .accessibilityLabel("\(positive) positive and \(negative) negative comments")
    }
}
