import Foundation

/// The "What's on your plate?" step: the recognizer's proposal, which the user corrects and
/// confirms. It holds no nutrition values; those are calculated only after confirmation.
struct PhotoReview: Hashable {
    var foods: [ProposedFood]
    var questions: [RecognitionQuestion]
    var answers: [UUID: QuestionAnswer] = [:]
    var uncertaintyNotes: [String]

    static let oilFoodID = "olive-oil"

    init(result: RecognitionResult) {
        foods = result.foods
        questions = result.questions
        uncertaintyNotes = result.uncertaintyNotes
    }

    /// Every food needs a name and an amount before the user can confirm.
    var canConfirm: Bool {
        !foods.isEmpty && foods.allSatisfy { food in
            !food.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && (food.quantity ?? 0) > 0
        }
    }

    /// Questions still relevant. A preparation question is retired, with its answer, once its
    /// food is removed or the user re-matches that food to something outside its options
    /// (for example "grilled or breaded chicken?" after correcting the food to salmon).
    var activeQuestions: [RecognitionQuestion] {
        questions.filter { question in
            guard case .preparation(let proposedFoodID, let options) = question.kind else { return true }
            guard let food = foods.first(where: { $0.id == proposedFoodID }) else { return false }
            guard let foodID = food.foodID else { return true }
            return options.contains { $0.foodID == foodID }
        }
    }

    mutating func remove(foodID: UUID) {
        foods.removeAll { $0.id == foodID }
    }

    /// Builds the editable meal draft from the confirmed foods and answers. Foods are matched to
    /// the food list by the recognizer's suggestion or an exact name match; anything else stays
    /// unresolved and named, never counted as zero.
    func makeDraft(day: Date, now: Date, database: FoodDatabase, calendar: Calendar) -> MealDraft {
        var draft = MealDraft(newOn: day, now: now, calendar: calendar)
        var assumptions: [String] = []
        var proposals = foods

        for question in activeQuestions {
            let answer = answers[question.id] ?? .notSure
            switch question.kind {
            case .oilOrSauce:
                switch answer {
                case .addAmount:
                    proposals.append(ProposedFood(
                        name: "Olive oil", preparation: nil, quantity: 1, unit: "tbsp", foodID: Self.oilFoodID
                    ))
                case .nothing, .option:
                    break
                case .notSure:
                    assumptions.append("Oil or sauce: not sure, so none is included. The real total may be higher.")
                }
            case .preparation(let proposedFoodID, _):
                guard let index = proposals.firstIndex(where: { $0.id == proposedFoodID }) else { continue }
                switch answer {
                case .option(let foodID):
                    if let food = database.food(id: foodID) {
                        proposals[index].foodID = food.id
                        proposals[index].name = food.name
                        proposals[index].preparation = food.preparation
                    }
                case .notSure, .nothing, .addAmount:
                    assumptions.append("\(proposals[index].name): preparation not confirmed, so the most likely one is used.")
                }
            }
        }

        draft.items = proposals.map { draftItem(for: $0, database: database) }
        draft.assumptions = uncertaintyNotes + assumptions
        return draft
    }

    private func draftItem(for proposal: ProposedFood, database: FoodDatabase) -> DraftItem {
        let match = database.food(id: proposal.foodID)
            ?? database.exactMatch(name: proposal.name, preparation: proposal.preparation)
        if let match {
            var item = DraftItem(food: match)
            item.quantity = proposal.quantity
            item.unit = proposal.unit
            item.isEstimate = true
            return item
        }
        var item = DraftItem(manualNamed: proposal.name.trimmingCharacters(in: .whitespacesAndNewlines))
        item.preparation = proposal.preparation
        item.quantity = proposal.quantity
        item.unit = proposal.unit
        item.isEstimate = true
        item.lookupFailed = true
        return item
    }
}
