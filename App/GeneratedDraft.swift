import Foundation

/// A draft contains only the provider’s suggested content. Local identifiers
/// are allocated when it is converted to library material.
struct GeneratedDraft: Decodable {
    private struct Item: Decodable {
        let stem: String
        let options: [String]
        let key: Int
        let explanation: String
    }
    private struct Card: Decodable {
        struct Region: Decodable {
            let x: Int, y: Int, w: Int, h: Int
            var cover: CardPicture.Cover {
                .init(x: Double(x) / 1000, y: Double(y) / 1000, w: Double(w) / 1000, h: Double(h) / 1000)
            }
        }
        let front: String
        let back: String
        let why: String
        let kind: String?
        let imageIndex: Int?
        let region: Region?
        let otherRegions: [Region]?
    }
    private struct Station: Decodable { let title: String; let steps: [String] }
    private struct Patient: Decodable {
        struct Action: Decodable {
            let title: String
            let result: String
            let minutes: Int
            let key: Bool
            let redFlag: Bool
            let mustNotMiss: Bool
            let lowYield: Bool
        }
        let title: String
        let presentation: String
        let observations: String
        let actions: [Action]
        let differential: [String]
        let correctDiagnosis: Int
        let nextSteps: [String]
        let correctStep: Int
        let teaching: String
        let budget: Int
        let priority: StudyPatient.Priority?
    }

    let title: String
    private let questions: [Item]?
    private let cards: [Card]?
    private let stations: [Station]?
    private let lines: [String]?
    private let patients: [Patient]?

    func prepare(for mode: StudyMode, questionLimit: Int = 3, images: [Data] = []) throws -> SharedSet {
        var set = SharedSet(mode: mode, title: title.trimmed, subject: "")
        switch mode {
        case .questions:
            if let questions, !questions.isEmpty, questions.count <= questionLimit, questions.allSatisfy({
                (4...5).contains($0.options.count) && $0.options.indices.contains($0.key)
            }) {
                set.questions = questions.map {
                    Question(stem: $0.stem, options: $0.options, key: $0.key, explanation: $0.explanation)
                }
            }
        case .cards:
            if let cards {
                let prepared = try cards.enumerated().map { position, card -> RecallCard in
                    switch card.kind {
                    case "occlusion":
                        guard let idx = card.imageIndex, images.indices.contains(idx),
                              let cover = card.region?.cover, cover.valid else {
                            throw StudyServiceError(message: "The draft contains an invalid image cover. Try again.")
                        }
                        let siblings = card.otherRegions?.map(\.cover) ?? cards.enumerated().compactMap { other, item in
                            other != position && item.imageIndex == idx ? item.region?.cover : nil
                        }
                        guard siblings.allSatisfy(\.valid) else {
                            throw StudyServiceError(message: "The draft contains an invalid image cover. Try again.")
                        }
                        return RecallCard(front: card.front, back: card.back, why: card.why,
                            picture: .init(data: images[idx], answerOnly: false, cover: cover, otherCovers: siblings),
                            format: .occlusion)
                    case "cloze":
                        return RecallCard(front: card.front, back: card.back, why: card.why, format: .cloze)
                    default:
                        return RecallCard(front: card.front, back: card.back, why: card.why, format: .question)
                    }
                }
                set.material = .cards(prepared)
            }
        case .osce:
            set.material = stations.map { .osce($0.filter { !$0.steps.isEmpty }.map { SkillStation(title: $0.title, steps: $0.steps) }) }
        case .audio:
            set.material = lines.map { .audio($0) }
        case .cases:
            if let patients, patients.allSatisfy({ patient in
                patient.differential.indices.contains(patient.correctDiagnosis) && patient.nextSteps.indices.contains(patient.correctStep)
                    && (10...30).contains(patient.budget) && patient.actions.allSatisfy { (1...8).contains($0.minutes) }
                    && (patient.priority?.valid(actions: patient.actions.count, budget: patient.budget,
                        choices: patient.nextSteps.count, correctStep: patient.correctStep) ?? true)
            }) {
                set.material = .cases(patients.map { patient in
                    StudyPatient(title: patient.title, presentation: patient.presentation, observations: patient.observations,
                                 actions: patient.actions.map {
                        .init(title: $0.title, result: $0.result, minutes: $0.minutes, key: $0.key,
                              redFlag: $0.redFlag, mustNotMiss: $0.mustNotMiss, lowYield: $0.lowYield)
                    }, differential: patient.differential, correctDiagnosis: patient.correctDiagnosis,
                                 nextSteps: patient.nextSteps, correctStep: patient.correctStep,
                                 teaching: patient.teaching, budget: patient.budget, priority: patient.priority)
                })
            }
        }
        guard !set.title.isEmpty, set.count > 0 else {
            throw StudyServiceError(message: "The draft was incomplete. Add source detail and try again.")
        }
        return set
    }
}
