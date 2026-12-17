import SwiftUI

struct ProductRoute: Hashable {
    let id: String
    let name: String
}

/// Search by product name or keyword, or by pasting a product link.
/// People who don't know what they want are pointed to Discover.
struct SearchView: View {
    @Environment(AppStore.self) private var store
    @State private var query = ""
    @State private var suggestions: [ProductSummary] = []
    @State private var path: [ProductRoute] = []
    @State private var searching: String?
    @State private var error: String?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if store.isDemo {
                    SampleDataBanner().listRowInsets(.init()).listRowBackground(Color.clear)
                }
                if query.isEmpty {
                    emptyState
                } else {
                    typingState
                }
            }
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Product, keyword or link")
            .onSubmit(of: .search) { run(query) }
            .task(id: query) { await loadSuggestions() }
            .navigationDestination(for: ProductRoute.self) { ProductView(route: $0) }
            .overlay { if let searching { SearchingView(name: searching) } }
            .alert("Couldn’t search", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
    }

    // MARK: States

    @ViewBuilder private var emptyState: some View {
        Section {
            PasteButton(payloadType: URL.self) { urls in
                guard let url = urls.first else { return }
                Task { @MainActor in lookup(.link(url), label: url.host() ?? "link") }
            }
            .buttonBorderShape(.capsule)
            .labelStyle(.titleAndIcon)
        } header: {
            Text("Have a product link?")
        } footer: {
            Text("Copy a product page from Amazon, a store or anywhere, then paste it here.")
        }

        if !store.recentSearches.isEmpty {
            Section {
                ForEach(store.recentSearches, id: \.self) { q in
                    Button { query = q; run(q) } label: {
                        Label(q, systemImage: "clock.arrow.circlepath").foregroundStyle(.primary)
                    }
                }
            } header: {
                HStack {
                    Text("Recent")
                    Spacer()
                    Button("Clear") { store.clearRecent() }.font(.subheadline).textCase(nil)
                }
            }
        }

        Section {
            Button {
                store.selectedTab = .discover
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Not sure what to get?").foregroundStyle(.primary)
                        Text("Browse categories to see what people praise and complain about.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "square.grid.2x2")
                }
            }
        }

        Section("Where comments come from") {
            Label("YouTube, Bluesky, Stack Exchange and Hacker News, ranked by their own likes or votes.", systemImage: "list.number")
            Label("Reddit, Amazon and TikTok open in their own apps. They don’t share comments with other apps.", systemImage: "arrow.up.forward.app")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    @ViewBuilder private var typingState: some View {
        if let url = Elsewhere.link(in: query) {
            Section {
                Button { lookup(.link(url), label: url.host() ?? "link") } label: {
                    Label("Find this product: \(url.host() ?? "link")", systemImage: "link")
                }
            }
        } else {
            Section {
                Button { run(query) } label: {
                    Label("Search all platforms for “\(query)”", systemImage: "magnifyingglass")
                }
            }
            if !suggestions.isEmpty {
                Section("In Vouch") {
                    ForEach(suggestions) { p in
                        NavigationLink(value: ProductRoute(id: p.id, name: p.name)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name)
                                if let price = p.price {
                                    Text(price.formatted).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Actions

    private func loadSuggestions() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2, Elsewhere.link(in: q) == nil else { suggestions = []; return }
        try? await Task.sleep(for: .milliseconds(250)) // debounce; cancelled when typing continues
        guard !Task.isCancelled else { return }
        suggestions = (try? await store.service.suggestions(q)) ?? []
    }

    private func run(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        if let url = Elsewhere.link(in: q) { return lookup(.link(url), label: url.host() ?? "link") }
        store.addRecent(q)
        lookup(.query(q), label: q)
    }

    private func lookup(_ request: LookupRequest, label: String) {
        guard searching == nil else { return }
        searching = label
        Task {
            defer { searching = nil }
            do {
                let result = try await store.service.lookup(request)
                path.append(ProductRoute(id: result.productId, name: result.name))
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// Full-screen loading state while the server collects comments.
private struct SearchingView: View {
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
