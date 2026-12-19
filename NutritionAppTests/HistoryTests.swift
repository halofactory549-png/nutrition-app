import XCTest
@testable import NutritionApp

private final class RecordingNotificationCenter: NotificationCenterClient {
    private(set) var pending: [ReminderRequest] = []

    func authorizationStatus() async -> NotificationAuthorization { .authorized }
    func requestAuthorization() async -> Bool { true }
    func pendingRequestIDs() async -> [String] { pending.map(\.id) }
    func removePending(ids: [String]) { pending.removeAll { ids.contains($0.id) } }
    func add(_ request: ReminderRequest) async throws {
        pending.removeAll { $0.id == request.id }
        pending.append(request)
    }
}

/// Step 6: calendar, history and moving between days.
final class HistoryTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 1
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 10, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func meal(_ calories: Double, at time: Date, title: String) -> Meal {
        Meal(time: time, label: .lunch, title: title, items: [
            FoodItem(
                name: title, preparation: nil, quantity: 1, unit: "serving", weightGrams: nil,
                source: "Test", nutrients: Nutrients(calories: calories, protein: 10, carbs: 20, fat: 5),
                isEstimate: false
            ),
        ])
    }

    private func makeState(
        today: Date,
        reminders: ReminderCoordinator? = nil,
        clock: Date? = nil
    ) throws -> (AppState, MealStore, WaterStore) {
        let container = try LogStorage.container(inMemory: true)
        let meals = MealStore(container: container, calendar: calendar)
        let water = WaterStore(container: container, calendar: calendar)
        let now = clock ?? today
        let state = AppState(
            mealStore: meals, waterStore: water, reminders: reminders,
            today: today, calendar: calendar, clock: { now }
        )
        return (state, meals, water)
    }

    // Acceptance: selecting yesterday updates meals, nutrition and water together.
    func testSelectingYesterdayUpdatesMealsNutritionAndWaterTogether() throws {
        let today = date(2026, 12, 18)
        let yesterday = date(2026, 12, 17)
        let (state, _, _) = try makeState(today: today)

        try state.saveMeal(meal(600, at: today, title: "Today lunch"), on: today)
        try state.addWater(DrinkPreset(name: "Bottle", volume: 24), now: today)

        state.select(yesterday)
        try state.saveMeal(meal(450, at: yesterday, title: "Yesterday lunch"), on: yesterday)
        try state.addWater(DrinkPreset(name: "Cup", volume: 8), now: today)

        state.select(yesterday)
        XCTAssertFalse(state.isViewingToday)
        XCTAssertEqual(state.selectedLog.meals.map(\.title), ["Yesterday lunch"])
        XCTAssertEqual(state.selectedLog.nutrients.calories, 450)
        XCTAssertEqual(state.selectedLog.waterTotal, 8)

        state.selectToday()
        XCTAssertEqual(state.selectedLog.meals.map(\.title), ["Today lunch"])
        XCTAssertEqual(state.selectedLog.nutrients.calories, 600)
        XCTAssertEqual(state.selectedLog.waterTotal, 24)
    }

    // Acceptance: adding water to yesterday leaves today's total (and today's reminders) unchanged.
    func testAddingWaterToYesterdayLeavesTodayUnchanged() async throws {
        let today = date(2026, 12, 18)
        let center = RecordingNotificationCenter()
        let coordinator = ReminderCoordinator(center: center)
        let (state, _, water) = try makeState(today: today, reminders: coordinator, clock: date(2026, 12, 18, 10))
        state.preferences.goals.water = 64
        state.preferences.reminders = ReminderSettings(isEnabled: true, startMinutes: 8 * 60, endMinutes: 20 * 60, intervalMinutes: 60)
        try state.addWater(DrinkPreset(name: "Cup", volume: 8), now: today)

        state.select(date(2026, 12, 17))
        // Enough to meet the goal, but on yesterday.
        let entry = try state.addCustomWater(volume: 64, now: today)
        try state.updateWater(WaterEntry(id: entry.id, time: date(2026, 12, 17, 15), volume: 70, name: "Custom"))
        await coordinator.waitForSync()

        XCTAssertEqual(state.log(for: today).waterTotal, 8, "Today is unchanged")
        XCTAssertEqual(state.log(for: date(2026, 12, 17)).waterTotal, 70)
        XCTAssertTrue(calendar.isDate(try XCTUnwrap(water.entries(on: date(2026, 12, 17)).first).time,
                                      inSameDayAs: date(2026, 12, 17)), "The drink is dated yesterday")
        XCTAssertTrue(center.pending.contains { calendar.isDate($0.fireDate, inSameDayAs: today) },
                      "Today's reminders keep going: yesterday's water doesn't meet today's goal")

        try state.deleteWater(id: entry.id)
        XCTAssertEqual(state.log(for: today).waterTotal, 8)
    }

    // Acceptance: crossing midnight starts a fresh day and preserves history.
    func testCrossingMidnightStartsAFreshDayAndKeepsHistory() throws {
        let (state, meals, water) = try makeState(today: date(2026, 12, 18))
        try state.saveMeal(meal(500, at: date(2026, 12, 18, 21), title: "Dinner"), on: date(2026, 12, 18))
        try state.addWater(DrinkPreset(name: "Bottle", volume: 24), now: date(2026, 12, 18, 22))

        state.handleDayChange(now: date(2026, 12, 19, 0, 1))

        XCTAssertTrue(calendar.isDate(state.today, inSameDayAs: date(2026, 12, 19)))
        XCTAssertTrue(state.isViewingToday, "Someone looking at Today moves to the new day")
        XCTAssertTrue(state.selectedLog.meals.isEmpty)
        XCTAssertEqual(state.selectedLog.waterTotal, 0)
        XCTAssertEqual(state.log(for: date(2026, 12, 18)).nutrients.calories, 500, "Yesterday is kept")
        XCTAssertEqual(state.log(for: date(2026, 12, 18)).waterTotal, 24)
        XCTAssertEqual(meals.reopened().meals(on: date(2026, 12, 18)).count, 1)
        XCTAssertEqual(water.reopened().entries(on: date(2026, 12, 18)).count, 1)

        // Calling it again on the same day changes nothing.
        state.handleDayChange(now: date(2026, 12, 19, 8))
        XCTAssertTrue(calendar.isDate(state.today, inSameDayAs: date(2026, 12, 19)))
    }

    func testMidnightKeepsAnotherSelectedDate() throws {
        let (state, _, _) = try makeState(today: date(2026, 12, 18))
        state.select(date(2026, 12, 10))
        state.handleDayChange(now: date(2026, 12, 19, 0, 1))
        XCTAssertTrue(calendar.isDate(state.selectedDate, inSameDayAs: date(2026, 12, 10)))
        state.selectToday()
        XCTAssertTrue(calendar.isDate(state.selectedDate, inSameDayAs: date(2026, 12, 19)))
    }

    func testMidnightAcrossYearEnd() throws {
        let (state, _, _) = try makeState(today: date(2026, 12, 31))
        state.handleDayChange(now: date(2027, 1, 1, 0, 0))
        XCTAssertTrue(calendar.isDate(state.today, inSameDayAs: date(2027, 1, 1)))
        XCTAssertTrue(state.isViewingToday)
    }

    // Acceptance: changing months and returning to Today works across year-end.
    func testMonthNavigationAcrossYearEndAndBackToToday() throws {
        let today = date(2026, 12, 31)
        let (state, _, _) = try makeState(today: today)

        let january = state.month(byAdding: 1, to: today)
        XCTAssertTrue(calendar.isDate(january, inSameDayAs: date(2027, 1, 1)), "December + 1 is January of the next year")
        let grid = state.monthGrid(for: january)
        XCTAssertEqual(grid.compactMap { $0 }.count, 31)
        XCTAssertEqual(grid.prefix { $0 == nil }.count, 5, "1 January 2027 is a Friday")

        let backToDecember = state.month(byAdding: -1, to: january)
        XCTAssertTrue(state.isSameMonth(backToDecember, today))
        let previousYear = state.month(byAdding: -12, to: today)
        XCTAssertEqual(calendar.component(.year, from: previousYear), 2025)
        XCTAssertEqual(calendar.component(.month, from: previousYear), 12)

        state.select(date(2027, 1, 2))
        XCTAssertTrue(state.isViewingToday, "A future day in January can't be selected")
        state.select(date(2025, 12, 24))
        XCTAssertFalse(state.isViewingToday)
        state.selectToday()
        XCTAssertTrue(state.isViewingToday)
        XCTAssertTrue(calendar.isDate(state.selectedDate, inSameDayAs: today))
    }

    func testWeekStripSpansTheYearEnd() throws {
        let (state, _, _) = try makeState(today: date(2026, 12, 31))
        let week = state.weekDays(containing: date(2026, 12, 31))
        XCTAssertEqual(week.count, 7)
        XCTAssertTrue(week.contains { calendar.isDate($0, inSameDayAs: date(2026, 12, 27)) })
        XCTAssertTrue(week.contains { calendar.isDate($0, inSameDayAs: date(2027, 1, 2)) })
    }

    func testDaysWithMealsOrWaterAreMarked() throws {
        let (state, _, _) = try makeState(today: date(2026, 12, 18))
        try state.saveMeal(meal(300, at: date(2026, 12, 15), title: "Snack"), on: date(2026, 12, 15))
        state.select(date(2026, 12, 16))
        try state.addWater(DrinkPreset(name: "Cup", volume: 8), now: date(2026, 12, 18))

        XCTAssertTrue(state.hasEntries(on: date(2026, 12, 15)), "Meal only")
        XCTAssertTrue(state.hasEntries(on: date(2026, 12, 16)), "Water only")
        XCTAssertFalse(state.hasEntries(on: date(2026, 12, 17)))
        XCTAssertFalse(state.hasEntries(on: date(2026, 12, 18)))
    }

    func testEditingAPastMealOnlyChangesThatDay() throws {
        let (state, _, _) = try makeState(today: date(2026, 12, 18))
        try state.saveMeal(meal(600, at: date(2026, 12, 18), title: "Today"), on: date(2026, 12, 18))
        var past = meal(400, at: date(2026, 12, 12), title: "Past")
        try state.saveMeal(past, on: date(2026, 12, 12))

        past.items[0].nutrients.calories = 250
        try state.saveMeal(past, on: date(2026, 12, 12))
        XCTAssertEqual(state.log(for: date(2026, 12, 12)).nutrients.calories, 250)
        XCTAssertEqual(state.log(for: date(2026, 12, 18)).nutrients.calories, 600)

        try state.deleteMeal(id: past.id)
        XCTAssertTrue(state.log(for: date(2026, 12, 12)).meals.isEmpty)
        XCTAssertEqual(state.log(for: date(2026, 12, 18)).nutrients.calories, 600)
    }
}
