import SwiftUI

/// Shown when meals and drinks can't be saved on the device, so nothing is lost without warning.
struct StorageWarningView: View {
    static let title = "Meals and drinks can't be saved right now"
    static let message = "The app couldn't open its storage. Anything you log will be lost when the app closes. Try closing and reopening the app."

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.title)
                    .font(.headline)
                Text(Self.message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.orange, lineWidth: 1.5)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Warning. \(Self.title). \(Self.message)")
    }
}

#if DEBUG
#Preview {
    StorageWarningView()
        .padding()
        .background(Theme.screenBackground)
}

#Preview("Today with warning") {
    TodayView()
        .environment(AppState(mealStorageFailed: true, today: SampleData.today))
}
#endif
