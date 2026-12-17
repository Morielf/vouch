import SwiftUI

/// Vouch's own reviews, shown apart from platform comments with a "Vouch review" badge.
struct VouchReviewsSection: View {
    @Environment(AppStore.self) private var store
    let page: ProductPage
    var write: () -> Void
    var reload: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Vouch reviews").font(.title3.weight(.semibold))
                Spacer()
                if !page.reviews.contains(where: \.isMine) {
                    Button("Write a review", systemImage: "square.and.pencil", action: write)
                        .font(.subheadline)
                }
            }
            .padding(.top, 24)

            if page.reviews.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No Vouch reviews yet").font(.subheadline.weight(.semibold))
                    Text("Own it or tried it? Your review helps the next person, and it counts toward the AI summary.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(page.reviews.enumerated()), id: \.element.id) { i, r in
                        if i > 0 { Divider().padding(.leading, 18) }
                        ReviewRow(review: r, reload: reload)
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
            }
            Text("Your review is saved on this iPhone only. The other reviews are samples.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

private struct ReviewRow: View {
    @Environment(AppStore.self) private var store
    let review: VouchReview
    var reload: () -> Void
    @State private var confirmDelete = false
    private var helpful: Bool { store.isHelpful(review.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Avatar(name: review.author ?? "Vouch user", size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(review.isMine ? "You" : (review.author ?? "Vouch user")).font(.subheadline.weight(.semibold))
                    HStack(spacing: 6) {
                        Label("Vouch review", systemImage: "checkmark.seal.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                        Text(review.ownership.label).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let s = review.sentiment { SentimentTag(sentiment: s) }
                menu
            }
            Text(review.text).font(.quote(.body))
            HStack {
                Button {
                    store.toggleHelpful(review.id)
                } label: {
                    Label("Helpful \(review.helpful + (helpful ? 1 : 0))", systemImage: helpful ? "hand.thumbsup.fill" : "hand.thumbsup")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .disabled(review.isMine)
                Spacer()
                if let date = review.createdAt {
                    Text(date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(18)
        .confirmationDialog("Delete your review?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                store.deleteReview(productId: String(review.id.dropFirst("mine-".count)))
                reload()
            }
        }
    }

    private var menu: some View {
        // Only your own review can be changed. Reviews stay on this phone in the TestFlight version.
        Group {
            if review.isMine {
                Menu {
                    Button("Delete review", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 30, height: 30).contentShape(.rect)
                }
                .accessibilityLabel("More")
            }
        }
    }
}

/// Write a review. Kept on this phone only (no account, no server).
struct WriteReviewSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let product: ProductSummary
    var posted: () -> Void

    @State private var ownership: Ownership = .owns
    @State private var text = ""
    @State private var error: String?
    @FocusState private var focused: Bool

    private var problem: String? { ReviewRules.problem(with: text) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Ownership", selection: $ownership) {
                        ForEach(Ownership.allCases) { Text($0.pickerLabel).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(.init())
                }

                Section {
                    TextEditor(text: $text)
                        .font(.quote(.body))
                        .frame(minHeight: 180)
                        .focused($focused)
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("What’s good, what’s not, and how long have you used it?")
                                    .font(.quote(.body))
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                } footer: {
                    HStack(alignment: .top) {
                        Text("Keep it about the product. No links or contact details. Your review is saved on this iPhone only.")
                        Spacer()
                        Text("\(text.count)/\(ReviewRules.maxLength)").monospacedDigit()
                    }
                }

                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Color.negative) }
                }
            }
            .navigationTitle(product.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { post() }.disabled(problem != nil)
                }
            }
            .onAppear { focused = true }
        }
        .interactiveDismissDisabled(!text.isEmpty)
    }

    private func post() {
        do {
            try store.saveReview(productId: product.id, text: text.trimmingCharacters(in: .whitespacesAndNewlines), ownership: ownership)
            posted()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
