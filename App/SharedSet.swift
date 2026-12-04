import Foundation

struct SharedSet: Encodable {
    let mode: StudyMode
    let title: String
    let subject: String
    var material: Material?
    var questions: [Question]?
    var omitted = 0

    var count: Int { material?.count ?? questions?.count ?? 0 }

    private struct PortableQuiz: Encodable {
        struct Item: Encodable {
            let stem: String
            let options: [String]
            let correctIndex: Int
            let explanation: String
            let imageIndex: Int?
        }

        let name: String
        let kind = "mcq"
        let subject: String
        let questions: [Item]
        let images: [String]
    }

    func encode(to encoder: Encoder) throws {
        if let material {
            try MaterialSet(title: title, subject: subject, material: material).encode(to: encoder)
        } else {
            var images: [String] = []
            let items = (questions ?? []).map { question in
                let index = question.image.map { data in
                    images.append(data.base64EncodedString())
                    return images.count - 1
                }
                return PortableQuiz.Item(stem: question.stem, options: question.options, correctIndex: question.key,
                                         explanation: question.explanation, imageIndex: index)
            }
            try PortableQuiz(name: title, subject: subject, questions: items, images: images).encode(to: encoder)
        }
    }

    private struct Legacy: Decodable {
        let name: String
        let kind: String
        var subject: String?
        var questions: [LegacyQuestion]?
        var cards: [LegacyCard]?
        var bookMarkdown: String?
        var osceChecklists: [LegacyStation]?
        var narrateSegments: [LegacyLine]?
        var caseFiles: [LegacyCase]?
        var images: [String]?
    }

    private struct LegacyQuestion: Decodable {
        var id: UUID?
        let stem: String
        let options: [String]
        let correctIndex: Int
        var explanation: String?
        var imageIndex: Int?
    }

    private struct LegacyCard: Decodable {
        var id: UUID?
        let type: String
        var front: String?
        var bullets: [String]?
        var clozeText: String?
        var why: String?
        var imageIndex: Int?
        var pictureOnBack: Bool?
        var occlusion: CardPicture.Cover?
        var siblings: [CardPicture.Cover]?
    }
    private struct LegacyLine: Decodable { let text: String }
    private struct LegacyStation: Decodable { var id: UUID?; let title: String; let steps: [String] }

    private struct LegacyCase: Decodable {
        var id: UUID?
        struct Name: Decodable { let name: String }
        struct Step: Decodable {
            let label: String
            let finding: String
            var minutes: Int?
            var value: String?
            var redFlag: Bool?
            var mustNotMiss: Bool?
        }
        struct Move: Decodable { let options: [String]; let key: Int; let why: String? }
        struct Observation: Decodable { let sign: String; let value: Double; var second: Double? }
        let title: String
        var complaint: String?
        var clerking: [String: String]?
        var arrival: [Observation]?
        let diagnosis: Name
        let nextStep: Move
        var differentials: [Name]?
        var distractors: [String]?
        var steps: [Step]?
        var teaching: [String]?
        var budgetMinutes: Int?
        var verification: String?

        var patient: StudyPatient? {
            guard verification != "held", !diagnosis.name.trimmed.isEmpty,
                  nextStep.options.indices.contains(nextStep.key) else { return nil }
            var names: [String] = []
            for name in (differentials ?? []).map(\.name) + (distractors ?? []) + [diagnosis.name] {
                if !name.trimmed.isEmpty && !names.contains(name) { names.append(name) }
            }
            guard names.count > 1, let key = names.firstIndex(of: diagnosis.name) else { return nil }
            let history = ["presenting", "history", "past", "drugs", "social"].compactMap { clerking?[$0] }
            let observations = (arrival ?? []).map { observation in
                let value = observation.value.formatted(.number.precision(.fractionLength(0...2)))
                let second = observation.second.map { "/" + $0.formatted(.number.precision(.fractionLength(0...2))) } ?? ""
                return "\(observation.sign.uppercased()) \(value)\(second)"
            }
            let findings = (steps ?? []).map {
                StudyPatient.Finding(title: $0.label, result: $0.finding, minutes: min(120, max(0, $0.minutes ?? 2)),
                                     key: $0.value == "key", redFlag: $0.redFlag ?? false,
                                     mustNotMiss: $0.mustNotMiss ?? false, lowYield: $0.value == "low")
            }
            return StudyPatient(title: title, presentation: ([complaint ?? ""] + history).filter { !$0.trimmed.isEmpty }.joined(separator: "\n\n"),
                                observations: observations.joined(separator: " · "), actions: findings, differential: names,
                                correctDiagnosis: key, nextSteps: nextStep.options, correctStep: nextStep.key,
                                teaching: ([nextStep.why ?? ""] + (teaching ?? [])).filter { !$0.trimmed.isEmpty }.joined(separator: "\n\n"),
                                budget: min(120, max(1, budgetMinutes ?? 20)))
        }
    }

    static func decode(_ data: Data, retainingItemIDs: Bool = false) -> Self? {
        let decoder = JSONDecoder()
        if let set = try? decoder.decode(MaterialSet.self, from: data) {
            guard let material = copied(set.material) else { return nil }
            return SharedSet(mode: material.mode, title: set.title, subject: set.subject, material: material)
        }
        guard let set = try? decoder.decode(Legacy.self, from: data) else { return nil }
        if set.kind == "book", let notes = set.bookMarkdown, !notes.trimmed.isEmpty {
            return SharedSet(mode: .audio, title: set.name, subject: set.subject ?? "", material: .audio([notes]))
        }
        guard let mode = StudyMode(rawValue: set.kind) else { return nil }
        var imported = SharedSet(mode: mode, title: set.name, subject: set.subject ?? "")
        switch mode {
        case .questions:
            let items = set.questions ?? []
            imported.questions = items.compactMap { item in
                guard !item.stem.trimmed.isEmpty, item.options.count > 1,
                      item.options.indices.contains(item.correctIndex) else { return nil }
                let image = picture(item.imageIndex, in: set.images)
                guard item.imageIndex == nil || image != nil else { return nil }
                return Question(id: retainingItemIDs ? item.id ?? UUID() : UUID(), stem: item.stem, options: item.options, key: item.correctIndex, explanation: item.explanation ?? "", image: image)
            }
            imported.omitted = items.count - imported.count
        case .cards:
            let items = set.cards ?? []
            imported.material = .cards(items.compactMap { item in
                let id = retainingItemIDs ? item.id ?? UUID() : UUID()
                let cover = item.occlusion.flatMap { $0.valid ? $0 : nil }
                let adjacent = items.filter { $0.imageIndex == item.imageIndex }.compactMap(\.occlusion)
                let covers = ((item.siblings?.isEmpty == false ? item.siblings : nil) ?? adjacent)
                    .filter { $0.valid && $0 != cover }
                let art = picture(item.imageIndex, in: set.images).map {
                    CardPicture(data: $0, answerOnly: item.pictureOnBack ?? false, cover: cover, otherCovers: covers)
                }
                guard item.imageIndex == nil || art != nil else { return nil }
                if item.type == "occlusion", cover != nil, let art {
                    return RecallCard(id: id, front: item.front?.trimmed.isEmpty == false ? (item.front ?? "") : "What’s hidden here?",
                                      back: "Compare with the uncovered label.", why: item.why ?? "", picture: art, format: .occlusion)
                }
                if item.type == "qa", let front = item.front, let bullets = item.bullets, !bullets.isEmpty {
                    return RecallCard(id: id, front: front, back: bullets.joined(separator: "\n"), why: item.why ?? "", picture: art)
                }
                if item.type == "cloze", let sentence = item.clozeText, var card = RecallCard.cloze(sentence, why: item.why ?? "") {
                    card.id = id
                    card.picture = art
                    return card
                }
                return nil
            })
            imported.omitted = items.count - imported.count
        case .osce:
            imported.material = .osce((set.osceChecklists ?? []).filter { !$0.steps.isEmpty }.map {
                SkillStation(id: retainingItemIDs ? $0.id ?? UUID() : UUID(), title: $0.title, steps: $0.steps)
            })
        case .audio: imported.material = .audio((set.narrateSegments ?? []).map(\.text))
        case .cases:
            let items = set.caseFiles ?? []
            imported.material = .cases(items.compactMap { item in
                guard var patient = item.patient else { return nil }
                if retainingItemIDs, let id = item.id { patient.id = id }
                return patient
            })
            imported.omitted = items.count - imported.count
        }
        return imported
    }

    private static func picture(_ index: Int?, in images: [String]?) -> Data? {
        guard let index, let images, images.indices.contains(index) else { return nil }
        let raw = images[index]
        let payload = raw.hasPrefix("data:") ? raw.split(separator: ",", maxSplits: 1).last.map(String.init) ?? "" : raw
        return Data(base64Encoded: payload)
    }

    private static func copied(_ source: Material) -> Material? {
        switch source {
        case .cards(let items): return .cards(items.map { var item = $0; item.id = UUID(); return item })
        case .osce(let items): return .osce(items.map { var item = $0; item.id = UUID(); return item })
        case .audio: return source
        case .cases(let items):
            guard items.allSatisfy({ $0.differential.indices.contains($0.correctDiagnosis)
                && $0.nextSteps.indices.contains($0.correctStep) && $0.actions.allSatisfy { (0...120).contains($0.minutes) } }) else { return nil }
            return .cases(items.map { var item = $0; item.id = UUID(); return item })
        }
    }
}

enum LibraryFileError: LocalizedError {
    case invalidSet, unsupportedBackup, invalidFile, exportFailed
    var errorDescription: String? {
        switch self {
        case .invalidSet: "Some study items in this file are invalid."
        case .unsupportedBackup: "This backup needs a different version of Stethoscore."
        case .invalidFile: "Choose a Stethoscore backup, a shared set, or an Anki package."
        case .exportFailed: "Couldn’t write the export."
        }
    }
}
