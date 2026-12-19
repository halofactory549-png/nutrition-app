import XCTest
@testable import NutritionApp

private final class AuthorizedCenter: NotificationCenterClient {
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

private final class CountingCamera: CameraAccess {
    var isCameraAvailable = true
    private(set) var requestCount = 0
    func authorizationStatus() -> CameraAuthorization { .notDetermined }
    func requestAccess() async -> Bool {
        requestCount += 1
        return true
    }
}

private struct ConnectionRecognizer: FoodRecognitionService {
    var availability: RecognitionAvailability
    func recognize(photoAt url: URL) async throws -> RecognitionResult {
        throw RecognitionError.noConnection
    }
}

/// Step 7: clearing data, deleting records, no future logging, and free, offline-friendly photo analysis.
final class PrivacyTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func meal(at time: Date) -> Meal {
        Meal(time: time, label: .dinner, title: "Salmon and rice", items: [
            FoodItem(
                name: "Salmon", preparation: nil, quantity: 150, unit: "g", weightGrams: 150,
                source: "Test", nutrients: Nutrients(calories: 309, protein: 33, carbs: 0, fat: 19),
                isEstimate: false
            ),
        ])
    }

    private func tempPhotoStore() -> DraftPhotoStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PrivacyTests-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return DraftPhotoStore(directory: directory)
    }

    // Acceptance: users can clear their local data, and nothing remains afterwards.
    func testClearAllDataLeavesNothingBehind() async throws {
        let suite = "PrivacyTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let preferencesStore = PreferencesStore(defaults: defaults)
        let container = try LogStorage.container(inMemory: true)
        let meals = MealStore(container: container, calendar: calendar)
        let water = WaterStore(container: container, calendar: calendar)
        let photos = tempPhotoStore()
        let center = AuthorizedCenter()
        let reminders = ReminderCoordinator(center: center)
        let now = date(18, 9)
        let state = AppState(
            hasCompletedSetup: false, store: preferencesStore, mealStore: meals, waterStore: water,
            photoStore: photos, reminders: reminders, today: now, calendar: calendar, clock: { now }
        )

        var choices = UserPreferences()
        choices.goals.water = 64
        choices.reminders.isEnabled = true
        state.completeSetup(with: choices)
        try state.saveMeal(meal(at: now), on: now)
        state.select(date(17))
        try state.saveMeal(meal(at: date(17)), on: date(17))
        try state.addWater(DrinkPreset(name: "Bottle", volume: 24), now: now)
        state.selectToday()
        try state.addCustomWater(volume: 12, now: now)
        _ = try photos.save(Data([0xFF, 0xD8]))
        await reminders.waitForSync()
        XCTAssertFalse(center.pending.isEmpty, "Reminders were scheduled before clearing")
        XCTAssertGreaterThan(try meals.storedRecordCount(), 0)

        try state.clearAllData()
        await reminders.waitForSync()

        XCTAssertEqual(try meals.storedRecordCount(), 0, "No meals or food items left")
        XCTAssertEqual(try water.storedRecordCount(), 0, "No drinks left")
        XCTAssertTrue(meals.reopened().mealsByDay.isEmpty)
        XCTAssertTrue(water.reopened().entriesByDay.isEmpty)
        XCTAssertNil(preferencesStore.loadPreferences(), "Saved preferences are removed")
        XCTAssertFalse(preferencesStore.setupCompleted)
        XCTAssertNil(defaults.object(forKey: "userPreferences.v1"))
        XCTAssertNil(defaults.object(forKey: "setupCompleted.v1"))
        XCTAssertTrue(photos.storedFiles().isEmpty, "Draft photos are deleted")
        XCTAssertTrue(center.pending.isEmpty, "Pending reminders are removed")
        XCTAssertEqual(state.preferences, UserPreferences())
        XCTAssertFalse(state.hasCompletedSetup, "The app returns to first-launch setup")
        XCTAssertTrue(state.isViewingToday)
        XCTAssertFalse(state.hasEntries(on: date(17)))
        XCTAssertFalse(state.hasEntries(on: now))

        // A relaunch after clearing starts fresh too.
        let relaunched = AppState.persistent(store: preferencesStore, mealStore: meals.reopened(), waterStore: water.reopened(), today: now)
        XCTAssertFalse(relaunched.hasCompletedSetup)
        XCTAssertTrue(relaunched.selectedLog.isEmpty)
    }

    // Acceptance: users can delete individual records.
    func testIndividualMealsAndDrinksCanBeDeleted() throws {
        let container = try LogStorage.container(inMemory: true)
        let meals = MealStore(container: container, calendar: calendar)
        let water = WaterStore(container: container, calendar: calendar)
        let state = AppState(mealStore: meals, waterStore: water, today: date(18), calendar: calendar)
        let keep = meal(at: date(18, 8))
        let remove = meal(at: date(18, 19))
        try state.saveMeal(keep, on: date(18))
        try state.saveMeal(remove, on: date(18))
        let cup = try state.addWater(DrinkPreset(name: "Cup", volume: 8), now: date(18))
        try state.addWater(DrinkPreset(name: "Bottle", volume: 24), now: date(18))

        try state.deleteMeal(id: remove.id)
        try state.deleteWater(id: cup.id)

        XCTAssertEqual(meals.reopened().meals(on: date(18)).map(\.id), [keep.id])
        XCTAssertEqual(water.reopened().entries(on: date(18)).map(\.volume), [24])
        XCTAssertEqual(try meals.storedRecordCount(), 2, "One meal and its one food item remain")
    }

    // Step 6 follow-up: future dates can't be selected, so nothing is logged on them.
    func testFutureDatesCantBeSelectedOrLoggedOn() throws {
        let state = AppState(waterStore: try WaterStore.inMemory(calendar: calendar), today: date(18), calendar: calendar)
        XCTAssertTrue(state.canSelect(date(18)))
        XCTAssertTrue(state.canSelect(date(1)))
        XCTAssertFalse(state.canSelect(date(19)))

        state.select(date(19))
        XCTAssertTrue(state.isViewingToday, "Selecting tomorrow is ignored")
        try state.addWater(DrinkPreset(name: "Cup", volume: 8), now: date(18))
        XCTAssertEqual(state.log(for: date(19)).waterTotal, 0)
        XCTAssertEqual(state.log(for: date(18)).waterTotal, 8)

        state.handleDayChange(now: date(19, 0))
        XCTAssertTrue(state.canSelect(date(19)), "Once it's today, it can be selected")
        XCTAssertFalse(state.canSelect(date(20)))
    }

    // Acceptance: the app explains when photo analysis needs a connection.
    @MainActor
    func testAnalysisNeedingAConnectionIsExplainedBeforeTheCamera() async {
        let camera = CountingCamera()
        let flow = PhotoMealFlow(
            recognizer: ConnectionRecognizer(availability: .needsConnection), camera: camera,
            photoStore: tempPhotoStore(), database: .bundled, day: date(18), calendar: calendar
        )
        await flow.start()
        XCTAssertEqual(flow.state, .analysisUnavailable(reason: RecognitionMessages.needsConnection))
        XCTAssertEqual(camera.requestCount, 0, "No camera prompt when the photo can't be analysed")
        flow.enterManually()
        guard case .manual = flow.state else { return XCTFail("Expected manual entry") }
    }

    @MainActor
    func testLosingTheConnectionDuringAnalysisOffersRetryAndManual() async {
        let camera = CountingCamera()
        camera.isCameraAvailable = true
        let flow = PhotoMealFlow(
            recognizer: ConnectionRecognizer(availability: .available), camera: camera,
            photoStore: tempPhotoStore(), database: .bundled, day: date(18), calendar: calendar
        )
        await flow.start()
        flow.captured(Data([0xFF, 0xD8]))
        await flow.analyze()
        guard case .failed(_, let failure) = flow.state else { return XCTFail("Expected failure") }
        XCTAssertEqual(failure, .noConnection)
        XCTAssertTrue(failure.canRetry)
        XCTAssertEqual(failure.message, RecognitionMessages.needsConnection)
        flow.enterManually()
        guard case .manual = flow.state else { return XCTFail("Expected manual entry") }
    }

    // Acceptance: no payment or credit balance is required for photo analysis.
    func testNoPhotoAnalysisMessageAsksForPaymentOrCredits() {
        let failures: [PhotoAnalysisFailure] = [
            .unavailable(reason: UnavailableRecognitionService.reason), .noConnection, .timedOut, .unclear, .failed,
        ]
        let texts = [UnavailableRecognitionService.reason, RecognitionMessages.needsConnection]
            + failures.flatMap { [$0.title, $0.message] }
        let banned = ["subscri", "payment", "pay ", "purchase", "credit", "premium", "trial", "upgrade", "unlock"]
        for text in texts {
            for word in banned {
                XCTAssertFalse(text.lowercased().contains(word), "\"\(text)\" mentions \(word)")
            }
        }
    }
}
