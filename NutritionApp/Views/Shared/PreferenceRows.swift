import SwiftUI
import UIKit

/// Ends text editing so number fields commit their value (the decimal pad has no Return key).
func endEditing() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

extension View {
    /// Adds a Done button above the keyboard that commits the field being edited.
    func keyboardDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { endEditing() }
            }
        }
    }
}

// Form rows shared by first-launch setup and Settings, so every setup choice stays editable.
// Each view returns rows only; the caller wraps them in a Section.

struct TrackedMetricRows: View {
    @Binding var tracked: TrackedMetrics

    var body: some View {
        Toggle("Calories", isOn: $tracked.calories)
        Toggle("Protein", isOn: $tracked.protein)
        Toggle("Carbohydrates", isOn: $tracked.carbs)
        Toggle("Fat", isOn: $tracked.fat)
        Toggle("Water", isOn: $tracked.water)
    }
}

/// Goal fields for tracked metrics only. Empty, zero, or negative means no goal.
struct GoalRows: View {
    @Binding var goals: Goals
    let tracked: TrackedMetrics

    var body: some View {
        if tracked.calories {
            GoalField(title: "Calories", unit: "cal", spokenUnit: "calories", value: positive($goals.calories))
        }
        if tracked.protein {
            GoalField(title: "Protein", unit: "g", spokenUnit: "grams", value: positive($goals.protein))
        }
        if tracked.carbs {
            GoalField(title: "Carbohydrates", unit: "g", spokenUnit: "grams", value: positive($goals.carbs))
        }
        if tracked.fat {
            GoalField(title: "Fat", unit: "g", spokenUnit: "grams", value: positive($goals.fat))
        }
        if tracked.water {
            GoalField(title: "Water", unit: "fl oz", spokenUnit: "fluid ounces", value: positive($goals.water))
        }
        if !tracked.tracksAnyNutrition && !tracked.water {
            Text("You aren't tracking any totals, so there are no targets to set.")
                .foregroundStyle(.secondary)
        }
    }

    private func positive(_ binding: Binding<Double?>) -> Binding<Double?> {
        Binding(
            get: { binding.wrappedValue },
            set: { newValue in
                if let newValue, newValue > 0 {
                    binding.wrappedValue = newValue
                } else {
                    binding.wrappedValue = nil
                }
            }
        )
    }
}

private struct GoalField: View {
    let title: String
    let unit: String
    let spokenUnit: String
    @Binding var value: Double?

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField("Not set", value: $value, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("\(title) goal in \(spokenUnit)")
                Text(unit)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Editable drink shortcuts, plus a row to add a named bottle.
/// Logged drinks copy the size, so editing or deleting a shortcut never changes past entries.
struct DrinkPresetRows: View {
    @Binding var presets: [DrinkPreset]
    @State private var newName = ""
    @State private var newSize: Double?

    var body: some View {
        ForEach($presets) { $preset in
            HStack {
                TextField("Name", text: $preset.name)
                    .accessibilityLabel("Shortcut name")
                SizeField(volume: $preset.volume, name: preset.displayName)
            }
        }
        .onDelete { presets.remove(atOffsets: $0) }

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("New bottle name", text: $newName)
                TextField("Size", value: $newSize, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 80)
                    .accessibilityLabel("New bottle size in fluid ounces")
                Text("fl oz")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            Button {
                addPreset()
            } label: {
                Label("Add bottle", systemImage: "plus.circle")
            }
            .buttonStyle(.borderless)
            .disabled(!canAdd)
        }
    }

    private var canAdd: Bool {
        guard let newSize else { return false }
        return newSize > 0
    }

    private func addPreset() {
        guard let newSize, newSize > 0 else { return }
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        presets.append(DrinkPreset(name: trimmed.isEmpty ? "Bottle" : trimmed, volume: newSize))
        newName = ""
        self.newSize = nil
    }
}

private struct SizeField: View {
    @Binding var volume: Double
    let name: String

    var body: some View {
        HStack(spacing: 6) {
            TextField("Size", value: positiveVolume, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 80)
                .accessibilityLabel("\(name) size in fluid ounces")
            Text("fl oz")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }

    /// Ignores zero or negative sizes and keeps the previous value.
    private var positiveVolume: Binding<Double> {
        Binding(
            get: { volume },
            set: { if $0 > 0 { volume = $0 } }
        )
    }
}

/// Reminder choices. Saved only: no notifications are scheduled in this build.
struct ReminderRows: View {
    @Binding var reminders: ReminderSettings

    var body: some View {
        Toggle("Water reminders", isOn: $reminders.isEnabled)
        if reminders.isEnabled {
            DatePicker("Start", selection: time($reminders.startMinutes), displayedComponents: .hourAndMinute)
            DatePicker("End", selection: time($reminders.endMinutes), displayedComponents: .hourAndMinute)
            Picker("Every", selection: $reminders.intervalMinutes) {
                ForEach(ReminderSettings.intervalChoices, id: \.self) { minutes in
                    Text(Self.intervalText(minutes)).tag(minutes)
                }
            }
            if !reminders.hasValidHours {
                Label("End time must be after start time.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
            }
        }
    }

    static func intervalText(_ minutes: Int) -> String {
        switch minutes {
        case 60: "1 hour"
        case let m where m % 60 == 0: "\(m / 60) hours"
        default: "\(minutes) minutes"
        }
    }

    /// Bridges minutes-after-midnight to the Date a DatePicker needs.
    private func time(_ minutes: Binding<Int>) -> Binding<Date> {
        let calendar = Calendar.current
        return Binding(
            get: {
                let value = minutes.wrappedValue
                return calendar.date(bySettingHour: value / 60, minute: value % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                let parts = calendar.dateComponents([.hour, .minute], from: date)
                minutes.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }
}
