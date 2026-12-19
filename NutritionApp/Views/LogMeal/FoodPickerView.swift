import SwiftUI

/// Adds a food to a meal: pick one from the bundled list, or enter one manually.
struct FoodPickerView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    let onPick: (DraftItem) -> Void

    var body: some View {
        let results = state.foodDatabase.search(query)

        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        FoodItemEditor(
                            item: DraftItem(manualNamed: query.trimmingCharacters(in: .whitespacesAndNewlines)),
                            doneTitle: "Add",
                            showsCancel: false
                        ) { item in
                            onPick(item)
                            dismiss()
                        }
                    } label: {
                        Label("Enter a food manually", systemImage: "square.and.pencil")
                    }
                }

                Section {
                    if results.isEmpty {
                        Text("No foods match \"\(query)\". Enter it manually instead.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(results) { food in
                        Button {
                            onPick(DraftItem(food: food))
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(food.name)
                                    .foregroundStyle(.primary)
                                if let preparation = food.preparation {
                                    Text(preparation)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityLabel(food.displayName)
                        .accessibilityHint("Adds this food. You can change the amount afterwards.")
                    }
                } header: {
                    Text("Foods")
                } footer: {
                    Text(state.foodDatabase.name)
                }
            }
            .searchable(text: $query, prompt: "Search foods")
            .navigationTitle("Add food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    FoodPickerView { _ in }
        .environment(SampleData.state())
}
#endif
