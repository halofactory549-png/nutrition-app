import SwiftUI

/// Log meal: choose Take photo or Enter manually. Both lead to the same review screen.
/// Take photo is a placeholder until photo analysis is built; it never touches the camera.
struct LogMealView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    private enum Mode {
        case choose, photo, review
    }

    @State private var mode: Mode = .choose
    @State private var draft: MealDraft?

    var body: some View {
        NavigationStack {
            switch mode {
            case .choose:
                chooser
            case .photo:
                photoPlaceholder
            case .review:
                if let draft {
                    MealReviewView(draft: draft, onCancel: { dismiss() }, onSaved: { dismiss() })
                }
            }
        }
    }

    private var dayText: String {
        state.isViewingToday ? "today" : state.selectedDate.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    private var chooser: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Log a meal for \(dayText)")
                    .font(.title2.weight(.bold))
                    .accessibilityAddTraits(.isHeader)

                ChoiceButton(
                    title: "Take photo",
                    detail: "Photograph your plate and check what's found.",
                    systemImage: "camera"
                ) {
                    mode = .photo
                }

                ChoiceButton(
                    title: "Enter manually",
                    detail: "Pick foods from the list or type your own.",
                    systemImage: "square.and.pencil"
                ) {
                    startManual()
                }
            }
            .padding(20)
        }
        .background(Theme.screenBackground)
        .navigationTitle("Log meal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
    }

    private var photoPlaceholder: some View {
        ContentUnavailableView {
            Label("Photo analysis isn't ready yet", systemImage: "camera")
        } description: {
            Text("This build doesn't use the camera. You can enter the meal manually instead.")
        } actions: {
            Button("Enter manually instead") { startManual() }
                .buttonStyle(PrimaryButtonStyle())
        }
        .navigationTitle("Take photo")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Back") { mode = .choose }
            }
        }
    }

    private func startManual() {
        draft = state.newMealDraft()
        mode = .review
    }
}

private struct ChoiceButton: View {
    let title: String
    let detail: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint(detail)
    }
}

#if DEBUG
#Preview {
    LogMealView()
        .environment(SampleData.state())
}
#endif
