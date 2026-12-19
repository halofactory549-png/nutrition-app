import XCTest
@testable import NutritionApp

/// Step 3: nutrition calculations, saved meals, and drafts.
final class NutritionCalculatorTests: XCTestCase {
    private let testFood = Food(
        id: "test-food",
        name: "Test food",
        preparation: nil,
        per100g: Nutrients(calories: 200, protein: 10, carbs: 30, fat: 5),
        servings: [Serving(unit: "cup", grams: 150)]
    )

    private var database: FoodDatabase { FoodDatabase(name: "Test data", foods: [testFood]) }

    private func item(_ quantity: Double?, _ unit: String) -> DraftItem {
        var item = DraftItem(food: testFood)
        item.quantity = quantity
        item.unit = unit
        return item
    }

    // Acceptance: A 150 g serving of a food with 200 calories per 100 g contributes 300 calories.
    func testOneHundredFiftyGramsAtTwoHundredPerHundredIsThreeHundred() throws {
        let direct = NutritionCalculator.nutrients(per100g: testFood.per100g, grams: 150)
        XCTAssertEqual(direct.calories, 300, accuracy: 0.0001)

        let resolved = try XCTUnwrap(NutritionCalculator.resolve(item(150, "g"), database: database).resolved)
        XCTAssertEqual(resolved.nutrients.calories, 300, accuracy: 0.0001)
        XCTAssertEqual(resolved.grams ?? 0, 150, accuracy: 0.0001)
        XCTAssertEqual(resolved.sourceID, "test-food")
    }

    func testHouseholdServingUsesDocumentedConversion() throws {
        // 1 cup = 150 g for this food, so the same 300 calories.
        let resolved = try XCTUnwrap(NutritionCalculator.resolve(item(1, "cup"), database: database).resolved)
        XCTAssertEqual(resolved.nutrients.calories, 300, accuracy: 0.0001)

        let plural = try XCTUnwrap(NutritionCalculator.resolve(item(2, "cups"), database: database).resolved)
        XCTAssertEqual(plural.nutrients.calories, 600, accuracy: 0.0001)

        let ounces = try XCTUnwrap(NutritionCalculator.resolve(item(1, "oz"), database: database).resolved)
        XCTAssertEqual(ounces.grams ?? 0, 28.349523125, accuracy: 0.000001)
    }

    // Acceptance: Editing a portion updates all four nutrition values.
    func testEditingPortionUpdatesAllFourValues() throws {
        var editable = item(100, "g")
        let before = try XCTUnwrap(NutritionCalculator.resolve(editable, database: database).resolved).nutrients
        XCTAssertEqual(before, Nutrients(calories: 200, protein: 10, carbs: 30, fat: 5))

        editable.quantity = 250
        let after = try XCTUnwrap(NutritionCalculator.resolve(editable, database: database).resolved).nutrients
        XCTAssertEqual(after.calories, 500, accuracy: 0.0001)
        XCTAssertEqual(after.protein, 25, accuracy: 0.0001)
        XCTAssertEqual(after.carbs, 75, accuracy: 0.0001)
        XCTAssertEqual(after.fat, 12.5, accuracy: 0.0001)
    }

    func testUnavailableConversionAsksForWeightInsteadOfGuessing() {
        let resolution = NutritionCalculator.resolve(item(2, "slice"), database: database)
        XCTAssertEqual(resolution.unresolvedReason, .needsConversion(unit: "slice"))
        XCTAssertNil(NutritionCalculator.total([resolution]))
    }

    func testMissingNutritionIsNeverCountedAsZero() {
        var manual = DraftItem(manualNamed: "Soup")
        manual.manual.calories = 220
        let resolution = NutritionCalculator.resolve(manual, database: database)
        XCTAssertEqual(resolution.unresolvedReason, .missingValues(["protein", "carbohydrates", "fat"]))

        var draft = MealDraft(newOn: Date(timeIntervalSince1970: 0))
        draft.items = [item(150, "g"), manual]
        XCTAssertNil(draft.totals(database: database), "A meal with a missing value has no total")
        XCTAssertNil(draft.makeMeal(database: database), "A meal with a missing value can't be saved")
        XCTAssertEqual(draft.unresolvedNames(database: database), ["Soup"])

        var unknown = item(100, "g")
        unknown.foodID = "not-in-database"
        XCTAssertEqual(NutritionCalculator.resolve(unknown, database: database).unresolvedReason, .unknownFood)

        XCTAssertEqual(NutritionCalculator.resolve(item(nil, "g"), database: database).unresolvedReason, .missingQuantity)
    }

    func testExplicitZeroIsAValue() throws {
        var water = DraftItem(manualNamed: "Sparkling water")
        water.manual = ManualNutrients(calories: 0, protein: 0, carbs: 0, fat: 0)
        let resolved = try XCTUnwrap(NutritionCalculator.resolve(water, database: database).resolved)
        XCTAssertEqual(resolved.nutrients, .zero)
        XCTAssertEqual(resolved.source, NutritionCalculator.manualSource)
    }

    func testTotalsSumUnroundedValuesAndRoundOnlyForDisplay() throws {
        var a = DraftItem(manualNamed: "A")
        a.manual = ManualNutrients(calories: 100.4, protein: 0.4, carbs: 0.4, fat: 0.4)
        var b = DraftItem(manualNamed: "B")
        b.manual = ManualNutrients(calories: 100.4, protein: 0.4, carbs: 0.4, fat: 0.4)
        var draft = MealDraft(newOn: Date(timeIntervalSince1970: 0))
        draft.items = [a, b]

        let totals = try XCTUnwrap(draft.totals(database: database))
        XCTAssertEqual(totals.calories, 200.8, accuracy: 0.0001)
        // Rounding each item first would give 200 and 0; rounding the sum gives 201 and 1.
        XCTAssertEqual(Format.whole(totals.calories), "201")
        XCTAssertEqual(Format.whole(totals.protein), "1")
    }

    func testBundledDatabaseLoadsWithCompleteValues() {
        let bundled = FoodDatabase.bundled
        XCTAssertGreaterThan(bundled.foods.count, 10)
        XCTAssertEqual(Set(bundled.foods.map(\.id)).count, bundled.foods.count, "IDs are unique")
        for food in bundled.foods {
            XCTAssertGreaterThanOrEqual(food.per100g.calories, 0, food.id)
            XCTAssertGreaterThanOrEqual(food.per100g.protein, 0, food.id)
            XCTAssertGreaterThanOrEqual(food.per100g.carbs, 0, food.id)
            XCTAssertGreaterThanOrEqual(food.per100g.fat, 0, food.id)
            XCTAssertTrue(food.servings.allSatisfy { $0.grams > 0 }, food.id)
        }
        XCTAssertNotNil(bundled.food(id: "rice-white-cooked"))
        XCTAssertFalse(bundled.search("rice").isEmpty)
    }
}

final class MealStorageTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    private var today: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 9))! }
    private var yesterday: Date { calendar.date(byAdding: .day, value: -1, to: today)! }

    private let testFood = Food(
        id: "test-food",
        name: "Test food",
        preparation: nil,
        per100g: Nutrients(calories: 200, protein: 10, carbs: 30, fat: 5),
        servings: []
    )

    private func database(caloriesPer100g: Double = 200) -> FoodDatabase {
        var food = testFood
        food.per100g.calories = caloriesPer100g
        return FoodDatabase(name: "Test data", foods: [food])
    }

    private func makeState(store: MealStore, database: FoodDatabase? = nil) -> AppState {
        AppState(
            mealStore: store,
            foodDatabase: database ?? self.database(),
            today: today,
            calendar: calendar
        )
    }

    /// A draft on the selected day with one 150 g serving of the test food (300 calories).
    private func draftWithTestFood(_ state: AppState) -> MealDraft {
        var draft = state.newMealDraft(now: today)
        var item = DraftItem(food: testFood)
        item.quantity = 150
        item.unit = "g"
        draft.items = [item]
        return draft
    }

    // Acceptance: Saving, editing, and deleting a meal updates the correct day.
    func testSaveEditDeleteUpdatesTheCorrectDay() throws {
        let store = try MealStore.inMemory(calendar: calendar)
        let state = makeState(store: store)
        state.select(yesterday)

        // Save to yesterday.
        let meal = try XCTUnwrap(draftWithTestFood(state).makeMeal(database: state.foodDatabase, calendar: calendar))
        try state.saveMeal(meal, on: state.selectedDate)
        XCTAssertEqual(state.log(for: yesterday).nutrients.calories, 300, accuracy: 0.0001)
        XCTAssertEqual(state.log(for: today).meals.count, 0)
        XCTAssertTrue(calendar.isDate(state.log(for: yesterday).meals[0].time, inSameDayAs: yesterday))

        // Edit: change the portion to 50 g.
        let found = try XCTUnwrap(state.meal(id: meal.id))
        var edit = MealDraft(editing: found.meal, day: found.day, calendar: calendar)
        edit.items[0].quantity = 50
        let edited = try XCTUnwrap(edit.makeMeal(database: state.foodDatabase, calendar: calendar))
        try state.saveMeal(edited, on: edit.day)
        XCTAssertEqual(state.log(for: yesterday).meals.count, 1, "Editing replaces the meal")
        XCTAssertEqual(state.log(for: yesterday).nutrients.calories, 100, accuracy: 0.0001)
        XCTAssertEqual(state.log(for: today).nutrients.calories, 0)

        // Survives relaunch.
        let relaunched = makeState(store: store.reopened())
        XCTAssertEqual(relaunched.log(for: yesterday).nutrients.calories, 100, accuracy: 0.0001)

        // Delete.
        try state.deleteMeal(id: meal.id)
        XCTAssertTrue(state.log(for: yesterday).meals.isEmpty)
        XCTAssertNil(state.meal(id: meal.id))
    }

    // Acceptance: Cancelling a draft leaves daily totals unchanged.
    func testCancellingDraftLeavesDailyTotalsUnchanged() throws {
        let store = try MealStore.inMemory(calendar: calendar)
        let state = makeState(store: store)
        let meal = try XCTUnwrap(draftWithTestFood(state).makeMeal(database: state.foodDatabase, calendar: calendar))
        try state.saveMeal(meal, on: today)
        let before = state.log(for: today).nutrients

        // A new draft that is filled in and then abandoned.
        var abandoned = draftWithTestFood(state)
        abandoned.items.append(abandoned.items[0])
        _ = abandoned.totals(database: state.foodDatabase)

        // An edit draft that changes the portion and is then cancelled.
        var cancelledEdit = MealDraft(editing: meal, day: today, calendar: calendar)
        cancelledEdit.items[0].quantity = 1000
        cancelledEdit.items.removeAll()

        XCTAssertEqual(state.log(for: today).nutrients, before)
        XCTAssertEqual(state.log(for: today).meals.count, 1)
        XCTAssertEqual(store.reopened().meals(on: today).count, 1)
    }

    func testSavingTheSameMealTwiceCreatesOneMeal() throws {
        let store = try MealStore.inMemory(calendar: calendar)
        let state = makeState(store: store)
        let meal = try XCTUnwrap(draftWithTestFood(state).makeMeal(database: state.foodDatabase, calendar: calendar))
        try state.saveMeal(meal, on: today)
        try state.saveMeal(meal, on: today)
        XCTAssertEqual(state.log(for: today).meals.count, 1)
        XCTAssertEqual(state.log(for: today).nutrients.calories, 300, accuracy: 0.0001)
    }

    func testSavedValuesDoNotChangeWhenTheDatabaseChanges() throws {
        let store = try MealStore.inMemory(calendar: calendar)
        let state = makeState(store: store, database: database(caloriesPer100g: 200))
        let meal = try XCTUnwrap(draftWithTestFood(state).makeMeal(database: state.foodDatabase, calendar: calendar))
        try state.saveMeal(meal, on: today)

        // Relaunch with a newer database where the same food has half the calories.
        let updated = makeState(store: store.reopened(), database: database(caloriesPer100g: 100))
        XCTAssertEqual(updated.log(for: today).nutrients.calories, 300, accuracy: 0.0001)

        // Reopening the meal without changing the portion keeps the saved values.
        let saved = try XCTUnwrap(updated.meal(id: meal.id)).meal
        var draft = MealDraft(editing: saved, day: today, calendar: calendar)
        XCTAssertEqual(draft.totals(database: updated.foodDatabase)?.calories ?? 0, 300, accuracy: 0.0001)

        // Changing the portion recalculates from the current database.
        draft.items[0].quantity = 200
        XCTAssertEqual(draft.totals(database: updated.foodDatabase)?.calories ?? 0, 200, accuracy: 0.0001)
    }

    func testStorageFailureFlagIsCarriedToTheState() {
        let defaults = UserDefaults(suiteName: "MealStorageTests.\(UUID().uuidString)")!
        let failed = AppState.persistent(store: PreferencesStore(defaults: defaults), mealStore: nil, mealStorageFailed: true)
        XCTAssertTrue(failed.mealStorageFailed)
        XCTAssertNil(failed.mealStore)
        XCTAssertFalse(AppState().mealStorageFailed, "Previews and tests don't warn by default")
    }

    func testMealsWithoutAStoreStayInMemory() throws {
        let state = AppState(foodDatabase: database(), today: today, calendar: calendar)
        let meal = try XCTUnwrap(draftWithTestFood(state).makeMeal(database: state.foodDatabase, calendar: calendar))
        try state.saveMeal(meal, on: today)
        XCTAssertEqual(state.log(for: today).meals.count, 1)
        try state.deleteMeal(id: meal.id)
        XCTAssertTrue(state.log(for: today).meals.isEmpty)
    }
}
