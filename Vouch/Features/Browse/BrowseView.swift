import SwiftUI

/// Browse: one colour tile per top category, with product count and price spread.
struct BrowseView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Browse").font(.display(34)).accessibilityAddTraits(.isHeader)
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: 12) {
                            ForEach(row) { c in
                                NavigationLink(value: CategoryRoute(slug: c.slug)) { tile(c) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(Color.page)
            .navigationDestination(for: CategoryRoute.self) { CategoryView(slug: $0.slug) }
            .navigationDestination(for: ProductRoute.self) { ProductView(route: $0) }
        }
    }

    /// First tile is wide; the last one too when it would otherwise sit alone. The rest go two by two.
    private var rows: [[ProductCategory]] {
        let cats = store.topCategories
        guard let first = cats.first else { return [] }
        var out: [[ProductCategory]] = [[first]]
        var rest = Array(cats.dropFirst())
        while !rest.isEmpty {
            out.append(Array(rest.prefix(2)))
            rest = Array(rest.dropFirst(2))
        }
        return out
    }

    private func tile(_ c: ProductCategory) -> some View {
        let products = store.allProducts.filter { store.topCategory(of: $0.categoryId)?.slug == c.slug }
        let lo = products.compactMap(\.price?.min).min()
        let hi = products.compactMap(\.price?.max).max()
        return ZStack(alignment: .topLeading) {
            Color.plate(c.slug)
            Image(systemName: ProductPlate.symbol(for: c.slug))
                .font(.system(size: 64))
                .foregroundStyle(Color(hex: 0x1F2229).opacity(0.85))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(16)
            VStack(alignment: .leading, spacing: 4) {
                Text(c.name).font(.display(20, relativeTo: .title3))
                Text("\(products.count) products").font(.footnote)
                if let lo, let hi {
                    Text(PriceRange.format(min: lo, max: hi, currency: "EUR")).font(.footnote).monospacedDigit()
                }
            }
            .foregroundStyle(Color(hex: 0x15171C))
            .padding(16)
        }
        .frame(height: 150)
        .clipShape(.rect(cornerRadius: 24))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(c.name), \(products.count) products")
        .accessibilityAddTraits(.isButton)
    }
}

/// A category: subcategory chips, filters and sort, and a grid of products.
struct CategoryView: View {
    @Environment(AppStore.self) private var store
    let slug: String

    @State private var sub: String?
    @State private var products: [ProductSummary] = []
    @State private var filter = ProductFilter(sort: .loved)
    @State private var loading = true

    private var category: ProductCategory? { store.category(slug) }
    private var base: [ProductSummary] {
        guard let sub else { return products }
        return products.filter { $0.categoryId == sub }
    }
    private var shown: [ProductSummary] { filter.apply(base) { store.topCategory(of: $0)?.slug } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(category?.name ?? "").font(.display(34)).accessibilityAddTraits(.isHeader)
                    Text("\(products.count) products. Prices are sample ranges.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)

                let subs = store.children(of: slug)
                if !subs.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Chip("All", isOn: sub == nil) { sub = nil }
                            ForEach(subs) { s in Chip(s.name, isOn: sub == s.slug) { sub = s.slug } }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                FilterBar(filter: $filter)

                Text(shown.count == base.count ? "\(base.count) products" : "\(shown.count) of \(base.count) products")
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal, 16)

                if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(40)
                } else if shown.isEmpty {
                    NoMatchView { filter = ProductFilter(sort: filter.sort) }
                } else {
                    ProductGrid(products: shown).padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 24)
        }
        .background(Color.page)
        .navigationTitle(category?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            products = (try? await store.service.categoryProducts(slug)) ?? []
            loading = false
        }
    }
}
