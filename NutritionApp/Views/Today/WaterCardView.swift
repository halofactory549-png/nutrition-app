import SwiftUI

/// Water total, optional goal progress, and quick-add buttons. Tapping the total opens drink history.
struct WaterCardView: View {
    let total: Double
    let goal: Double?
    let presets: [DrinkPreset]
    let onAdd: (DrinkPreset) -> Void
    let onCustom: () -> Void

    var body: some View {
        Card {
            NavigationLink(value: Route.drinkHistory) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        heading
                        Spacer(minLength: 12)
                        amount
                        chevron
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        heading
                        HStack(alignment: .firstTextBaseline) {
                            amount
                            chevron
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Water, \(spokenAmount)")
            .accessibilityHint("Shows drink history for this day")

            if let goal, goal > 0 {
                ProgressView(value: min(total / goal, 1))
                    .tint(.accentColor)
                    .accessibilityLabel("Water goal")
                    .accessibilityValue("\(Int((total / goal * 100).rounded())) percent")
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons }
                VStack(spacing: 8) { buttons }
            }
        }
    }

    private var heading: some View {
        Text("Water")
            .font(.title3.weight(.bold))
    }

    private var amount: some View {
        Text(amountText)
            .font(.body.weight(.semibold))
            .monospacedDigit()
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tertiary)
    }

    @ViewBuilder private var buttons: some View {
        ForEach(presets) { preset in
            Button {
                onAdd(preset)
            } label: {
                Text("+ \(Format.volume(preset.volume)) oz \(preset.buttonName)")
            }
            .buttonStyle(SecondaryButtonStyle())
            .accessibilityLabel("Add \(preset.buttonName), \(Format.spokenVolume(preset.volume))")
        }
        Button("Custom", action: onCustom)
            .buttonStyle(SecondaryButtonStyle())
            .accessibilityLabel("Add a custom amount")
    }

    private var amountText: String {
        if let goal, goal > 0 {
            return "\(Format.volume(total)) / \(Format.volume(goal)) fl oz"
        }
        return "\(Format.volume(total)) fl oz"
    }

    private var spokenAmount: String {
        if let goal, goal > 0 {
            return "\(Format.volume(total)) of \(Format.spokenVolume(goal))"
        }
        return Format.spokenVolume(total)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        WaterCardView(
            total: 32, goal: 64, presets: UserPreferences().drinkPresets,
            onAdd: { _ in }, onCustom: {}
        )
        .padding()
    }
}
#endif
