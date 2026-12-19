import SwiftUI

/// "What's on your plate?": the user corrects the proposed foods and portions, answers the
/// focused questions, and confirms. No nutrition is shown until after confirmation.
struct PhotoConfirmView: View {
    @Environment(AppState.self) private var state

    let photo: MealPhoto
    @State private var review: PhotoReview
    let onConfirm: (PhotoReview) -> Void
    let onRetake: () -> Void
    let onManual: () -> Void
    let onCancel: () -> Void

    @State private var editingFood: ProposedFood?
    @State private var addingFood = false

    init(
        photo: MealPhoto,
        review: PhotoReview,
        onConfirm: @escaping (PhotoReview) -> Void,
        onRetake: @escaping () -> Void,
        onManual: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.photo = photo
        _review = State(initialValue: review)
        self.onConfirm = onConfirm
        self.onRetake = onRetake
        self.onManual = onManual
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(spacing: 0) {
            // The photo stays in view while the list scrolls, so it can be compared with the foods.
            MealPhotoView(photo: photo, maxHeight: 180)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)

            List {
                Section {
                    ForEach(review.foods) { food in
                        ProposedFoodRow(food: food) {
                            editingFood = food
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets.sorted(by: >) {
                            review.remove(foodID: review.foods[index].id)
                        }
                    }

                    Button {
                        addingFood = true
                    } label: {
                        Label("Add missing food", systemImage: "plus.circle")
                    }
                } header: {
                    Text("What's on your plate?")
                        .font(.headline)
                        .textCase(nil)
                } footer: {
                    Text("Check each food and amount. Tap Edit to correct one, or swipe left to remove a wrong one.")
                }

                ForEach(review.activeQuestions) { question in
                    Section {
                        QuestionOptions(question: question, foods: review.foods, answer: answerBinding(for: question))
                    } header: {
                        Text(question.prompt)
                            .textCase(nil)
                    }
                }

                if !review.uncertaintyNotes.isEmpty {
                    Section("What the photo can't show") {
                        ForEach(review.uncertaintyNotes, id: \.self) { note in
                            Text(note)
                                .font(.subheadline)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
        .background(Theme.screenBackground)
        .safeAreaInset(edge: .bottom) {
            Button {
                onConfirm(review)
            } label: {
                Text("Confirm foods and portions").frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!review.canConfirm)
            .opacity(review.canConfirm ? 1 : 0.5)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.bar)
        }
        .navigationTitle("Check foods")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", action: onCancel)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Retake photo", systemImage: "camera", action: onRetake)
                    Button("Enter manually instead", systemImage: "square.and.pencil", action: onManual)
                } label: {
                    Label("More options", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(item: $editingFood) { food in
            NavigationStack {
                ProposedFoodEditor(food: food, title: "Edit food") { updated in
                    if let index = review.foods.firstIndex(where: { $0.id == updated.id }) {
                        review.foods[index] = updated
                    }
                    editingFood = nil
                }
            }
            .environment(state)
        }
        .sheet(isPresented: $addingFood) {
            NavigationStack {
                ProposedFoodEditor(
                    food: ProposedFood(name: "", preparation: nil, quantity: nil, unit: "serving", foodID: nil),
                    title: "Add food"
                ) { added in
                    review.foods.append(added)
                    addingFood = false
                }
            }
            .environment(state)
        }
    }

    private func answerBinding(for question: RecognitionQuestion) -> Binding<QuestionAnswer?> {
        Binding(
            get: { review.answers[question.id] },
            set: { review.answers[question.id] = $0 }
        )
    }
}

private struct ProposedFoodRow: View {
    let food: ProposedFood
    let onEdit: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(food.name.isEmpty ? "Unnamed food" : food.name)
                if let preparation = food.preparation, !preparation.isEmpty {
                    Text(preparation)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text(amountText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("Edit", action: onEdit)
                .buttonStyle(.borderless)
                .accessibilityLabel("Edit \(food.name)")
        }
        .accessibilityElement(children: .combine)
    }

    private var amountText: String {
        guard let quantity = food.quantity, quantity > 0 else { return "Amount needed" }
        return "About \(Format.quantity(quantity)) \(food.unit)"
    }
}

#if DEBUG
#Preview("Check foods") {
    NavigationStack {
        PhotoConfirmView(
            photo: MealPhoto(id: UUID(), fileURL: URL(fileURLWithPath: "/nonexistent.jpg")),
            review: PhotoReview(result: DemoRecognitionService.sampleResult),
            onConfirm: { _ in }, onRetake: {}, onManual: {}, onCancel: {}
        )
    }
    .environment(SampleData.state())
}
#endif

/// Options for one question, always including "Not sure".
private struct QuestionOptions: View {
    let question: RecognitionQuestion
    let foods: [ProposedFood]
    @Binding var answer: QuestionAnswer?

    var body: some View {
        switch question.kind {
        case .oilOrSauce:
            option("None", .nothing)
            option("Add amount", .addAmount, detail: "Adds 1 tbsp of olive oil, which you can change on the next screen.")
            option("Not sure", .notSure, detail: "Nothing is added, and the estimate says so.")
        case .preparation(_, let options):
            ForEach(options, id: \.self) { choice in
                option(choice.label, .option(foodID: choice.foodID))
            }
            option("Not sure", .notSure, detail: "The most likely preparation is used, and the estimate says so.")
        }
    }

    private func option(_ title: String, _ value: QuestionAnswer, detail: String? = nil) -> some View {
        Button {
            answer = value
        } label: {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundStyle(.primary)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if answer == value {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(answer == value ? .isSelected : [])
    }
}
