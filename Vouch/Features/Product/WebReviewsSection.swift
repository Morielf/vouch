import SwiftUI

/// "What web reviews say": the AI summary plus up to five good and five bad points.
/// Tapping a point shows the words behind it and opens the review.
struct WebReviewsSection: View {
    /// Nil while the server is reading the reviews.
    let reviews: WebReviews?
    var open: (WebReviews.Point) -> Void

    var body: some View {
        if let reviews {
            if reviews.status == .ok { loaded(reviews) } else { note(for: reviews.status) }
        } else {
            HStack(spacing: 12) {
                ProgressView()
                Text("Reading web reviews…").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private func loaded(_ r: WebReviews) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 9) {
                AILabel(detail: "of \(r.sources?.count ?? 0) web reviews")
                if let lines = r.summary, !lines.isEmpty {
                    Text(lines.map(\.text).joined(separator: " ")).font(.body)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()

            list("What reviewers like", r.good, .positive)
            list("What they don’t like", r.bad, .negative)
            ShopFootnote(footnote(r))
        }
    }

    @ViewBuilder
    private func list(_ title: String, _ points: [WebReviews.Point], _ polarity: Polarity) -> some View {
        if !points.isEmpty {
            ShopSectionHeader(title)
            ShopGroup {
                ForEach(Array(points.enumerated()), id: \.element.id) { i, p in
                    if i > 0 { Divider().padding(.leading, 52) }
                    Button { open(p) } label: {
                        HStack(spacing: 14) {
                            Image(systemName: polarity.symbol).foregroundStyle(polarity.color).frame(width: 22)
                            Text(p.label).foregroundStyle(.primary).multilineTextAlignment(.leading)
                            Spacer()
                            Text(p.evidence.count == 1 ? "1 review" : "\(p.evidence.count) reviews")
                                .font(.footnote).foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 48)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows the reviews behind this")
                }
            }
        }
    }

    private func footnote(_ r: WebReviews) -> String {
        let base = "Written by AI from Google results for reviews. Tap a point to see the words behind it."
        let short = r.good.count < WebReviews.pointsPerSide || r.bad.count < WebReviews.pointsPerSide
        return short ? base + " Vouch only lists points a review really makes, so there can be fewer than five." : base
    }

    private func note(for status: WebReviews.Status) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("No AI summary yet", systemImage: "sparkle").font(.subheadline.weight(.semibold))
            Text(status == .empty ? "There aren’t enough reviews of this exact product on the web yet."
                 : status == .limit ? "Vouch has written as many summaries as it can today. Try again tomorrow."
                 : "Vouch couldn’t read the reviews just now. Try again in a moment.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// The exact words behind a point, each with a link to the review.
struct WebPointSheet: View {
    @Environment(\.dismiss) private var dismiss
    let point: WebReviews.Point
    let reviews: WebReviews

    var body: some View {
        NavigationStack {
            List {
                ForEach(point.evidence, id: \.self) { e in
                    if let source = reviews.source(e.source) {
                        Link(destination: source.url) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("“\(e.quote)”").font(.quote(.body)).foregroundStyle(Color.primary)
                                HStack(spacing: 6) {
                                    Text(source.site).fontWeight(.semibold)
                                    Image(systemName: "arrow.up.forward")
                                }
                                .font(.footnote)
                                Text(source.title).font(.footnote).foregroundStyle(Color.secondary).lineLimit(2)
                            }
                            .multilineTextAlignment(.leading)
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle(point.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Image(systemName: point.polarity.symbol).foregroundStyle(point.polarity.color)
                        .accessibilityLabel(point.polarity == .positive ? "Good point" : "Bad point")
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Done", systemImage: "xmark") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
