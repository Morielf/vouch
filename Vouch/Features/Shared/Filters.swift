import SwiftUI

struct ProductRoute: Hashable {
    let id: String
    let name: String
}

struct CategoryRoute: Hashable {
    let slug: String
}

struct BoardRoute: Hashable {
    let id: String
}

enum ProductSort: String, CaseIterable, Identifiable {
    case match, loved, reviewed, priceLow, priceHigh
    var id: String { rawValue }
    var label: String {
        switch self {
        case .match: "Best match"
        case .loved: "Most loved"
        case .reviewed: "Most reviewed"
        case .priceLow: "Price: low to high"
        case .priceHigh: "Price: high to low"
        }
    }
}

/// Shopping-app filters and sort, shared by Search results and category lists.
struct ProductFilter: Equatable {
    static let priceCeiling: Double = 1300

    var minPrice: Double = 0
    var maxPrice: Double = ProductFilter.priceCeiling
    var minPositive = 0
    var categories: Set<String> = []
    var sort: ProductSort = .match

    var priceIsSet: Bool { minPrice > 0 || maxPrice < Self.priceCeiling }
    /// Number of active filters (sort not counted), for the badge.
    var count: Int { (priceIsSet ? 1 : 0) + (minPositive > 0 ? 1 : 0) + (categories.isEmpty ? 0 : 1) }

    var priceLabel: String {
        guard priceIsSet else { return "Price" }
        let hi = maxPrice >= Self.priceCeiling ? "€\(Int(Self.priceCeiling))+" : "€\(Int(maxPrice))"
        return "€\(Int(minPrice))–\(hi)"
    }

    func apply(_ list: [ProductSummary], categoryOf: (String?) -> String?) -> [ProductSummary] {
        let kept = list.filter { p in
            if let price = p.price {
                if price.max < minPrice { return false }
                if maxPrice < Self.priceCeiling, price.min > maxPrice { return false }
            }
            if p.likes.positivePercent < minPositive { return false }
            if !categories.isEmpty {
                let top = categoryOf(p.categoryId) ?? ""
                if !categories.contains(p.categoryId ?? "") && !categories.contains(top) { return false }
            }
            return true
        }
        switch sort {
        case .match: return kept
        case .loved: return kept.sorted { $0.likes.positiveShare > $1.likes.positiveShare }
        case .reviewed: return kept.sorted { $0.likes.total > $1.likes.total }
        case .priceLow: return kept.sorted { ($0.price?.min ?? .infinity) < ($1.price?.min ?? .infinity) }
        case .priceHigh: return kept.sorted { ($0.price?.max ?? 0) > ($1.price?.max ?? 0) }
        }
    }
}

/// Filters, Sort and quick chips above a product list.
struct FilterBar: View {
    @Binding var filter: ProductFilter
    var showCategories = false
    @State private var showFilters = false
    @State private var showSort = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "Filters", isOn: true, badge: filter.count, leading: {
                    Image(systemName: "slider.horizontal.3")
                }) { showFilters = true }
                Chip(title: filter.sort.label, leading: {
                    Image(systemName: "arrow.up.arrow.down")
                }) { showSort = true }
                Chip(filter.priceLabel, isOn: filter.priceIsSet, showsChevron: true) { showFilters = true }
                Chip(filter.minPositive > 0 ? "\(filter.minPositive)%+ positive" : "Positive %",
                     isOn: filter.minPositive > 0, showsChevron: true) { showFilters = true }
            }
            .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
        .sheet(isPresented: $showFilters) { FiltersSheet(filter: $filter, showCategories: showCategories) }
        .sheet(isPresented: $showSort) { SortSheet(sort: $filter.sort) }
    }
}

struct FiltersSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Binding var filter: ProductFilter
    var showCategories: Bool
    @State private var draft = ProductFilter()

    private struct Band: Identifiable {
        let label: String
        let min: Double
        let max: Double
        var id: String { label }
    }

    private let bands: [Band] = [
        Band(label: "Under €100", min: 0, max: 100), Band(label: "€100–300", min: 100, max: 300),
        Band(label: "€300–600", min: 300, max: 600), Band(label: "€600+", min: 600, max: ProductFilter.priceCeiling),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    FlowLayout(spacing: 8) {
                        ForEach(bands) { band in
                            Chip(band.label, isOn: draft.minPrice == band.min && draft.maxPrice == band.max) {
                                draft.minPrice = band.min
                                draft.maxPrice = band.max
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(.init(top: 4, leading: 0, bottom: 4, trailing: 0))
                    VStack(alignment: .leading) {
                        LabeledContent("From") { Text("€\(Int(draft.minPrice))").monospacedDigit() }
                        Slider(value: $draft.minPrice, in: 0...ProductFilter.priceCeiling, step: 10)
                            .onChange(of: draft.minPrice) { _, v in if v > draft.maxPrice { draft.maxPrice = v } }
                        LabeledContent("Up to") {
                            Text(draft.maxPrice >= ProductFilter.priceCeiling ? "Any" : "€\(Int(draft.maxPrice))").monospacedDigit()
                        }
                        Slider(value: $draft.maxPrice, in: 0...ProductFilter.priceCeiling, step: 10)
                            .onChange(of: draft.maxPrice) { _, v in if v < draft.minPrice { draft.minPrice = v } }
                    }
                } header: {
                    Text("Price")
                } footer: {
                    Text("Prices are sample ranges for now.")
                }

                Section("Positive likes") {
                    Picker("At least", selection: $draft.minPositive) {
                        Text("Any").tag(0)
                        Text("50%+").tag(50)
                        Text("60%+").tag(60)
                        Text("70%+").tag(70)
                    }
                    .pickerStyle(.segmented)
                }

                if showCategories {
                    Section("Category") {
                        ForEach(store.topCategories) { c in
                            Toggle(c.name, isOn: Binding(
                                get: { draft.categories.contains(c.slug) },
                                set: { on in if on { draft.categories.insert(c.slug) } else { draft.categories.remove(c.slug) } }))
                        }
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { draft = ProductFilter(sort: draft.sort) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Show results") { filter = draft; dismiss() }.fontWeight(.semibold)
                }
            }
            .onAppear { draft = filter }
        }
        .presentationDetents([.large])
    }
}

struct SortSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var sort: ProductSort

    var body: some View {
        NavigationStack {
            List {
                ForEach(ProductSort.allCases) { s in
                    Button {
                        sort = s
                        dismiss()
                    } label: {
                        HStack {
                            Text(s.label).foregroundStyle(.primary)
                            Spacer()
                            if s == sort { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                        }
                    }
                }
            }
            .navigationTitle("Sort by")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium])
    }
}

/// "No products match" with a reset button.
struct NoMatchView: View {
    var reset: () -> Void
    var body: some View {
        ContentUnavailableView {
            Label("No products match", systemImage: "slider.horizontal.3")
        } description: {
            Text("Loosen a filter, or reset them all.")
        } actions: {
            Button("Reset filters", action: reset)
        }
    }
}
