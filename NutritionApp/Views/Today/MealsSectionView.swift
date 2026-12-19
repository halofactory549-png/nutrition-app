import SwiftUI

/// The day's meals, with Log meal always visible. Empty days show a short invitation.
struct MealsSectionView: View {
    let meals: [Meal]
    let onLogMeal: () -> Void

    var body: some View {
        Card {
            ViewThatFits(in: .horizontal) {
                HStack {
                    heading
                    Spacer(minLength: 12)
                    logButton
                }
                VStack(alignment: .leading, spacing: 12) {
                    heading
                    logButton
                }
            }

            if meals.isEmpty {
                Text("Nothing logged for this day yet. Log a meal to see your nutrition here.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 0) {
                    let sorted = meals.sorted { $0.time < $1.time }
                    ForEach(Array(sorted.enumerated()), id: \.element.id) { index, meal in
                        NavigationLink(value: Route.meal(meal.id)) {
                            MealRow(meal: meal)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(meal.displayLabel), \(meal.displayTitle),\(Format.spokenCalories(meal.nutrients.calories))")
                        .accessibilityHint("Shows foods and nutrition")
                        if index < sorted.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
    }

    private var heading: some View {
        Text("Meals")
            .font(.title3.weight(.bold))
            .accessibilityAddTraits(.isHeader)
    }

    private var logButton: some View {
        Button(action: onLogMeal) {
            Label("Log meal", systemImage: "plus")
        }
        .buttonStyle(PrimaryButtonStyle())
    }
}

private struct MealRow: View {
    let meal: Meal
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    labelAndTitle
                    HStack {
                        calories
                        Spacer()
                        chevron
                    }
                }
            } else {
                HStack(spacing: 12) {
                    labelAndTitle
                    Spacer(minLength: 8)
                    calories
                    chevron
                }
            }
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private var labelAndTitle: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(meal.displayLabel)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(meal.displayTitle)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var calories: some View {
        Text(Format.calories(meal.nutrients.calories))
            .font(.body.weight(.semibold))
            .monospacedDigit()
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tertiary)
    }
}

#if DEBUG
#Preview("Meals") {
    NavigationStack {
        MealsSectionView(meals: SampleData.busyDay.meals, onLogMeal: {})
            .padding()
    }
}

#Preview("Empty") {
    NavigationStack {
        MealsSectionView(meals: [], onLogMeal: {})
            .padding()
    }
}
#endif
