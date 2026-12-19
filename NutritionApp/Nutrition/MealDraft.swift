import Foundation

/// Nutrition typed in by hand for a whole portion. Every value is optional so that an
/// empty field stays "missing" instead of becoming zero.
struct ManualNutrients: Hashable {
    var calories: Double?
    var protein: Double?
    var carbs: Double?
    var fat: Double?

    init(calories: Double? = nil, protein: Double? = nil, carbs: Double? = nil, fat: Double? = nil) {
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }

    init(_ nutrients: Nutrients) {
        self.init(calories: nutrients.calories, protein: nutrients.protein, carbs: nutrients.carbs, fat: nutrients.fat)
    }

    /// All four values, or nil if any is missing.
    var complete: Nutrients? {
        guard let calories, let protein, let carbs, let fat else { return nil }
        return Nutrients(calories: calories, protein: protein, carbs: carbs, fat: fat)
    }

    var missingNames: [String] {
        var names: [String] = []
        if calories == nil { names.append("calories") }
        if protein == nil { names.append("protein") }
        if carbs == nil { names.append("carbohydrates") }
        if fat == nil { names.append("fat") }
        return names
    }

    func scaled(by factor: Double) -> ManualNutrients {
        ManualNutrients(
            calories: calories.map { $0 * factor },
            protein: protein.map { $0 * factor },
            carbs: carbs.map { $0 * factor },
            fat: fat.map { $0 * factor }
        )
    }
}

/// The values an item was saved with, kept while editing so that reopening a meal never
/// silently recalculates it from a newer food database.
struct PreservedValues: Hashable {
    var quantity: Double
    var unit: String
    var foodID: String?
    var resolved: ResolvedItem

    func matches(_ item: DraftItem) -> Bool {
        item.foodID != nil
            && item.foodID == foodID
            && item.quantity == quantity
            && NutritionCalculator.normalized(item.unit) == NutritionCalculator.normalized(unit)
    }
}

/// One editable food in a meal being reviewed.
struct DraftItem: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var preparation: String?
    var quantity: Double?
    var unit: String
    /// Database record to calculate from, or nil for a manual entry.
    var foodID: String?
    /// Used only when `foodID` is nil.
    var manual = ManualNutrients()
    var isEstimate: Bool
    var preserved: PreservedValues?
    /// True for a food from photo analysis that matched nothing in the food list. It stays
    /// unresolved, and is named, until the user picks a food or enters its values.
    var lookupFailed = false

    var isManual: Bool { foodID == nil }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Unnamed food" : trimmed
    }

    /// A database food with a starting portion: one documented serving, or 100 g.
    init(food: Food) {
        name = food.name
        preparation = food.preparation
        if let serving = food.servings.first {
            quantity = 1
            unit = serving.unit
        } else {
            quantity = 100
            unit = "g"
        }
        foodID = food.id
        isEstimate = true
    }

    /// A blank manual entry.
    init(manualNamed name: String = "") {
        self.name = name
        quantity = 1
        unit = "serving"
        foodID = nil
        isEstimate = false
    }

    /// An item from a saved meal, keeping its saved values.
    init(saved item: FoodItem) {
        id = item.id
        name = item.name
        preparation = item.preparation
        quantity = item.quantity
        unit = item.unit
        foodID = item.sourceID
        isEstimate = item.isEstimate
        if item.sourceID == nil {
            manual = ManualNutrients(item.nutrients)
        } else {
            preserved = PreservedValues(
                quantity: item.quantity,
                unit: item.unit,
                foodID: item.sourceID,
                resolved: ResolvedItem(
                    nutrients: item.nutrients,
                    grams: item.weightGrams,
                    source: item.source,
                    sourceID: item.sourceID
                )
            )
        }
    }
}

/// A meal being created or edited. Nothing here is saved until the user taps Save, so
/// cancelling leaves the log unchanged.
struct MealDraft: Hashable {
    /// The saved meal being edited, or nil for a new meal.
    var mealID: UUID?
    /// The day the meal belongs to (start of day).
    var day: Date
    /// Only the time of day is used.
    var time: Date
    var label: MealLabel?
    var title: String
    var items: [DraftItem]
    /// Stable ID for a new meal, so saving the same draft twice replaces rather than duplicates.
    var draftID = UUID()
    /// Assumptions left in an estimate, such as "oil or sauce not included". Shown during review.
    var assumptions: [String] = []

    var isNew: Bool { mealID == nil }

    init(newOn day: Date, now: Date = .now, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: day)
        let isToday = calendar.isDate(start, inSameDayAs: now)
        self.day = start
        time = isToday ? now : (calendar.date(bySettingHour: 12, minute: 0, second: 0, of: start) ?? start)
        label = MealLabel.suggested(forHour: calendar.component(.hour, from: time))
        title = ""
        items = []
    }

    init(editing meal: Meal, day: Date, calendar: Calendar = .current) {
        mealID = meal.id
        self.day = calendar.startOfDay(for: day)
        time = meal.time
        label = meal.label
        title = meal.title ?? ""
        items = meal.items.map(DraftItem.init(saved:))
    }

    func resolutions(database: FoodDatabase) -> [ItemResolution] {
        items.map { NutritionCalculator.resolve($0, database: database) }
    }

    /// Unrounded meal total, or nil while any item is unresolved.
    func totals(database: FoodDatabase) -> Nutrients? {
        NutritionCalculator.total(resolutions(database: database))
    }

    func unresolvedNames(database: FoodDatabase) -> [String] {
        zip(items, resolutions(database: database))
            .filter { $0.1.resolved == nil }
            .map { $0.0.displayName }
    }

    /// The meal to save, or nil when it has no foods or any food is unresolved.
    func makeMeal(database: FoodDatabase, calendar: Calendar = .current) -> Meal? {
        guard !items.isEmpty else { return nil }
        var foodItems: [FoodItem] = []
        for item in items {
            guard let resolved = NutritionCalculator.resolve(item, database: database).resolved,
                  let quantity = item.quantity
            else { return nil }
            let preparation = item.preparation?.trimmingCharacters(in: .whitespacesAndNewlines)
            foodItems.append(FoodItem(
                id: item.id,
                name: item.displayName,
                preparation: (preparation?.isEmpty ?? true) ? nil : preparation,
                quantity: quantity,
                unit: item.unit.trimmingCharacters(in: .whitespacesAndNewlines),
                weightGrams: resolved.grams,
                source: resolved.source,
                sourceID: resolved.sourceID,
                nutrients: resolved.nutrients,
                isEstimate: item.isEstimate
            ))
        }
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        let mealTime = calendar.date(
            bySettingHour: parts.hour ?? 12, minute: parts.minute ?? 0, second: 0, of: day
        ) ?? day
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return Meal(
            id: mealID ?? draftID,
            time: mealTime,
            label: label,
            title: trimmedTitle.isEmpty ? nil : trimmedTitle,
            items: foodItems
        )
    }
}
