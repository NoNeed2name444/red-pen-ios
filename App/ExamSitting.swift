import Foundation

struct ExamQuestion {
    let question: Question
    let subject: String
    var notes: String? = nil
}

struct ExamPaperItem: Codable, Hashable, Identifiable {
    let question: Question
    let subject: String
    /// Selection and strike-through use original indices, even after display order is shuffled.
    let optionOrder: [Int]

    var id: UUID { question.id }
    var stemPieces: [String] { StemPieces.split(question.stem) }
}

struct ExamPaper: Codable, Identifiable, Hashable {
    struct Section: Codable, Hashable {
        let title: String
        let items: [ExamPaperItem]
        let seconds: TimeInterval
    }

    let id: UUID
    let title: String
    let examName: String
    let intendedCount: Int
    let passMark: Double?
    let penalty: Double
    let sections: [Section]

    var items: [ExamPaperItem] { sections.flatMap(\.items) }
    var seconds: TimeInterval { sections.reduce(0) { $0 + $1.seconds } }

    static func assemble(spec: MockPaperSpec, pool: [ExamQuestion], exam: TargetExam?, minimum: Int) -> Self? {
        let byID = Dictionary(pool.map { ($0.question.id, $0) }, uniquingKeysWith: { first, _ in first })
        let unique = MockAssembler.dedupe(pool.map { MockCandidate(id: $0.question.id, subject: $0.subject) })
        guard unique.count >= minimum, spec.questionCount > 0 else { return nil }

        var rng = SystemRandomNumberGenerator()
        var selected: [MockCandidate]
        if let exam {
            let plan = ExamBlueprint.plan(primary: exam, secondary: nil)
            let domains = Set(plan.map(\.domain))
            let titled = unique.map { candidate in
                let entry = byID[candidate.id]
                let domain = ExamBlueprint.domain(of: candidate.subject, within: domains)
                    ?? entry.flatMap { ExamBlueprint.domain(of: $0.question.stem, within: domains) }
                return (candidate: candidate, domain: domain)
            }
            selected = ExamMock.select(titled, wanted: spec.questionCount, plan: plan, using: &rng)
        } else {
            selected = MockAssembler.spread(unique, take: min(spec.questionCount, unique.count), using: &rng)
        }
        selected.shuffle(using: &rng)
        var cursor = 0
        let sections = spec.sections.compactMap { section -> Section? in
            let count = min(section.questions, selected.count - cursor)
            guard count > 0 else { return nil }
            let part = selected[cursor..<(cursor + count)]
            cursor += count
            let items = part.compactMap { candidate in
                byID[candidate.id].map { entry in
                    ExamPaperItem(question: entry.question, subject: entry.subject,
                                  optionOrder: entry.question.options.indices.shuffled(using: &rng))
                }
            }
            let seconds = (Double(section.minutes * 60) * Double(count) / Double(max(1, section.questions))).rounded(.up)
            return Section(title: section.title, items: items, seconds: max(1, seconds))
        }
        guard !sections.isEmpty else { return nil }
        return Self(id: UUID(), title: spec.title, examName: exam?.name ?? "General revision",
                    intendedCount: spec.questionCount, passMark: exam?.passMark,
                    penalty: MockMarking.penalty(exam?.negativeMarking), sections: sections)
    }
}

struct ExamSitting: Equatable {
    struct Checkpoint: Codable, Equatable {
        let paperID: UUID
        var section = 0
        var position = 0
        var remaining: TimeInterval
        var onBreak = false
        var selected: [UUID: Int] = [:]
        var flagged: Set<UUID> = []
        var struck: [UUID: Set<Int>] = [:]
        var highlights: [UUID: Set<Int>] = [:]
        var spent: [UUID: TimeInterval] = [:]
        var finishedAt: Date?
    }

    let paper: ExamPaper
    var checkpoint: Checkpoint

    init(paper: ExamPaper) {
        self.paper = paper
        checkpoint = Checkpoint(paperID: paper.id, remaining: paper.sections.first?.seconds ?? 0)
    }

    private init(paper: ExamPaper, checkpoint: Checkpoint) {
        self.paper = paper
        self.checkpoint = checkpoint
    }

    static func restore(paper: ExamPaper, checkpoint: Checkpoint) -> Self? {
        guard checkpoint.paperID == paper.id,
              paper.sections.indices.contains(checkpoint.section),
              paper.sections[checkpoint.section].items.indices.contains(checkpoint.position),
              checkpoint.remaining.isFinite, checkpoint.remaining >= 0,
              checkpoint.remaining <= paper.sections[checkpoint.section].seconds
        else { return nil }
        let items = paper.items
        guard paper.sections.allSatisfy({ !$0.items.isEmpty && $0.seconds.isFinite && $0.seconds > 0 }),
              Set(items.map(\.id)).count == items.count,
              items.allSatisfy({ item in
                  item.question.options.indices.contains(item.question.key) &&
                      item.optionOrder.sorted() == Array(item.question.options.indices)
              }),
              paper.penalty.isFinite, (0...1).contains(paper.penalty),
              paper.passMark.map({ (0...1).contains($0) }) ?? true
        else { return nil }
        let options = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.question.options.indices) })
        guard checkpoint.selected.allSatisfy({ options[$0.key]?.contains($0.value) == true }),
              checkpoint.spent.values.allSatisfy({ $0.isFinite && $0 >= 0 })
        else { return nil }
        return Self(paper: paper, checkpoint: checkpoint)
    }

    var section: ExamPaper.Section { paper.sections[checkpoint.section] }
    var current: ExamPaperItem { section.items[checkpoint.position] }
    var finished: Bool { checkpoint.finishedAt != nil }
    var finalSection: Bool { checkpoint.section == paper.sections.count - 1 }
    var answeredInSection: Int { section.items.filter { checkpoint.selected[$0.id] != nil }.count }

    var result: MockResult {
        let marks = paper.items.map { item in
            let answer = checkpoint.selected[item.id]
            return MockMark(questionId: item.id, subject: item.subject, picked: answer,
                            correct: answer == item.question.key, flagged: checkpoint.flagged.contains(item.id),
                            seconds: checkpoint.spent[item.id, default: 0])
        }
        return MockResult(marks: marks, passMark: paper.passMark ?? 0, penalty: paper.penalty)
    }

    mutating func jump(to position: Int) {
        guard !finished, !checkpoint.onBreak, section.items.indices.contains(position) else { return }
        checkpoint.position = position
    }

    mutating func choose(_ option: Int) {
        guard !finished, !checkpoint.onBreak, current.question.options.indices.contains(option) else { return }
        let id = current.id
        checkpoint.struck[id]?.remove(option)
        checkpoint.selected[id] = checkpoint.selected[id] == option ? nil : option
    }

    mutating func toggleStrike(_ option: Int) {
        guard !finished, !checkpoint.onBreak, current.question.options.indices.contains(option) else { return }
        let id = current.id
        if checkpoint.struck[id, default: []].insert(option).inserted {
            if checkpoint.selected[id] == option { checkpoint.selected[id] = nil }
        } else {
            checkpoint.struck[id]?.remove(option)
        }
    }

    mutating func toggleHighlight(_ piece: Int) {
        guard !finished, !checkpoint.onBreak, current.stemPieces.indices.contains(piece) else { return }
        let id = current.id
        if !checkpoint.highlights[id, default: []].insert(piece).inserted { checkpoint.highlights[id]?.remove(piece) }
    }

    mutating func toggleFlag() {
        guard !finished, !checkpoint.onBreak else { return }
        let id = current.id
        if !checkpoint.flagged.insert(id).inserted { checkpoint.flagged.remove(id) }
    }

    mutating func elapse(_ seconds: TimeInterval, now: Date) {
        guard seconds > 0, !finished, !checkpoint.onBreak else { return }
        let spent = min(checkpoint.remaining, seconds)
        checkpoint.spent[current.id, default: 0] += spent
        checkpoint.remaining -= spent
        if checkpoint.remaining == 0 { closeSection(at: now) }
    }

    mutating func closeSection(at date: Date) {
        guard !finished else { return }
        if finalSection {
            checkpoint.finishedAt = date
        } else {
            checkpoint.section += 1
            checkpoint.position = 0
            checkpoint.remaining = section.seconds
            checkpoint.onBreak = true
        }
    }

    mutating func beginSection() {
        guard !finished else { return }
        checkpoint.onBreak = false
    }
}

/// The immutable paper is written once. Each atomic checkpoint is small enough to save on every answer and timer tick.
struct ExamSittingStore {
    let directory: URL

    init(directory: URL? = nil) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.directory = directory ?? support.appendingPathComponent("ExamSitting", isDirectory: true)
    }

    private var checkpointURL: URL { directory.appendingPathComponent("checkpoint.json") }
    private func paperURL(_ id: UUID) -> URL { directory.appendingPathComponent("\(id.uuidString).json") }

    func load() throws -> ExamSitting? {
        let data: Data
        do { data = try Data(contentsOf: checkpointURL) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
        let checkpoint = try JSONDecoder().decode(ExamSitting.Checkpoint.self, from: data)
        let paper = try JSONDecoder().decode(ExamPaper.self, from: Data(contentsOf: paperURL(checkpoint.paperID)))
        guard let sitting = ExamSitting.restore(paper: paper, checkpoint: checkpoint) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return sitting
    }

    func start(_ sitting: ExamSitting) throws {
        let previous = try load()?.paper.id
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = paperURL(sitting.paper.id)
        try JSONEncoder().encode(sitting.paper).write(to: url, options: .atomic)
        do { try write(sitting.checkpoint) }
        catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        if let previous, previous != sitting.paper.id { try? FileManager.default.removeItem(at: paperURL(previous)) }
    }

    func save(_ checkpoint: ExamSitting.Checkpoint, replacing prior: ExamSitting.Checkpoint) throws {
        let current = try JSONDecoder().decode(ExamSitting.Checkpoint.self, from: Data(contentsOf: checkpointURL))
        guard current == prior, checkpoint.paperID == prior.paperID else { throw CocoaError(.fileWriteUnknown) }
        try write(checkpoint)
    }

    private func write(_ checkpoint: ExamSitting.Checkpoint) throws {
        try JSONEncoder().encode(checkpoint).write(to: checkpointURL, options: .atomic)
    }
}
