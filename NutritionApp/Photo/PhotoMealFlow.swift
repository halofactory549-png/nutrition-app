import Foundation
import Observation

/// Why analysis didn't produce a food list. Every case leaves a manual path.
enum PhotoAnalysisFailure: Hashable {
    case unavailable(reason: String)
    case noConnection
    case timedOut
    case unclear
    case failed

    var title: String {
        switch self {
        case .unavailable: "Photo analysis isn't available"
        case .noConnection: "No internet connection"
        case .timedOut: "Analysis took too long"
        case .unclear: "The photo isn't clear enough"
        case .failed: "Analysis didn't work"
        }
    }

    var message: String {
        switch self {
        case .unavailable(let reason): reason
        case .noConnection: RecognitionMessages.needsConnection
        case .timedOut: "Try again, retake the photo, or enter the meal manually."
        case .unclear: "Try a brighter photo taken from above, or enter the meal manually."
        case .failed: "Try again, or enter the meal manually."
        }
    }

    /// Whether analysing the same photo again could help.
    var canRetry: Bool {
        switch self {
        case .timedOut, .failed, .noConnection: true
        case .unavailable, .unclear: false
        }
    }
}

/// Drives Take photo from permission to the editable meal. The photo exists only as a file in
/// the temporary directory and is deleted on retake, cancel, manual entry and save. Nothing is
/// saved here: saving happens only from the review screen after the user confirms.
@MainActor
@Observable
final class PhotoMealFlow {
    enum State: Hashable {
        case checking
        /// The recognizer can't run, so the camera is never requested.
        case analysisUnavailable(reason: String)
        case permissionDenied
        /// No camera (for example the simulator): a photo can still be chosen from the library.
        case cameraUnavailable
        case capturing
        case preview(MealPhoto)
        case analyzing(MealPhoto)
        case failed(MealPhoto, PhotoAnalysisFailure)
        /// The user checks foods and portions. No nutrition is shown yet.
        case confirming(MealPhoto, PhotoReview)
        /// Confirmed: the meal review with nutrition, still editable before Save meal.
        case breakdown(MealPhoto, MealDraft)
        case manual(MealDraft)
        case finished
    }

    private(set) var state: State = .checking

    @ObservationIgnored private let recognizer: any FoodRecognitionService
    @ObservationIgnored private let camera: any CameraAccess
    @ObservationIgnored private let photoStore: DraftPhotoStore
    @ObservationIgnored private let database: FoodDatabase
    @ObservationIgnored private let day: Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let timeoutSeconds: Double
    @ObservationIgnored private let now: () -> Date

    init(
        recognizer: any FoodRecognitionService,
        camera: any CameraAccess,
        photoStore: DraftPhotoStore,
        database: FoodDatabase,
        day: Date,
        calendar: Calendar = .current,
        timeoutSeconds: Double = 30,
        now: @escaping () -> Date = { .now }
    ) {
        self.recognizer = recognizer
        self.camera = camera
        self.photoStore = photoStore
        self.database = database
        self.day = day
        self.calendar = calendar
        self.timeoutSeconds = timeoutSeconds
        self.now = now
    }

    /// The photo currently held, if any.
    var currentPhoto: MealPhoto? {
        switch state {
        case .preview(let photo), .analyzing(let photo), .failed(let photo, _),
             .confirming(let photo, _), .breakdown(let photo, _):
            photo
        default:
            nil
        }
    }

    // MARK: Camera

    /// Called after the user taps Take photo. This is the only place camera access is requested.
    func start() async {
        // Runs once; a view reappearing must not restart a flow that's already under way.
        guard state == .checking else { return }
        switch recognizer.availability {
        case .unavailable(let reason):
            state = .analysisUnavailable(reason: reason)
            return
        case .needsConnection:
            state = .analysisUnavailable(reason: RecognitionMessages.needsConnection)
            return
        case .available:
            break
        }
        guard camera.isCameraAvailable else {
            state = .cameraUnavailable
            return
        }
        switch camera.authorizationStatus() {
        case .authorized:
            state = .capturing
        case .denied:
            state = .permissionDenied
        case .notDetermined:
            state = await camera.requestAccess() ? .capturing : .permissionDenied
        }
    }

    /// A photo was taken or chosen. Any previous photo is deleted first.
    func captured(_ imageData: Data) {
        discardPhoto()
        do {
            state = .preview(try photoStore.save(imageData))
        } catch {
            state = .manual(newDraft())
        }
    }

    /// Deletes the current photo and opens the camera again (or the library choice without one).
    func retake() {
        discardPhoto()
        state = camera.isCameraAvailable && camera.authorizationStatus() == .authorized ? .capturing : .cameraUnavailable
    }

    /// The camera was closed without a photo.
    func cameraCancelled() {
        cancel()
    }

    // MARK: Analysis

    func analyze() async {
        guard let photo = currentPhoto else { return }
        state = .analyzing(photo)
        let recognizer = self.recognizer
        let url = photo.fileURL
        do {
            let result = try await Recognition.withTimeout(seconds: timeoutSeconds) {
                try await recognizer.recognize(photoAt: url)
            }
            guard case .analyzing(let current) = state, current == photo else { return }
            if result.isUnclear || result.foods.isEmpty {
                state = .failed(photo, .unclear)
            } else {
                state = .confirming(photo, PhotoReview(result: result))
            }
        } catch {
            guard case .analyzing(let current) = state, current == photo else { return }
            state = .failed(photo, Self.failure(for: error))
        }
    }

    private static func failure(for error: Error) -> PhotoAnalysisFailure {
        switch error as? RecognitionError {
        case .unavailable(let reason): .unavailable(reason: reason)
        case .noConnection: .noConnection
        case .timedOut: .timedOut
        case .unclearPhoto: .unclear
        case .failed, nil: .failed
        }
    }

    // MARK: Confirmation

    /// The user confirmed foods and portions. Only now are they matched to nutrition records.
    func confirm(_ review: PhotoReview) {
        guard case .confirming(let photo, _) = state, review.canConfirm else { return }
        let draft = review.makeDraft(day: day, now: now(), database: database, calendar: calendar)
        state = .breakdown(photo, draft)
    }

    // MARK: Leaving

    /// Switches to manual entry and deletes the photo.
    func enterManually() {
        discardPhoto()
        state = .manual(newDraft())
    }

    /// Ends the flow after Save meal or Cancel, deleting the photo either way.
    func finish() {
        discardPhoto()
        state = .finished
    }

    func cancel() {
        finish()
    }

    private func discardPhoto() {
        if let photo = currentPhoto {
            photoStore.delete(photo)
        }
    }

    private func newDraft() -> MealDraft {
        MealDraft(newOn: day, now: now(), calendar: calendar)
    }
}
