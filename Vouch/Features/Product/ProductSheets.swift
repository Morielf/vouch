import SwiftUI

// MARK: - Keyword: the comments behind it

struct KeywordSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let keyword: Keyword
    let page: ProductPage
    var open: (Comment) -> Void

    private var comments: [Comment] {
        page.comments.filter { keyword.commentIds.contains($0.id) }
    }
    private var reviews: [VouchReview] {
        page.reviews.filter { keyword.commentIds.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("A \(keyword.polarity == .positive ? "praised topic" : "complaint") in \(keyword.count) of \(page.insight?.commentsRead ?? keyword.count) comments, found by AI. These comments have \(keyword.likes.shortCount) likes together.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                ForEach(Platform.ranked.filter { p in comments.contains { $0.platform == p } }) { p in
                    Section {
                        ForEach(comments.filter { $0.platform == p }.sorted { $0.metric > $1.metric }) { c in
                            Button { open(c) } label: { KeywordQuote(author: c.author, text: c.text, platform: p, metric: c.metric) }
                                .buttonStyle(.plain)
                        }
                    } header: {
                        HStack(spacing: 8) { PlatformDot(platform: p); Text(p.name) }
                    }
                }
                if !reviews.isEmpty {
                    Section("Vouch reviews") {
                        ForEach(reviews) { r in
                            KeywordQuote(author: r.author ?? "Vouch user", text: r.text, platform: .vouch, metric: r.helpful)
                        }
                    }
                }
            }
            .navigationTitle(keyword.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Image(systemName: keyword.polarity.symbol).foregroundStyle(keyword.polarity.color)
                        .accessibilityLabel(keyword.polarity == .positive ? "Praised" : "Complaint")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct KeywordQuote: View {
    let author: String
    let text: String
    let platform: Platform
    let metric: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Avatar(name: author, size: 28)
                Text(author).font(.subheadline.weight(.semibold))
                Spacer()
                MetricLabel(platform: platform, value: metric)
            }
            Text(text).font(.quote(.body))
        }
        .padding(.vertical, 4)
    }
}

// MARK: - How the likes split is counted

struct SplitDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let insight: Insight

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row(title: "All platforms", totals: insight.split.total, bold: true)
                }
                Section("Per platform") {
                    ForEach(insight.split.platforms) { p in
                        row(title: p.platform.name, totals: p.totals, dot: p.platform)
                    }
                }
                Section("How it’s counted") {
                    Text("The AI tags each comment as positive, negative or mixed. Its likes go to that side.")
                    Text("YouTube likes, Bluesky likes and Stack Exchange votes are added up as they are on each platform. Vouch reviews count with their Helpful votes.")
                    Text("Hacker News doesn’t share comment scores and Reddit is links only, so neither is counted.")
                    Text("Model: \(insight.model)").foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
            .navigationTitle("Likes split")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done", systemImage: "xmark") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(title: String, totals: LikesTotals, bold: Bool = false, dot: Platform? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let dot { PlatformDot(platform: dot) }
                Text(title).fontWeight(bold ? .semibold : .regular)
                Spacer()
                Text("\(Int((totals.positiveShare * 100).rounded()))% positive")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.positive)
            }
            LikesSplitBar(totals: totals, height: 8)
            LikesLegend(totals: totals)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - One comment

struct CommentSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let comment: Comment
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Avatar(name: comment.author, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(comment.author).font(.headline)
                            HStack(spacing: 6) {
                                PlatformDot(platform: comment.platform)
                                Text(comment.platform.name)
                                if let date = comment.publishedAt {
                                    Text("·")
                                    Text(date, format: .relative(presentation: .named))
                                }
                            }
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let s = comment.sentiment { SentimentTag(sentiment: s) }
                    }

                    Text(comment.text)
                        .font(.quote(.title3))
                        .textSelection(.enabled)

                    Label("\(comment.metric.formatted()) \(comment.platform.metricWord(comment.metric))",
                          systemImage: comment.platform.metricSymbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    if let context = comment.context {
                        Label(context, systemImage: comment.platform == .youtube ? "play.rectangle" : "text.bubble")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 14))
                    }

                    Button {
                        openURL(comment.url)
                    } label: {
                        Label(comment.platform.openLabel, systemImage: "arrow.up.forward.app")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)

                    HStack(spacing: 10) {
                        ShareLink(item: comment.url) {
                            Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                        }
                        Button {
                            UIPasteboard.general.string = "“\(comment.text)” — \(comment.author)\n\(comment.url.absoluteString)"
                            copied = true
                        } label: {
                            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc").frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    if comment.sentiment != nil {
                        Text("The Positive, Negative or Mixed tag is the AI’s reading of this comment.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(20)
            }
            .toolbar { Button("Done", systemImage: "xmark") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Where to buy (affiliate)

struct WhereToBuySheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let page: ProductPage

    private var mine: [Store] { store.stores.filter { store.savedStoreIds.contains($0.id) } }
    private var others: [Store] { store.stores.filter { !store.savedStoreIds.contains($0.id) }.sorted { $0.name < $1.name } }

    var body: some View {
        NavigationStack {
            List {
                // Earnings note first, before any store.
                Section {
                    Label {
                        Text("Vouch may earn a commission when you buy through these links. It doesn’t change the price you pay or which comments you see.")
                    } icon: {
                        Image(systemName: "info.circle")
                    }
                    .font(.subheadline)
                }

                if let price = page.product.price {
                    Section {
                        LabeledContent("Price range") { Text(price.formatted).monospacedDigit() }
                        Text(price.isSample
                             ? "Sample range for now. Check the store for today’s price."
                             : "Checked \(price.checkedAt?.formatted(.relative(presentation: .named)) ?? "recently"). Check the store for today’s price.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if !mine.isEmpty {
                    Section("My stores") { ForEach(mine) { storeRow($0) } }
                }
                Section(mine.isEmpty ? "Stores" : "Other stores") { ForEach(others) { storeRow($0) } }
            }
            .navigationTitle("Where to buy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done", systemImage: "xmark") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }

    private func storeRow(_ s: Store) -> some View {
        let offer = page.offers.first { $0.storeId == s.id }
        return HStack {
            if let url = Elsewhere.storeURL(s, productName: page.product.name, offer: offer) {
                Link(destination: url) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.name).foregroundStyle(.primary)
                        HStack(spacing: 6) {
                            if let lo = offer?.priceMin, let hi = offer?.priceMax {
                                Text(PriceRange.format(min: lo, max: hi, currency: page.product.price?.currency ?? "EUR")).monospacedDigit()
                            } else {
                                Text("Search the store")
                            }
                            if s.affiliate { Text("· Affiliate link") }
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            Button {
                store.toggleStore(s.id)
            } label: {
                Image(systemName: store.savedStoreIds.contains(s.id) ? "star.fill" : "star")
                    .foregroundStyle(store.savedStoreIds.contains(s.id) ? Color.accentColor : .secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(store.savedStoreIds.contains(s.id) ? "Remove from My stores" : "Add to My stores")
        }
    }
}
