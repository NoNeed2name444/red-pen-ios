import Foundation
import SwiftData

@Model
final class StudyFolder {
    var id: UUID
    var name: String
    var created: Date

    init(id: UUID = UUID(), name: String, created: Date = .now) {
        self.id = id
        self.name = name
        self.created = created
    }
}

struct LibraryBackup: Codable {
    private let version: Int
    let created: Date
    let folders: [Folder]
    let questions: [QuestionArchive]
    let materials: [MaterialArchive]
    let activity: ActivitySnapshot

    struct Folder: Codable {
        let id: UUID
        let name: String
        let created: Date

        init(_ folder: StudyFolder) {
            id = folder.id
            name = folder.name
            created = folder.created
        }

        func makeFolder() -> StudyFolder { StudyFolder(id: id, name: name, created: created) }
    }

    struct QuestionArchive: Codable {
        let id: UUID
        let title: String
        let created: Date
        let questions: [Question]
        let subject: String?
        let lectureNotes: String?
        let folder: UUID?

        init(_ record: QuestionSet, id: UUID) {
            self.id = id
            title = record.title
            created = record.created
            questions = record.questions
            subject = record.subject
            lectureNotes = record.lectureNotes
            folder = record.folderID
        }

        func makeRecord(in folders: Set<UUID>) -> QuestionSet {
            let record = QuestionSet(title: title, questions: questions)
            record.created = created
            record.subject = subject
            record.lectureNotes = lectureNotes
            record.libraryID = id
            record.folderID = folder.flatMap { folders.contains($0) ? $0 : nil }
            return record
        }
    }

    struct MaterialArchive: Codable {
        let set: MaterialSet
        let created: Date
        let folder: UUID?

        func makeRecord(in folders: Set<UUID>) throws -> SavedMaterial {
            let record = try SavedMaterial(set)
            record.created = created
            record.folderID = folder.flatMap { folders.contains($0) ? $0 : nil }
            return record
        }
    }

    init(folders: [Folder], questions: [QuestionArchive], materials: [MaterialArchive], activity: ActivitySnapshot) {
        version = 1
        created = .now
        self.folders = folders
        self.questions = questions
        self.materials = materials
        self.activity = activity
    }

    var setCount: Int { questions.count + materials.count }

    static var empty: Self { Self(folders: [], questions: [], materials: [], activity: ActivitySnapshot()) }

    @MainActor
    static func capture(in context: ModelContext, activity: ActivitySnapshot) throws -> Self {
        let questions = try context.fetch(FetchDescriptor<QuestionSet>(sortBy: [SortDescriptor(\.created)]))
        let materials = try context.fetch(FetchDescriptor<SavedMaterial>(sortBy: [SortDescriptor(\.created)]))
        let folders = try context.fetch(FetchDescriptor<StudyFolder>(sortBy: [SortDescriptor(\.created)]))
        let archivedMaterials = try materials.map { record in
            guard let set = record.material else { throw LibraryFileError.invalidSet }
            return MaterialArchive(set: set, created: record.created, folder: record.folderID)
        }
        let needsIdentity = questions.contains { $0.libraryID == nil }
        let archivedQuestions = questions.map { record in
            let id = record.libraryID ?? UUID()
            record.libraryID = id
            return QuestionArchive(record, id: id)
        }
        if needsIdentity {
            do { try context.save() }
            catch { context.rollback(); throw error }
        }
        return Self(folders: folders.map(Folder.init), questions: archivedQuestions, materials: archivedMaterials, activity: activity)
    }

    func validated() throws -> Self {
        guard version == 1 else { throw LibraryFileError.unsupportedBackup }
        guard Self.unique(folders.map(\.id)), Self.unique(questions.map(\.id)), Self.unique(materials.map { $0.set.id }),
              folders.allSatisfy({ !$0.name.trimmed.isEmpty }),
              questions.allSatisfy({ !$0.title.trimmed.isEmpty && Self.validQuestions($0.questions) }),
              materials.allSatisfy({ Self.validMaterial($0.set) }) else {
            throw LibraryFileError.invalidSet
        }
        return self
    }

    @MainActor
    @discardableResult
    func merge(into context: ModelContext, history: StudyHistory) throws -> Int {
        try store(in: context, history: history, replacing: false)
    }

    @MainActor
    func replace(into context: ModelContext, history: StudyHistory) throws {
        _ = try store(in: context, history: history, replacing: true)
    }

    @MainActor
    private func store(in context: ModelContext, history: StudyHistory, replacing: Bool) throws -> Int {
        _ = try validated()
        let existingFolders = try context.fetch(FetchDescriptor<StudyFolder>())
        let existingQuestions = try context.fetch(FetchDescriptor<QuestionSet>())
        let existingMaterials = try context.fetch(FetchDescriptor<SavedMaterial>())
        var knownFolders = replacing ? Set<UUID>() : Set(existingFolders.map(\.id))
        let knownQuestions = replacing ? Set<UUID>() : Set(existingQuestions.compactMap(\.libraryID))
        let knownMaterials = replacing ? Set<UUID>() : Set(existingMaterials.compactMap { $0.material?.id })
        var imported = 0
        do {
            if replacing {
                existingFolders.forEach { context.delete($0) }
                existingQuestions.forEach { context.delete($0) }
                existingMaterials.forEach { context.delete($0) }
            }
            for folder in folders where knownFolders.insert(folder.id).inserted {
                context.insert(folder.makeFolder())
            }
            for set in questions where !knownQuestions.contains(set.id) {
                context.insert(set.makeRecord(in: knownFolders))
                imported += 1
            }
            for set in materials where !knownMaterials.contains(set.set.id) {
                context.insert(try set.makeRecord(in: knownFolders))
                imported += 1
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        history.update { snapshot in snapshot = replacing ? activity : LibraryBackup.combined(snapshot, with: activity) }
        return imported
    }

    private static func combined(_ local: ActivitySnapshot, with imported: ActivitySnapshot) -> ActivitySnapshot {
        var result = local
        result.reviews.merge(imported.reviews) { existing, _ in existing }
        result.positions.merge(imported.positions) { existing, _ in existing }
        result.stations.merge(imported.stations) { existing, _ in existing }
        result.patients.merge(imported.patients) { existing, _ in existing }
        result.quizzes.merge(imported.quizzes) { existing, _ in existing }
        result.flags.formUnion(imported.flags)
        if let twins = imported.twins { result.mergeTwins(twins) }
        if let packs = imported.reasoningPacks {
            result.reasoningPacks = (result.reasoningPacks ?? [:]).merging(packs) { local, imported in
                local.updatedAt >= imported.updatedAt ? local : imported
            }
        }
        if let plays = imported.duelPlays {
            let byID = Dictionary(((result.duelPlays ?? []) + plays).map { ($0.id, $0) },
                                  uniquingKeysWith: { first, _ in first })
            result.duelPlays = byID.values.sorted { $0.date < $1.date }
        }
        if let seen = imported.seenTranscriptWarmUps {
            result.seenTranscriptWarmUps = (result.seenTranscriptWarmUps ?? []).union(seen)
        }
        result.rules.merge(imported.rules) { existing, _ in existing }
        var events = Dictionary(local.events.enumerated().map { (EventKey($0.element), $0.offset) },
                                uniquingKeysWith: { first, _ in first })
        for event in imported.events {
            let key = EventKey(event)
            if let index = events[key] {
                let updated = event.mistakeUpdatedAt ?? .distantPast
                if updated > (result.events[index].mistakeUpdatedAt ?? .distantPast) {
                    result.events[index].mistake = event.mistake
                    result.events[index].mistakeUpdatedAt = updated
                }
            } else {
                events[key] = result.events.count
                result.events.append(event)
            }
        }
        result.studyDays = Array(Set(local.studyDays).union(imported.studyDays)).sorted()
        if let verification = imported.verification {
            result.verification = (result.verification ?? [:]).merging(verification) { existing, _ in existing }
        }
        return result
    }

    private struct EventKey: Hashable {
        let question: UUID
        let date: Date
        let correct: Bool
        let subject: String
        let confidence: Confidence?

        init(_ event: AnswerEvent) {
            question = event.questionID
            date = event.date
            correct = event.correct
            subject = event.subject
            confidence = event.confidence
        }
    }

    static func validQuestions(_ questions: [Question]) -> Bool {
        !questions.isEmpty && unique(questions.map(\.id)) && questions.allSatisfy {
            !$0.stem.trimmed.isEmpty && $0.options.count >= 2 && !$0.options.contains(where: { $0.trimmed.isEmpty })
                && $0.options.indices.contains($0.key)
        }
    }

    static func validMaterial(_ set: MaterialSet) -> Bool {
        guard !set.title.trimmed.isEmpty, set.material.count > 0 else { return false }
        switch set.material {
        case .cards(let cards):
            return unique(cards.map(\.id)) && cards.allSatisfy {
                $0.picture.map { artwork in
                    !artwork.data.isEmpty && artwork.cover?.valid != false && artwork.otherCovers.allSatisfy(\.valid)
                } ?? true
            }
        case .osce(let stations):
            return unique(stations.map(\.id)) && stations.allSatisfy { !$0.steps.isEmpty }
        case .audio(let lines):
            return lines.contains { !$0.trimmed.isEmpty }
        case .cases(let cases):
            return unique(cases.map(\.id)) && cases.allSatisfy { patient in
                patient.differential.indices.contains(patient.correctDiagnosis)
                    && patient.nextSteps.indices.contains(patient.correctStep)
                    && (1...120).contains(patient.budget)
                    && unique(patient.actions.map(\.id))
                    && patient.actions.allSatisfy { (0...120).contains($0.minutes) }
                    && (patient.priority?.valid(actions: patient.actions.count, budget: patient.budget,
                                                 choices: patient.nextSteps.count, correctStep: patient.correctStep) ?? true)
            }
        }
    }

    private static func unique<T: Hashable>(_ elements: [T]) -> Bool { Set(elements).count == elements.count }
}
