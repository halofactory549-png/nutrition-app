import SwiftUI

/// Short first-launch setup. Every page can be skipped, and "Skip setup" finishes at once with
/// the current choices (defaults on first launch). Nothing is saved until setup finishes.
struct SetupView: View {
    enum Page: Hashable {
        case track, targets, drinks, reminders
    }

    private let initial: UserPreferences
    private let onFinish: (UserPreferences) -> Void

    @State private var draft: UserPreferences
    @State private var wantsTargets: Bool
    @State private var started = false
    @State private var page: Page = .track

    init(initial: UserPreferences, onFinish: @escaping (UserPreferences) -> Void) {
        self.initial = initial
        self.onFinish = onFinish
        _draft = State(initialValue: initial)
        _wantsTargets = State(initialValue: initial.goals != Goals())
    }

    /// Drink and reminder questions only apply when water is tracked.
    private var pages: [Page] {
        draft.tracked.water ? [.track, .targets, .drinks, .reminders] : [.track, .targets]
    }

    private var pageIndex: Int { pages.firstIndex(of: page) ?? 0 }
    private var isLastPage: Bool { pageIndex == pages.count - 1 }

    var body: some View {
        NavigationStack {
            Group {
                if started {
                    questionPage
                } else {
                    welcome
                }
            }
            .background(Theme.screenBackground)
        }
    }

    // MARK: Welcome

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "fork.knife.circle")
                    .font(.system(size: 56))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                Text("Let's set up your day")
                    .font(.largeTitle.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text("A few quick questions about what you want to track. You can skip any of them and change everything later in Settings.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 12) {
                    Button {
                        started = true
                    } label: {
                        Text("Get started").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button("Skip setup") {
                        onFinish(initial)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                .padding(.top, 12)
            }
            .padding(24)
            .padding(.top, 40)
        }
    }

    // MARK: Questions

    private var questionPage: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(heading)
                        .font(.title2.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(detail)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }

            switch page {
            case .track:
                Section { TrackedMetricRows(tracked: $draft.tracked) }
            case .targets:
                Section {
                    Toggle("Set daily targets", isOn: $wantsTargets)
                }
                if wantsTargets {
                    Section { GoalRows(goals: $draft.goals, tracked: draft.tracked) }
                }
            case .drinks:
                Section {
                    DrinkPresetRows(presets: $draft.drinkPresets)
                } footer: {
                    Text("Shortcuts appear as one-tap buttons on Today. Swipe left on a shortcut to remove it.")
                }
            case .reminders:
                Section {
                    ReminderRows(reminders: $draft.reminders)
                } footer: {
                    Text("If you turn reminders on, you'll be asked to allow notifications when you finish setup. They stop for the day once you reach your water goal.")
                }
            }
        }
        .keyboardDoneButton()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Step \(pageIndex + 1) of \(pages.count)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back") { goBack() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Skip") { skipPage() }
                    .accessibilityHint("Keeps the current choice for this question and moves on")
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                advance()
            } label: {
                Text(isLastPage ? "Finish" : "Next").frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!canAdvance)
            .opacity(canAdvance ? 1 : 0.5)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.bar)
        }
    }

    private var heading: String {
        switch page {
        case .track: "What do you want to track?"
        case .targets: "Do you want daily targets?"
        case .drinks: "What do you usually drink from?"
        case .reminders: "Would water reminders help?"
        }
    }

    private var detail: String {
        switch page {
        case .track: "Only the totals you choose appear on Today. Meals are always available."
        case .targets: "Targets add progress bars. Without them, Today shows your totals only."
        case .drinks: "Edit the cup and bottle to match what you use, or add a named bottle with its actual size."
        case .reminders: "Choose the hours and how often. You can turn reminders off at any time."
        }
    }

    private var canAdvance: Bool {
        page != .reminders || !draft.reminders.isEnabled || draft.reminders.hasValidHours
    }

    // MARK: Navigation

    /// Ends editing first so a number still being typed is committed, then moves on.
    private func advance() {
        endEditing()
        DispatchQueue.main.async {
            if isLastPage {
                finish()
            } else {
                page = pages[pageIndex + 1]
            }
        }
    }

    /// Restores this page's choice to what it was before setup, then moves on.
    private func skipPage() {
        switch page {
        case .track: draft.tracked = initial.tracked
        case .targets:
            draft.goals = initial.goals
            wantsTargets = initial.goals != Goals()
        case .drinks: draft.drinkPresets = initial.drinkPresets
        case .reminders: draft.reminders = initial.reminders
        }
        advance()
    }

    private func goBack() {
        if pageIndex == 0 {
            started = false
        } else {
            page = pages[pageIndex - 1]
        }
    }

    private func finish() {
        var choices = draft
        if !wantsTargets { choices.goals = Goals() }
        if !choices.reminders.hasValidHours { choices.reminders = initial.reminders }
        onFinish(choices)
    }
}

#if DEBUG
#Preview("First launch") {
    SetupView(initial: UserPreferences()) { _ in }
}

#Preview("Dark, larger text") {
    SetupView(initial: UserPreferences()) { _ in }
        .preferredColorScheme(.dark)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
