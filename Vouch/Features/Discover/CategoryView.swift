import SwiftUI

/// One category: market at a glance (price spread, most praised, most complained about)
/// and every product in it, with subcategory chips to narrow down.
struct CategoryView: View {
    @Environment(AppStore.self) private var store
    let slug: String

    enum Sort: String, CaseIterable, Identifiable {
        case praised = "Most praised", fewestComplaints = "Fewest complaints", priceLow = "Price: low to high", priceHigh = "Price: high to low"
        var id: String { rawValue }
    }

    @State private var selected: String?
    @State private var products: [ProductSummary] = []
    @State private var sort: Sort = .praised
    @State private var loading = true
    @State private var error: String?

    private var category: ProductCategory? { store.category(slug) }
    private var subcategories: [ProductCategory] { store.children(of: slug) }

    var body: some View {
        List {
            if !subcategories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip("All", isOn: selected == nil) { selected = nil }
                        ForEach(subcategories) { c in
                            chip(c.name, isOn: selected == c.slug) { selected = c.slug }
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .listRowInsets(.init())
                .listRowBackground(Color.clear)
            }

            if loading {
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            } else if let error {
                ContentUnavailableView("Couldn’t load", systemImage: "wifi.exclamationmark", description: Text(error))
            } else if products.isEmpty {
                ContentUnavailableView("Nothing here yet", systemImage: "shippingbox",
                                       description: Text("Search for a product in this category and it will show up here."))
            } else {
                Section("Market at a glance") { MarketGlance(products: products) }

                Section {
                    NavigationLink(value: BudgetRoute(category: selected ?? slug)) {
                        Label("Top 10 in my budget", systemImage: "eurosign.circle")
                    }
                }

                Section {
                    ForEach(sorted) { p in
                        NavigationLink(value: ProductRoute(id: p.id, name: p.name)) {
                            ProductRow(product: p)
                        }
                        .swipeActions {
                            Button(store.isSaved(p.id) ? "Unsave" : "Save", systemImage: store.isSaved(p.id) ? "bookmark.slash" : "bookmark") {
                                store.toggleSaved(p)
                            }
                            .tint(.accentColor)
                        }
                    }
                } header: {
                    HStack {
                        Text("\(products.count) products")
                        Spacer()
                        Menu {
                            Picker("Sort", selection: $sort) {
                                ForEach(Sort.allCases) { Text($0.rawValue).tag($0) }
                            }
                        } label: {
                            Label(sort.rawValue, systemImage: "arrow.up.arrow.down").font(.subheadline)
                        }
                        .textCase(nil)
                    }
                }
            }
        }
        .navigationTitle(category?.name ?? "Category")
        .task(id: selected) { await load() }
        .refreshable { await load() }
    }

    private var sorted: [ProductSummary] {
        switch sort {
        case .praised: products.sorted { $0.likes.positive > $1.likes.positive }
        case .fewestComplaints: products.sorted { $0.likes.negativeShare < $1.likes.negativeShare }
        case .priceLow: products.sorted { ($0.price?.min ?? .infinity) < ($1.price?.min ?? .infinity) }
        case .priceHigh: products.sorted { ($0.price?.max ?? 0) > ($1.price?.max ?? 0) }
        }
    }

    private func load() async {
        loading = products.isEmpty
        do {
            products = try await store.service.categoryProducts(selected ?? slug)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }

    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 13)
                .frame(height: 34)
                .foregroundStyle(isOn ? Color(.systemBackground) : .primary)
                .background(isOn ? Color.primary : Color(.secondarySystemGroupedBackground), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Price spread, most praised and most complained-about products in the list.
private struct MarketGlance: View {
    let products: [ProductSummary]

    var body: some View {
        let priced = products.compactMap(\.price)
        if let low = priced.map(\.min).min(), let high = priced.map(\.max).max(), let currency = priced.first?.currency {
            LabeledContent("Prices") {
                Text(PriceRange.format(min: low, max: high, currency: currency)).monospacedDigit()
            }
        }
        if let best = products.max(by: { $0.likes.positive < $1.likes.positive }), best.likes.positive > 0 {
            LabeledContent {
                Text(best.name).multilineTextAlignment(.trailing)
            } label: {
                Label("Most praised", systemImage: "plus.circle").foregroundStyle(Color.positive)
            }
        }
        if let worst = products.max(by: { $0.likes.negative < $1.likes.negative }), worst.likes.negative > 0 {
            LabeledContent {
                Text(worst.name).multilineTextAlignment(.trailing)
            } label: {
                Label("Most complaints", systemImage: "minus.circle").foregroundStyle(Color.negative)
            }
        }
        if priced.contains(where: \.isSample) {
            Text("Prices are sample ranges for now, not live store prices.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
