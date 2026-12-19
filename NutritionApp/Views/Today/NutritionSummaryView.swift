import SwiftUI

/// Tracked calories and macros for the selected day. Goal progress appears only when a goal is set.
struct NutritionSummaryView: View {
    let totals: Nutrients
    let goals: Goals
    var tracked = TrackedMetrics()

    var body: some View {
        Card {
            if tracked.calories {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Format.whole(totals.calories))
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .monospacedDigit()
                    Text(calorieCaption)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(calorieAccessibilityLabel)

                if let goal = goals.calories, goal > 0 {
                    ProgressView(value: min(totals.calories / goal, 1))
                        .tint(.accentColor)
                        .accessibilityLabel("Calorie goal")
                        .accessibilityValue("\(Int((totals.calories / goal * 100).rounded())) percent")
                }
            }

            if tracked.protein || tracked.carbs || tracked.fat {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 16) { macros }
                    VStack(alignment: .leading, spacing: 12) { macros }
                }
            }
        }
    }

    @ViewBuilder private var macros: some View {
        if tracked.protein {
            MacroView(name: "Protein", value: totals.protein, goal: goals.protein)
        }
        if tracked.carbs {
            MacroView(name: "Carbs", value: totals.carbs, goal: goals.carbs)
        }
        if tracked.fat {
            MacroView(name: "Fat", value: totals.fat, goal: goals.fat)
        }
    }

    private var calorieCaption: String {
        if let goal = goals.calories, goal > 0 {
            return "of \(Format.whole(goal)) calories"
        }
        return "calories logged"
    }

    private var calorieAccessibilityLabel: String {
        var text = "\(Format.spokenCalories(totals.calories)) logged"
        if let goal = goals.calories, goal > 0 {
            text += " of a \(Format.whole(goal)) calorie goal"
        }
        return text
    }
}

private struct MacroView: View {
    let name: String
    let value: Double
    let goal: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(Format.grams(value))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
            if let goal, goal > 0 {
                Text("of \(Format.grams(goal))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        var text = "\(name), \(Format.spokenGrams(value))"
        if let goal, goal > 0 { text += " of \(Format.spokenGrams(goal))" }
        return text
    }
}

#if DEBUG
#Preview("With goals") {
    NutritionSummaryView(totals: SampleData.partialDay.nutrients, goals: SampleData.sampleGoals)
        .padding()
        .background(Theme.screenBackground)
}

#Preview("No goals, empty") {
    NutritionSummaryView(totals: .zero, goals: Goals())
        .padding()
        .background(Theme.screenBackground)
}

#Preview("Calories and protein only") {
    NutritionSummaryView(
        totals: SampleData.partialDay.nutrients,
        goals: Goals(),
        tracked: TrackedMetrics(calories: true, protein: true, carbs: false, fat: false, water: true)
    )
    .padding()
    .background(Theme.screenBackground)
}
#endif
