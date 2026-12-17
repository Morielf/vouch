import SwiftUI

/// Budget: pick a category and a price range, see the top 10 products ranked by the likes on
/// their positive comments, each with its top praise and top complaint.
struct BudgetView: View {
    @Environment(AppStore.self) private var store
    let initialCategory: String?

    struct Band: Identifiable, Hashable {
        let label: String
        let min: Double
        let max: Double
        var id: String { label }
    }

    private static let bands: [Band] = [
        Band(label: "Under €100", min: 0, max: 100),
        Band(label: "€100–300", min: 100, max: 300),
        Band(label: "€300–600", min: 300, max: 600),
        Band(label: "€600–1,000", min: 600, max: 1000),
        Band(label: "€1,000+", min: 1000, max: 100_000),
    ]

    @State private var category: String = ""
    @State private var band: Band? = BudgetView.bands[2]
    @State private var customMin = ""
    @State private var customMax = ""
    @State private var sort: BudgetSort = .praised
    @State private var results: [ProductSummary] = []
    @State private var loading = false
    @State private var error: String?

    private var range: (Double, Double)? {
        if let band { return (band.min, band.max) }
        guard let lo = Double(customMin.filter(\.isNumber)), let hi = Double(customMax.filter(\.isNumber)), hi >= lo else { return nil }
        return (lo, hi)
    }

    var body: some View {
        List {
            Section {
                Picker("Category", selection: $category) {
                    ForEach(store.topCategories) { top in
                        Text(top.name).tag(top.slug)
                        ForEach(store.children(of: top.slug)) { c in
                            Text("   \(c.name)").tag(c.slug)
                        }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Self.bands) { b in
                            bandChip(b.label, isOn: band == b) { band = b }
                        }
                        bandChip("Custom", isOn: band == nil) { band = nil }
                    }
                }
                .listRowInsets(.init(top: 10, leading: 16, bottom: 10, trailing: 16))

                if band == nil {
                    HStack {
                        TextField("Min €", text: $customMin).keyboardType(.numberPad)
                        Text("to").foregroundStyle(.secondary)
                        TextField("Max €", text: $customMax).keyboardType(.numberPad)
                    }
                    .textFieldStyle(.roundedBorder)
                }

                Picker("Rank by", selection: $sort) {
                    ForEach(BudgetSort.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text(sort == .praised
                     ? "Ranked by the likes on positive comments across YouTube, Bluesky, Stack Exchange and Vouch reviews."
                     : "Ranked by the share of likes that go to positive rather than negative comments.")
            }

            if loading {
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            } else if let error {
                ContentUnavailableView("Couldn’t load", systemImage: "wifi.exclamationmark", description: Text(error))
            } else if results.isEmpty {
                ContentUnavailableView("Nothing in this range", systemImage: "eurosign.circle",
                                       description: Text("Try a wider price range or another category."))
            } else {
                Section {
                    ForEach(Array(results.enumerated()), id: \.element.id) { i, p in
                        NavigationLink(value: ProductRoute(id: p.id, name: p.name)) {
                            ProductRow(product: p, rank: i + 1)
                        }
                    }
                } header: {
                    Text("Top \(results.count)")
                } footer: {
                    if results.contains(where: { $0.price?.isSample == true }) {
                        Text("Prices are sample ranges for now. Live prices come later from Amazon and other stores.")
                    }
                }
            }
        }
        .navigationTitle("Top 10 in budget")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if category.isEmpty { category = initialCategory ?? store.topCategories.first?.slug ?? "" } }
        .task(id: "\(category)|\(band?.id ?? "custom")|\(customMin)|\(customMax)|\(sort.rawValue)") { await load() }
    }

    private func load() async {
        guard !category.isEmpty, let r = range else { results = []; return }
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        loading = results.isEmpty
        do {
            results = try await store.service.budgetTop10(category: category, min: r.0, max: r.1, sort: sort)
            error = nil
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
        loading = false
    }

    private func bandChip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 13)
                .frame(height: 34)
                .foregroundStyle(isOn ? Color(.systemBackground) : .primary)
                .background(isOn ? Color.primary : Color(.tertiarySystemFill), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
