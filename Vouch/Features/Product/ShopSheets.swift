import SwiftUI

// MARK: - Save to a board

struct SaveToBoardSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let product: ProductSummary
    @State private var newName = ""
    @FocusState private var naming: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.boards) { b in
                        Button { store.toggle(product, onBoard: b.id) } label: {
                            HStack(spacing: 12) {
                                ProductPlate(product: b.products.first, category: product.categoryId, symbolSize: 18, cornerRadius: 10)
                                    .frame(width: 44, height: 44)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(b.name).foregroundStyle(.primary)
                                    Text("\(b.products.count) item\(b.products.count == 1 ? "" : "s")")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: store.isOnBoard(product.id, b.id) ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(store.isOnBoard(product.id, b.id) ? Color.accentColor : .secondary)
                            }
                        }
                        .accessibilityAddTraits(store.isOnBoard(product.id, b.id) ? .isSelected : [])
                    }
                }
                Section("New board") {
                    HStack {
                        TextField("Gift ideas, upgrades…", text: $newName)
                            .focused($naming)
                            .submitLabel(.done)
                            .onSubmit(create)
                        Button("Add", action: create).disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .navigationTitle("Save to board")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.fontWeight(.semibold) }
        }
        .presentationDetents([.medium, .large])
    }

    private func create() {
        if let b = store.addBoard(named: newName) {
            store.toggle(product, onBoard: b.id)
            newName = ""
            naming = false
        }
    }
}

// MARK: - Price alert

struct PriceAlertSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let product: ProductSummary
    @State private var price: Double = 0

    private var lowest: Double { product.price?.min ?? 100 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Tell me when it’s under")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text(price.formatted(.currency(code: "EUR").precision(.fractionLength(0))))
                            .font(.display(40))
                            .monospacedDigit()
                        Slider(value: $price, in: max(lowest * 0.5, 5)...max(lowest, 10), step: 5)
                        Text("Lowest sample price now: \(lowest.formatted(.currency(code: "EUR").precision(.fractionLength(0))))")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                } footer: {
                    Text("Alerts are kept on this iPhone. Price-drop notifications come later, when live prices are added.")
                }
                if store.alert(for: product.id) != nil {
                    Section {
                        Button("Remove alert", role: .destructive) {
                            store.setAlert(product, below: nil)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(product.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set alert") {
                        store.setAlert(product, below: price)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                price = store.alert(for: product.id)?.below ?? (lowest * 0.9 / 5).rounded() * 5
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Compare (up to 3)

struct CompareSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// The product whose alternatives are listed. Nil: the first product in Compare.
    var anchor: ProductSummary? = nil

    @State private var similar: SimilarProducts?
    @State private var loadedFor: String?

    private var base: ProductSummary? { anchor ?? store.compareList.first }

    var body: some View {
        NavigationStack {
            Group {
                if store.compareList.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing to compare yet", systemImage: "square.split.2x1")
                    } description: {
                        Text("Tap Compare on up to \(AppStore.compareLimit) products to see them side by side.")
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .top, spacing: 10) {
                                ForEach(store.compareList) { p in column(p) }
                            }
                            if let base { alternatives(base) }
                        }
                        .padding(16)
                    }
                }
            }
            .task(id: base?.id) { await loadSimilar() }
            .background(Color.page)
            .navigationDestination(for: ProductRoute.self) { ProductView(route: $0) }
            .navigationTitle("Compare")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if !store.compareList.isEmpty { Button("Clear", role: .destructive) { store.clearCompare() } }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) }
            }
        }
        .presentationDetents([.large])
    }

    private func column(_ p: ProductSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ProductPlate(product: p, symbolSize: 34, cornerRadius: 16)
                .frame(height: 96)
                .overlay(alignment: .topTrailing) {
                    Button { store.toggleCompare(p) } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color(hex: 0x15171C))
                            .frame(width: 26, height: 26)
                            .background(.white.opacity(0.9), in: .circle)
                    }
                    .padding(6)
                    .accessibilityLabel("Remove \(p.name) from Compare")
                }
            Text(p.name).font(.subheadline.weight(.semibold)).lineLimit(3, reservesSpace: true)
            row("Positive") {
                // No tagged comments yet: a dash, not a green 0% that looks like a real score.
                if p.likes.total > 0 {
                    Text("\(p.likes.positivePercent)%").font(.display(24, relativeTo: .title2)).foregroundStyle(Color.positive)
                } else {
                    Text("–").font(.display(24, relativeTo: .title2)).foregroundStyle(.secondary)
                }
            }
            row("Likes counted") { Text(p.likes.total > 0 ? p.likes.total.shortCount : "–").font(.subheadline.weight(.semibold)) }
            row("Price") { Text(p.price?.formatted ?? "–").font(.subheadline.weight(.semibold)).monospacedDigit() }
            row("Top praise") {
                Text(p.topPraise.map { "“\($0.text)”" } ?? "–").font(.quote(.footnote)).lineLimit(6)
            }
            row("Top complaint") {
                Text(p.topComplaint.map { "“\($0.text)”" } ?? "–").font(.quote(.footnote)).lineLimit(6)
            }
            NavigationLink("Open", value: ProductRoute(id: p.id, name: p.name))
                .font(.subheadline.weight(.semibold))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color.surface, in: .rect(cornerRadius: 20))
    }

    private func row<V: View>(_ label: String, @ViewBuilder _ value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            value()
        }
    }

    // MARK: Alternatives

    private func loadSimilar() async {
        guard let base, loadedFor != base.id else { return }
        similar = nil
        let found = await store.similar(to: base)
        similar = found
        loadedFor = base.id
    }

    @ViewBuilder
    private func alternatives(_ base: ProductSummary) -> some View {
        if let similar {
            let close = similar.closePrice
            let also = similar.alsoViewed
            if close.isEmpty && also.isEmpty {
                ShopFootnote("No products close in price to \(base.name) yet.")
                    .padding(.top, 20)
            } else {
                if !close.isEmpty {
                    ShopSectionHeader("Close in price", note: base.price.map { "to \($0.formatted)" })
                    alternativeGroup(close, base: base)
                    ShopFootnote("Same kind of product, within \(Int(SimilarRules.closeGap * 100))% of the price, closest first.")
                }
                if !also.isEmpty {
                    ShopSectionHeader("People also looked at")
                    alternativeGroup(also, base: base)
                    ShopFootnote("Opened by people who also opened \(base.name).")
                }
            }
        } else {
            HStack(spacing: 8) {
                ProgressView()
                Text("Finding similar products…").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.top, 26)
        }
    }

    private func alternativeGroup(_ products: [ProductSummary], base: ProductSummary) -> some View {
        ShopGroup {
            ForEach(Array(products.enumerated()), id: \.element.id) { i, p in
                if i > 0 { Divider().padding(.leading, 80) }
                alternativeRow(p, base: base)
            }
        }
    }

    private func alternativeRow(_ p: ProductSummary, base: ProductSummary) -> some View {
        let added = store.isComparing(p.id)
        let full = store.compareList.count >= AppStore.compareLimit
        return HStack(spacing: 12) {
            NavigationLink(value: ProductRoute(id: p.id, name: p.name)) {
                HStack(spacing: 12) {
                    ProductPlate(product: p, symbolSize: 22, cornerRadius: 12)
                        .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            .lineLimit(2).multilineTextAlignment(.leading)
                        HStack(spacing: 6) {
                            if let price = p.price { Text(price.formatted).monospacedDigit() }
                            if let diff = priceDifference(p, base) { Text(diff).foregroundStyle(.secondary) }
                            if p.likes.total > 0 {
                                Text("\(p.likes.positivePercent)%").fontWeight(.bold).foregroundStyle(Color.positive)
                            }
                        }
                        .font(.footnote)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            Button { store.toggleCompare(p) } label: {
                Image(systemName: added ? "checkmark" : "plus")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(added ? Color.onInk : Color.primary)
                    .frame(width: 36, height: 36)
                    .background(added ? Color.ink : Color.page, in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!added && full)
            .opacity(!added && full ? 0.35 : 1)
            .accessibilityLabel(added ? "Remove \(p.name) from Compare" : "Add \(p.name) to Compare")
            .accessibilityHint(!added && full ? "Compare holds \(AppStore.compareLimit). Remove one first." : "")
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 10)
    }

    /// "€20 less" or "€35 more", from the middle of each price range. Nil when about the same.
    private func priceDifference(_ p: ProductSummary, _ base: ProductSummary) -> String? {
        guard let a = p.midPrice, let b = base.midPrice, let currency = p.price?.currency, currency == base.price?.currency else { return nil }
        let diff = (a - b).rounded()
        guard abs(diff) >= 1 else { return "same price" }
        let amount = abs(diff).formatted(.currency(code: currency).precision(.fractionLength(0)))
        return diff < 0 ? "\(amount) less" : "\(amount) more"
    }
}

// MARK: - How videos are picked

struct VideoInfoSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Vouch searches YouTube for reviews of this exact model and keeps at most 3.", systemImage: "magnifyingglass")
                    Label("It prefers videos made after the release date, with a good like-to-view ratio, from channels that don’t sell the product.", systemImage: "hand.thumbsup")
                    Label("Videos marked as paid placements show a Sponsored tag.", systemImage: "tag")
                    Label("Tapping a video opens it on YouTube.", systemImage: "play.rectangle")
                } footer: {
                    Text("In this test version the three videos are samples. Tapping one searches YouTube for its title.")
                }
            }
            .navigationTitle("How videos are picked")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.fontWeight(.semibold) }
        }
        .presentationDetents([.medium])
    }
}
