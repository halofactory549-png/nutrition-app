import SwiftUI

/// A meal's foods, portions, and nutrition breakdown.
struct MealDetailView: View {
    let meal: Meal

    var body: some View {
        let totals = meal.nutrients

        List {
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
                        Text("These values are estimates. A photo can't show exact weights, hidden ingredients, or how much oil was used.")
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
        MealDetailView(meal: SampleData.sampleMeal)
    }
}

#Preview("Dark, larger text") {
    NavigationStack {
        MealDetailView(meal: SampleData.busyDay.meals[4])
    }
    .environment(\.dynamicTypeSize, .accessibility3)
    .preferredColorScheme(.dark)
}
#endif
