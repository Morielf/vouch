import SwiftUI

/// Product page (design v3): AI summary and likes split, Known for, top comments per platform,
/// Elsewhere links, Vouch reviews, and a Where to buy bar.
struct ProductView: View {
    @Environment(AppStore.self) private var store
    let route: ProductRoute

    @State private var page: ProductPage?
    @State private var error: String?
    @State private var platform: Platform = .youtube
    @State private var filter: Sentiment?
    @State private var openKeyword: Keyword?
    @State private var openComment: Comment?
    @State private var showSplit = false
    @State private var showWrite = false
    @State private var showBuy = false

    var body: some View {
        Group {
            if let page {
                content(page)
            } else if let error {
                ContentUnavailableView {
                    Label("Couldn’t load this product", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error)
                } actions: {
                    Button("Try again") { Task { await load() } }.buttonStyle(.borderedProminent)
                }
            } else {
                loadingSkeleton
            }
        }
        .navigationTitle(route.name)
        .navigationBarTitleDisplayMode(.large)
        .background(Color(.systemGroupedBackground))
        .toolbar {
            if let page {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        store.toggleLiked(page.product)
                    } label: {
                        Image(systemName: store.isLiked(page.product.id) ? "heart.fill" : "heart")
                    }
                    .accessibilityLabel(store.isLiked(page.product.id) ? "Unlike" : "Like")
                    Button {
                        store.toggleSaved(page.product)
                    } label: {
                        Image(systemName: store.isSaved(page.product.id) ? "bookmark.fill" : "bookmark")
                    }
                    .accessibilityLabel(store.isSaved(page.product.id) ? "Remove from Saved" : "Save")
                    ShareLink(item: shareText(page.product)) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $openKeyword) { k in
            if let page { KeywordSheet(keyword: k, page: page, open: { openKeyword = nil; openComment = $0 }) }
        }
        .sheet(item: $openComment) { CommentSheet(comment: $0) }
        .sheet(isPresented: $showSplit) {
            if let insight = page?.insight { SplitDetailSheet(insight: insight) }
        }
        .sheet(isPresented: $showWrite) {
            if let page { WriteReviewSheet(product: page.product) { Task { await load() } } }
        }
        .sheet(isPresented: $showBuy) {
            if let page { WhereToBuySheet(page: page) }
        }
    }

    // MARK: Content

    private func content(_ page: ProductPage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(page)
                if store.isDemo { SampleDataBanner().padding(.top, 12) }

                if let insight = page.insight {
                    SummaryCard(insight: insight, showSplit: { showSplit = true })
                        .padding(.top, 14)
                    KnownForSection(insight: insight) { openKeyword = $0 }
                } else {
                    noSummary(page).padding(.top, 14)
                }

                CommentsSection(page: page, platform: $platform, filter: $filter) { openComment = $0 }
                ElsewhereSection(productName: page.product.name)
                VouchReviewsSection(page: page, write: {
                    showWrite = true
                }, reload: { Task { await load() } })
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 90)
        }
        .safeAreaInset(edge: .bottom) { buyBar(page) }
    }

    private func header(_ page: ProductPage) -> some View {
        HStack(spacing: 10) {
            if let name = store.category(page.product.categoryId)?.name {
                Text(name)
            }
            if let updated = page.insight?.updatedAt {
                Text("Updated \(updated, format: .relative(presentation: .named))")
            }
            Spacer()
            if let price = page.product.price { PriceTag(price: price) }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }

    private func noSummary(_ page: ProductPage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("No AI summary yet", systemImage: "sparkle").font(.subheadline.weight(.semibold))
            Text(page.comments.count < 3
                 ? "Vouch found too few comments to summarise. The comments it did find are below."
                 : "The summary is being written. Pull down to refresh in a moment.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func buyBar(_ page: ProductPage) -> some View {
        Button { showBuy = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "bag")
                Text("Where to buy").fontWeight(.semibold)
                if let price = page.product.price {
                    Text(price.formatted).foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
                Text("Buy")
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 38)
                    .background(Color.accentColor, in: .capsule)
            }
            .padding(.leading, 18)
            .padding(.trailing, 7)
            .frame(height: 52)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(in: .capsule)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private var loadingSkeleton: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                RoundedRectangle(cornerRadius: 26).frame(height: 190)
                RoundedRectangle(cornerRadius: 8).frame(width: 120, height: 20)
                HStack { ForEach(0..<3, id: \.self) { _ in Capsule().frame(width: 100, height: 32) } }
                ForEach(0..<3, id: \.self) { _ in RoundedRectangle(cornerRadius: 20).frame(height: 110) }
            }
            .foregroundStyle(Color(.secondarySystemGroupedBackground))
            .padding(16)
        }
        .redacted(reason: .placeholder)
        .accessibilityLabel("Loading")
    }

    // MARK: Data

    private func load() async {
        do {
            var p = try await store.service.productPage(route.id)
            // Your own review is kept on this phone; show it first.
            if let mine = store.myReview(for: p.product.id) { p.reviews.insert(mine, at: 0) }
            page = p
            store.recordView(p.product)
            error = nil
            if !p.platforms.contains(platform), let first = p.platforms.first { platform = first }
        } catch {
            if page == nil { self.error = error.localizedDescription }
        }
    }

    private func shareText(_ p: ProductSummary) -> String {
        var lines = ["\(p.name) on Vouch"]
        if let praise = p.topPraise { lines.append("+ “\(praise.text)”") }
        if let complaint = p.topComplaint { lines.append("− “\(complaint.text)”") }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Summary

struct SummaryCard: View {
    let insight: Insight
    var showSplit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AILabel(detail: "of \(insight.commentsRead) top comments")
            summaryText
                .font(.body)
                .padding(.top, 9)

            Divider().padding(.vertical, 13)

            let t = insight.split.total
            Text("\(Int((t.positiveShare * 100).rounded()))% of likes back positive comments")
                .font(.headline)
            LikesSplitBar(totals: t).padding(.top, 10)
            LikesLegend(totals: t).padding(.top, 9)
            Button("How this is counted", action: showSplit)
                .font(.footnote)
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// Each sentence ends in a small count of the comments behind it.
    private var summaryText: Text {
        let sentences = splitSentences(insight.summary)
        guard sentences.count == insight.summaryCites.count, !sentences.isEmpty else { return Text(insight.summary) }
        var out = Text("")
        for (i, s) in sentences.enumerated() {
            let cite = Text(" \(Image(systemName: "text.bubble"))\u{2009}\(insight.summaryCites[i])")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            out = Text("\(out)\(i > 0 ? " " : "")\(s)\(cite)")
        }
        return out
    }

    private func splitSentences(_ text: String) -> [String] {
        var parts: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sub, _, _, _ in
            if let s = sub?.trimmingCharacters(in: .whitespaces), !s.isEmpty { parts.append(s) }
        }
        return parts
    }
}

struct KnownForSection: View {
    let insight: Insight
    var open: (Keyword) -> Void

    var body: some View {
        if !insight.keywords.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Known for").font(.title3.weight(.semibold)).padding(.top, 22)
                if !insight.praised.isEmpty {
                    Text("Praised").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    FlowLayout(spacing: 7) { ForEach(insight.praised) { k in KeywordChip(keyword: k) { open(k) } } }
                }
                if !insight.complaints.isEmpty {
                    Text("Complaints").font(.footnote.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
                    FlowLayout(spacing: 7) { ForEach(insight.complaints) { k in KeywordChip(keyword: k) { open(k) } } }
                }
            }
        }
    }
}

// MARK: - Comments, one list per platform

struct CommentsSection: View {
    let page: ProductPage
    @Binding var platform: Platform
    @Binding var filter: Sentiment?
    var open: (Comment) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Top comments").font(.title3.weight(.semibold))
                Spacer()
                Menu {
                    Picker("Show", selection: $filter) {
                        Text("All").tag(Sentiment?.none)
                        ForEach(Sentiment.allCases) { Text($0.label).tag(Sentiment?.some($0)) }
                    }
                } label: {
                    Label(filter?.label ?? "All", systemImage: "line.3.horizontal.decrease.circle")
                        .font(.subheadline)
                }
            }
            .padding(.top, 24)

            if page.platforms.isEmpty {
                Text("No comments found on YouTube, Bluesky, Stack Exchange or Hacker News yet. Try the links below.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .card()
            } else {
                Picker("Platform", selection: $platform) {
                    ForEach(page.platforms) { p in
                        Text("\(p.shortName) \(page.comments(on: p).count)").tag(p)
                    }
                }
                .pickerStyle(.segmented)

                let list = page.comments(on: platform).filter { filter == nil || $0.sentiment == filter }
                VStack(spacing: 0) {
                    if list.isEmpty {
                        Text("No \(filter?.label.lowercased() ?? "") comments on \(platform.name).")
                            .font(.subheadline).foregroundStyle(.secondary).padding(18)
                    }
                    let top = list.first?.metric ?? 1
                    ForEach(Array(list.prefix(10).enumerated()), id: \.element.id) { i, c in
                        if i > 0 { Divider().padding(.leading, 18) }
                        CommentRow(comment: c, maxMetric: max(top, 1), isTop: i == 0) { open(c) }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))

                if platform == .hackernews {
                    Text("Hacker News doesn’t share comment scores, so these show the thread’s points and aren’t counted in the likes split.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct CommentRow: View {
    let comment: Comment
    let maxMetric: Int
    let isTop: Bool
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Avatar(name: comment.author, size: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(comment.author).font(.subheadline.weight(.semibold)).lineLimit(1)
                        if let date = comment.publishedAt {
                            Text(date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if let s = comment.sentiment { SentimentTag(sentiment: s) }
                    MetricLabel(platform: comment.platform, value: comment.metric)
                }
                Text(comment.text)
                    .font(.quote(.body))
                    .lineLimit(6)
                    .multilineTextAlignment(.leading)
                // Like bar: this comment's count against the platform's top comment.
                GeometryReader { g in
                    Capsule().fill(isTop ? Color.accentColor : Color(.tertiaryLabel))
                        .frame(width: max(g.size.width * CGFloat(comment.metric) / CGFloat(maxMetric), 6))
                }
                .frame(height: 3)
                .accessibilityHidden(true)
                if let context = comment.context {
                    Label(context, systemImage: comment.platform == .youtube ? "play.rectangle" : "text.bubble")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(18)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Link(destination: comment.url) { Label(comment.platform.openLabel, systemImage: "arrow.up.forward.app") }
            Button { UIPasteboard.general.string = "“\(comment.text)” — \(comment.author)\n\(comment.url.absoluteString)" } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            ShareLink(item: comment.url) { Label("Share", systemImage: "square.and.arrow.up") }
        }
    }
}

// MARK: - Elsewhere

struct ElsewhereSection: View {
    let productName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Elsewhere").font(.title3.weight(.semibold)).padding(.top, 24)
            VStack(spacing: 0) {
                ForEach(Array(Elsewhere.links(for: productName).enumerated()), id: \.element.id) { i, l in
                    if i > 0 { Divider().padding(.leading, 54) }
                    Link(destination: l.url) {
                        HStack(spacing: 14) {
                            Image(systemName: l.symbol).frame(width: 24).foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l.title).foregroundStyle(.primary)
                                Text(l.subtitle).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.forward").font(.footnote).foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
            Text("Reddit, Amazon and TikTok don’t let other apps read their comments, so Vouch opens their own pages and shows no counts for them.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Flow layout for chips

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for (i, sub) in subviews.enumerated() {
            let size = sub.sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var r = rows[rows.count - 1]
            r.width = r.indices.isEmpty ? size.width : r.width + spacing + size.width
            r.height = max(r.height, size.height)
            r.indices.append(i)
            rows[rows.count - 1] = r
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}
