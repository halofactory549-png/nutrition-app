import SwiftUI

/// Every setup choice, editable at any time. Changes are saved as they're made.
struct SettingsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.openURL) private var openURL
    @State private var confirmingClear = false
    @State private var clearError: String?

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
                    if state.preferences.reminders.isEnabled && state.reminders?.authorization == .denied {
                        VStack(alignment: .leading, spacing: 8) {
                            Label {
                                Text("Notifications are turned off for this app, so no reminders will be sent. Water logging still works.")
                                    .font(.subheadline)
                            } icon: {
                                Image(systemName: "bell.slash")
                                    .foregroundStyle(.orange)
                            }
                            Button("Open Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text("Reminders come between your start and end times, and stop for the day once you reach your water goal. They're planned a few days ahead, so opening the app now and then keeps them coming.")
                }
            }

            Section {
                Button("Run setup again") { state.restartSetup() }
            } footer: {
                Text("Setup starts with your current choices.")
            }

            Section {
                Button("Clear all local data", role: .destructive) {
                    confirmingClear = true
                }
            } header: {
                Text("Data")
            } footer: {
                Text("Deletes every meal, drink and setting on this iPhone, then starts setup again. To remove one record, delete it from its meal or drink screen instead.")
            }

            Section("Privacy") {
                Label("Everything you log stays on this iPhone. There's no account, and nothing is sent anywhere.", systemImage: "lock")
                Label("Meal photos are temporary and are deleted when you save or cancel.", systemImage: "photo")
                Label("Logging, water and history work offline. The app is free: no subscription, payment or credits.", systemImage: "wifi.slash")
            }
            .font(.subheadline)
        }
        .alert("Clear all local data?", isPresented: $confirmingClear) {
            Button("Clear everything", role: .destructive) { clearAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes every meal, drink and setting on this iPhone. It can't be undone.")
        }
        .alert("Couldn't clear all data", isPresented: clearErrorShown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(clearError ?? "")
        }
        .keyboardDoneButton()
        .scrollDismissesKeyboard(.interactively)
        .onDisappear { endEditing() }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension SettingsView {
    fileprivate var clearErrorShown: Binding<Bool> {
        Binding(get: { clearError != nil }, set: { if !$0 { clearError = nil } })
    }

    fileprivate func clearAll() {
        do {
            try state.clearAllData()
        } catch {
            clearError = "Some data couldn't be deleted. Please try again."
        }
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
