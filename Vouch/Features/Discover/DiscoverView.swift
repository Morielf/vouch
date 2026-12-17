import SwiftUI

struct CategoryRoute: Hashable { let slug: String }
struct BudgetRoute: Hashable { let category: String? }

/// "Look around the market": budget picks and categories, for people without a product name or link.
struct DiscoverView: View {
    @Environment(AppStore.self) private var store

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if store.isDemo { SampleDataBanner() }

                    NavigationLink(value: BudgetRoute(category: nil)) {
                        BudgetCard()
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Browse categories").font(.title3.weight(.semibold))
                        Text("See what’s out there, what it costs and what people praise or complain about.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if store.categories.isEmpty {
                            ProgressView().frame(maxWidth: .infinity).padding()
                        }
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(store.topCategories) { c in
                                NavigationLink(value: CategoryRoute(slug: c.slug)) {
                                    CategoryTile(category: c, subcategories: store.children(of: c.slug))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Discover")
            .navigationDestination(for: CategoryRoute.self) { CategoryView(slug: $0.slug) }
            .navigationDestination(for: BudgetRoute.self) { BudgetView(initialCategory: $0.category) }
            .navigationDestination(for: ProductRoute.self) { ProductView(route: $0) }
        }
    }
}

private struct BudgetCard: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "eurosign.circle.fill")
                .font(.system(size: 40))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 4) {
                Text("Top 10 in your budget").font(.headline)
                Text("Pick a category and a price range. See the 10 products people praise most, with their top complaint.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

private struct CategoryTile: View {
    let category: ProductCategory
    let subcategories: [ProductCategory]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: category.symbol)
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(height: 30)
            Text(category.name).font(.headline)
            Text(subcategories.map(\.name).joined(separator: ", "))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
