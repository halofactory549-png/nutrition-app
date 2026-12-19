import SwiftUI

/// Full month view. Dots mark days with entries; tapping a day selects it and closes the sheet.
struct MonthCalendarView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var displayedMonth: Date

    init(initialMonth: Date) {
        _displayedMonth = State(initialValue: initialMonth)
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    monthHeader

                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(Array(state.orderedWeekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                            Text(symbol)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .accessibilityHidden(true)
                        }

                        ForEach(Array(state.monthGrid(for: displayedMonth).enumerated()), id: \.offset) { _, date in
                            if let date {
                                DayCell(
                                    date: date,
                                    isSelected: state.isSelected(date),
                                    isToday: state.isToday(date),
                                    hasEntries: state.hasEntries(on: date),
                                    style: .month,
                                    isFuture: !state.canSelect(date)
                                ) {
                                    state.select(date)
                                    dismiss()
                                }
                            } else {
                                Color.clear
                                    .frame(minHeight: 44)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.screenBackground)
            .navigationTitle("Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Today") {
                        state.selectToday()
                        dismiss()
                    }
                    .accessibilityHint("Shows today's log")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var monthHeader: some View {
        HStack {
            Button {
                shiftMonth(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Previous month")

            Spacer()

            Text(displayedMonth.formatted(.dateTime.month(.wide).year()))
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button {
                shiftMonth(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Next month")
        }
        .font(.body.weight(.semibold))
    }

    private func shiftMonth(by value: Int) {
        displayedMonth = state.month(byAdding: value, to: displayedMonth)
    }
}

#if DEBUG
#Preview("Light") {
    MonthCalendarView(initialMonth: SampleData.today)
        .environment(SampleData.state())
}

#Preview("Dark, larger text") {
    MonthCalendarView(initialMonth: SampleData.today)
        .environment(SampleData.state())
        .environment(\.dynamicTypeSize, .accessibility2)
        .preferredColorScheme(.dark)
}
#endif
