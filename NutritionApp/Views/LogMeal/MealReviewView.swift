import SwiftUI

/// The editable meal review screen, used for new meals and for editing saved ones.
/// Nothing is written until Save; Cancel leaves the log exactly as it was.
struct MealReviewView: View {
    @Environment(AppState.self) private var state

    @State private var draft: MealDraft
    private let original: MealDraft
    /// The meal photo, kept visible while reviewing a photo-based meal. Never saved.
    private let photo: MealPhoto?
    private let onCancel: () -> Void
    private let onSaved: () -> Void

    @State private var editingItem: DraftItem?
    @State private var showingFoodPicker = false
    @State private var confirmingDiscard = false
    @State private var isSaving = false
    @State private var saveError: String?

    init(
        draft: MealDraft,
        photo: MealPhoto? = nil,
        onCancel: @escaping () -> Void,
        onSaved: @escaping () -> Void
    ) {
        _draft = State(initialValue: draft)
        original = draft
        self.photo = photo
        self.onCancel = onCancel
        self.onSaved = onSaved
    }

    /// A photo-based meal always asks before discarding, since the confirmed foods would be lost.
    private var hasChanges: Bool { draft != original || photo != nil }

    var body: some View {
        let database = state.foodDatabase
        let totals = draft.totals(database: database)

        Form {
            if let photo {
                Section {
                    MealPhotoView(photo: photo, maxHeight: 200)
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                } footer: {
                    Text("Estimated from your photo and your answers. The photo is deleted when you save or cancel.")
                }
            }

            if state.mealStorageFailed {
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(StorageWarningView.title)
                                .font(.headline)
                            Text("This meal will only be kept until the app closes.")
                                .font(.subheadline)
                        }
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(dayHeading)
                        .font(.title3.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    if !isToday {
                        Text("This meal will be saved to this earlier day.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                DatePicker("Time", selection: $draft.time, displayedComponents: .hourAndMinute)
                Picker("Meal", selection: $draft.label) {
                    Text("None").tag(MealLabel?.none)
                    ForEach(MealLabel.allCases, id: \.self) { label in
                        Text(label.title).tag(MealLabel?.some(label))
                    }
                }
                TextField("Name (optional)", text: $draft.title)
            }

            Section {
                if draft.items.isEmpty {
                    Text("No foods yet. Add at least one food to save this meal.")
                        .foregroundStyle(.secondary)
                }
                ForEach(draft.items) { item in
                    let resolution = NutritionCalculator.resolve(item, database: database)
                    Button {
                        editingItem = item
                    } label: {
                        ReviewItemRow(item: item, resolution: resolution)
                    }
                    .accessibilityHint("Edits this food")
                }
                .onDelete { draft.items.remove(atOffsets: $0) }

                Button {
                    showingFoodPicker = true
                } label: {
                    Label("Add food", systemImage: "plus.circle")
                }
            } header: {
                Text("Foods")
            } footer: {
                if !draft.items.isEmpty {
                    Text("Tap a food to change it. Swipe left to remove it.")
                }
            }

            Section("Total") {
                if let totals {
                    NutrientRows(nutrients: totals)
                } else if draft.items.isEmpty {
                    Text("Add a food to see the total.")
                        .foregroundStyle(.secondary)
                } else {
                    Label {
                        Text("No total yet: \(draft.unresolvedNames(database: database).joined(separator: ", ")) still needs details.")
                    } icon: {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                    }
                }
            }

            if !draft.assumptions.isEmpty {
                Section {
                    ForEach(draft.assumptions, id: \.self) { assumption in
                        Label {
                            Text(assumption)
                                .font(.subheadline)
                        } icon: {
                            Image(systemName: "info.circle")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                } header: {
                    Text("Assumptions in this estimate")
                } footer: {
                    Text("A photo can't show exact weights, hidden ingredients, or how much oil was used.")
                }
            }

            if let saveError {
                Section {
                    Text(saveError)
                        .foregroundStyle(.red)
                }
            }
        }
        .keyboardDoneButton()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(draft.isNew ? "New meal" : "Edit meal")
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(hasChanges)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if hasChanges {
                        confirmingDiscard = true
                    } else {
                        onCancel()
                    }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(saveTitle) { save() }
                    .disabled(totals == nil || isSaving)
            }
        }
        .confirmationDialog("Discard this meal?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button(draft.isNew ? "Discard meal" : "Discard changes", role: .destructive) { onCancel() }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("Nothing will be saved.")
        }
        .sheet(item: $editingItem) { item in
            NavigationStack {
                FoodItemEditor(item: item) { updated in
                    if let index = draft.items.firstIndex(where: { $0.id == updated.id }) {
                        draft.items[index] = updated
                    }
                    editingItem = nil
                }
            }
            .environment(state)
        }
        .sheet(isPresented: $showingFoodPicker) {
            FoodPickerView { newItem in
                draft.items.append(newItem)
            }
            .environment(state)
        }
    }

    private var isToday: Bool { state.isToday(draft.day) }

    private var dayHeading: String {
        isToday ? "Today" : draft.day.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
    }

    private var saveTitle: String {
        if isToday { return "Save" }
        return "Save to \(draft.day.formatted(.dateTime.month(.abbreviated).day()))"
    }

    /// Saves once. Repeated taps are ignored while a save is in progress, and the button stays
    /// disabled after success while the screen closes.
    private func save() {
        guard !isSaving else { return }
        isSaving = true
        endEditing()
        DispatchQueue.main.async {
            guard let meal = draft.makeMeal(database: state.foodDatabase, calendar: state.calendar) else {
                isSaving = false
                return
            }
            do {
                try state.saveMeal(meal, on: draft.day)
                onSaved()
            } catch {
                saveError = "The meal couldn't be saved. Please try again."
                isSaving = false
            }
        }
    }
}

private struct ReviewItemRow: View {
    let item: DraftItem
    let resolution: ItemResolution

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayName)
                    .foregroundStyle(.primary)
                Text(portion)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let reason = resolution.unresolvedReason {
                    Label {
                        Text(reason.message)
                            .foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                    }
                    .font(.subheadline)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let resolved = resolution.resolved {
                Text(Format.calories(resolved.nutrients.calories))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    private var portion: String {
        var parts: [String] = []
        if let preparation = item.preparation, !preparation.isEmpty { parts.append(preparation) }
        if let quantity = item.quantity {
            parts.append("\(Format.quantity(quantity)) \(item.unit)")
        } else {
            parts.append("No amount yet")
        }
        return parts.joined(separator: " · ")
    }
}

/// Calories and the three macros, as labelled rows.
struct NutrientRows: View {
    let nutrients: Nutrients

    var body: some View {
        LabeledContent("Calories", value: Format.calories(nutrients.calories))
            .accessibilityValue(Format.spokenCalories(nutrients.calories))
        LabeledContent("Protein", value: Format.grams(nutrients.protein))
            .accessibilityValue(Format.spokenGrams(nutrients.protein))
        LabeledContent("Carbs", value: Format.grams(nutrients.carbs))
            .accessibilityValue(Format.spokenGrams(nutrients.carbs))
        LabeledContent("Fat", value: Format.grams(nutrients.fat))
            .accessibilityValue(Format.spokenGrams(nutrients.fat))
    }
}

#if DEBUG
#Preview("New meal") {
    NavigationStack {
        MealReviewView(draft: SampleData.state().newMealDraft(now: SampleData.at(0, 12, 30)), onCancel: {}, onSaved: {})
    }
    .environment(SampleData.state())
}

#Preview("Editing, larger text") {
    let state = SampleData.state()
    return NavigationStack {
        MealReviewView(draft: MealDraft(editing: SampleData.sampleMeal, day: SampleData.today), onCancel: {}, onSaved: {})
    }
    .environment(state)
    .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
