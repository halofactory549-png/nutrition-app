#if DEBUG
import Foundation

/// Sample days for SwiftUI previews and debug screenshots only.
/// Compiled out of release builds; never shown in a real user's history.
enum SampleData {
    enum Scenario {
        /// Today, matching the spec mock: 3 meals, 1,240 cal, 32 fl oz.
        case partial
        /// Yesterday: six meals and plenty of water, with long names for wrapping.
        case busy
        /// Two days ago: nothing logged.
        case empty
    }

    static let calendar = Calendar.current

    /// Fixed "today" (Friday, 18 December 2026, as in the spec mock) so previews don't drift.
    static let today: Date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18)) ?? .now

    /// Goals used only in sample data. These are not defaults.
    static let sampleGoals = Goals(calories: 2000, protein: 120, carbs: 220, fat: 65, water: 64)

    static func state(_ scenario: Scenario = .partial, withGoals: Bool = true) -> AppState {
        var preferences = UserPreferences()
        if withGoals { preferences.goals = sampleGoals }
        let selected: Date = switch scenario {
        case .partial: today
        case .busy: day(-1)
        case .empty: day(-2)
        }
        return AppState(
            logs: logs,
            preferences: preferences,
            today: today,
            selectedDate: selected,
            calendar: calendar
        )
    }

    /// A first-launch state: no entries, no goals.
    static func blankState() -> AppState {
        AppState(today: today, calendar: calendar)
    }

    static var sampleMeal: Meal { partialDay.meals[1] }

    // MARK: Days

    static var logs: [DayLog] { [partialDay, busyDay, lightDay, waterOnlyDay, lastMonthDay] }

    /// Built once, so meal IDs stay stable for previews that look meals up by ID.
    static let partialDay: DayLog = makePartialDay()

    private static func makePartialDay() -> DayLog {
        DayLog(
            date: day(0),
            meals: [
                Meal(time: at(0, 7, 45), label: .breakfast, title: "Oatmeal and berries", items: [
                    item("Oatmeal", prep: "Cooked with milk", qty: 1, unit: "cup", grams: 240,
                         Nutrients(calories: 300, protein: 13, carbs: 48, fat: 7)),
                    item("Mixed berries", prep: "Fresh", qty: 0.75, unit: "cup", grams: 110,
                         Nutrients(calories: 80, protein: 1, carbs: 19, fat: 0.5)),
                ]),
                Meal(time: at(0, 12, 30), label: .lunch, title: "Chicken rice bowl", items: [
                    item("Chicken breast", prep: "Grilled", qty: 130, unit: "g", grams: 130,
                         Nutrients(calories: 215, protein: 40, carbs: 0, fat: 4.7)),
                    item("White rice", prep: "Steamed", qty: 0.75, unit: "cup", grams: 120,
                         Nutrients(calories: 155, protein: 3, carbs: 34, fat: 0.3)),
                    item("Broccoli", prep: "Steamed", qty: 0.5, unit: "cup", grams: 45,
                         Nutrients(calories: 27, protein: 1, carbs: 5, fat: 0.3)),
                    item("Sesame-ginger dressing", prep: nil, qty: 3, unit: "tbsp", grams: nil,
                         Nutrients(calories: 223, protein: 0, carbs: 10, fat: 20.7)),
                ]),
                Meal(time: at(0, 15, 10), label: .snack, title: "Yogurt and granola", items: [
                    item("Greek yogurt", prep: "Plain", qty: 170, unit: "g", grams: 170,
                         Nutrients(calories: 100, protein: 17, carbs: 6, fat: 0.7)),
                    item("Granola", prep: nil, qty: 0.25, unit: "cup", grams: 30,
                         Nutrients(calories: 140, protein: 3, carbs: 20, fat: 5.8)),
                ]),
            ],
            water: [
                WaterEntry(time: at(0, 8, 5), volume: 8, name: "Cup"),
                WaterEntry(time: at(0, 13, 0), volume: 24, name: "Bottle"),
            ]
        )
    }

    /// Built once, so meal IDs stay stable for previews that look meals up by ID.
    static let busyDay: DayLog = makeBusyDay()

    private static func makeBusyDay() -> DayLog {
        DayLog(
            date: day(-1),
            meals: [
                Meal(time: at(-1, 7, 15), label: .breakfast, title: "Scrambled eggs on whole-grain toast", items: [
                    item("Eggs", prep: "Scrambled in butter", qty: 2, unit: "large", grams: 100,
                         Nutrients(calories: 200, protein: 13, carbs: 2, fat: 15)),
                    item("Whole-grain toast", prep: "Toasted", qty: 2, unit: "slices", grams: 70,
                         Nutrients(calories: 220, protein: 9, carbs: 38, fat: 3)),
                ]),
                Meal(time: at(-1, 9, 40), label: .snack, title: "Oat milk latte", items: [
                    item("Oat milk latte", prep: nil, qty: 16, unit: "fl oz", grams: nil,
                         Nutrients(calories: 190, protein: 3, carbs: 27, fat: 7)),
                ]),
                Meal(time: at(-1, 12, 45), label: .lunch, title: "Turkey and avocado sandwich", items: [
                    item("Turkey and avocado sandwich", prep: "On sourdough", qty: 1, unit: "sandwich", grams: 250,
                         Nutrients(calories: 560, protein: 34, carbs: 52, fat: 22)),
                ]),
                Meal(time: at(-1, 16, 0), label: .snack, title: "Apple with peanut butter", items: [
                    item("Apple", prep: "Sliced", qty: 1, unit: "medium", grams: 180,
                         Nutrients(calories: 95, protein: 0.5, carbs: 25, fat: 0.3)),
                    item("Peanut butter", prep: nil, qty: 2, unit: "tbsp", grams: 32,
                         Nutrients(calories: 190, protein: 7, carbs: 7, fat: 16)),
                ]),
                Meal(time: at(-1, 19, 20), label: .dinner, title: "Salmon with roasted potatoes and green salad", items: [
                    item("Salmon fillet", prep: "Baked", qty: 150, unit: "g", grams: 150,
                         Nutrients(calories: 310, protein: 33, carbs: 0, fat: 19)),
                    item("Potatoes", prep: "Roasted in olive oil", qty: 1, unit: "cup", grams: 150,
                         Nutrients(calories: 230, protein: 4, carbs: 33, fat: 9)),
                    item("Green salad", prep: "With vinaigrette", qty: 2, unit: "cups", grams: 90,
                         Nutrients(calories: 120, protein: 2, carbs: 6, fat: 10)),
                ]),
                Meal(time: at(-1, 21, 30), label: .snack, title: "Dark chocolate", items: [
                    item("Dark chocolate", prep: "70% cocoa", qty: 30, unit: "g", grams: 30,
                         Nutrients(calories: 170, protein: 2, carbs: 13, fat: 12)),
                ]),
            ],
            water: [
                WaterEntry(time: at(-1, 7, 0), volume: 8, name: "Cup"),
                WaterEntry(time: at(-1, 10, 30), volume: 24, name: "Bottle"),
                WaterEntry(time: at(-1, 14, 15), volume: 24, name: "Bottle"),
                WaterEntry(time: at(-1, 17, 45), volume: 12.5, name: "Custom"),
                WaterEntry(time: at(-1, 20, 0), volume: 8, name: "Cup"),
            ]
        )
    }

    /// Built once, so meal IDs stay stable for previews that look meals up by ID.
    static let lightDay: DayLog = makeLightDay()

    private static func makeLightDay() -> DayLog {
        DayLog(
            date: day(-3),
            meals: [
                Meal(time: at(-3, 13, 0), label: .lunch, title: nil, items: [
                    item("Lentil soup", prep: nil, qty: 1.5, unit: "cups", grams: 360,
                         Nutrients(calories: 320, protein: 18, carbs: 50, fat: 5)),
                ]),
            ],
            water: [WaterEntry(time: at(-3, 9, 0), volume: 16, name: "Custom")]
        )
    }

    /// Built once, so meal IDs stay stable for previews that look meals up by ID.
    static let waterOnlyDay: DayLog = makeWaterOnlyDay()

    private static func makeWaterOnlyDay() -> DayLog {
        DayLog(date: day(-5), water: [WaterEntry(time: at(-5, 11, 0), volume: 24, name: "Bottle")])
    }

    /// Built once, so meal IDs stay stable for previews that look meals up by ID.
    static let lastMonthDay: DayLog = makeLastMonthDay()

    private static func makeLastMonthDay() -> DayLog {
        DayLog(
            date: day(-20),
            meals: [
                Meal(time: at(-20, 18, 30), label: nil, title: nil, items: [
                    item("Vegetable stir-fry", prep: "With tofu", qty: 1, unit: "plate", grams: nil,
                         Nutrients(calories: 350, protein: 18, carbs: 30, fat: 17)),
                    item("Brown rice", prep: "Steamed", qty: 0.5, unit: "cup", grams: 100,
                         Nutrients(calories: 110, protein: 2.5, carbs: 23, fat: 0.9)),
                ]),
            ]
        )
    }

    // MARK: Helpers

    static func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: today) ?? today
    }

    static func at(_ offset: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day(offset)) ?? day(offset)
    }

    static func item(
        _ name: String, prep: String?, qty: Double, unit: String, grams: Double?, _ nutrients: Nutrients
    ) -> FoodItem {
        FoodItem(
            name: name, preparation: prep, quantity: qty, unit: unit, weightGrams: grams,
            source: "Sample values (not from a nutrition database)",
            nutrients: nutrients, isEstimate: true
        )
    }
}
#endif
