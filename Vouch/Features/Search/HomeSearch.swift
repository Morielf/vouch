import SwiftUI

/// The search bar on Home. Tapping it turns Home into search: the dropdown (paste a link, recent
/// searches) sits right under the field, and typing shows matching products as a grid with Filters and Sort.
struct HomeSearch: View {
    @Environment(AppStore.self) private var store
    @Binding var path: NavigationPath
    @Binding var active: Bool
    @Binding var searching: String?
    @Binding var error: String?
    @State private var query = ""
    @State private var filter = ProductFilter()
    @State private var remote: [ProductSummary] = []
    /// Products found in shops for `shopQuery` (anything not in the catalogue, like a phone that just came out).
    @State private var shopResults: [ProductSummary] = []
    @State private var shopQuery: String?
    @State private var shopMessage: String?
    /// The words being looked up in shops right now, if any.
    @State private var findingQuery: String?
    private var findingInShops: Bool { findingQuery == trimmed }
    @FocusState private var focused: Bool

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Matches in the catalogue already on the phone: every word must appear in name, brand or category.
    private var hits: [ProductSummary] {
        let words = trimmed.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty, Elsewhere.link(in: trimmed) == nil else { return [] }
        let local = store.allProducts.filter { p in
            let hay = [p.name, p.brand ?? "", store.category(p.categoryId)?.name ?? "", store.topCategory(of: p.categoryId)?.name ?? ""]
                .joined(separator: " ").lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
        let shops = shopQuery == trimmed ? shopResults : []
        // The server's suggestions are fuzzy ("iPhone 17" for "iphone 18"): keep those with every word.
        let close = remote.filter { p in
            let hay = (p.name + " " + (p.brand ?? "")).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
        var seen = Set(local.map(\.id))
        let extra = (close + shops).filter { seen.insert($0.id).inserted }
        return local + extra
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                field
                if active {
                    Button("Cancel") { close() }
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16)

            if active {
                if trimmed.isEmpty {
                    dropdown
                } else if let url = Elsewhere.link(in: trimmed) {
                    linkState(url)
                } else {
                    matchingRecents
                    results
                }
            }
        }
        .onChange(of: focused) { _, isFocused in if isFocused { active = true } }
        .task(id: trimmed) { await loadRemote() }
        .task {
            // For screenshots and testing: launch with `-VouchSearch <words>` to open Home in search.
            if let q = UserDefaults.standard.string(forKey: "VouchSearch"), query.isEmpty {
                query = q
                active = true
                // `-VouchSearchSubmit YES` also presses Search.
                if UserDefaults.standard.bool(forKey: "VouchSearchSubmit") { submit() }
            }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Name, keyword or link", text: $query)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit { submit() }
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 54)
        .background(Color.surface, in: .capsule)
        .shadow(color: .black.opacity(0.06), radius: 10, y: 3)
        .contentShape(.capsule)
        .onTapGesture { focused = true }
    }

    private func close() {
        query = ""
        focused = false
        filter = ProductFilter()
        active = false
    }

    // MARK: Dropdown

    /// Shown under the field before anything is typed: paste a shop link, then recent searches.
    private var dropdown: some View {
        ShopGroup {
            PasteButton(payloadType: URL.self) { urls in
                guard let url = urls.first else { return }
                Task { @MainActor in lookup(.link(url), label: url.host() ?? "link") }
            }
            .buttonBorderShape(.capsule)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            if store.recentSearches.isEmpty {
                Divider()
                Text("Type a product name or brand, or paste a link from a shop.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(store.recentSearches, id: \.self) { q in
                Divider().padding(.leading, 52)
                HStack(spacing: 0) {
                    Button { query = q; submit() } label: {
                        ShopRow(title: q, subtitle: nil) {
                            Image(systemName: "clock").frame(width: 24).foregroundStyle(.secondary)
                        } trailing: { EmptyView() }
                    }
                    .buttonStyle(.plain)
                    Button {
                        store.removeRecent(q)
                    } label: {
                        Image(systemName: "xmark").font(.footnote).foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(q) from recent searches")
                }
            }
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder private var matchingRecents: some View {
        let matches = store.recentSearches.filter { $0.localizedCaseInsensitiveContains(trimmed) && $0 != trimmed }.prefix(3)
        if !matches.isEmpty {
            ShopGroup {
                ForEach(Array(matches.enumerated()), id: \.element) { i, q in
                    if i > 0 { Divider().padding(.leading, 52) }
                    Button { query = q; submit() } label: {
                        ShopRow(title: q, subtitle: nil) {
                            Image(systemName: "clock").frame(width: 24).foregroundStyle(.secondary)
                        } trailing: { EmptyView() }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: States

    private func linkState(_ url: URL) -> some View {
        ShopGroup {
            Button { lookup(.link(url), label: url.host() ?? "link") } label: {
                ShopRow(title: "Find this product", subtitle: url.host()) {
                    Image(systemName: "link").frame(width: 24).foregroundStyle(Color.accentColor)
                } trailing: {
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder private var results: some View {
        let base = hits
        let shown = filter.apply(base) { store.topCategory(of: $0)?.slug }
        if findingInShops && base.isEmpty {
            findingRow
        } else if base.isEmpty {
            if store.isDemo {
                ContentUnavailableView {
                    Label("Nothing found yet", systemImage: "magnifyingglass")
                } description: {
                    Text("Press Search to look for “\(trimmed)” on every platform.")
                } actions: {
                    Button("Search everywhere") { submit() }.buttonStyle(.borderedProminent)
                }
            } else if shopQuery == trimmed {
                ContentUnavailableView {
                    Label("No “\(trimmed)” in shops", systemImage: "bag")
                } description: {
                    Text(shopMessage ?? "Shops don’t have anything by that name right now. Check the spelling or try fewer words.")
                }
            } else {
                ContentUnavailableView {
                    Label("Not in Vouch yet", systemImage: "magnifyingglass")
                } description: {
                    Text("Search the shops for “\(trimmed)”. Vouch adds what it finds, with photos and prices.")
                } actions: {
                    Button("Search shops") { findInShops(trimmed) }.buttonStyle(.borderedProminent)
                }
            }
        } else {
            FilterBar(filter: $filter, showCategories: true)
            Text(shown.count == base.count ? "\(base.count) result\(base.count == 1 ? "" : "s")" : "\(shown.count) of \(base.count) results")
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.horizontal, 16)
            if shown.isEmpty {
                NoMatchView { filter = ProductFilter(sort: filter.sort) }
            } else {
                ProductGrid(products: shown).padding(.horizontal, 16)
            }
            moreFromShops
        }
    }

    /// Under results from the catalogue: the model you want may be newer than anything in it.
    @ViewBuilder private var moreFromShops: some View {
        if findingInShops {
            findingRow
        } else if !store.isDemo && shopQuery != trimmed {
            Button { findInShops(trimmed) } label: {
                Label("Not here? Search shops for “\(trimmed)”", systemImage: "bag")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .padding(.horizontal, 16)
        } else if let shopMessage, shopQuery == trimmed {
            Text(shopMessage).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 16)
        }
    }

    private var findingRow: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text("Looking in shops for “\(trimmed)”…").font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 80)
        .accessibilityElement(children: .combine)
    }

    // MARK: Actions

    /// Live backends may know products that aren't in the catalogue on the phone yet.
    private func loadRemote() async {
        guard !store.isDemo, trimmed.count >= 2, Elsewhere.link(in: trimmed) == nil else { remote = []; return }
        try? await Task.sleep(for: .milliseconds(250)) // debounce; cancelled when typing continues
        guard !Task.isCancelled else { return }
        remote = (try? await store.service.suggestions(trimmed)) ?? []
        // Like a web search: once typing pauses, also look in the shops. The server remembers each answer.
        guard trimmed.count >= 3 else { return }
        try? await Task.sleep(for: .milliseconds(650))
        guard !Task.isCancelled else { return }
        findInShops(trimmed)
    }

    private func submit() {
        let q = trimmed
        guard !q.isEmpty else { return }
        if let url = Elsewhere.link(in: q) { return lookup(.link(url), label: url.host() ?? "link") }
        store.addRecent(q)
        focused = false
        if store.isDemo {
            if hits.isEmpty { lookup(.query(q), label: q) }
            return
        }
        findInShops(q)
    }

    /// Asks the server to find the product in shops. It adds new products to Vouch and remembers the
    /// answer, so the next person searching the same words gets it straight away.
    private func findInShops(_ q: String) {
        guard !store.isDemo, findingQuery != q, shopQuery != q else { return }
        findingQuery = q
        Task {
            defer { if findingQuery == q { findingQuery = nil } }
            do {
                let result = try await store.service.find(q)
                // Typing moved on: keep the answer only if it's still what's in the field.
                guard q == trimmed else { return }
                shopResults = result.products
                shopMessage = result.message
                shopQuery = q
            } catch {
                if q == trimmed { self.error = error.localizedDescription }
            }
        }
    }

    private func lookup(_ request: LookupRequest, label: String) {
        guard searching == nil else { return }
        searching = label
        Task {
            defer { searching = nil }
            do {
                let result = try await store.service.lookup(request)
                focused = false
                path.append(ProductRoute(id: result.productId, name: result.name))
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// Full-screen loading state while the server collects comments.
struct SearchingView: View {
    let name: String

    var body: some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text("Finding top comments").font(.headline)
            Text("Checking YouTube, Bluesky, Stack Exchange and Hacker News for “\(name)”. New products take a few seconds.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: 320)
        .glassEffect(in: .rect(cornerRadius: 28))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.08))
        .accessibilityElement(children: .combine)
    }
}
