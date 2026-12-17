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
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(store.compareList) { p in column(p) }
                        }
                        .padding(16)
                    }
                }
            }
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
                Text("\(p.likes.positivePercent)%").font(.display(24, relativeTo: .title2)).foregroundStyle(Color.positive)
            }
            row("Likes counted") { Text(p.likes.total.shortCount).font(.subheadline.weight(.semibold)) }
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
