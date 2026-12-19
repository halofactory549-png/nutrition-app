import XCTest
@testable import NutritionApp

final class PreferencesTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "PreferencesTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    private var store: PreferencesStore { PreferencesStore(defaults: defaults) }

    // Acceptance: Skipping setup still leads to a usable Today screen.
    func testFirstLaunchShowsSetupAndSkippingFinishesWithDefaults() {
        let state = AppState.persistent(store: store)
        XCTAssertFalse(state.hasCompletedSetup)

        state.completeSetup(with: state.preferences)

        XCTAssertTrue(state.hasCompletedSetup)
        XCTAssertEqual(state.preferences, UserPreferences())
        XCTAssertTrue(state.preferences.tracked.water)
        XCTAssertEqual(state.preferences.drinkPresets.map(\.volume), [8, 24])
        XCTAssertNil(state.preferences.goals.calories)
    }

    // Acceptance: A user can track water without a calorie goal.
    func testWaterGoalWithoutCalorieGoal() throws {
        let state = AppState(store: store)
        state.preferences.goals.water = 64

        try state.addWater(state.preferences.drinkPresets[0])

        XCTAssertNil(state.preferences.goals.calories)
        XCTAssertEqual(state.preferences.goals.water, 64)
        XCTAssertEqual(state.selectedLog.waterTotal, 8)
    }

    // Acceptance: Preferences survive closing and reopening the app.
    func testPreferencesSurviveRelaunch() {
        let first = AppState.persistent(store: store)
        var choices = UserPreferences()
        choices.tracked.fat = false
        choices.goals.protein = 120
        choices.drinkPresets.append(DrinkPreset(name: "Gym bottle", volume: 32))
        choices.reminders.isEnabled = true
        choices.reminders.intervalMinutes = 60
        first.completeSetup(with: choices)

        let relaunched = AppState.persistent(store: store)

        XCTAssertTrue(relaunched.hasCompletedSetup)
        XCTAssertEqual(relaunched.preferences, choices)
    }

    func testSettingsEditsAreSaved() {
        let state = AppState.persistent(store: store)
        state.completeSetup(with: UserPreferences())

        state.preferences.goals.calories = 1800
        state.preferences.drinkPresets[1].volume = 20

        let relaunched = AppState.persistent(store: store)
        XCTAssertEqual(relaunched.preferences.goals.calories, 1800)
        XCTAssertEqual(relaunched.preferences.drinkPresets[1].volume, 20)
    }

    // Acceptance: Changing a bottle size leaves previous entries unchanged.
    func testChangingBottleSizeLeavesPreviousEntriesUnchanged() throws {
        let state = AppState(store: store)
        try state.addWater(state.preferences.drinkPresets[1])

        state.preferences.drinkPresets[1].volume = 32
        state.preferences.drinkPresets[1].name = "Big bottle"

        XCTAssertEqual(state.selectedLog.water.map(\.volume), [24])
        XCTAssertEqual(state.selectedLog.water.map(\.name), ["Bottle"])
        XCTAssertEqual(state.selectedLog.waterTotal, 24)
    }

    func testDecodingOlderDataWithMissingFieldsUsesDefaults() throws {
        let json = Data(#"{"goals":{"water":64}}"#.utf8)
        let decoded = try JSONDecoder().decode(UserPreferences.self, from: json)
        XCTAssertEqual(decoded.goals.water, 64)
        XCTAssertEqual(decoded.tracked, TrackedMetrics())
        XCTAssertEqual(decoded.drinkPresets.map(\.volume), [8, 24])
    }

    func testDecodingNestedTypesWithMissingFieldsUsesDefaults() throws {
        let json = Data(#"{"tracked":{"fat":false},"reminders":{"isEnabled":true},"drinkPresets":[{"name":"Jar","volume":16}]}"#.utf8)
        let decoded = try JSONDecoder().decode(UserPreferences.self, from: json)
        XCTAssertFalse(decoded.tracked.fat)
        XCTAssertTrue(decoded.tracked.water)
        XCTAssertTrue(decoded.reminders.isEnabled)
        XCTAssertEqual(decoded.reminders.startMinutes, 8 * 60)
        XCTAssertEqual(decoded.drinkPresets.map(\.name), ["Jar"])
    }

    func testRestartSetupKeepsChoices() {
        let state = AppState.persistent(store: store)
        var choices = UserPreferences()
        choices.goals.water = 80
        state.completeSetup(with: choices)

        state.restartSetup()

        let relaunched = AppState.persistent(store: store)
        XCTAssertFalse(relaunched.hasCompletedSetup)
        XCTAssertEqual(relaunched.preferences.goals.water, 80)
    }
}

final class MealTitleTests: XCTestCase {
    private func item(_ name: String, _ calories: Double) -> FoodItem {
        FoodItem(
            name: name, preparation: nil, quantity: 1, unit: "serving", weightGrams: nil,
            source: "Test", nutrients: Nutrients(calories: calories, protein: 0, carbs: 0, fat: 0),
            isEstimate: false
        )
    }

    func testTitleIsUsedWhenPresent() {
        let meal = Meal(time: .now, label: .lunch, title: "Chicken rice bowl", items: [item("Rice", 200)])
        XCTAssertEqual(meal.displayTitle, "Chicken rice bowl")
    }

    func testBlankTitleFallsBackToMainFoods() {
        let meal = Meal(time: .now, label: .lunch, title: "  ", items: [
            item("Broccoli", 30), item("Chicken", 250), item("Rice", 200), item("Sauce", 80),
        ])
        XCTAssertEqual(meal.displayTitle, "Chicken, Rice, and 2 more")
    }

    func testMissingTitleWithTwoFoods() {
        let meal = Meal(time: .now, label: nil, title: nil, items: [item("Yogurt", 100), item("Granola", 140)])
        XCTAssertEqual(meal.displayTitle, "Granola and Yogurt")
    }

    func testMissingTitleWithNoFoodsUsesLabel() {
        let meal = Meal(time: .now, label: .snack, title: nil, items: [])
        XCTAssertEqual(meal.displayTitle, "Snack")
    }
}
