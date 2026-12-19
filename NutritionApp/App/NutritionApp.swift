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
    /// A real launch loads saved preferences and starts with an empty day log.
    /// Debug-only launch arguments:
    /// - `-ResetPreferences` clears saved preferences, so setup appears again.
    /// - `-UseSampleData` shows sample days instead (nothing is saved). Release builds contain no sample data.
    static func makeForLaunch() -> AppState {
        let store = PreferencesStore(defaults: .standard)
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-ResetPreferences") {
            store.reset()
        }
        if arguments.contains("-UseSampleData") {
            return SampleData.state()
        }
        #endif
        return AppState.persistent(store: store)
    }
}
