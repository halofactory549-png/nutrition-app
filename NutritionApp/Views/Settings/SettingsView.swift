import SwiftUI

/// Every setup choice, editable at any time. Changes are saved as they're made.
struct SettingsView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state

        Form {
            Section {
                TrackedMetricRows(tracked: $state.preferences.tracked)
            } header: {
                Text("Show on Today")
            } footer: {
                Text("Meals are always shown.")
            }

            Section {
                GoalRows(goals: $state.preferences.goals, tracked: state.preferences.tracked)
            } header: {
                Text("Daily goals")
            } footer: {
                Text("Leave a goal empty to track totals without a target.")
            }

            if state.preferences.tracked.water {
                Section {
                    DrinkPresetRows(presets: $state.preferences.drinkPresets)
                } header: {
                    Text("Drink shortcuts")
                } footer: {
                    Text("Changing or removing a shortcut doesn't change drinks you've already logged. Swipe left on a shortcut to remove it.")
                }

                Section {
                    ReminderRows(reminders: $state.preferences.reminders)
                } header: {
                    Text("Reminders")
                } footer: {
                    Text("Your choices are saved. Reminders aren't sent in this build yet.")
                }
            }

            Section {
                Button("Run setup again") { state.restartSetup() }
            } footer: {
                Text("Setup starts with your current choices.")
            }

            Section {
                Button("Clear local data", role: .destructive) {}
                    .disabled(true)
            } header: {
                Text("Data")
            } footer: {
                Text("Clearing all saved data arrives in a later build. You can delete single meals from their detail screen.")
            }
        }
        .keyboardDoneButton()
        .scrollDismissesKeyboard(.interactively)
        .onDisappear { endEditing() }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#if DEBUG
#Preview("Sample goals") {
    NavigationStack { SettingsView() }
        .environment(SampleData.state())
}

#Preview("No goals, larger text") {
    NavigationStack { SettingsView() }
        .environment(SampleData.blankState())
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
