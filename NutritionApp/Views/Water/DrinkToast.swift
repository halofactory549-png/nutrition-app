import SwiftUI

/// "Added 24 fl oz" with Undo, shown briefly after logging a drink.
struct DrinkToast: View {
    let entry: WaterEntry
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "drop.fill")
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Added \(Format.spokenVolume(entry.volume))")
            Spacer(minLength: 8)
            Button("Undo", action: onUndo)
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .accessibilityHint("Removes the drink you just added")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
    }

    /// "Added 24 fl oz bottle", or "Added 12 fl oz" for a custom amount.
    private var text: String {
        let amount = "Added \(Format.volume(entry.volume)) fl oz"
        let name = entry.name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty || name.caseInsensitiveCompare("Custom") == .orderedSame { return amount }
        let lower = name.lowercased()
        return "\(amount) \(["cup", "bottle", "drink"].contains(lower) ? lower : name)"
    }
}

/// Logs any positive amount, such as part of a bottle.
struct CustomDrinkView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var volume: Double?
    @State private var name = ""
    let onAdd: (Double, String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Amount") {
                        HStack(spacing: 6) {
                            TextField("0", value: $volume, format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .accessibilityLabel("Amount in fluid ounces")
                            Text("fl oz")
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                    }
                    TextField("Name (optional)", text: $name)
                } footer: {
                    Text("For part of a bottle, enter what you actually drank, such as 12 fl oz.")
                }
            }
            .keyboardDoneButton()
            .navigationTitle("Custom amount")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add() }
                        .disabled(!isValid)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var isValid: Bool {
        guard let volume else { return false }
        return volume > 0 && volume.isFinite
    }

    /// Ends editing first so the number being typed is committed.
    private func add() {
        endEditing()
        DispatchQueue.main.async {
            guard let volume, volume > 0, volume.isFinite else { return }
            onAdd(volume, name)
            dismiss()
        }
    }
}
