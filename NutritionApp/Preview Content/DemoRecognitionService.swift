#if DEBUG
import Foundation

/// Canned results for SwiftUI previews and debug simulator runs (`-DemoRecognition`).
/// Compiled out of release builds, so production never shows simulated analysis.
struct DemoRecognitionService: FoodRecognitionService {
    var delaySeconds: Double = 1.2

    var availability: RecognitionAvailability { .available }

    func recognize(photoAt url: URL) async throws -> RecognitionResult {
        try await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
        return Self.sampleResult
    }

    static var sampleResult: RecognitionResult {
        let chicken = ProposedFood(
            name: "Chicken breast", preparation: "Grilled", quantity: 150, unit: "g",
            foodID: "chicken-breast-roasted"
        )
        return RecognitionResult(
            foods: [
                chicken,
                ProposedFood(name: "White rice", preparation: "Cooked", quantity: 1, unit: "cup", foodID: "rice-white-cooked"),
                ProposedFood(name: "Broccoli", preparation: "Boiled", quantity: 0.5, unit: "cup", foodID: "broccoli-boiled"),
                ProposedFood(name: "Teriyaki glaze", preparation: nil, quantity: 2, unit: "tbsp", foodID: nil),
            ],
            questions: [
                RecognitionQuestion(prompt: "Was there oil or sauce?", kind: .oilOrSauce),
                RecognitionQuestion(
                    prompt: "Was the chicken grilled or breaded?",
                    kind: .preparation(proposedFoodID: chicken.id, options: [
                        PreparationOption(label: "Grilled", foodID: "chicken-breast-roasted"),
                        PreparationOption(label: "Breaded and fried", foodID: "chicken-breast-breaded-fried"),
                    ])
                ),
            ],
            uncertaintyNotes: [
                "Portions are estimated from the photo; weights aren't exact.",
                "Sauce under the rice may not be visible.",
            ]
        )
    }
}
#endif
