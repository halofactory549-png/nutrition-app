import Foundation
import SwiftData

/// A confirmed meal stored on the device.
@Model
final class SavedMeal {
    @Attribute(.unique) var id: UUID
    var time: Date
    /// Local calendar day the meal belongs to (start of day).
    var logDate: Date
    var labelRaw: String?
    var title: String?
    @Relationship(deleteRule: .cascade, inverse: \SavedFoodItem.meal)
    var items: [SavedFoodItem] = []

    init(id: UUID, time: Date, logDate: Date, labelRaw: String?, title: String?) {
        self.id = id
        self.time = time
        self.logDate = logDate
        self.labelRaw = labelRaw
        self.title = title
    }

    var asMeal: Meal {
        Meal(
            id: id,
            time: time,
            label: labelRaw.flatMap(MealLabel.init(rawValue:)),
            title: title,
            items: items.sorted { $0.order < $1.order }.map(\.asFoodItem)
        )
    }
}

/// A food in a saved meal. The nutrient values are the ones calculated when the meal was
/// saved, so a later change to the food database never changes an old meal.
@Model
final class SavedFoodItem {
    var id: UUID
    var order: Int
    var name: String
    var preparation: String?
    var quantity: Double
    var unit: String
    var weightGrams: Double?
    var source: String
    var sourceID: String?
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var isEstimate: Bool
    var meal: SavedMeal?

    init(_ item: FoodItem, order: Int) {
        id = item.id
        self.order = order
        name = item.name
        preparation = item.preparation
        quantity = item.quantity
        unit = item.unit
        weightGrams = item.weightGrams
        source = item.source
        sourceID = item.sourceID
        calories = item.nutrients.calories
        protein = item.nutrients.protein
        carbs = item.nutrients.carbs
        fat = item.nutrients.fat
        isEstimate = item.isEstimate
    }

    var asFoodItem: FoodItem {
        FoodItem(
            id: id,
            name: name,
            preparation: preparation,
            quantity: quantity,
            unit: unit,
            weightGrams: weightGrams,
            source: source,
            sourceID: sourceID,
            nutrients: Nutrients(calories: calories, protein: protein, carbs: carbs, fat: fat),
            isEstimate: isEstimate
        )
    }
}
