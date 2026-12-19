import SwiftUI

/// Edits one food: its portion for a database food, or its name, portion and values for a
/// manual entry. The caller wraps it in a NavigationStack and closes it from `onDone`.
struct FoodItemEditor: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    @State private var item: DraftItem
    /// The amount the manual values currently describe. Set only when the values were already
    /// complete on opening (or after switching from a listed food), so typing a brand-new entry
    /// never rescales values the user just entered.
    @State private var scalingBase: Double?
    private let doneTitle: String
    private let showsCancel: Bool
    private let onDone: (DraftItem) -> Void

    init(
        item: DraftItem,
        doneTitle: String = "Done",
        showsCancel: Bool = true,
        onDone: @escaping (DraftItem) -> Void
    ) {
        _item = State(initialValue: item)
        _scalingBase = State(initialValue: item.isManual && item.manual.complete != nil ? item.quantity : nil)
        self.doneTitle = doneTitle
        self.showsCancel = showsCancel
        self.onDone = onDone
    }

    var body: some View {
        let database = state.foodDatabase
        let food = database.food(id: item.foodID)
        let resolution = NutritionCalculator.resolve(item, database: database)

        Form {
            if let food {
                databaseSections(food: food, resolution: resolution)
            } else if item.foodID != nil {
                Section {
                    Text(UnresolvedReason.unknownFood.message)
                    Button("Enter values manually") { switchToManual(resolution: resolution) }
                }
            } else {
                manualSections
            }

            Section("Nutrition") {
                if let resolved = resolution.resolved {
                    NutrientRows(nutrients: resolved.nutrients)
                    if let grams = resolved.grams {
                        LabeledContent("Weight", value: Format.grams(grams))
                            .accessibilityValue(Format.spokenGrams(grams))
                    }
                    LabeledContent("Source", value: resolved.source)
                } else if let reason = resolution.unresolvedReason {
                    Label {
                        Text(reason.message)
                    } icon: {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                    }
                }
            }

            Section {
                Toggle("Portion is an estimate", isOn: $item.isEstimate)
            } footer: {
                Text("Turn this on if you guessed the amount rather than weighing or measuring it.")
            }
        }
        .keyboardDoneButton()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(item.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsCancel {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(doneTitle) { finish() }
                    .disabled(item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .onChange(of: item.quantity) { _, newValue in
            // Saved manual values describe the whole portion, so they scale with it. Clearing the
            // field keeps the last amount as the base, so typing a new number still scales once.
            guard item.isManual, let base = scalingBase, base > 0, let newValue, newValue > 0 else { return }
            item.manual = item.manual.scaled(by: newValue / base)
            scalingBase = newValue
        }
    }

    // MARK: Database food

    @ViewBuilder
    private func databaseSections(food: Food, resolution: ItemResolution) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(food.name)
                    .font(.headline)
                if let preparation = food.preparation {
                    Text(preparation)
                        .foregroundStyle(.secondary)
                }
            }
            Button("Enter values manually instead") { switchToManual(resolution: resolution) }
        }

        Section {
            AmountField(quantity: $item.quantity)
            Picker("Unit", selection: $item.unit) {
                ForEach(unitChoices(for: food), id: \.self) { unit in
                    Text(unitLabel(unit, food: food)).tag(unit)
                }
            }
        } header: {
            Text("Portion")
        } footer: {
            Text("Values are calculated from the food's nutrition per 100 g.")
        }
    }

    private func unitChoices(for food: Food) -> [String] {
        var units = NutritionCalculator.unitChoices(for: food)
        if !units.contains(item.unit) { units.append(item.unit) }
        return units
    }

    private func unitLabel(_ unit: String, food: Food) -> String {
        if let serving = food.servings.first(where: { $0.unit == unit }) {
            return "\(unit) (\(Format.grams(serving.grams)))"
        }
        return unit
    }

    // MARK: Manual entry

    @ViewBuilder
    private var manualSections: some View {
        Section {
            TextField("Name", text: $item.name)
            TextField("Preparation (optional)", text: preparation)
            NavigationLink {
                FoodMatchList(initialQuery: item.name) { food in
                    useListedFood(food)
                }
            } label: {
                Label("Choose from the food list", systemImage: "list.bullet")
            }
        } header: {
            Text("Food")
        } footer: {
            if item.lookupFailed {
                Text("This food from your photo isn't in the food list under that name. Pick the closest food, or enter its values below.")
            }
        }

        Section("Portion") {
            AmountField(quantity: $item.quantity)
            LabeledContent("Unit") {
                TextField("serving, cup, g", text: $item.unit)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.never)
            }
        }

        Section {
            ManualNutrientField(title: "Calories", unit: "cal", spokenUnit: "calories", value: $item.manual.calories)
            ManualNutrientField(title: "Protein", unit: "g", spokenUnit: "grams", value: $item.manual.protein)
            ManualNutrientField(title: "Carbs", unit: "g", spokenUnit: "grams", value: $item.manual.carbs)
            ManualNutrientField(title: "Fat", unit: "g", spokenUnit: "grams", value: $item.manual.fat)
        } header: {
            Text("Nutrition for this portion")
        } footer: {
            Text("Enter 0 if a value is truly zero. An empty field counts as missing, and the meal can't be saved until it's filled in. When you reopen a food that already has all four values, changing its amount scales them.")
        }
    }

    private var preparation: Binding<String> {
        Binding(
            get: { item.preparation ?? "" },
            set: { item.preparation = $0.isEmpty ? nil : $0 }
        )
    }

    // MARK: Actions

    /// Keeps the current values (if calculated) so the switch doesn't lose them.
    private func switchToManual(resolution: ItemResolution) {
        if let food = state.foodDatabase.food(id: item.foodID) {
            item.name = food.name
            item.preparation = food.preparation
        }
        item.manual = resolution.resolved.map { ManualNutrients($0.nutrients) } ?? ManualNutrients()
        item.foodID = nil
        item.preserved = nil
        scalingBase = item.manual.complete != nil ? item.quantity : nil
    }

    /// Turns a manual or unmatched food into a listed one, keeping the amount when it converts.
    private func useListedFood(_ food: Food) {
        let quantity = item.quantity ?? 1
        let keepsAmount = NutritionCalculator.grams(quantity: quantity, unit: item.unit, food: food) != nil
        item.foodID = food.id
        item.name = food.name
        item.preparation = food.preparation
        item.lookupFailed = false
        item.preserved = nil
        scalingBase = nil
        if !keepsAmount {
            item.unit = food.servings.first?.unit ?? "g"
            item.quantity = food.servings.isEmpty ? 100 : 1
        }
    }

    private func finish() {
        endEditing()
        DispatchQueue.main.async {
            onDone(item)
        }
    }
}

private struct AmountField: View {
    @Binding var quantity: Double?

    var body: some View {
        LabeledContent("Amount") {
            TextField("Amount", value: positive, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel("Amount")
        }
    }

    /// Zero or negative amounts count as missing.
    private var positive: Binding<Double?> {
        Binding(
            get: { quantity },
            set: { newValue in
                if let newValue, newValue > 0 {
                    quantity = newValue
                } else {
                    quantity = nil
                }
            }
        )
    }
}

private struct ManualNutrientField: View {
    let title: String
    let unit: String
    let spokenUnit: String
    @Binding var value: Double?

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField("Missing", value: nonNegative, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("\(title) in \(spokenUnit)")
                Text(unit)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Negative values are ignored; zero is kept as a real value.
    private var nonNegative: Binding<Double?> {
        Binding(
            get: { value },
            set: { newValue in
                if let newValue, newValue < 0 { return }
                value = newValue
            }
        )
    }
}

#if DEBUG
#Preview("Database food") {
    let state = SampleData.state()
    return NavigationStack {
        FoodItemEditor(item: DraftItem(food: state.foodDatabase.foods[0])) { _ in }
    }
    .environment(state)
}

#Preview("Manual, missing values") {
    var item = DraftItem(manualNamed: "Homemade soup")
    item.manual.calories = 220
    return NavigationStack {
        FoodItemEditor(item: item) { _ in }
    }
    .environment(SampleData.state())
}
#endif
