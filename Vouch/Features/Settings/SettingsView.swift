import SwiftUI

/// Appearance, erase data, and how Vouch uses AI and affiliate links. There is no account.
struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmErase = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            List {
                Section("Appearance") {
                    Picker("Appearance", selection: $store.appearance) {
                        ForEach(Appearance.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section {
                    Button("Erase my data on this iPhone", role: .destructive) { confirmErase = true }
                } header: {
                    Text("Your data")
                } footer: {
                    Text("Vouch has no accounts. Saved and liked products, your reviews, history and stores are kept only on this iPhone and are never sent anywhere.")
                }

                if !store.isDemo {
                    Section {
                        Toggle("Share anonymous views", isOn: $store.shareViews)
                    } footer: {
                        Text("Vouch notes which products are opened, under a random number that isn’t linked to you, so Compare can show what people also looked at. A product only shows there once at least two people opened both. Erasing your data gives you a new number.")
                    }
                }

                Section("About Vouch") {
                    Label("Comments are shown word for word with their likes, and link back to the original.", systemImage: "quote.opening")
                    Label("The AI summary, Known for topics and Positive or Negative tags are written by a free open model. Every claim links to the comments behind it.", systemImage: "sparkle")
                    Label("Some store links are affiliate links. Vouch may earn a commission, which never changes the price or the comments you see.", systemImage: "bag")
                    if store.isDemo {
                        Label("Sample data: invented comments and prices, for testing.", systemImage: "info.circle")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done", systemImage: "xmark") { dismiss() } }
            .confirmationDialog("Erase everything Vouch keeps on this iPhone?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase", role: .destructive) { store.eraseLocalData() }
            } message: {
                Text("Saved and liked products, your reviews, history and recent searches will be deleted. This can’t be undone.")
            }
        }
    }
}
