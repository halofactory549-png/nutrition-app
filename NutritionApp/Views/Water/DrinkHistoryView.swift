import SwiftUI

/// Read-only list of the selected day's drinks. Editing and deleting come with hydration logging.
struct DrinkHistoryView: View {
    @Environment(AppState.self) private var state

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
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.name)
                                        .font(.body)
                                    Text(entry.time.formatted(date: .omitted, time: .shortened))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                Text("\(Format.volume(entry.volume)) fl oz")
                                    .font(.body.weight(.semibold))
                                    .monospacedDigit()
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(entry.name), \(Format.spokenVolume(entry.volume)), \(entry.time.formatted(date: .omitted, time: .shortened))")
                        }
                    } footer: {
                        Text("Total \(Format.volume(log.waterTotal)) fl oz")
                            .accessibilityLabel("Total \(Format.spokenVolume(log.waterTotal))")
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Drinks")
        .navigationBarTitleDisplayMode(.inline)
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
