import SwiftUI

/// Saved: Boards, Liked, Alerts and History, then My reviews, Compare, My stores and Settings.
/// Everything here is kept on this iPhone only. There is no account.
struct SavedView: View {
    @Environment(AppStore.self) private var store
    @State private var section: SavedSection = .boards
    @State private var showCompare = false
    @State private var newBoard = false
    @State private var newBoardName = ""

    enum SavedSection: String, CaseIterable, Identifiable {
        case boards = "Boards", liked = "Liked", alerts = "Alerts", history = "History"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Saved").font(.display(34)).accessibilityAddTraits(.isHeader)
                    Picker("Show", selection: $section) {
                        ForEach(SavedSection.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    switch section {
                    case .boards: boards
                    case .liked: liked
                    case .alerts: alerts
                    case .history: history
                    }

                    ShopSectionHeader("Your things")
                    ShopGroup {
                        NavigationLink(value: MyReviewsRoute()) {
                            ShopRow(title: "My reviews") { icon("text.bubble") } trailing: { meta("\(store.myReviewCount)") }
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 52)
                        Button { showCompare = true } label: {
                            ShopRow(title: "Compare list") { icon("square.split.2x1") } trailing: { meta("\(store.compareList.count)") }
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 52)
                        NavigationLink(value: StoresRoute()) {
                            ShopRow(title: "My stores") { icon("storefront") } trailing: { meta("\(store.savedStoreIds.count)") }
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 52)
                        Button { store.showSettings = true } label: {
                            ShopRow(title: "Appearance and data") { icon("gearshape") } trailing: { meta(store.appearance.label) }
                        }
                        .buttonStyle(.plain)
                    }
                    ShopFootnote("No account needed. All of this is kept on this iPhone only.")
                }
                .padding(16)
            }
            .background(Color.page)
            .navigationDestination(for: ProductRoute.self) { ProductView(route: $0) }
            .navigationDestination(for: BoardRoute.self) { BoardView(id: $0.id) }
            .navigationDestination(for: MyReviewsRoute.self) { _ in MyReviewsView() }
            .navigationDestination(for: StoresRoute.self) { _ in MyStoresView() }
            .sheet(isPresented: $showCompare) { CompareSheet() }
            .alert("New board", isPresented: $newBoard) {
                TextField("Gift ideas, upgrades…", text: $newBoardName)
                Button("Cancel", role: .cancel) { newBoardName = "" }
                Button("Create") {
                    store.addBoard(named: newBoardName)
                    newBoardName = ""
                }
            }
        }
    }

    // MARK: Sections

    private var boards: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(store.boards) { b in
                NavigationLink(value: BoardRoute(id: b.id)) { BoardTile(board: b) }
                    .buttonStyle(.plain)
            }
            Button { newBoard = true } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: "plus")
                        .font(.title)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 130)
                        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 18))
                    Text("New board").font(.subheadline.weight(.semibold))
                    Text("Gifts, upgrades…").font(.caption).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var liked: some View {
        if store.likedProducts.isEmpty {
            empty("Nothing liked yet. Tap the heart on a product.", "heart")
        } else {
            ProductGrid(products: store.likedProducts)
        }
    }

    @ViewBuilder private var alerts: some View {
        if store.alerts.isEmpty {
            empty("No alerts yet. Tap Alert on a product.", "bell")
        } else {
            ShopGroup {
                ForEach(Array(store.alerts.enumerated()), id: \.element.id) { i, a in
                    if i > 0 { Divider().padding(.leading, 72) }
                    NavigationLink(value: ProductRoute(id: a.product.id, name: a.product.name)) {
                        ShopRow(title: a.product.name, subtitle: alertLine(a)) {
                            ProductPlate(product: a.product, symbolSize: 20, cornerRadius: 10).frame(width: 44, height: 44)
                        } trailing: {
                            let reached = (a.product.price?.min ?? .infinity) <= a.below
                            Text(reached ? "Reached" : "Waiting")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(reached ? Color.positive : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            ShopFootnote("Alerts are checked against the sample prices. Notifications come with live prices.")
        }
    }

    @ViewBuilder private var history: some View {
        if store.history.isEmpty {
            empty("Products you open show up here.", "clock")
        } else {
            ShopGroup {
                ForEach(Array(store.history.prefix(50).enumerated()), id: \.element.id) { i, h in
                    if i > 0 { Divider().padding(.leading, 72) }
                    NavigationLink(value: ProductRoute(id: h.product.id, name: h.product.name)) {
                        ShopRow(title: h.product.name,
                                subtitle: "\(h.product.likes.positivePercent)% positive · \(h.viewedAt.formatted(.relative(presentation: .named)))") {
                            ProductPlate(product: h.product, symbolSize: 20, cornerRadius: 10).frame(width: 44, height: 44)
                        } trailing: {
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Button("Clear history", role: .destructive) { store.clearHistory() }
                .font(.subheadline)
                .padding(.top, 4)
        }
    }

    // MARK: Helpers

    private func alertLine(_ a: PriceAlert) -> String {
        let under = a.below.formatted(.currency(code: "EUR").precision(.fractionLength(0)))
        guard let low = a.product.price?.min else { return "Under \(under)" }
        return "Under \(under) · lowest now \(low.formatted(.currency(code: "EUR").precision(.fractionLength(0))))"
    }

    private func empty(_ text: String, _ symbol: String) -> some View {
        ShopGroup {
            ShopRow(title: text) {
                Image(systemName: symbol).frame(width: 24).foregroundStyle(.secondary)
            } trailing: { EmptyView() }
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name).frame(width: 24).foregroundStyle(Color.accentColor)
    }

    private func meta(_ text: String) -> some View {
        HStack(spacing: 6) {
            Text(text).foregroundStyle(.secondary)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
    }
}

struct MyReviewsRoute: Hashable {}
struct StoresRoute: Hashable {}

/// Board cover: up to four product plates in a 2×2 collage.
struct BoardTile: View {
    let board: Board

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                GridRow { cell(0); cell(1) }
                GridRow { cell(2); cell(3) }
            }
            .frame(height: 130)
            .clipShape(.rect(cornerRadius: 18))
            Text(board.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text("\(board.products.count) item\(board.products.count == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func cell(_ i: Int) -> some View {
        if i < board.products.count {
            ProductPlate(product: board.products[i], symbolSize: 22)
        } else {
            Color.primary.opacity(0.05)
        }
    }
}

struct BoardView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let b = store.board(id) {
                    Text(b.name).font(.display(34)).accessibilityAddTraits(.isHeader)
                    Text("\(b.products.count) item\(b.products.count == 1 ? "" : "s")").font(.subheadline).foregroundStyle(.secondary)
                    if b.products.isEmpty {
                        ContentUnavailableView("Empty board", systemImage: "bookmark",
                                               description: Text("Tap Save on any product to add it here."))
                    } else {
                        ProductGrid(products: b.products)
                    }
                    if !b.isDefault {
                        Button("Delete board", role: .destructive) { confirmDelete = true }
                            .padding(.top, 12)
                    }
                }
            }
            .padding(16)
        }
        .background(Color.page)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete this board?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete board", role: .destructive) {
                store.deleteBoard(id)
                dismiss()
            }
        } message: {
            Text("The products stay in Vouch; only the board goes.")
        }
    }
}

struct MyReviewsView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        List {
            if store.myReviews.isEmpty {
                ContentUnavailableView("No reviews yet", systemImage: "text.bubble",
                                       description: Text("Write a review on any product page. It stays on this iPhone."))
            }
            ForEach(store.myReviews) { item in
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.product?.name ?? "Product").font(.headline)
                    Text(item.review.ownership.label).font(.caption).foregroundStyle(.secondary)
                    Text(item.review.text).font(.quote(.body))
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("My reviews")
    }
}

struct MyStoresView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        List {
            Section {
                ForEach(store.stores.sorted { $0.name < $1.name }) { s in
                    Toggle(isOn: Binding(
                        get: { store.savedStoreIds.contains(s.id) },
                        set: { _ in store.toggleStore(s.id) })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name)
                            Text(s.affiliate ? "Vouch may earn a commission" : "No commission")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                Text("Stores you turn on come first in Where to buy.")
            }
        }
        .navigationTitle("My stores")
    }
}
