import Foundation

// The recognition service proposes foods and portions from a photo. It never calculates
// nutrition: the confirmed foods go through NutritionCalculator separately, so each side can be
// tested and replaced on its own.

/// A food the recognizer thinks is on the plate. The user can change every field.
struct ProposedFood: Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var preparation: String?
    /// Estimated amount. Nil or zero means the user still has to give one.
    var quantity: Double?
    var unit: String
    /// Suggested record in the local food list, if the recognizer found one.
    var foodID: String?
}

/// One answer a preparation question can lead to, mapped to a food-list record.
struct PreparationOption: Hashable, Sendable {
    var label: String
    var foodID: String
}

enum QuestionKind: Hashable, Sendable {
    /// "Was there oil or sauce?" with None, Add amount, Not sure.
    case oilOrSauce
    /// For example "Was the chicken grilled or breaded?", tied to one proposed food.
    case preparation(proposedFoodID: UUID, options: [PreparationOption])
}

/// A focused question about a detail that could change the estimate a lot.
struct RecognitionQuestion: Identifiable, Hashable, Sendable {
    var id = UUID()
    var prompt: String
    var kind: QuestionKind
}

enum QuestionAnswer: Hashable, Sendable {
    /// "None": no oil or sauce.
    case nothing
    case addAmount
    case option(foodID: String)
    case notSure
}

struct RecognitionResult: Hashable, Sendable {
    var foods: [ProposedFood]
    var questions: [RecognitionQuestion] = []
    /// Things the photo can't establish, shown to the user as assumptions.
    var uncertaintyNotes: [String] = []
    /// True when the photo is too dark, blurry or unclear to analyse.
    var isUnclear = false
}

enum RecognitionError: Error, Hashable {
    /// No analysis is available, for example no model in this build.
    case unavailable(reason: String)
    /// A service that needs the internet couldn't reach it.
    case noConnection
    case timedOut
    case unclearPhoto
    case failed
}

enum RecognitionAvailability: Hashable {
    case available
    case unavailable(reason: String)
    /// For a service that needs the internet, reported before the camera is used.
    case needsConnection
}

enum RecognitionMessages {
    /// Shown whenever analysis needs a connection. Photo analysis is free, so no message here
    /// ever mentions a subscription, payment or credits.
    static let needsConnection = "Photo analysis needs an internet connection. Connect and try again, or enter the meal manually. Logging, water and history all work offline."
}

/// Replaceable photo recognition. A real implementation (on-device model or a consented cloud
/// service) plugs in here without touching the review flow or the nutrition calculator.
protocol FoodRecognitionService {
    /// Checked before the camera is requested, so the app never asks for camera access when
    /// it can't analyse the photo anyway.
    var availability: RecognitionAvailability { get }
    /// Implementations must honour task cancellation (for example by checking
    /// `Task.isCancelled` or using cancellable network calls). The flow's timeout cancels the
    /// task, but can only return promptly once the recognizer stops.
    func recognize(photoAt url: URL) async throws -> RecognitionResult
}

/// The production default until a real model is chosen (SPEC.md, Step 7). It reports that
/// analysis is unavailable and never invents results.
struct UnavailableRecognitionService: FoodRecognitionService {
    static let reason = "Photo analysis isn't available in this version of the app yet. You can enter the meal manually."

    var availability: RecognitionAvailability { .unavailable(reason: Self.reason) }

    func recognize(photoAt url: URL) async throws -> RecognitionResult {
        throw RecognitionError.unavailable(reason: Self.reason)
    }
}

enum Recognition {
    /// Runs the analysis and gives up after `seconds`, so a stalled analysis always leaves the
    /// user a way forward.
    static func withTimeout<T: Sendable>(
        seconds: Double,
        _ operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(max(seconds, 0) * 1_000_000_000))
                throw RecognitionError.timedOut
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else { throw RecognitionError.failed }
            return result
        }
    }
}
