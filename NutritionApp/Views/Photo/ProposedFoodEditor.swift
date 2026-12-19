import SwiftUI

/// Corrects one proposed food: its name, amount, unit and food-list match. Changing the match
/// changes the nutrition source used after confirmation.
struct ProposedFoodEditor: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    @State private var food: ProposedFood
    let title: String
    let onDone: (ProposedFood) -> Void

    init(food: ProposedFood, title: String, onDone: @escaping (ProposedFood) -> Void) {
        _food = State(initialValue: food)
        self.title = title
        self.onDone = onDone
    }

    var body: some View {
        let matched = state.foodDatabase.food(id: food.foodID)

        Form {
            Section("Food") {
                TextField("Name", text: $food.name)
                TextField("Preparation (optional)", text: preparation)
            }

            Section("Amount") {
                LabeledContent("Amount") {
                    TextField("Amount", value: $food.quantity, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                }
                if let matched {
                    Picker("Unit", selection: $food.unit) {
                        ForEach(unitChoices(for: matched), id: \.self) { Text($0).tag($0) }
                    }
                } else {
                    LabeledContent("Unit") {
                        TextField("serving, cup, g", text: $food.unit)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                    }
                }
            }

            Section {
                if let matched {
                    LabeledContent("Matched to", value: matched.displayName)
                    Button("Remove match", role: .destructive) { food.foodID = nil }
                }
                NavigationLink {
                    FoodMatchList(initialQuery: food.name) { selected in
                        apply(selected)
                    }
                } label: {
                    Text(matched == nil ? "Choose from the food list" : "Choose a different food")
                }
            } header: {
                Text("Nutrition source")
            } footer: {
                Text(matched == nil
                     ? "Without a match, you'll be asked for this food's values after confirming."
                     : "Values come from this food-list record after you confirm.")
            }
        }
        .keyboardDoneButton()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    endEditing()
                    DispatchQueue.main.async { onDone(food) }
                }
                .disabled(food.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private var preparation: Binding<String> {
        Binding(
            get: { food.preparation ?? "" },
            set: { food.preparation = $0.isEmpty ? nil : $0 }
        )
    }

    private func unitChoices(for matched: Food) -> [String] {
        var units = NutritionCalculator.unitChoices(for: matched)
        if !units.contains(food.unit) { units.append(food.unit) }
        return units
    }

    /// Switching to another record keeps the amount if its unit still converts; otherwise it
    /// starts from the new food's first serving.
    private func apply(_ selected: Food) {
        food.foodID = selected.id
        food.name = selected.name
        food.preparation = selected.preparation
        let quantity = food.quantity ?? 0
        if NutritionCalculator.grams(quantity: max(quantity, 1), unit: food.unit, food: selected) == nil {
            food.unit = selected.servings.first?.unit ?? "g"
            food.quantity = selected.servings.isEmpty ? 100 : 1
        }
    }
}

/// Searchable list of the bundled foods. Picking one calls `onSelect` and goes back.
struct FoodMatchList: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var query: String
    let onSelect: (Food) -> Void

    init(initialQuery: String = "", onSelect: @escaping (Food) -> Void) {
        _query = State(initialValue: initialQuery)
        self.onSelect = onSelect
    }

    var body: some View {
        let results = state.foodDatabase.search(query)
        List {
            if results.isEmpty {
                Text("No foods match \"\(query)\".")
                    .foregroundStyle(.secondary)
            }
            ForEach(results) { food in
                Button {
                    onSelect(food)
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
            }
        }
        .searchable(text: $query, prompt: "Search foods")
        .navigationTitle("Food list")
        .navigationBarTitleDisplayMode(.inline)
    }
}
