import SwiftUI

/// The seven days around the selected date. Tapping a day updates the whole Today screen.
struct WeekStripView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let days = state.weekDays(containing: state.selectedDate)

        // Equal columns when they fit; a horizontal scroller at very large text sizes.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                ForEach(days, id: \.self) { cell(for: $0) }
            }
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(days, id: \.self) { cell(for: $0).id($0) }
                    }
                }
                .onAppear { proxy.scrollTo(state.selectedDate, anchor: .center) }
                .onChange(of: state.selectedDate) { _, newValue in
                    withAnimation { proxy.scrollTo(newValue, anchor: .center) }
                }
            }
        }
    }

    private func cell(for date: Date) -> some View {
        DayCell(
            date: date,
            isSelected: state.isSelected(date),
            isToday: state.isToday(date),
            hasEntries: state.hasEntries(on: date),
            style: .weekday,
            isFuture: !state.canSelect(date)
        ) {
            state.select(date)
        }
    }
}

/// One tappable day, shared by the week strip and the month calendar.
struct DayCell: View {
    enum Style { case weekday, month }

    let date: Date
    let isSelected: Bool
    let isToday: Bool
    let hasEntries: Bool
    let style: Style
    /// Future days can't be selected: this is a log of what was eaten and drunk, not a planner.
    var isFuture: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                if style == .weekday {
                    Text(date.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.caption)
                        .foregroundStyle(isSelected ? Theme.onAccent : .secondary)
                }
                Text(date.formatted(.dateTime.day()))
                    .font(.body.weight(isToday || isSelected ? .bold : .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(style == .month ? 0.5 : 1)
                    .foregroundStyle(numberColor)
                Circle()
                    .fill(dotColor)
                    .frame(width: 5, height: 5)
            }
            .padding(.vertical, style == .weekday ? 8 : 4)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.accentColor : Color.clear)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .opacity(isFuture ? 0.35 : 1)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isFuture ? "Not available yet" : (hasEntries ? "Has entries" : "No entries"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var numberColor: Color {
        if isSelected { return Theme.onAccent }
        return isToday ? .accentColor : .primary
    }

    private var dotColor: Color {
        guard hasEntries else { return .clear }
        return isSelected ? Theme.onAccent : .accentColor
    }

    private var accessibilityLabel: String {
        let full = date.formatted(date: .complete, time: .omitted)
        return isToday ? "Today, \(full)" : full
    }
}

#if DEBUG
#Preview {
    WeekStripView()
        .padding()
        .environment(SampleData.state())
}
#endif
