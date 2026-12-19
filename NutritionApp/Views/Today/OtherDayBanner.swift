import SwiftUI

/// Shown on Today when another date is selected, so it's always clear which day is being edited.
struct OtherDayBanner: View {
    let date: Date
    let isPast: Bool
    let onToday: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "calendar")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(date.formatted(.dateTime.weekday(.wide).month(.wide).day().year()))
                    .font(.headline)
                Text(isPast
                     ? "You're viewing an earlier day. Meals and drinks you add go to this date."
                     : "You're viewing a later day. Meals and drinks you add go to this date.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Button("Today", action: onToday)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityLabel("Back to Today")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.accentColor, lineWidth: 1.5)
        )
    }
}

#if DEBUG
#Preview {
    OtherDayBanner(date: SampleData.day(-1), isPast: true, onToday: {})
        .padding()
        .background(Theme.screenBackground)
}

#Preview("Larger text") {
    OtherDayBanner(date: SampleData.day(-1), isPast: true, onToday: {})
        .padding()
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
