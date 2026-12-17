import SwiftUI

/// Home: big question, search field, category chips, recently viewed, loved this week, most talked about.
struct HomeView: View {
    @Environment(AppStore.self) private var store
    @State private var path = NavigationPath()

    private var loved: [ProductSummary] {
        Array(store.allProducts.filter { $0.likes.total > 0 }.sorted { $0.likes.positiveShare > $1.likes.positiveShare }.prefix(8))
    }
    private var talkedAbout: [ProductSummary] {
        Array(store.allProducts.sorted { $0.likes.total > $1.likes.total }.prefix(5))
    }
    private var recent: [ProductSummary] { Array(store.history.prefix(8).map(\.product)) }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    Text("What are you\nbuying next?")
                        .font(.display(38))
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                        .accessibilityAddTraits(.isHeader)
                    searchField.padding(.horizontal, 16).padding(.top, 18)
                    categoryChips.padding(.top, 12)
                    if store.isDemo { SampleDataBanner().padding(.horizontal, 16).padding(.top, 14) }

                    if !recent.isEmpty {
                        ShopSectionHeader(title: "Recently viewed") {
                            Button("See all") { store.selectedTab = .saved }.font(.subheadline)
                        }
                        .padding(.horizontal, 16)
                        ProductCarousel(products: recent)
                    }

                    ShopSectionHeader(title: "Loved this week") {
                        Button("See all") { store.selectedTab = .browse }.font(.subheadline)
                    }
                    .padding(.horizontal, 16)
                    ProductCarousel(products: loved)

                    ShopSectionHeader("Most talked about").padding(.horizontal, 16)
                    ShopGroup {
                        ForEach(Array(talkedAbout.enumerated()), id: \.element.id) { i, p in
                            if i > 0 { Divider().padding(.leading, 104) }
                            NavigationLink(value: ProductRoute(id: p.id, name: p.name)) {
                                ShopRow(title: p.name, subtitle: "\(p.likes.total.shortCount) likes on top comments") {
                                    Text("\(i + 1)")
                                        .font(.display(18, relativeTo: .headline))
                                        .foregroundStyle(i < 3 ? Color.accentColor : .secondary)
                                        .frame(width: 20)
                                    ProductPlate(product: p, symbolSize: 20, cornerRadius: 10).frame(width: 44, height: 44)
                                } trailing: {
                                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    ShopFootnote("Counted from likes on the top comments Vouch shows.").padding(.horizontal, 16)
                }
                .padding(.bottom, 24)
            }
            .background(Color.page)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ProductRoute.self) { ProductView(route: $0) }
            .navigationDestination(for: CategoryRoute.self) { CategoryView(slug: $0.slug) }
            .refreshable { await store.loadAllProducts() }
            .task {
                // For screenshots and testing: launch with `-VouchProduct <id>` to open a product page.
                if let id = UserDefaults.standard.string(forKey: "VouchProduct"), path.isEmpty {
                    path.append(ProductRoute(id: id, name: ""))
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Vouch").font(.display(22, relativeTo: .title2))
            Spacer()
            Button { store.showSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.body.weight(.medium))
                    .frame(width: 44, height: 44)
                    .background(Color.surface, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var searchField: some View {
        Button { store.selectedTab = .search } label: {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                Text("Name, keyword or link").foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "doc.on.clipboard").foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal, 18)
            .frame(height: 54)
            .background(Color.surface, in: .capsule)
            .shadow(color: .black.opacity(0.06), radius: 10, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Search for a product, keyword or link")
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.topCategories) { c in
                    CategoryChip(category: c) { path.append(CategoryRoute(slug: c.slug)) }
                }
            }
            .padding(.horizontal, 16)
        }
    }
}
