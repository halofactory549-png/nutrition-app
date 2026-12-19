import Foundation

// Value types the views use. Saved meals are stored with SwiftData (see SavedMeal.swift)
// and converted to these types; water is still in memory only.

struct Nutrients: Hashable, Codable {
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double

    static let zero = Nutrients(calories: 0, protein: 0, carbs: 0, fat: 0)

    static func + (lhs: Nutrients, rhs: Nutrients) -> Nutrients {
        Nutrients(
            calories: lhs.calories + rhs.calories,
            protein: lhs.protein + rhs.protein,
            carbs: lhs.carbs + rhs.carbs,
            fat: lhs.fat + rhs.fat
        )
    }

    static func * (lhs: Nutrients, factor: Double) -> Nutrients {
        Nutrients(
            calories: lhs.calories * factor,
            protein: lhs.protein * factor,
            carbs: lhs.carbs * factor,
            fat: lhs.fat * factor
        )
    }
}

enum MealLabel: String, CaseIterable, Hashable {
    case breakfast, lunch, dinner, snack

    var title: String {
        switch self {
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .dinner: "Dinner"
        case .snack: "Snack"
        }
    }

    /// A sensible default for a new meal logged at this time of day.
    static func suggested(forHour hour: Int) -> MealLabel {
        switch hour {
        case 4..<11: .breakfast
        case 11..<15: .lunch
        case 17..<22: .dinner
        default: .snack
        }
    }
}

/// A confirmed food in a saved meal. Nutrient values are the ones calculated at save time
/// and are never recalculated from the food database afterwards.
struct FoodItem: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var preparation: String?
    var quantity: Double
    var unit: String
    var weightGrams: Double?
    /// Human-readable source, such as the dataset name or "Entered manually".
    var source: String
    /// The food database record used, or nil for manual entries.
    var sourceID: String? = nil
    var nutrients: Nutrients
    var isEstimate: Bool
}

struct Meal: Identifiable, Hashable {
    var id = UUID()
    var time: Date
    var label: MealLabel?
    /// Optional name such as "Chicken rice bowl". When empty, the main food items are shown instead.
    var title: String?
    var items: [FoodItem]

    /// Sum of unrounded item values; rounding happens only for display.
    var nutrients: Nutrients { items.reduce(.zero) { $0 + $1.nutrients } }
    var hasEstimates: Bool { items.contains { $0.isEstimate } }
    var displayLabel: String { label?.title ?? "Meal" }

    /// The title, or the highest-calorie food items: "A", "A and B", or "A, B, and 2 more".
    var displayTitle: String {
        if let title = title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            return title
        }
        let names = items
            .sorted { $0.nutrients.calories > $1.nutrients.calories }
            .map(\.name)
        switch names.count {
        case 0: return displayLabel
        case 1: return names[0]
        case 2: return "\(names[0]) and \(names[1])"
        default: return "\(names[0]), \(names[1]), and \(names.count - 2) more"
        }
    }
}

/// A logged drink. Volume and name are copied from the shortcut when logged,
/// so editing or deleting a shortcut later never changes past entries.
struct WaterEntry: Identifiable, Hashable {
    let id = UUID()
    var time: Date
    /// Volume in US fluid ounces.
    var volume: Double
    var name: String
}

struct DayLog: Hashable {
    var date: Date
    var meals: [Meal] = []
    var water: [WaterEntry] = []

    var nutrients: Nutrients { meals.reduce(.zero) { $0 + $1.nutrients } }
    var waterTotal: Double { water.reduce(0) { $0 + $1.volume } }
    var isEmpty: Bool { meals.isEmpty && water.isEmpty }
}
