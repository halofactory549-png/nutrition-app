import SwiftUI

@main
struct NutritionApp: App {
    @State private var state = AppState.makeForLaunch()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(state)
        }
    }
}

/// Shows first-launch setup until it is finished or skipped, then Today.
struct RootView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if state.hasCompletedSetup {
            TodayView()
        } else {
            SetupView(initial: state.preferences) { choices in
                state.completeSetup(with: choices)
            }
        }
    }
}

extension AppState {
    /// A real launch loads saved preferences and saved meals. Water starts empty (Step 5).
    /// Debug-only launch arguments:
    /// - `-ResetPreferences` clears saved preferences, so setup appears again.
    /// - `-InMemoryMeals` uses a throwaway meal store, so test runs leave no saved meals.
    /// - `-UseSampleData` shows sample days instead (nothing is saved). Release builds contain no sample data.
    /// - `-DemoRecognition` uses the canned demo recognizer so the photo flow can be tried on a
    ///   simulator. Release builds contain no simulated results.
    static func makeForLaunch() -> AppState {
        // Delete draft photos left behind if the app was closed during a review.
        DraftPhotoStore.standard.removeAll()

        let store = PreferencesStore(defaults: .standard)
        var useInMemoryMeals = false
        var recognizer: any FoodRecognitionService = UnavailableRecognitionService()
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-ResetPreferences") {
            store.reset()
        }
        if arguments.contains("-UseSampleData") {
            return SampleData.state()
        }
        useInMemoryMeals = arguments.contains("-InMemoryMeals")
        if arguments.contains("-DemoRecognition") {
            recognizer = DemoRecognitionService()
        }
        #endif
        // If the on-device store can't open, meals are kept in memory for this launch rather
        // than blocking the app, and Today and the review screen show a warning.
        let mealStore = try? (useInMemoryMeals ? MealStore.inMemory() : MealStore.onDevice())
        return AppState.persistent(
            store: store,
            mealStore: mealStore,
            mealStorageFailed: mealStore == nil,
            recognizer: recognizer
        )
    }
}
