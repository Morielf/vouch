import SwiftUI

// Building blocks for design B "Shop window".

/// A product photo when there is one, otherwise a simple drawing (SF Symbol) on the category plate.
struct ProductPlate: View {
    @Environment(\.colorScheme) private var colorScheme
    let product: ProductSummary?
    var category: String? = nil
    var symbolSize: CGFloat = 54
    var cornerRadius: CGFloat = 0

    private var cat: String? { product?.categoryId ?? category }

    /// Extra space at the top, e.g. under the status bar on the product page.
    var topInset: CGFloat = 0
    @State private var photoLoaded = false

    var body: some View {
        ZStack {
            // A real photo gets the light plate in both modes (dimmed in dark), so its white background
            // can blend in with multiply instead of showing as a white box.
            (photoLoaded ? Color.photoPlate(cat) : Color.plate(cat))
            if let url = product?.imageURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit()
                            .blendMode(.multiply)
                            .padding(symbolSize * 0.3)
                            .padding(.top, topInset)
                            .onAppear { photoLoaded = true }
                    } else if phase.error == nil {
                        ProgressView().opacity(0.5).padding(.top, topInset)
                    } else {
                        drawing.padding(.top, topInset)
                    }
                }
            } else {
                drawing.padding(.top, topInset)
            }
        }
        .compositingGroup()
        .brightness(photoLoaded && colorScheme == .dark ? -0.12 : 0)
        .clipShape(.rect(cornerRadius: cornerRadius))
        .accessibilityHidden(true)
    }

    private var drawing: some View {
        Image(systemName: Self.symbol(for: cat))
            .font(.system(size: symbolSize, weight: .regular))
            .foregroundStyle(Color.onPlate.opacity(0.85))
    }

    static func symbol(for category: String?) -> String {
        switch category {
        case "headphones", "audio": "headphones"
        case "earbuds": "airpodspro"
        case "phones", "phones-tablets": "iphone"
        case "tablets": "ipad"
        case "vacuums": "circle.circle"
        case "coffee", "home": "cup.and.saucer"
        case "fragrance", "beauty": "drop"
        case "hair-tools": "wind"
        default: "shippingbox"
        }
    }
}

/// Image-first product card: plate, name, likes bar with %, count, price.
struct ProductCard: View {
    @Environment(AppStore.self) private var store
    let product: ProductSummary
    var width: CGFloat? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProductPlate(product: product, symbolSize: 50)
                .frame(height: 120)
                .overlay(alignment: .topTrailing) {
                    if store.isLiked(product.id) {
                        Image(systemName: "heart.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 26, height: 26)
                            .background(.white.opacity(0.92), in: .circle)
                            .padding(8)
                    }
                }
            VStack(alignment: .leading, spacing: 8) {
                Text(product.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                if product.likes.total > 0 {
                    HStack(spacing: 6) {
                        LikesSplitBar(totals: product.likes, height: 5).frame(width: 56)
                        Text("\(product.likes.positivePercent)%")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Color.positive)
                        Spacer(minLength: 0)
                        Text(product.likes.total.shortCount)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .monospacedDigit()
                }
                if let price = product.price {
                    Text(price.formatted).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            .padding(12)
        }
        .frame(width: width)
        .background(Color.surface)
        .clipShape(.rect(cornerRadius: 22))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
        .contentShape(.rect(cornerRadius: 22))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = [product.name]
        if product.likes.total > 0 { parts.append("\(product.likes.positivePercent)% of likes positive") }
        if let p = product.price { parts.append(p.formatted) }
        if store.isLiked(product.id) { parts.append("Liked") }
        return parts.joined(separator: ", ")
    }
}

/// Two-column grid of product cards that open the product page.
struct ProductGrid: View {
    let products: [ProductSummary]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(products) { p in
                NavigationLink(value: ProductRoute(id: p.id, name: p.name)) {
                    ProductCard(product: p)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Horizontal strip of product cards.
struct ProductCarousel: View {
    let products: [ProductSummary]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(products) { p in
                    NavigationLink(value: ProductRoute(id: p.id, name: p.name)) {
                        ProductCard(product: p, width: 170)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
        .scrollClipDisabled()
    }
}

/// Capsule chip. Selected chips use the ink fill (inverted in dark mode).
struct Chip<Leading: View>: View {
    let title: String
    var isOn = false
    var showsChevron = false
    var badge: Int? = nil
    @ViewBuilder var leading: Leading
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                leading
                Text(title).lineLimit(1)
                if let badge, badge > 0 {
                    Text("\(badge)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(isOn ? Color.ink : Color.onInk)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(isOn ? Color.onInk : Color.accentColor, in: .circle)
                }
                if showsChevron { Image(systemName: "chevron.down").font(.caption2.weight(.bold)) }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(isOn ? Color.onInk : Color.primary)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(isOn ? Color.ink : Color.surface, in: .capsule)
            .overlay(Capsule().strokeBorder(Color.primary.opacity(isOn ? 0 : 0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension Chip where Leading == EmptyView {
    init(_ title: String, isOn: Bool = false, showsChevron: Bool = false, badge: Int? = nil, action: @escaping () -> Void) {
        self.init(title: title, isOn: isOn, showsChevron: showsChevron, badge: badge, leading: { EmptyView() }, action: action)
    }
}

/// Category chip with a small plate icon, used on Home and Search.
struct CategoryChip: View {
    let category: ProductCategory
    var action: () -> Void

    var body: some View {
        Chip(title: category.name, leading: {
            Image(systemName: ProductPlate.symbol(for: category.slug))
                .font(.caption)
                .foregroundStyle(Color.onPlate)
                .frame(width: 24, height: 24)
                .background(Color.plate(category.slug), in: .circle)
                .padding(.leading, -8)
        }, action: action)
    }
}

/// Bold section header with an optional note or trailing button.
struct ShopSectionHeader<Trailing: View>: View {
    let title: String
    var note: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.display(22, relativeTo: .title2))
            if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
            Spacer()
            trailing
        }
        .padding(.top, 26)
        .padding(.bottom, 10)
        .accessibilityAddTraits(.isHeader)
    }
}

extension ShopSectionHeader where Trailing == EmptyView {
    init(_ title: String, note: String? = nil) {
        self.init(title: title, note: note, trailing: { EmptyView() })
    }
}

/// White rounded group, like an inset list section.
struct ShopGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(Color.surface, in: .rect(cornerRadius: 22))
    }
}

/// One tappable row inside a ShopGroup.
struct ShopRow<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary).multilineTextAlignment(.leading)
                if let subtitle {
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 52)
        .contentShape(.rect)
    }
}

/// Footnote under a group.
struct ShopFootnote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
