import XCTest
@testable import NutritionApp

/// Step 5: saved drinks, undo, custom amounts, and water reminders.
final class WaterLoggingTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 10))! }

    private func makeState(store: WaterStore? = nil, reminders: ReminderCoordinator? = nil) throws -> AppState {
        AppState(
            waterStore: try store ?? WaterStore.inMemory(calendar: calendar),
            reminders: reminders,
            today: now,
            calendar: calendar
        )
    }

    private var cup: DrinkPreset { DrinkPreset(name: "Cup", volume: 8) }
    private var bottle: DrinkPreset { DrinkPreset(name: "Bottle", volume: 24) }

    // Acceptance: one 8 oz cup and one 24 oz bottle total 32 fl oz.
    func testCupAndBottleTotalThirtyTwo() throws {
        let store = try WaterStore.inMemory(calendar: calendar)
        let state = try makeState(store: store)
        try state.addWater(cup, now: now)
        try state.addWater(bottle, now: now)
        XCTAssertEqual(state.selectedLog.waterTotal, 32, accuracy: 0.0001)
        XCTAssertEqual(store.reopened().entries(on: now).count, 2, "Drinks are saved")
    }

    // Acceptance: undoing the bottle leaves 8 fl oz.
    func testUndoingTheBottleLeavesEight() throws {
        let state = try makeState()
        try state.addWater(cup, now: now)
        let added = try state.addWater(bottle, now: now)
        try state.deleteWater(id: added.id)
        XCTAssertEqual(state.selectedLog.waterTotal, 8, accuracy: 0.0001)
        XCTAssertEqual(state.selectedLog.water.map(\.name), ["Cup"])
    }

    // Acceptance: a partial bottle can be logged as a custom amount.
    func testPartialBottleAsCustomAmount() throws {
        let state = try makeState()
        let entry = try state.addCustomWater(volume: 12.5, now: now)
        XCTAssertEqual(entry.name, "Custom")
        XCTAssertEqual(state.selectedLog.waterTotal, 12.5, accuracy: 0.0001)

        XCTAssertThrowsError(try state.addCustomWater(volume: 0, now: now))
        XCTAssertThrowsError(try state.addCustomWater(volume: -4, now: now))
        XCTAssertEqual(state.selectedLog.water.count, 1, "Invalid amounts add nothing")
    }

    func testEditingAndDeletingADrinkKeepsItsDay() throws {
        let store = try WaterStore.inMemory(calendar: calendar)
        let state = try makeState(store: store)
        var entry = try state.addWater(bottle, now: now)

        entry.volume = 16
        entry.time = calendar.date(byAdding: .day, value: 3, to: calendar.date(bySettingHour: 15, minute: 30, second: 0, of: now)!)!
        try state.updateWater(entry)
        let saved = try XCTUnwrap(store.reopened().entries(on: now).first)
        XCTAssertEqual(saved.volume, 16)
        XCTAssertTrue(calendar.isDate(saved.time, inSameDayAs: now), "Editing the time stays on the same day")
        XCTAssertEqual(calendar.component(.hour, from: saved.time), 15)

        XCTAssertThrowsError(try state.updateWater(WaterEntry(id: entry.id, time: now, volume: 0, name: "Bottle")))

        try state.deleteWater(id: entry.id)
        XCTAssertTrue(store.reopened().entries(on: now).isEmpty)
    }

    func testDrinkOnAnEarlierDayGoesToThatDay() throws {
        let state = try makeState()
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        state.select(yesterday)
        try state.addWater(cup, now: now)
        XCTAssertEqual(state.log(for: yesterday).waterTotal, 8)
        XCTAssertEqual(state.log(for: now).waterTotal, 0)
    }
}

// MARK: Reminders

private final class FakeNotificationCenter: NotificationCenterClient {
    var status: NotificationAuthorization
    var grantOnRequest: Bool
    private(set) var requestCount = 0
    /// Pending requests in order. Adding an existing ID replaces it, as the system does.
    private(set) var pending: [ReminderRequest] = []

    init(status: NotificationAuthorization = .notDetermined, grantOnRequest: Bool = true) {
        self.status = status
        self.grantOnRequest = grantOnRequest
    }

    func authorizationStatus() async -> NotificationAuthorization { status }

    func requestAuthorization() async -> Bool {
        requestCount += 1
        status = grantOnRequest ? .authorized : .denied
        return grantOnRequest
    }

    func pendingRequestIDs() async -> [String] { pending.map(\.id) }

    func removePending(ids: [String]) {
        pending.removeAll { ids.contains($0.id) }
    }

    func add(_ request: ReminderRequest) async throws {
        pending.removeAll { $0.id == request.id }
        pending.append(request)
    }
}

final class ReminderTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    private func at(_ hour: Int, _ minute: Int = 0, dayOffset: Int = 0) -> Date {
        let base = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18 + dayOffset, hour: hour, minute: minute))!
        return base
    }

    private func settings(start: Int = 8 * 60, end: Int = 20 * 60, every interval: Int = 90, enabled: Bool = true) -> ReminderSettings {
        ReminderSettings(isEnabled: enabled, startMinutes: start, endMinutes: end, intervalMinutes: interval)
    }

    private func input(_ settings: ReminderSettings, goal: Double? = 64, total: Double = 0, now: Date) -> ReminderInput {
        ReminderInput(settings: settings, tracksWater: true, waterGoal: goal, todayTotal: total, now: now, calendar: calendar)
    }

    // MARK: Planner

    func testPlanRunsFromStartToEndEveryInterval() {
        let plan = ReminderPlanner.plan(settings: settings(), todayGoalMet: false, now: at(6), calendar: calendar)
        let today = plan.filter { calendar.isDate($0.fireDate, inSameDayAs: at(6)) }
        let times = today.map { calendar.component(.hour, from: $0.fireDate) * 60 + calendar.component(.minute, from: $0.fireDate) }
        XCTAssertEqual(times, [480, 570, 660, 750, 840, 930, 1020, 1110, 1200]) // 8:00 to 20:00 every 90 min
    }

    func testPlanSkipsTimesAlreadyPast() {
        let plan = ReminderPlanner.plan(settings: settings(), todayGoalMet: false, now: at(14, 10), calendar: calendar)
        XCTAssertEqual(plan.first?.fireDate, at(15, 30))
    }

    func testGoalMetStopsTodayAndResumesTomorrowAtStart() {
        let plan = ReminderPlanner.plan(settings: settings(), todayGoalMet: true, now: at(11), calendar: calendar)
        XCTAssertFalse(plan.contains { calendar.isDate($0.fireDate, inSameDayAs: at(11)) })
        XCTAssertEqual(plan.first?.fireDate, at(8, dayOffset: 1))
    }

    func testNothingPlannedWhenOffOrHoursInvalid() {
        XCTAssertTrue(ReminderPlanner.plan(settings: settings(enabled: false), todayGoalMet: false, now: at(6), calendar: calendar).isEmpty)
        XCTAssertTrue(ReminderPlanner.plan(settings: settings(start: 20 * 60, end: 8 * 60), todayGoalMet: false, now: at(6), calendar: calendar).isEmpty)
    }

    func testPlanStaysUnderTheSystemLimitWithUniqueIDs() {
        let plan = ReminderPlanner.plan(settings: settings(every: 30), todayGoalMet: false, now: at(6), calendar: calendar)
        XCTAssertLessThanOrEqual(plan.count, ReminderPlanner.maxRequests)
        XCTAssertEqual(Set(plan.map(\.id)).count, plan.count)
        XCTAssertTrue(plan.allSatisfy { $0.id.hasPrefix(ReminderPlanner.idPrefix) })
    }

    // MARK: Scheduling

    // Acceptance: changing the schedule replaces old reminders without duplicates.
    func testChangingTheScheduleReplacesOldRemindersWithoutDuplicates() async {
        let center = FakeNotificationCenter(status: .authorized)
        let coordinator = ReminderCoordinator(center: center)
        coordinator.sync(input(settings(every: 60), now: at(6)))
        coordinator.sync(input(settings(every: 60), now: at(6))) // same schedule twice
        coordinator.sync(input(settings(start: 9 * 60, end: 17 * 60, every: 120), now: at(6)))
        await coordinator.waitForSync()

        let expected = ReminderPlanner.plan(
            settings: settings(start: 9 * 60, end: 17 * 60, every: 120), todayGoalMet: false, now: at(6), calendar: calendar
        )
        XCTAssertEqual(center.pending.map(\.id), expected.map(\.id))
        XCTAssertEqual(Set(center.pending.map(\.id)).count, center.pending.count, "No duplicates")
        XCTAssertFalse(center.pending.contains { calendar.component(.hour, from: $0.fireDate) == 8 }, "Old 8:00 reminders are gone")
    }

    func testTurningRemindersOffRemovesThemAll() async {
        let center = FakeNotificationCenter(status: .authorized)
        let coordinator = ReminderCoordinator(center: center)
        coordinator.sync(input(settings(), now: at(6)))
        coordinator.sync(input(settings(enabled: false), now: at(6)))
        await coordinator.waitForSync()
        XCTAssertTrue(center.pending.isEmpty)
    }

    func testReachingTheGoalStopsTodaysReminders() async {
        let center = FakeNotificationCenter(status: .authorized)
        let coordinator = ReminderCoordinator(center: center)
        coordinator.sync(input(settings(), goal: 64, total: 64, now: at(11)))
        await coordinator.waitForSync()
        XCTAssertFalse(center.pending.isEmpty)
        XCTAssertFalse(center.pending.contains { calendar.isDate($0.fireDate, inSameDayAs: at(11)) })
    }

    func testPermissionIsRequestedOnlyWhenRemindersAreOn() async {
        let center = FakeNotificationCenter(status: .notDetermined)
        let coordinator = ReminderCoordinator(center: center)
        coordinator.sync(input(settings(enabled: false), now: at(6)))
        await coordinator.waitForSync()
        XCTAssertEqual(center.requestCount, 0, "Opening the app with reminders off asks nothing")

        coordinator.sync(input(settings(), now: at(6)))
        await coordinator.waitForSync()
        XCTAssertEqual(center.requestCount, 1)
        XCTAssertEqual(coordinator.authorization, .authorized)
    }

    // Acceptance: denying notifications leaves water logging fully usable.
    func testDenyingNotificationsLeavesWaterLoggingUsable() async throws {
        let center = FakeNotificationCenter(status: .notDetermined, grantOnRequest: false)
        let coordinator = ReminderCoordinator(center: center)
        let state = AppState(
            waterStore: try WaterStore.inMemory(calendar: calendar),
            reminders: coordinator,
            today: at(10),
            calendar: calendar
        )
        state.preferences.reminders = settings()
        await coordinator.waitForSync()
        XCTAssertEqual(coordinator.authorization, .denied)
        XCTAssertTrue(center.pending.isEmpty)

        try state.addWater(DrinkPreset(name: "Cup", volume: 8), now: at(10))
        let bottle = try state.addWater(DrinkPreset(name: "Bottle", volume: 24), now: at(10))
        XCTAssertEqual(state.selectedLog.waterTotal, 32)
        try state.deleteWater(id: bottle.id)
        try state.addCustomWater(volume: 12, now: at(10))
        XCTAssertEqual(state.selectedLog.waterTotal, 20)
        await coordinator.waitForSync()
        XCTAssertTrue(center.pending.isEmpty)
    }

    func testNotTrackingWaterSchedulesNothing() async {
        let center = FakeNotificationCenter(status: .authorized)
        let coordinator = ReminderCoordinator(center: center)
        var off = input(settings(), now: at(6))
        off.tracksWater = false
        coordinator.sync(off)
        await coordinator.waitForSync()
        XCTAssertTrue(center.pending.isEmpty)
    }
}
