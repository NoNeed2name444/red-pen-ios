import Foundation

/// Reads the manifest and supported study data in the original Red Pen ZIP format.
enum OriginalBackup {
    private struct Manifest: Decodable { let format: String; let version: Int; let createdAt: Date }
    private struct Schedule: Decodable {
        let due: Date
        let intervalMin: Double
        let suspended: Bool?
        let buriedUntil: Date?
        let ratedAt: Date?
        let introducedAt: Date?
        let stability: Double?
        let difficulty: Double?
        let lapses: Int?

        var review: CardReview {
            let memory = stability.flatMap { days in difficulty.map { FSRS.State(stability: days, difficulty: $0) } }
            return CardReview(due: due, minutes: intervalMin, suspended: suspended ?? false, buriedUntil: buriedUntil,
                              memory: memory, ratedAt: ratedAt, introducedAt: introducedAt, lapses: lapses)
        }
    }
    private struct Progress: Decodable {
        struct Event: Decodable { let questionId: UUID; let correct: Bool; let date: Date; let confidence: String? }
        struct Rule: Decodable { let text: String }
        struct Mistake: Decodable { let reason: String; let date: Date }
        struct Reading: Decodable { let position: Int }
        struct Station: Decodable { let checklistIndex: Int; let checklistTitle: String; let stepIndex: Int; let missed: [Int] }
        struct QuizState: Decodable {
            struct Answer: Decodable { let selected: Int?; let checked: Bool }
            let current: Int
            let questionIds: [UUID]
            let answers: [Answer]
        }
        let flagged: Set<UUID>?
        let mistakeReasons: [UUID: Mistake]?
        let answerLog: [Event]?
        let ruleSheet: [UUID: Rule]?
        let readingProgress: [UUID: Reading]?
        let osceProgress: [UUID: Station]?
        let quizProgress: [UUID: QuizState]?
    }

    static func read(_ data: Data) throws -> (LibraryBackup, [String: Data]) {
        let names: Set = ["manifest.json", "library.json", "reviews.json", "progress.json", "studylog.json"]
        let directory = Zip.directory(of: data)
        let parts = Zip.entries(in: data, where: names.contains)
        for name in names where directory.contains(where: { $0.name == name }) && parts[name] == nil {
            throw LibraryFileError.invalidFile
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let manifestData = parts["manifest.json"], let libraryData = parts["library.json"],
              let manifest = try? decoder.decode(Manifest.self, from: manifestData),
              manifest.format == "stethoscore-backup", manifest.version == 1,
              let document = try JSONSerialization.jsonObject(with: libraryData) as? [String: Any],
              let sets = document["library"] as? [[String: Any]]
        else { throw LibraryFileError.invalidFile }

        let folders = try (document["folders"] as? [[String: Any]] ?? []).map { raw in
            guard let id = uuid(raw["id"]), let name = raw["name"] as? String else { throw LibraryFileError.invalidSet }
            return LibraryBackup.Folder(StudyFolder(id: id, name: name, created: manifest.createdAt))
        }
        var quizzes: [LibraryBackup.QuestionArchive] = []
        var materials: [LibraryBackup.MaterialArchive] = []
        var subjects: [UUID: String] = [:]
        var knownCards: Set<UUID> = []
        var sources: [LegacyBackupAssets.Sources] = []
        var recordings: [LegacyBackupAssets.Audio] = []
        let dateParser = ISO8601DateFormatter()

        for raw in sets {
            if (raw["kind"] as? String) == "qa" { continue } // Retired before the original snapshot.
            guard let id = uuid(raw["id"]), let set = SharedSet.decode(try JSONSerialization.data(withJSONObject: raw), retainingItemIDs: true),
                  set.omitted == 0 else { throw LibraryFileError.invalidSet }
            let created = (raw["createdAt"] as? String).flatMap(dateParser.date(from:)) ?? manifest.createdAt
            let sourceDocs = raw["sources"] as? [[String: Any]] ?? []
            let titles = sourceDocs.compactMap { $0["name"] as? String }
            let notes = sourceDocs.flatMap { document in
                (document["pages"] as? [[String: Any]] ?? []).compactMap { page -> String? in
                    guard let text = page["text"] as? String else { return nil }
                    return [document["name"] as? String, (page["number"] as? Int).map { "p. \($0)" }, text]
                        .compactMap { $0 }.joined(separator: "\n")
                }
            }.joined(separator: "\n\n")
            let folder = uuid(raw["folderId"])
            let documents = sourceDocs.prefix(128).compactMap { item -> StudySourceDocument? in
                guard let bytes = try? JSONSerialization.data(withJSONObject: item) else { return nil }
                return (try? decoder.decode(LegacySourceReference.self, from: bytes))?.document
            }
            if let questions = set.questions, !questions.isEmpty {
                let record = QuestionSet(title: set.title, questions: questions)
                record.created = created
                record.subject = set.subject
                record.lectureNotes = notes.isEmpty ? nil : notes
                record.folderID = folder
                quizzes.append(.init(record, id: id))
                for question in questions { subjects[question.id] = set.subject }
                sources.append(.init(owner: id, files: documents))
            } else if let material = set.material, material.count > 0 {
                let record = MaterialSet(id: id, title: set.title, subject: set.subject, material: material,
                                         source: titles.isEmpty ? nil : titles.joined(separator: ", "),
                                         lectureNotes: notes.isEmpty ? nil : notes)
                materials.append(.init(set: record, created: created, folder: folder))
                if case .cards(let cards) = material { knownCards.formUnion(cards.map(\.id)) }
                sources.append(.init(owner: id, files: documents))
                if case .audio(let transcript) = material, (raw["kind"] as? String) == "narrate" {
                    let segments = (raw["narrateSegments"] as? [[String: Any]]) ?? []
                    let encoded = try JSONSerialization.data(withJSONObject: segments)
                    let lines = (try? decoder.decode([LegacyTranscriptLine].self, from: encoded)) ?? []
                    recordings.append(.init(owner: id, blocks: LegacyTranscriptLine.blocks(lines, transcript: transcript)))
                }
            }
        }

        var activity = ActivitySnapshot()
        if let bytes = parts["reviews.json"] {
            let schedules = try decoder.decode([UUID: Schedule].self, from: bytes)
            activity.reviews = schedules.filter { knownCards.contains($0.key) }.mapValues(\.review)
        }
        if let bytes = parts["studylog.json"] {
            let daily = try decoder.decode([String: Int].self, from: bytes)
            let parseDay = DateFormatter()
            parseDay.calendar = Calendar(identifier: .gregorian)
            parseDay.locale = Locale(identifier: "en_US_POSIX")
            parseDay.dateFormat = "yyyy-MM-dd"
            let remaining = daily.sorted { $0.key > $1.key }.prefix(3660)
            for (day, count) in remaining {
                if let noon = parseDay.date(from: day)?.addingTimeInterval(12 * 3600) {
                    activity.studyDays += (0..<min(500, max(0, count))).map { noon.addingTimeInterval(Double($0)) }
                }
            }
        }
        if let bytes = parts["progress.json"] {
            let progress = try decoder.decode(Progress.self, from: bytes)
            activity.flags = progress.flagged ?? []
            activity.rules = progress.ruleSheet?.mapValues(\.text) ?? [:]
            activity.positions = progress.readingProgress?.mapValues { max(0, $0.position) } ?? [:]
            activity.events = (progress.answerLog ?? []).map {
                AnswerEvent(questionID: $0.questionId, subject: subjects[$0.questionId] ?? "General", correct: $0.correct,
                            confidence: $0.confidence.flatMap { Confidence(rawValue: $0.capitalized) }, date: $0.date)
            }
            for (id, note) in progress.mistakeReasons ?? [:] {
                if let reason = MistakeReason(rawValue: note.reason) {
                    activity.setMistake(reason, for: id, now: note.date)
                }
            }
            for item in materials {
                guard let state = progress.osceProgress?[item.set.id], case .osce(let stations) = item.set.material,
                      stations.indices.contains(state.checklistIndex) else { continue }
                let station = stations[state.checklistIndex]
                if station.title == state.checklistTitle, station.steps.indices.contains(state.stepIndex) {
                    activity.stations[station.id] = StationProgress(step: state.stepIndex, restarts: state.missed.count)
                }
            }
            for item in quizzes {
                guard let state = progress.quizProgress?[item.id], let first = item.questions.first,
                      state.questionIds == item.questions.map(\.id), state.answers.indices.contains(state.current) else { continue }
                let resume = StudySession.Resume(ids: state.questionIds, position: state.current, selection: state.answers[state.current].selected,
                                                 checked: state.answers.prefix(while: \.checked).compactMap(\.selected))
                activity.quizzes[first.id] = StudySession(item.questions, resume: resume).resume
            }
        }
        let eventsByDay = Dictionary(grouping: activity.events) { Calendar.current.startOfDay(for: $0.date) }
        let days = Dictionary(grouping: activity.studyDays) { Calendar.current.startOfDay(for: $0) }
        activity.studyDays = days.flatMap { day, activity in
            activity.dropFirst(eventsByDay[day]?.count ?? 0)
        }.sorted()
        let library = try LibraryBackup(folders: folders, questions: quizzes, materials: materials, activity: activity).validated()
        var assets = try LegacyBackupAssets.read(data, sources: sources, recordings: recordings)
        let limits = Zip.Limits(entryBytes: 128 << 10, totalBytes: 128 << 10, ratio: 1_100)
        if let settings = Zip.entries(in: data, limits: limits, where: { $0 == "settings.plist" })["settings.plist"],
           let preferences = BackupStudyPreferences(original: settings) {
            assets[BackupStudyPreferences.path] = try JSONEncoder().encode(preferences)
        }
        return (library, assets)
    }

    private static func uuid(_ value: Any?) -> UUID? { (value as? String).flatMap(UUID.init(uuidString:)) }
}
