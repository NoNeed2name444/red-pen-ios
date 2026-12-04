import Foundation

enum StudySetConversion {
    static func title(for set: SharedSet, target: StudyMode) -> String {
        set.title + " · " + target.title
    }

    static func canRearrange(_ set: SharedSet, target: StudyMode) -> Bool {
        if target == .cards {
            switch set.mode {
            case .questions: return set.questions?.contains(where: { card(from: $0) != nil }) == true
            case .osce:
                if case .osce(let stations) = set.material { return stations.contains { !$0.steps.isEmpty } }
                return false
            default: return false
            }
        }
        if target == .questions, case .cards = set.material { return true }
        return false
    }

    static func rearrange(_ set: SharedSet, target: StudyMode, choiceCount: Int = 4) -> SharedSet? {
        let name = title(for: set, target: target)
        if target == .cards {
            var cards = set.questions?.compactMap(card(from:)) ?? []
            if case .osce(let stations) = set.material { cards += stations.flatMap(orderCards(from:)) }
            guard !cards.isEmpty else { return nil }
            return SharedSet(mode: target, title: name, subject: set.subject, material: .cards(cards))
        }
        if target == .questions, case .cards(let cards) = set.material {
            let draft = DeckQuiz.build(from: cards, choiceCount: choiceCount)
            guard draft.questions.count >= 3 else { return nil }
            return SharedSet(mode: target, title: name, subject: set.subject, questions: draft.questions,
                             omitted: draft.skippedCount)
        }
        return nil
    }

    static func card(from question: Question) -> RecallCard? {
        guard question.options.indices.contains(question.key),
              !question.stem.trimmed.isEmpty, !question.options[question.key].trimmed.isEmpty else { return nil }
        let picture = question.image.map { CardPicture(data: $0, answerOnly: false, otherCovers: []) }
        return RecallCard(front: question.stem, back: question.options[question.key], why: question.explanation, picture: picture)
    }

    private static func orderCards(from station: SkillStation) -> [RecallCard] {
        let steps = station.steps.map(\.trimmed).filter { !$0.isEmpty }
        return steps.indices.map { index in
            let prompt = index == 0 ? "What is the first step?" : "What follows “\(steps[index - 1])”?"
            return RecallCard(front: "\(station.title). \(prompt)", back: steps[index],
                              why: "Step \(index + 1) of \(steps.count).")
        }
    }

    static func material(from set: SharedSet, notes: String?) -> String {
        if let notes, !notes.trimmed.isEmpty { return notes.trimmed }
        let parts: [String]
        if let questions = set.questions {
            parts = questions.compactMap { question in
                guard let card = card(from: question) else { return nil }
                return [card.front, "Answer: " + card.back, card.why].filter { !$0.isEmpty }.joined(separator: "\n")
            }
        } else if case .cards(let cards) = set.material {
            parts = cards.filter { $0.kind != .occlusion }.map { card in
                [card.front, "Answer: " + card.back, card.why].filter { !$0.isEmpty }.joined(separator: "\n")
            }
        } else if case .cases(let cases) = set.material {
            parts = cases.map { patient in
                let diagnosis = patient.differential.indices.contains(patient.correctDiagnosis) ? patient.differential[patient.correctDiagnosis] : ""
                let next = patient.nextSteps.indices.contains(patient.correctStep) ? patient.nextSteps[patient.correctStep] : ""
                return ([patient.title, patient.presentation, patient.observations, diagnosis, next, patient.teaching]
                        + patient.actions.map { $0.title + ": " + $0.result })
                    .filter { !$0.isEmpty }.joined(separator: "\n")
            }
        } else {
            parts = [set.material?.searchText ?? ""]
        }
        return parts.joined(separator: "\n\n").trimmed
    }
}
