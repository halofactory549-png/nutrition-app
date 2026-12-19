import Foundation

/// A food item whose nutrition could be calculated.
struct ResolvedItem: Hashable {
    var nutrients: Nutrients
    var grams: Double?
    var source: String
    var sourceID: String?
}

/// Why an item's nutrition can't be calculated yet. Missing data is never counted as zero.
enum UnresolvedReason: Hashable {
    case missingName
    case missingQuantity
    case unknownFood
    case needsConversion(unit: String)
    case missingValues([String])
    case noMatch(name: String)

    var message: String {
        switch self {
        case .missingName:
            "Add a name for this food."
        case .missingQuantity:
            "Add an amount."
        case .unknownFood:
            "This food isn't in the food list. Choose another food or enter its values."
        case .needsConversion(let unit):
            "There's no conversion for \"\(unit)\". Enter a weight in g or oz, choose a listed serving, or enter the values manually."
        case .missingValues(let names):
            "Missing \(Self.list(names)). Enter 0 if a value is truly zero."
        case .noMatch(let name):
            "No nutrition match found for \"\(name)\". Choose it from the food list or enter its values."
        }
    }

    private static func list(_ names: [String]) -> String {
        switch names.count {
        case 0: ""
        case 1: names[0]
        case 2: "\(names[0]) and \(names[1])"
        default: names.dropLast().joined(separator: ", ") + ", and " + names[names.count - 1]
        }
    }
}

enum ItemResolution: Hashable {
    case resolved(ResolvedItem)
    case unresolved(UnresolvedReason)

    var resolved: ResolvedItem? {
        if case .resolved(let item) = self { return item }
        return nil
    }

    var unresolvedReason: UnresolvedReason? {
        if case .unresolved(let reason) = self { return reason }
        return nil
    }
}

/// Derives nutrition from confirmed quantities and food data. It never guesses foods or portions,
/// so photo recognition can be added later as a separate, replaceable service.
enum NutritionCalculator {
    static let manualSource = "Entered manually"

    /// Weight units that convert for any food.
    static let gramsPerWeightUnit: [String: Double] = [
        "g": 1,
        "kg": 1000,
        "oz": 28.349523125,
        "lb": 453.59237,
    ]

    private static let unitAliases: [String: String] = [
        "gram": "g", "grams": "g",
        "kilogram": "kg", "kilograms": "kg",
        "ounce": "oz", "ounces": "oz",
        "pound": "lb", "pounds": "lb", "lbs": "lb",
        "tablespoon": "tbsp", "tablespoons": "tbsp",
        "teaspoon": "tsp", "teaspoons": "tsp",
    ]

    static func normalized(_ unit: String) -> String {
        let key = unit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return unitAliases[key] ?? key
    }

    /// Units offered for a database food: weights first, then its documented servings.
    static func unitChoices(for food: Food) -> [String] {
        ["g", "oz"] + food.servings.map(\.unit)
    }

    /// Converts a portion to grams using a weight unit or one of the food's documented servings.
    /// Returns nil when no documented conversion exists.
    static func grams(quantity: Double, unit: String, food: Food?) -> Double? {
        let key = normalized(unit)
        if let factor = gramsPerWeightUnit[key] {
            return quantity * factor
        }
        guard let food else { return nil }
        let singular = key.hasSuffix("s") ? String(key.dropLast()) : key
        let serving = food.servings.first { normalized($0.unit) == key }
            ?? food.servings.first { normalized($0.unit) == singular }
        return serving.map { quantity * $0.grams }
    }

    /// Values listed per 100 g, multiplied by the confirmed weight in grams divided by 100.
    static func nutrients(per100g: Nutrients, grams: Double) -> Nutrients {
        per100g * (grams / 100)
    }

    static func resolve(_ item: DraftItem, database: FoodDatabase) -> ItemResolution {
        guard !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .unresolved(.missingName)
        }
        guard let quantity = item.quantity, quantity > 0 else {
            return .unresolved(.missingQuantity)
        }

        // A saved item keeps the values it was saved with until its food or portion changes.
        if let preserved = item.preserved, preserved.matches(item) {
            return .resolved(preserved.resolved)
        }

        if let foodID = item.foodID {
            guard let food = database.food(id: foodID) else {
                return .unresolved(.unknownFood)
            }
            guard let grams = grams(quantity: quantity, unit: item.unit, food: food) else {
                return .unresolved(.needsConversion(unit: item.unit))
            }
            return .resolved(ResolvedItem(
                nutrients: nutrients(per100g: food.per100g, grams: grams),
                grams: grams,
                source: database.name,
                sourceID: food.id
            ))
        }

        guard let values = item.manual.complete else {
            if item.lookupFailed {
                return .unresolved(.noMatch(name: item.displayName))
            }
            return .unresolved(.missingValues(item.manual.missingNames))
        }
        return .resolved(ResolvedItem(
            nutrients: values,
            grams: grams(quantity: quantity, unit: item.unit, food: nil),
            source: manualSource,
            sourceID: nil
        ))
    }

    /// Sum of unrounded values, or nil if any item is unresolved or there are no items.
    static func total(_ resolutions: [ItemResolution]) -> Nutrients? {
        guard !resolutions.isEmpty else { return nil }
        var sum = Nutrients.zero
        for resolution in resolutions {
            guard let item = resolution.resolved else { return nil }
            sum = sum + item.nutrients
        }
        return sum
    }
}
