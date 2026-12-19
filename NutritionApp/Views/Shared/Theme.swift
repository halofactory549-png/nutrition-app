import SwiftUI

enum Theme {
    /// Text and icons placed on an accent fill: white in light mode, black in dark mode,
    /// because the lighter dark-mode teal is too light for white text.
    static let onAccent = Color("OnAccent")
    static let cardBackground = Color(.secondarySystemGroupedBackground)
    static let screenBackground = Color(.systemGroupedBackground)
}

/// Filled accent button for the main action in a section.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(Color.accentColor, in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
    }
}

/// Outlined accent button for quick actions. Accent text sits on the card background,
/// which keeps contrast higher than a tinted fill.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 1.5)
            )
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct Card<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// Screens the Today screen navigates to.
enum Route: Hashable {
    case meal(Meal)
    case drinkHistory
    case settings
}

/// Actions whose real flow belongs to a later build step.
enum PendingFeature: String, Identifiable {
    case logMeal
    case customDrink

    var id: String { rawValue }

    var title: String {
        switch self {
        case .logMeal: "Log meal"
        case .customDrink: "Custom amount"
        }
    }

    var message: String {
        switch self {
        case .logMeal: "Meal logging isn't built yet. This build only shows the layout."
        case .customDrink: "Custom drink amounts aren't built yet. This build only shows the layout."
        }
    }
}

struct PendingFeatureView: View {
    let feature: PendingFeature
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                feature.title,
                systemImage: "hammer",
                description: Text(feature.message)
            )
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
