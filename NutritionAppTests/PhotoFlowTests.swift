import XCTest
@testable import NutritionApp

// MARK: Test doubles (tests only)

private final class SpyCamera: CameraAccess {
    var isCameraAvailable: Bool
    var status: CameraAuthorization
    var grantOnRequest: Bool
    private(set) var requestCount = 0

    init(available: Bool = true, status: CameraAuthorization = .notDetermined, grantOnRequest: Bool = true) {
        isCameraAvailable = available
        self.status = status
        self.grantOnRequest = grantOnRequest
    }

    func authorizationStatus() -> CameraAuthorization { status }

    func requestAccess() async -> Bool {
        requestCount += 1
        status = grantOnRequest ? .authorized : .denied
        return grantOnRequest
    }
}

private struct StubRecognizer: FoodRecognitionService {
    var availability: RecognitionAvailability = .available
    var result: RecognitionResult?
    var error: RecognitionError?
    var delaySeconds: Double = 0

    func recognize(photoAt url: URL) async throws -> RecognitionResult {
        if delaySeconds > 0 {
            try await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
        }
        if let error { throw error }
        return result ?? RecognitionResult(foods: [])
    }
}

@MainActor
final class PhotoFlowTests: XCTestCase {
    private let database = FoodDatabase.bundled
    private let photoBytes = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00])

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    private var today: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 12))! }

    private func makeStore() -> DraftPhotoStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PhotoFlowTests-\(UUID().uuidString)", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return DraftPhotoStore(directory: directory)
    }

    private func plateResult(chickenFoodID: String = "chicken-breast-roasted") -> (RecognitionResult, chickenID: UUID) {
        let chicken = ProposedFood(name: "Chicken breast", preparation: "Grilled", quantity: 150, unit: "g", foodID: chickenFoodID)
        let result = RecognitionResult(
            foods: [
                chicken,
                ProposedFood(name: "White rice", preparation: nil, quantity: 1, unit: "cup", foodID: "rice-white-cooked"),
                ProposedFood(name: "Broccoli", preparation: nil, quantity: 0.5, unit: "cup", foodID: "broccoli-boiled"),
            ],
            questions: [
                RecognitionQuestion(prompt: "Was there oil or sauce?", kind: .oilOrSauce),
                RecognitionQuestion(prompt: "Grilled or breaded?", kind: .preparation(proposedFoodID: chicken.id, options: [
                    PreparationOption(label: "Grilled", foodID: "chicken-breast-roasted"),
                    PreparationOption(label: "Breaded", foodID: "chicken-breast-breaded-fried"),
                ])),
            ],
            uncertaintyNotes: ["Portions are estimated."]
        )
        return (result, chicken.id)
    }

    private func makeFlow(
        recognizer: any FoodRecognitionService = StubRecognizer(),
        camera: any CameraAccess = SpyCamera(status: .authorized),
        store: DraftPhotoStore? = nil,
        timeout: Double = 5
    ) -> (PhotoMealFlow, DraftPhotoStore) {
        let store = store ?? makeStore()
        let fixedNow = today
        let flow = PhotoMealFlow(
            recognizer: recognizer, camera: camera, photoStore: store, database: database,
            day: today, calendar: calendar, timeoutSeconds: timeout, now: { fixedNow }
        )
        return (flow, store)
    }

    /// Takes a photo and runs analysis, ending on the confirmation step.
    private func confirmingFlow(_ result: RecognitionResult) async throws -> (PhotoMealFlow, DraftPhotoStore, PhotoReview) {
        let (flow, store) = makeFlow(recognizer: StubRecognizer(result: result))
        await flow.start()
        flow.captured(photoBytes)
        await flow.analyze()
        guard case .confirming(_, let review) = flow.state else {
            XCTFail("Expected the confirmation step, got \(flow.state)")
            throw XCTSkip("Not confirming")
        }
        return (flow, store, review)
    }

    private func breakdownDraft(_ flow: PhotoMealFlow) -> MealDraft? {
        if case .breakdown(_, let draft) = flow.state { return draft }
        return nil
    }

    // MARK: Camera permission

    func testCameraIsRequestedOnlyAfterTakePhoto() async {
        let camera = SpyCamera(status: .notDetermined, grantOnRequest: true)
        let (flow, _) = makeFlow(camera: camera)
        XCTAssertEqual(camera.requestCount, 0, "Creating the flow (opening Log meal) requests nothing")

        await flow.start()
        XCTAssertEqual(camera.requestCount, 1)
        XCTAssertEqual(flow.state, .capturing)

        await flow.start()
        XCTAssertEqual(camera.requestCount, 1, "Starting again doesn't ask twice")
    }

    func testOpeningTodayNeverTouchesTheCamera() {
        // The app state can be built and Today's data read without any camera object at all.
        let state = AppState(today: today, calendar: calendar)
        XCTAssertTrue(state.selectedLog.meals.isEmpty)
        XCTAssertTrue(state.recognizer is UnavailableRecognitionService)
    }

    // Acceptance: denied camera access leaves a usable manual path.
    func testDeniedCameraLeavesManualPath() async {
        let camera = SpyCamera(status: .notDetermined, grantOnRequest: false)
        let (flow, _) = makeFlow(camera: camera)
        await flow.start()
        XCTAssertEqual(flow.state, .permissionDenied)

        flow.enterManually()
        guard case .manual(let draft) = flow.state else { return XCTFail("Expected manual entry") }
        XCTAssertTrue(calendar.isDate(draft.day, inSameDayAs: today))
        XCTAssertTrue(draft.items.isEmpty)
    }

    // Acceptance: unavailable analysis leaves a usable manual path (and never asks for the camera).
    func testUnavailableAnalysisNeverRequestsCameraAndOffersManual() async {
        let camera = SpyCamera(status: .notDetermined)
        let (flow, _) = makeFlow(recognizer: UnavailableRecognitionService(), camera: camera)
        await flow.start()
        XCTAssertEqual(camera.requestCount, 0)
        XCTAssertEqual(flow.state, .analysisUnavailable(reason: UnavailableRecognitionService.reason))
        flow.enterManually()
        guard case .manual = flow.state else { return XCTFail("Expected manual entry") }
    }

    func testNoCameraOffersLibraryChoice() async {
        let (flow, _) = makeFlow(camera: SpyCamera(available: false))
        await flow.start()
        XCTAssertEqual(flow.state, .cameraUnavailable)
    }

    // MARK: Temporary photos

    // Acceptance: retaking, saving and cancelling remove the corresponding temporary images.
    func testRetakeDiscardsThePreviousPhoto() async throws {
        let (flow, store) = makeFlow()
        await flow.start()
        flow.captured(photoBytes)
        let first = try XCTUnwrap(flow.currentPhoto)
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.fileURL.path))

        flow.retake()
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.fileURL.path))
        XCTAssertEqual(flow.state, .capturing)

        flow.captured(photoBytes)
        let second = try XCTUnwrap(flow.currentPhoto)
        XCTAssertNotEqual(first.fileURL, second.fileURL)
        XCTAssertEqual(store.storedFiles().count, 1)
    }

    func testCapturingAgainWithoutRetakeStillKeepsOnePhoto() async {
        let (flow, store) = makeFlow()
        await flow.start()
        flow.captured(photoBytes)
        flow.captured(photoBytes)
        XCTAssertEqual(store.storedFiles().count, 1)
    }

    func testCancelDeletesThePhoto() async {
        let (flow, store) = makeFlow()
        await flow.start()
        flow.captured(photoBytes)
        flow.cancel()
        XCTAssertTrue(store.storedFiles().isEmpty)
        XCTAssertEqual(flow.state, .finished)
    }

    func testManualFallbackDeletesThePhoto() async {
        let (flow, store) = makeFlow(recognizer: StubRecognizer(error: .unavailable(reason: "Offline")))
        await flow.start()
        flow.captured(photoBytes)
        await flow.analyze()
        flow.enterManually()
        XCTAssertTrue(store.storedFiles().isEmpty)
    }

    func testSavingDeletesThePhotoAndNeverStoresIt() async throws {
        let (flow, store, review) = try await confirmingFlow(plateResult().0)
        flow.confirm(review)
        let draft = try XCTUnwrap(breakdownDraft(flow))
        let meal = try XCTUnwrap(draft.makeMeal(database: database, calendar: calendar))

        let mealStore = try MealStore.inMemory(calendar: calendar)
        let state = AppState(mealStore: mealStore, today: today, calendar: calendar)
        try state.saveMeal(meal, on: draft.day)
        flow.finish()

        XCTAssertTrue(store.storedFiles().isEmpty, "The photo file is gone after saving")
        // The saved meal has no field that could hold an image or a file reference.
        let saved = try XCTUnwrap(mealStore.reopened().meals(on: today).first)
        let mealFields = Mirror(reflecting: saved).children.map { type(of: $0.value) }
        let itemFields = saved.items.flatMap { Mirror(reflecting: $0).children.map { type(of: $0.value) } }
        for fieldType in mealFields + itemFields {
            XCTAssertFalse(fieldType == URL.self || fieldType == Data.self || fieldType == URL?.self || fieldType == Data?.self)
        }
    }

    // Draft files left by an interrupted review are removed on the next launch.
    func testLaunchCleanupRemovesAbandonedDraftPhotos() throws {
        let store = makeStore()
        _ = try store.save(photoBytes)
        _ = try store.save(photoBytes)
        XCTAssertEqual(store.storedFiles().count, 2)

        DraftPhotoStore(directory: store.directory).removeAll()
        XCTAssertTrue(store.storedFiles().isEmpty)
    }

    // MARK: Analysis and confirmation

    // Acceptance: a photo produces an editable food list, and the user confirms before any breakdown.
    func testUserConfirmsFoodsBeforeSeeingTheBreakdown() async throws {
        let (flow, _, review) = try await confirmingFlow(plateResult().0)
        XCTAssertEqual(review.foods.map(\.name), ["Chicken breast", "White rice", "Broccoli"])
        XCTAssertNil(breakdownDraft(flow), "No nutrition breakdown before confirmation")

        flow.confirm(review)
        let draft = try XCTUnwrap(breakdownDraft(flow))
        let totals = try XCTUnwrap(draft.totals(database: database))
        // 150 g chicken (165/100 g) + 1 cup rice (158 g at 130/100 g) + ½ cup broccoli (78 g at 35/100 g).
        XCTAssertEqual(totals.calories, 247.5 + 205.4 + 27.3, accuracy: 0.01)
        XCTAssertTrue(draft.items.allSatisfy(\.isEstimate))
        XCTAssertTrue(draft.assumptions.contains("Portions are estimated."))
    }

    func testConfirmIsRefusedWhenAFoodHasNoAmount() async throws {
        var result = plateResult().0
        result.foods[1].quantity = nil
        let (flow, _, review) = try await confirmingFlow(result)
        XCTAssertFalse(review.canConfirm)
        flow.confirm(review)
        XCTAssertNil(breakdownDraft(flow))
    }

    // Acceptance: correcting a mistaken food changes the nutrition source.
    func testCorrectingAFoodChangesTheNutritionSource() async throws {
        let (flow, _, review) = try await confirmingFlow(plateResult().0)
        var corrected = review
        corrected.foods[0].foodID = "chicken-breast-breaded-fried"
        corrected.foods[0].preparation = "Breaded and fried"
        flow.confirm(corrected)

        let draft = try XCTUnwrap(breakdownDraft(flow))
        let resolved = try XCTUnwrap(NutritionCalculator.resolve(draft.items[0], database: database).resolved)
        XCTAssertEqual(resolved.sourceID, "chicken-breast-breaded-fried")
        XCTAssertEqual(resolved.nutrients.calories, 390, accuracy: 0.01) // 150 g at 260/100 g
    }

    func testPreparationAnswerSwitchesTheFoodRecord() async throws {
        let (flow, _, review) = try await confirmingFlow(plateResult().0)
        var answered = review
        let question = try XCTUnwrap(answered.questions.first { $0.kind != .oilOrSauce })
        answered.answers[question.id] = .option(foodID: "chicken-breast-breaded-fried")
        flow.confirm(answered)

        let draft = try XCTUnwrap(breakdownDraft(flow))
        XCTAssertEqual(draft.items.first?.foodID, "chicken-breast-breaded-fried")
    }

    func testCorrectingAFoodRetiresItsPreparationQuestion() async throws {
        let (flow, _, review) = try await confirmingFlow(plateResult().0)
        var edited = review
        let question = try XCTUnwrap(edited.questions.first { $0.kind != .oilOrSauce })
        edited.answers[question.id] = .option(foodID: "chicken-breast-roasted")
        // The user then corrects the food: it was salmon, not chicken.
        edited.foods[0].foodID = "salmon-cooked"
        edited.foods[0].name = "Salmon"
        XCTAssertFalse(edited.activeQuestions.contains { $0.id == question.id }, "The chicken question is gone")

        flow.confirm(edited)
        let draft = try XCTUnwrap(breakdownDraft(flow))
        XCTAssertEqual(draft.items.first?.foodID, "salmon-cooked", "The old answer doesn't undo the correction")
        XCTAssertFalse(draft.assumptions.contains { $0.contains("preparation") })
    }

    func testRemovingADetectionAndAddingAMissingFood() async throws {
        let (flow, _, review) = try await confirmingFlow(plateResult().0)
        var edited = review
        edited.remove(foodID: edited.foods[2].id)
        edited.foods.append(ProposedFood(name: "Avocado", preparation: nil, quantity: 0.5, unit: "cup", foodID: nil))
        flow.confirm(edited)
        let draft = try XCTUnwrap(breakdownDraft(flow))
        XCTAssertEqual(draft.items.map(\.name), ["Chicken breast", "White rice", "Avocado"])
        XCTAssertEqual(draft.items[2].foodID, "avocado-raw", "Matched by exact name")
    }

    func testOilQuestionAnswers() async throws {
        let (result, _) = plateResult()
        let oil = try XCTUnwrap(result.questions.first { $0.kind == .oilOrSauce })

        var addAmount = PhotoReview(result: result)
        addAmount.answers[oil.id] = .addAmount
        let withOil = addAmount.makeDraft(day: today, now: today, database: database, calendar: calendar)
        XCTAssertEqual(withOil.items.last?.foodID, PhotoReview.oilFoodID)

        var none = PhotoReview(result: result)
        none.answers[oil.id] = .nothing
        let withoutOil = none.makeDraft(day: today, now: today, database: database, calendar: calendar)
        XCTAssertEqual(withoutOil.items.count, 3)
        XCTAssertFalse(withoutOil.assumptions.contains { $0.hasPrefix("Oil or sauce") })

        var unsure = PhotoReview(result: result)
        unsure.answers[oil.id] = .notSure
        let unknown = unsure.makeDraft(day: today, now: today, database: database, calendar: calendar)
        XCTAssertEqual(unknown.items.count, 3)
        XCTAssertTrue(unknown.assumptions.contains { $0.hasPrefix("Oil or sauce: not sure") })
    }

    // Acceptance: a failed lookup identifies the unresolved food.
    func testFailedLookupIdentifiesTheUnresolvedFood() async throws {
        var result = plateResult().0
        result.foods.append(ProposedFood(name: "Teriyaki glaze", preparation: nil, quantity: 2, unit: "tbsp", foodID: nil))
        let (flow, _, review) = try await confirmingFlow(result)
        flow.confirm(review)

        let draft = try XCTUnwrap(breakdownDraft(flow))
        let glaze = try XCTUnwrap(draft.items.last)
        XCTAssertEqual(NutritionCalculator.resolve(glaze, database: database).unresolvedReason, .noMatch(name: "Teriyaki glaze"))
        XCTAssertEqual(draft.unresolvedNames(database: database), ["Teriyaki glaze"])
        XCTAssertNil(draft.totals(database: database), "No total while a food is unresolved")
        XCTAssertNil(draft.makeMeal(database: database, calendar: calendar), "Can't be saved")

        // Entering its values resolves it.
        var fixed = draft
        fixed.items[fixed.items.count - 1].manual = ManualNutrients(calories: 60, protein: 1, carbs: 14, fat: 0)
        XCTAssertNotNil(fixed.makeMeal(database: database, calendar: calendar))
    }

    // Acceptance: an unclear photo offers a retake or manual entry.
    func testUnclearPhotoOffersRetakeOrManual() async {
        let (flow, _) = makeFlow(recognizer: StubRecognizer(result: RecognitionResult(foods: [], isUnclear: true)))
        await flow.start()
        flow.captured(photoBytes)
        await flow.analyze()
        guard case .failed(_, let failure) = flow.state else { return XCTFail("Expected failure") }
        XCTAssertEqual(failure, .unclear)
        flow.retake()
        XCTAssertEqual(flow.state, .capturing)
    }

    func testEmptyResultIsTreatedAsUnclear() async {
        let (flow, _) = makeFlow(recognizer: StubRecognizer(result: RecognitionResult(foods: [])))
        await flow.start()
        flow.captured(photoBytes)
        await flow.analyze()
        guard case .failed(_, .unclear) = flow.state else { return XCTFail("Expected unclear") }
    }

    // Acceptance: a timeout leaves a usable manual path.
    func testTimeoutOffersRetryAndManual() async {
        let slow = StubRecognizer(result: plateResult().0, delaySeconds: 2)
        let (flow, _) = makeFlow(recognizer: slow, timeout: 0.05)
        await flow.start()
        flow.captured(photoBytes)
        await flow.analyze()
        guard case .failed(_, let failure) = flow.state else { return XCTFail("Expected failure") }
        XCTAssertEqual(failure, .timedOut)
        XCTAssertTrue(failure.canRetry)
        flow.enterManually()
        guard case .manual = flow.state else { return XCTFail("Expected manual entry") }
    }

    func testUnavailableDuringAnalysisOffersManual() async {
        let (flow, _) = makeFlow(recognizer: StubRecognizer(error: .unavailable(reason: "No connection")))
        await flow.start()
        flow.captured(photoBytes)
        await flow.analyze()
        XCTAssertEqual(flow.state, .failed(flow.currentPhoto!, .unavailable(reason: "No connection")))
    }

    // MARK: Saving

    // Acceptance: repeated taps on Save create only one meal.
    func testRepeatedSaveCreatesOneMeal() async throws {
        let (flow, _, review) = try await confirmingFlow(plateResult().0)
        flow.confirm(review)
        let draft = try XCTUnwrap(breakdownDraft(flow))
        let state = AppState(mealStore: try MealStore.inMemory(calendar: calendar), today: today, calendar: calendar)

        for _ in 0..<3 {
            let meal = try XCTUnwrap(draft.makeMeal(database: database, calendar: calendar))
            try state.saveMeal(meal, on: draft.day)
        }
        XCTAssertEqual(state.log(for: today).meals.count, 1)
    }

    // Acceptance: no meal is saved without explicit confirmation.
    func testNothingIsSavedByTheFlowItself() async throws {
        let state = AppState(mealStore: try MealStore.inMemory(calendar: calendar), today: today, calendar: calendar)
        let (flow, _, review) = try await confirmingFlow(plateResult().0)
        XCTAssertTrue(state.log(for: today).meals.isEmpty, "Nothing after analysis")
        flow.confirm(review)
        XCTAssertTrue(state.log(for: today).meals.isEmpty, "Nothing after confirming foods; only Save meal saves")
        flow.cancel()
        XCTAssertTrue(state.log(for: today).meals.isEmpty, "Nothing after cancelling")
    }

    // Production builds contain no simulated AI results.
    func testProductionRecognizerNeverReturnsResults() async {
        let service = UnavailableRecognitionService()
        XCTAssertEqual(service.availability, .unavailable(reason: UnavailableRecognitionService.reason))
        do {
            _ = try await service.recognize(photoAt: URL(fileURLWithPath: "/nonexistent.jpg"))
            XCTFail("The production recognizer must not return results")
        } catch {
            XCTAssertEqual(error as? RecognitionError, .unavailable(reason: UnavailableRecognitionService.reason))
        }
    }
}
