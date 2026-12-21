import SwiftUI

/// Product page (design B v4). Order, as decided: photo and verdict %, AI summary of web reviews with good and bad
/// points (sample mode: of comments, with Known for further down), video reviews, specialist sites, Reddit/Amazon/TikTok links,
/// top comments per platform, Vouch reviews. The Buy bar stays fixed at the bottom.
struct ProductView: View {
    @Environment(AppStore.self) private var store
    let route: ProductRoute

    @State private var page: ProductPage?
    /// Live mode: the summary comes from web reviews, not from comments. Nil while it loads.
    @State private var webReviews: WebReviews?
    @State private var openPoint: WebReviews.Point?
    @State private var error: String?
    @State private var platform: Platform?
    @State private var filter: Sentiment?
    @State private var openKeyword: Keyword?
    @State private var openComment: Comment?
    /// Live mode: true while the server fetches and tags comments; asked once per page.
    @State private var loadingComments = false
    @State private var askedForComments = false
    /// Live mode: the server can't fetch comments (no YouTube key yet, or today's limit reached).
    @State private var commentsPaused = false
    @State private var showWrite = false
    @State private var showBuy = false
    @State private var showBoards = false
    @State private var showAlert = false
    @State private var showCompare = false
    @State private var showVideoInfo = false
    @State private var compareFull = false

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
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color.page)
        .navigationTitle(route.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if let page {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: shareText(page.product)) { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("Share")
                }
            }
        }
        .task { await load() }
        .sheet(item: $openKeyword) { k in
            if let page { KeywordSheet(keyword: k, page: page, open: { openKeyword = nil; openComment = $0 }) }
        }
        .sheet(item: $openPoint) { p in
            if let webReviews { WebPointSheet(point: p, reviews: webReviews) }
        }
        .sheet(item: $openComment) { CommentSheet(comment: $0) }
        .sheet(isPresented: $showWrite) {
            if let page { WriteReviewSheet(product: page.product) { Task { await load() } } }
        }
        .sheet(isPresented: $showBuy) {
            if let page { WhereToBuySheet(page: page) }
        }
        .sheet(isPresented: $showBoards) {
            if let page { SaveToBoardSheet(product: page.product) }
        }
        .sheet(isPresented: $showAlert) {
            if let page { PriceAlertSheet(product: page.product) }
        }
        .sheet(isPresented: $showCompare) { CompareSheet(anchor: page?.product) }
        .sheet(isPresented: $showVideoInfo) { VideoInfoSheet() }
        .alert("Compare is full", isPresented: $compareFull) {
            Button("Open Compare") { showCompare = true }
            Button("OK", role: .cancel) {}
        } message: {
            Text("You can compare up to \(AppStore.compareLimit) products. Remove one first.")
        }
    }

    // MARK: Content

    private func content(_ page: ProductPage) -> some View {
        let p = page.product
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Photo sized to stay sharp, clear of the status bar and the back and share buttons.
                ProductPlate(product: p, symbolSize: 110, topInset: 70)
                    .frame(height: 340)

                VStack(alignment: .leading, spacing: 0) {
                    top(page)
                    if store.isDemo { SampleDataBanner().padding(.top, 14) }

                    if !store.isDemo {
                        WebReviewsSection(reviews: webReviews) { openPoint = $0 }
                            .padding(.top, 18)
                    } else if let insight = page.insight {
                        SummaryCard(insight: insight, open: { openKeyword = $0 })
                            .padding(.top, 18)
                    } else {
                        noSummary(page).padding(.top, 18)
                    }

                    videos(p)

                    if store.isDemo, let insight = page.insight {
                        KnownForSection(insight: insight) { openKeyword = $0 }
                    }

                    specialists(p)
                    ElsewhereSection(productName: p.name)
                    CommentsSection(page: page, loading: loadingComments, paused: commentsPaused, platform: $platform, filter: $filter) { openComment = $0 }
                    VouchReviewsSection(page: page, write: { showWrite = true }, reload: { Task { await load() } })
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)
                .background(Color.page, in: UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
                .padding(.top, -28)
            }
            .padding(.bottom, 96)
        }
        .ignoresSafeArea(.container, edges: .top)
        .safeAreaInset(edge: .bottom) { buyBar(page) }
    }

    @ViewBuilder
    private func top(_ page: ProductPage) -> some View {
        let p = page.product
        VStack(alignment: .leading, spacing: 0) {
            Text([p.brand, store.category(p.categoryId)?.name].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(displayName(p))
                .font(.display(30, relativeTo: .title))
                .padding(.top, 2)
                .accessibilityAddTraits(.isHeader)

            actions(p).padding(.top, 14)

            OpinionSection(opinion: Opinion(comments: page.comments), loading: loadingComments)
                .padding(.top, 16)

            if store.isDemo, let insight = page.insight, !insight.keywords.isEmpty {
                HStack(spacing: 10) {
                    verdictCard("Loved for", insight.praised.prefix(2).map(\.label), .positive, insight.praised.first)
                    verdictCard("Watch out for", insight.complaints.prefix(2).map(\.label), .negative, insight.complaints.first)
                }
                .padding(.top, 16)
            }
        }
    }

    private func verdictCard(_ title: String, _ labels: [String], _ polarity: Polarity, _ keyword: Keyword?) -> some View {
        Button { if let keyword { openKeyword = keyword } } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(polarity.color)
                Text(labels.isEmpty ? "Nothing yet" : labels.joined(separator: ", "))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(polarity.color.opacity(0.1), in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(keyword == nil)
    }

    /// Like, Save, Alert, Compare: four equal buttons.
    private func actions(_ p: ProductSummary) -> some View {
        let liked = store.isLiked(p.id)
        let saved = store.isSaved(p.id)
        let alert = store.alert(for: p.id)
        let comparing = store.isComparing(p.id)
        return HStack(spacing: 8) {
            actionButton(liked ? "Liked" : "Like", liked ? "heart.fill" : "heart", on: liked) { store.toggleLiked(p) }
            actionButton(saved ? "Saved" : "Save", saved ? "bookmark.fill" : "bookmark", on: saved) { showBoards = true }
            actionButton(alert.map { "Under €\(Int($0.below))" } ?? "Alert", alert == nil ? "bell" : "bell.fill", on: alert != nil) { showAlert = true }
            actionButton(comparing ? "Compare \(store.compareList.count)" : "Compare", "square.split.2x1", on: comparing) {
                // Adding opens Compare straight away, with alternatives close in price and what people also looked at.
                if comparing || store.toggleCompare(p) { showCompare = true } else { compareFull = true }
            }
        }
    }

    private func actionButton(_ title: String, _ symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.body.weight(.medium))
                Text(title).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? Color.onInk : Color.primary)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(on ? Color.ink : Color.surface, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.primary.opacity(on ? 0 : 0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private func videos(_ p: ProductSummary) -> some View {
        if store.isDemo { sampleVideos(p) } else { youTubeLink(p) }
    }

    /// Live mode has no real video picks yet (they need the YouTube API key), so it never shows made-up ones:
    /// one honest link to YouTube's own search instead.
    @ViewBuilder
    private func youTubeLink(_ p: ProductSummary) -> some View {
        let q = "\(p.name) review".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "https://www.youtube.com/results?search_query=\(q)") {
            ShopSectionHeader(title: "Video reviews", note: "Opens YouTube") { EmptyView() }
            Link(destination: url) {
                Label("Watch “\(p.name)” reviews on YouTube", systemImage: "play.rectangle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
    }

    @ViewBuilder
    private func sampleVideos(_ p: ProductSummary) -> some View {
        let picks = VideoPick.samples(for: p)
        ShopSectionHeader(title: "Video reviews", note: "Sample picks") { EmptyView() }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(picks) { v in
                    if let url = v.url {
                        Link(destination: url) { videoCard(v, p) }.buttonStyle(.plain)
                    }
                }
            }
        }
        .scrollClipDisabled()
        Button("How videos are picked") { showVideoInfo = true }
            .font(.subheadline)
            .padding(.top, 8)
    }

    private func videoCard(_ v: VideoPick, _ p: ProductSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ProductPlate(product: p, symbolSize: 38, cornerRadius: 14)
                .frame(width: 180, height: 102)
                .overlay {
                    Image(systemName: "play.fill")
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(.black.opacity(0.6), in: .circle)
                }
                .overlay(alignment: .bottomTrailing) {
                    Text("\(v.minutes):\(String(format: "%02d", v.minutes * 7 % 60))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.7), in: .rect(cornerRadius: 4))
                        .padding(6)
                }
            Text(v.title).font(.footnote.weight(.semibold)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
            HStack(spacing: 0) {
                Text("\(v.channel) · \(v.views.shortCount) views")
                if v.sponsored { Text(" · Sponsored").fontWeight(.bold) }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .frame(width: 180)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func specialists(_ p: ProductSummary) -> some View {
        let sites = SpecialistSite.sites(for: p.categoryId)
        if !sites.isEmpty {
            ShopSectionHeader(title: "Specialist sites", note: store.category(p.categoryId).map { "Experts in \($0.name.lowercased())" }) { EmptyView() }
            ShopGroup {
                ForEach(Array(sites.enumerated()), id: \.element.id) { i, s in
                    if i > 0 { Divider().padding(.leading, 64) }
                    if let url = s.url(for: p.name) {
                        Link(destination: url) {
                            ShopRow(title: s.name, subtitle: s.what) {
                                Text(String(s.name.prefix(1)))
                                    .font(.headline)
                                    .foregroundStyle(Color.onInk)
                                    .frame(width: 36, height: 36)
                                    .background(Color.ink, in: .rect(cornerRadius: 10))
                            } trailing: {
                                Text("Opens \(s.domain)").font(.caption).foregroundStyle(.secondary)
                                Image(systemName: "arrow.up.forward").font(.footnote).foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            ShopFootnote("These sites don’t share reviews with apps, so tapping opens their page for this exact product.")
        }
    }

    private func noSummary(_ page: ProductPage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("No AI summary yet", systemImage: "sparkle").font(.subheadline.weight(.semibold))
            Text(page.comments.count < 3
                 ? "Vouch found too few comments to summarise. The comments it did find are below."
                 : "The summary is being written. Come back in a moment.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func buyBar(_ page: ProductPage) -> some View {
        Button { showBuy = true } label: {
            HStack(spacing: 12) {
                if let price = page.product.price {
                    Text("From \(price.min.formatted(.currency(code: price.currency).precision(.fractionLength(0)))) at \(store.stores.count) stores")
                        .fontWeight(.semibold)
                        .monospacedDigit()
                } else {
                    Text("Where to buy").fontWeight(.semibold)
                }
                Spacer()
                Text("Buy")
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .frame(height: 42)
                    .background(Color.accentColor, in: .capsule)
            }
            .foregroundStyle(Color.onInk)
            .padding(.leading, 20)
            .padding(.trailing, 6)
            .frame(height: 54)
            .background(Color.ink, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 6)
        // Fade the page out behind the bar so text never shows below it.
        .background {
            LinearGradient(stops: [.init(color: Color.page.opacity(0), location: 0), .init(color: Color.page, location: 0.35)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
        }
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
            if !store.isDemo, !askedForComments {
                askedForComments = true
                let id = p.product.id
                Task { await refreshComments(id) }
            }
            if !store.isDemo, webReviews?.status != .ok {
                let id = p.product.id
                Task { webReviews = await store.service.webReviews(id) }
            }
            // Products found in shops start with a small photo; the server fetches the big one once.
            if !store.isDemo, let better = await store.service.upgradePhoto(p.product.id) {
                page?.product = better
            }
        } catch {
            if page == nil { self.error = error.localizedDescription }
        }
    }

    /// Asks the server for real comments (it fetches them only when older than 3 days), then shows them.
    private func refreshComments(_ id: String) async {
        loadingComments = page?.comments.isEmpty ?? true
        let result = await store.service.refreshComments(id)
        commentsPaused = result?.status == "unavailable" || result?.status == "limit"
        if result?.updated == true, let fresh = try? await store.service.productPage(id) {
            page?.comments = fresh.comments
            page?.insight = fresh.insight
        }
        loadingComments = false
    }

    private func displayName(_ p: ProductSummary) -> String {
        if let brand = p.brand, p.name.hasPrefix(brand + " ") { return String(p.name.dropFirst(brand.count + 1)) }
        return p.name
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
    var open: (Keyword) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AILabel(detail: "of \(insight.commentsRead) top comments")
            summaryText
                .font(.body)
                .padding(.top, 9)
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
                ShopSectionHeader("Known for")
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
    var loading = false
    var paused = false
    /// nil = all platforms (top 3 each), otherwise that platform's top 20.
    @Binding var platform: Platform?
    @Binding var filter: Sentiment?
    var open: (Comment) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ShopSectionHeader("Top comments")
                .padding(.bottom, -10)

            if page.platforms.isEmpty, loading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Finding real comments on YouTube and other sites…").font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            } else if page.platforms.isEmpty, paused {
                Text("Vouch can’t fetch comments for this product right now. Try again later, or use the links above.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            } else if page.platforms.isEmpty {
                Text("No comments found on YouTube, Bluesky, Stack Exchange or Hacker News yet. Try the links above.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .card()
            } else {
                Picker("Show", selection: $filter) {
                    Text("All").tag(Sentiment?.none)
                    Text("Positive").tag(Sentiment?.some(.positive))
                    Text("Negative").tag(Sentiment?.some(.negative))
                }
                .pickerStyle(.segmented)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip("All", isOn: platform == nil) { platform = nil }
                        ForEach(page.platforms) { p in
                            Chip(title: "\(p.shortName) \(page.comments(on: p).count)", isOn: platform == p, leading: {
                                PlatformDot(platform: p)
                            }) { platform = p }
                        }
                    }
                }
                .scrollClipDisabled()

                ForEach(platform.map { [$0] } ?? page.platforms) { p in
                    let all = page.comments(on: p).filter { filter == nil || $0.sentiment == filter }
                    // One platform only (often just YouTube): show its whole list straight away.
                    let short = platform == nil && page.platforms.count > 1
                    let list = Array(all.prefix(short ? 3 : 20))
                    HStack {
                        PlatformDot(platform: p)
                        Text("Most \(p == .youtube || p == .bluesky ? "liked" : "voted") on \(p.name)")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if short, all.count > 3 {
                            Button("See all \(all.count)") { platform = p }.font(.subheadline)
                        }
                    }
                    .padding(.top, 8)
                    VStack(spacing: 0) {
                        if list.isEmpty {
                            Text("No comments match this filter.")
                                .font(.subheadline).foregroundStyle(.secondary).padding(18)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        let top = page.comments(on: p).first?.metric ?? 1
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
                            if i > 0 { Divider().padding(.leading, 18) }
                            CommentRow(comment: c, maxMetric: max(top, 1), isTop: c.metric == top) { open(c) }
                        }
                    }
                    .background(Color.surface, in: .rect(cornerRadius: 22))
                    if p == .hackernews {
                        Text("Hacker News doesn’t share comment scores, so these show the thread’s points and aren’t counted in the likes split.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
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
            ShopSectionHeader("More reviews elsewhere").padding(.bottom, -10)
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
            .background(Color.surface, in: .rect(cornerRadius: 22))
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
