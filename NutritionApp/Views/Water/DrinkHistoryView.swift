import SwiftUI

/// The selected day's drinks. Tap a drink to edit it; swipe left to delete it.
struct DrinkHistoryView: View {
    @Environment(AppState.self) private var state
    @State private var editing: WaterEntry?
    @State private var errorMessage: String?

    var body: some View {
        let log = state.selectedLog
        let entries = log.water.sorted { $0.time < $1.time }

        Group {
            if entries.isEmpty {
                ContentUnavailableView(
                    "No drinks logged",
                    systemImage: "drop",
                    description: Text("Use the cup, bottle, or Custom buttons on Today to add water.")
                )
            } else {
                List {
                    Section {
                        ForEach(entries) { entry in
                            Button {
                                editing = entry
                            } label: {
                                DrinkRow(entry: entry)
                            }
                            .accessibilityHint("Edits this drink")
                        }
                        .onDelete { offsets in
                            delete(offsets.map { entries[$0] })
                        }
                    } footer: {
                        Text("Total \(Format.volume(log.waterTotal)) fl oz. Tap a drink to change it, or swipe left to delete it.")
                            .accessibilityLabel("Total \(Format.spokenVolume(log.waterTotal))")
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle(state.isViewingToday ? "Drinks" : "Drinks, \(state.selectedDate.formatted(.dateTime.month(.abbreviated).day()))")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .top) {
            if !state.isViewingToday {
                Label(state.selectedDate.formatted(.dateTime.weekday(.wide).month(.wide).day().year()), systemImage: "calendar")
                    .font(.headline)
                    .foregroundStyle(Color.accentColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(.bar)
            }
        }
        .sheet(item: $editing) { entry in
            DrinkEntryEditor(
                entry: entry,
                day: state.isViewingToday ? nil : state.selectedDate.formatted(.dateTime.month(.abbreviated).day())
            ) { updated in
                do {
                    try state.updateWater(updated)
                    editing = nil
                } catch {
                    errorMessage = "The drink couldn't be saved. Please try again."
                }
            } onDelete: {
                delete([entry])
                editing = nil
            }
        }
        .alert("Something went wrong", isPresented: errorShown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var errorShown: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func delete(_ entries: [WaterEntry]) {
        do {
            for entry in entries {
                try state.deleteWater(id: entry.id)
            }
        } catch {
            errorMessage = "The drink couldn't be deleted. Please try again."
        }
    }
}

private struct DrinkRow: View {
    let entry: WaterEntry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.body)
                    .foregroundStyle(.primary)
                Text(entry.time.formatted(date: .omitted, time: .shortened))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text("\(Format.volume(entry.volume)) fl oz")
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.name), \(Format.spokenVolume(entry.volume)), \(entry.time.formatted(date: .omitted, time: .shortened))")
    }
}

/// Changes a drink's amount, name or time, or deletes it.
private struct DrinkEntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entry: WaterEntry
    @State private var volume: Double?
    @State private var confirmingDelete = false
    /// Set when the drink belongs to another day, such as "Dec 17".
    let day: String?
    let onSave: (WaterEntry) -> Void
    let onDelete: () -> Void

    init(entry: WaterEntry, day: String?, onSave: @escaping (WaterEntry) -> Void, onDelete: @escaping () -> Void) {
        _entry = State(initialValue: entry)
        _volume = State(initialValue: entry.volume)
        self.day = day
        self.onSave = onSave
        self.onDelete = onDelete
    }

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
                    TextField("Name", text: $entry.name)
                    DatePicker("Time", selection: $entry.time, displayedComponents: .hourAndMinute)
                }

                Section {
                    Button("Delete drink", role: .destructive) { confirmingDelete = true }
                }
            }
            .keyboardDoneButton()
            .navigationTitle("Edit drink")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(day.map { "Save to \($0)" } ?? "Save") { save() }
                        .disabled(!isValid)
                }
            }
            .confirmationDialog("Delete this drink?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete drink", role: .destructive) { onDelete() }
                Button("Cancel", role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var isValid: Bool {
        guard let volume else { return false }
        return volume > 0 && volume.isFinite
    }

    private func save() {
        endEditing()
        DispatchQueue.main.async {
            guard let volume, volume > 0, volume.isFinite else { return }
            var updated = entry
            updated.volume = volume
            let name = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.name = name.isEmpty ? "Drink" : name
            onSave(updated)
        }
    }
}

#if DEBUG
#Preview("Busy day") {
    NavigationStack { DrinkHistoryView() }
        .environment(SampleData.state(.busy))
}

#Preview("Empty") {
    NavigationStack { DrinkHistoryView() }
        .environment(SampleData.state(.empty))
}
#endif
