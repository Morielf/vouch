import SwiftUI

/// Saved products, liked products, history and My stores. All kept on this iPhone, no account.
struct SavedView: View {
    @Environment(AppStore.self) private var store
    @State private var section: SavedSection = .saved

    enum SavedSection: String, CaseIterable, Identifiable {
        case saved = "Saved", liked = "Liked", history = "History", stores = "Stores"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Show", selection: $section) {
                        ForEach(SavedSection.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(.init())
                }
                switch section {
                case .saved: products(store.savedProducts, empty: "Tap the bookmark on a product to save it here.", icon: "bookmark") {
                    store.toggleSaved($0)
                }
                case .liked: products(store.likedProducts, empty: "Tap the heart on a product to like it.", icon: "heart") {
                    store.toggleLiked($0)
                }
                case .history: historyList
                case .stores: storesList
                }
            }
            .navigationTitle("Saved")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { store.showSettings = true } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .navigationDestination(for: ProductRoute.self) { ProductView(route: $0) }
        }
    }

    @ViewBuilder
    private func products(_ items: [ProductSummary], empty: String, icon: String,
                          remove: @escaping (ProductSummary) -> Void) -> some View {
        Section {
            if items.isEmpty {
                Label(empty, systemImage: icon).foregroundStyle(.secondary)
            }
            ForEach(items) { p in
                NavigationLink(value: ProductRoute(id: p.id, name: p.name)) {
                    ProductRow(product: p)
                }
                .swipeActions {
                    Button("Remove", systemImage: "trash", role: .destructive) { remove(p) }
                }
            }
        } footer: {
            Text("Kept on this iPhone only.")
        }
    }

    @ViewBuilder
    private var historyList: some View {
        Section {
            if store.history.isEmpty {
                Label("Products you open show up here.", systemImage: "clock").foregroundStyle(.secondary)
            }
            ForEach(store.history) { entry in
                NavigationLink(value: ProductRoute(id: entry.product.id, name: entry.product.name)) {
                    VStack(alignment: .leading, spacing: 4) {
                        ProductRow(product: entry.product)
                        Text(entry.viewedAt, format: .relative(presentation: .named))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } footer: {
            if !store.history.isEmpty {
                Button("Clear history", role: .destructive) { store.clearHistory() }
            }
        }
    }

    private var storesList: some View {
        Section {
            ForEach(store.stores) { s in
                Toggle(isOn: Binding(
                    get: { store.savedStoreIds.contains(s.id) },
                    set: { _ in store.toggleStore(s.id) })) {
                    Text(s.name)
                }
            }
        } header: {
            Text("My stores")
        } footer: {
            Text("Your stores come first in Where to buy.")
        }
    }
}
