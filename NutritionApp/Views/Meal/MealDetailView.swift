import SwiftUI

/// A meal's foods, portions, and nutrition breakdown, with Edit and Delete.
struct MealDetailView: View {
    let mealID: UUID

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var deleteError: String?

    var body: some View {
        if let found = state.meal(id: mealID) {
            content(meal: found.meal)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button {
                                editing = true
                            } label: {
                                Label("Edit meal", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                confirmingDelete = true
                            } label: {
                                Label("Delete meal", systemImage: "trash")
                            }
                        } label: {
                            Label("Meal actions", systemImage: "ellipsis.circle")
                        }
                    }
                }
                .sheet(isPresented: $editing) {
                    NavigationStack {
                        MealReviewView(
                            draft: MealDraft(editing: found.meal, day: found.day, calendar: state.calendar),
                            onCancel: { editing = false },
                            onSaved: { editing = false }
                        )
                    }
                    .environment(state)
                }
                .confirmationDialog("Delete this meal?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                    Button("Delete meal", role: .destructive) { delete() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("It will be removed from \(found.day.formatted(.dateTime.weekday(.wide).month(.wide).day())). This can't be undone.")
                }
                .alert("Couldn't delete the meal", isPresented: deleteErrorShown) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(deleteError ?? "")
                }
        } else {
            ContentUnavailableView("Meal not found", systemImage: "fork.knife", description: Text("It may have been deleted."))
        }
    }

    private var deleteErrorShown: Binding<Bool> {
        Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })
    }

    private func delete() {
        do {
            try state.deleteMeal(id: mealID)
            dismiss()
        } catch {
            deleteError = "Please try again."
        }
    }

    private func content(meal: Meal) -> some View {
        let totals = meal.nutrients

        return List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(meal.displayTitle)
                        .font(.title2.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text("\(meal.displayLabel) · \(meal.time.formatted(date: .abbreviated, time: .shortened))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)

                VStack(alignment: .leading, spacing: 2) {
                    Text(Format.whole(totals.calories))
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .monospacedDigit()
                    Text(meal.hasEstimates ? "estimated calories" : "calories")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(meal.hasEstimates ? "Estimated " : "")\(Format.spokenCalories(totals.calories))")

                LabeledContent("Protein", value: Format.grams(totals.protein))
                    .accessibilityValue(Format.spokenGrams(totals.protein))
                LabeledContent("Carbs", value: Format.grams(totals.carbs))
                    .accessibilityValue(Format.spokenGrams(totals.carbs))
                LabeledContent("Fat", value: Format.grams(totals.fat))
                    .accessibilityValue(Format.spokenGrams(totals.fat))
            }

            Section("Foods") {
                ForEach(meal.items) { item in
                    FoodItemRow(item: item)
                }
            }

            if meal.hasEstimates {
                Section {
                    Label {
                        Text("Some portions are estimates, so these values may be off. Exact weights, hidden ingredients and cooking oil can't be confirmed without measuring.")
                            .font(.footnote)
                    } icon: {
                        Image(systemName: "info.circle")
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(meal.displayLabel)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct FoodItemRow: View {
    let item: FoodItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.name)
                    .font(.headline)
                Spacer(minLength: 8)
                Text(Format.calories(item.nutrients.calories))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
            }

            Text(portionLine)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("Protein \(Format.grams(item.nutrients.protein)) · Carbs \(Format.grams(item.nutrients.carbs)) · Fat \(Format.grams(item.nutrients.fat))")
                .font(.subheadline)
                .monospacedDigit()

            Text(item.source)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var portionLine: String {
        [item.preparation, Format.portion(item)].compactMap { $0 }.joined(separator: " · ")
    }

    private var accessibilityLabel: String {
        let n = item.nutrients
        return [
            item.name,
            portionLine,
            Format.spokenCalories(n.calories),
            "protein \(Format.spokenGrams(n.protein))",
            "carbs \(Format.spokenGrams(n.carbs))",
            "fat \(Format.spokenGrams(n.fat))",
            item.source,
        ].joined(separator: ", ")
    }
}

#if DEBUG
#Preview("Lunch") {
    NavigationStack {
        MealDetailView(mealID: SampleData.sampleMeal.id)
    }
    .environment(SampleData.state())
}

#Preview("Dark, larger text") {
    NavigationStack {
        MealDetailView(mealID: SampleData.busyDay.meals[4].id)
    }
    .environment(SampleData.state(.busy))
    .environment(\.dynamicTypeSize, .accessibility3)
    .preferredColorScheme(.dark)
}
#endif
