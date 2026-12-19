import Combine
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
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if state.hasCompletedSetup {
                TodayView()
            } else {
                SetupView(initial: state.preferences) { choices in
                    state.completeSetup(with: choices)
                }
            }
        }
        // Reminders are planned a few days ahead, so top them up whenever the app comes back.
        // This never asks for permission unless reminders are turned on. Coming back after
        // midnight also starts a fresh Today; history stays where it was saved.
        .onAppear { state.refreshReminders() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                state.handleDayChange()
                state.refreshReminders()
            }
        }
        // Midnight while the app is open.
        .onReceive(
            NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)
        ) { _ in
            state.handleDayChange()
        }
    }
}

extension AppState {
    /// A real launch loads saved preferences, meals and drinks.
    /// Debug-only launch arguments:
    /// - `-ResetPreferences` clears saved preferences, so setup appears again.
    /// - `-InMemoryMeals` uses a throwaway store, so test runs leave no saved meals or drinks.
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
        // If the on-device store can't open, meals and drinks are kept in memory for this launch
        // rather than blocking the app, and Today and the review screen show a warning.
        let container = try? LogStorage.container(inMemory: useInMemoryMeals)
        return AppState.persistent(
            store: store,
            mealStore: container.map { MealStore(container: $0) },
            waterStore: container.map { WaterStore(container: $0) },
            mealStorageFailed: container == nil,
            recognizer: recognizer,
            reminders: ReminderCoordinator(center: SystemNotificationCenter())
        )
    }
}
