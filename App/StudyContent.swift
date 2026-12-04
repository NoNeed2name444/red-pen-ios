import Foundation

enum StudyMode: String, Codable, CaseIterable, Identifiable {
    case questions = "mcq", cards = "anki", cases, osce, audio = "narrate"
    var id: Self { self }

    var title: String {
        switch self {
        case .questions: "Questions"
        case .cards: "Cards"
        case .cases: "Cases"
        case .osce: "OSCE"
        case .audio: "Audio"
        }
    }

    var symbol: String {
        switch self {
        case .questions: "checklist"
        case .cards: "rectangle.on.rectangle"
        case .cases: "person.text.rectangle"
        case .osce: "list.clipboard"
        case .audio: "waveform"
        }
    }

    var item: String {
        switch self {
        case .questions: "question"
        case .cards: "card"
        case .cases: "patient"
        case .osce: "station"
        case .audio: "line"
        }
    }
}

enum CardFormat: String, Codable, CaseIterable, Identifiable {
    case question = "Q&A", cloze = "Cloze", occlusion = "Image occlusion"
    var id: Self { self }
}

struct RecallCard: Codable, Identifiable, Hashable {
    var id = UUID()
    let front: String
    let back: String
    var why = ""
    var picture: CardPicture?
    var format: CardFormat?

    var kind: CardFormat { format ?? (picture?.cover != nil ? .occlusion : .question) }

    static func cloze(_ sentence: String, why: String = "") -> Self? {
        let source = sentence.trimmed
        let raw = source as NSString
        guard let regex = try? NSRegularExpression(pattern: #"\{\{([^{}]+)\}\}"#) else { return nil }
        let matches = regex.matches(in: source, range: NSRange(location: 0, length: raw.length))
        guard !matches.isEmpty else { return nil }
        let front = NSMutableString(string: source)
        let back = NSMutableString(string: source)
        for match in matches.reversed() {
            let body = raw.substring(with: match.range(at: 1))
                .replacingOccurrences(of: #"^c\d+::"#, with: "", options: .regularExpression)
            let answer = body.components(separatedBy: "::")[0].trimmed
            guard !answer.isEmpty else { return nil }
            front.replaceCharacters(in: match.range, with: "____")
            back.replaceCharacters(in: match.range, with: answer)
        }
        guard !back.contains("{{"), !back.contains("}}") else { return nil }
        return Self(front: front as String, back: back as String, why: why, format: .cloze)
    }

    static func occlusions(image: Data, covers: [CardPicture.Cover]) -> [Self] {
        guard !image.isEmpty else { return [] }
        let regions = covers.filter(\.valid)
        return regions.enumerated().map { index, region in
            let otherRegions = regions.enumerated().filter { $0.offset != index }.map(\.element)
            return Self(front: "What’s hidden here?", back: "Compare with the uncovered label.",
                        picture: CardPicture(data: image, answerOnly: false, cover: region, otherCovers: otherRegions),
                        format: .occlusion)
        }
    }
}

struct CardPicture: Codable, Hashable {
    var data: Data
    var answerOnly: Bool
    var cover: Cover?
    var otherCovers: [Cover]

    struct Cover: Codable, Hashable {
        var x: Double
        var y: Double
        var w: Double
        var h: Double

        var valid: Bool {
            [x, y, w, h].allSatisfy { (0...1).contains($0) } && w > 0 && h > 0 && x + w <= 1.0001 && y + h <= 1.0001
        }
    }
}

struct SkillStation: Codable, Identifiable {
    var id = UUID()
    let title: String
    let steps: [String]
}

struct StudyPatient: Codable, Identifiable {
    var id = UUID()
    let title: String
    let presentation: String
    let observations: String
    let actions: [Finding]
    let differential: [String]
    let correctDiagnosis: Int
    let nextSteps: [String]
    let correctStep: Int
    let teaching: String
    var budget = 15
    var priority: Priority? = nil

    struct Priority: Codable {
        let firstAction: Int
        let deadline: Int
        let fatalSteps: [Int]
        let rationale: String

        func valid(actions: Int, budget: Int, choices: Int, correctStep: Int) -> Bool {
            (0..<actions).contains(firstAction) && (0...budget).contains(deadline) && !rationale.trimmed.isEmpty &&
                (deadline > 0 || fatalSteps.isEmpty) && fatalSteps.allSatisfy { (0..<choices).contains($0) && $0 != correctStep }
        }
    }

    struct Finding: Codable, Identifiable {
        var id = UUID()
        let title: String
        let result: String
        let minutes: Int
        var key = false
        var redFlag = false
        var mustNotMiss = false
        var lowYield = false
    }

    func marks(_ attempt: PatientAttempt) -> [(String, Int, Int)] {
        let found = actions.filter { attempt.findings.contains($0.id) }
        func share(_ items: [Finding], _ cap: Int) -> Int {
            guard !items.isEmpty else { return cap }
            return Int((Double(items.filter { attempt.findings.contains($0.id) }.count * cap) / Double(items.count)).rounded())
        }
        let time = found.reduce(0) { $0 + $1.minutes }
        let lowYield = found.filter(\.lowYield).count
        let rankedFirst = priority.flatMap { actions[safe: $0.firstAction]?.id }
        let priorityPoints = rankedFirst.map { action in attempt.actionOrder?.first == action ? 10 : 0 }
        let priorityMarks = priorityPoints.map { [("Prioritization", $0, 10)] } ?? []
        return [
            ("Diagnosis", attempt.ranked.first == correctDiagnosis ? 30 : 0, 30),
            ("Next step", attempt.next == correctStep ? 20 : 0, 20),
            ("Key findings", share(actions.filter(\.key), 25), 25),
            ("Red flags", share(actions.filter(\.redFlag), 15), 15),
            ("Overall time budget", max(0, 10 - 2 * max(0, lowYield - 1) - (time > budget ? 5 : 0)), 10)
        ] + priorityMarks
    }

    func total(_ attempt: PatientAttempt) -> Int {
        let rubric = marks(attempt)
        let sum = Int((100 * Double(rubric.reduce(0) { $0 + $1.1 }) / Double(rubric.reduce(0) { $0 + $1.2 })).rounded())
        if attempt.outcome == .fatalDelay || attempt.outcome == .fatalDecision { return min(40, sum) }
        return actions.contains { $0.mustNotMiss && !attempt.findings.contains($0.id) } ? min(60, sum) : sum
    }

    func minutesUsed(_ attempt: PatientAttempt) -> Int {
        actions.filter { attempt.findings.contains($0.id) }.reduce(0) { $0 + $1.minutes }
    }

    func perform(_ action: Finding, in attempt: inout PatientAttempt) {
        guard !attempt.finished, attempt.findings.insert(action.id).inserted else { return }
        attempt.actionOrder = (attempt.actionOrder ?? []) + [action.id]
        if missedDeadline(attempt) {
            attempt.outcome = .fatalDelay
            attempt.finished = true
        }
    }

    func finish(_ attempt: inout PatientAttempt) {
        guard !attempt.finished, let next = attempt.next else { return }
        if let priority, priority.fatalSteps.contains(next) { attempt.outcome = .fatalDecision }
        else if missedDeadline(attempt) { attempt.outcome = .fatalDelay }
        else if next != correctStep || attempt.ranked.first != correctDiagnosis ||
            (priority.flatMap { actions[safe: $0.firstAction]?.id }.map { $0 != attempt.actionOrder?.first } ?? false) {
            attempt.outcome = .needsReview
        } else { attempt.outcome = .managed }
        attempt.finished = true
    }

    private func missedDeadline(_ attempt: PatientAttempt) -> Bool {
        guard let priority, priority.deadline > 0, let critical = actions[safe: priority.firstAction] else { return false }
        if attempt.findings.contains(critical.id), let order = attempt.actionOrder,
           let performed = order.firstIndex(of: critical.id) {
            let completed = Set(order.prefix(through: performed))
            return actions.filter { completed.contains($0.id) }.reduce(0) { $0 + $1.minutes } > priority.deadline
        }
        return minutesUsed(attempt) >= priority.deadline
    }
}

struct PatientAttempt: Codable {
    enum Outcome: String, Codable { case managed, needsReview, fatalDelay, fatalDecision }
    var findings: Set<UUID> = []
    var ranked: [Int] = []
    var next: Int?
    var finished = false
    var actionOrder: [UUID]?
    var outcome: Outcome?
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

enum Material: Codable {
    case cards([RecallCard]), cases([StudyPatient]), osce([SkillStation]), audio([String])

    private enum CodingKeys: String, CodingKey { case cards, cases, osce, audio }
    private enum AssociatedValue: String, CodingKey { case _0 }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        if fields.allKeys.isEmpty, let retired = try? RetiredReading(from: decoder) {
            self = .audio(retired.book._0.map { "\($0.title)\n\n\($0.text)" })
            return
        }
        guard fields.allKeys.count == 1, let kind = fields.allKeys.first else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown study material."))
        }
        let contents = try fields.nestedContainer(keyedBy: AssociatedValue.self, forKey: kind)
        switch kind {
        case .cards: self = .cards(try contents.decode([RecallCard].self, forKey: ._0))
        case .cases: self = .cases(try contents.decode([StudyPatient].self, forKey: ._0))
        case .osce: self = .osce(try contents.decode([SkillStation].self, forKey: ._0))
        case .audio: self = .audio(try contents.decode([String].self, forKey: ._0))
        }
    }

    // Keep saved reading notes accessible after retiring the reading mode.
    private struct RetiredReading: Decodable {
        struct Page: Decodable { let title: String; let text: String }
        struct Payload: Decodable { let _0: [Page] }
        let book: Payload
    }

    var mode: StudyMode {
        switch self {
        case .cards: .cards
        case .cases: .cases
        case .osce: .osce
        case .audio: .audio
        }
    }

    var count: Int {
        switch self {
        case .cards(let items): items.count
        case .cases(let items): items.count
        case .osce(let items): items.count
        case .audio(let items): items.count
        }
    }

    var searchText: String {
        switch self {
        case .cards(let items): items.map { "\($0.front) \($0.back)" }.joined(separator: "\n")
        case .cases(let items): items.map { "\($0.title) \($0.presentation)" }.joined(separator: "\n")
        case .osce(let items): items.map { $0.title + "\n" + $0.steps.joined(separator: "\n") }.joined(separator: "\n")
        case .audio(let items): items.joined(separator: "\n")
        }
    }

    static func typed(_ input: String, mode: StudyMode, title: String) -> Self? {
        let lines = input.components(separatedBy: .newlines).map(\.trimmed).filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }
        switch mode {
        case .cards:
            let cards: [RecallCard] = lines.compactMap { line in
                guard let divider = line.range(of: "|") else { return nil }
                let front = String(line[..<divider.lowerBound]).trimmed
                let back = String(line[divider.upperBound...]).trimmed
                guard !front.isEmpty, !back.isEmpty else { return nil }
                return RecallCard(front: front, back: back)
            }
            return cards.count == lines.count ? .cards(cards) : nil
        case .osce: return .osce([SkillStation(title: title, steps: lines)])
        case .audio: return .audio(lines)
        case .cases, .questions: return nil
        }
    }
}

struct MaterialSet: Codable, Identifiable {
    var id = UUID()
    let title: String
    let subject: String
    let material: Material
    var source: String?
    var lectureNotes: String?
}

enum RecallRating: String, CaseIterable {
    case again = "Again", hard = "Hard", good = "Good", easy = "Easy"

    func minutes(prior: Double, due: Date? = nil, now: Date, exam: Date?) -> Double {
        let day = 1440.0
        let remaining = due.map { $0.timeIntervalSince(now) / 60 } ?? 0
        let earned: Double
        if self != .again, remaining > 0, prior >= day {
            let floor = self == .hard ? prior * 0.6 : prior
            earned = max(floor, interval(from: max(0, prior - remaining)))
        } else {
            earned = interval(from: prior)
        }
        return Self.examCapped(earned, now: now, exam: exam)
    }

    static func examCapped(_ minutes: Double, now: Date, exam: Date?) -> Double {
        let day = 1440.0
        let capped = min(minutes, 36500 * day)
        guard capped >= day, let exam else { return capped }
        let untilExam = exam.timeIntervalSince(now) / 60
        guard untilExam > 0, capped > untilExam - day else { return capped }
        return max(10, min(capped, untilExam - min(day * 2, untilExam / 2)))
    }

    private func interval(from prior: Double) -> Double {
        let day = 1440.0
        switch self {
        case .again: return 1
        case .hard: return max(5, prior * 1.2)
        case .good: return (10..<day).contains(prior) ? day : max(10, prior * 2.5)
        case .easy: return max(4 * day, prior * 4)
        }
    }

    func label(prior: Double, due: Date? = nil, now: Date, exam: Date?) -> String {
        let minutes = minutes(prior: prior, due: due, now: now, exam: exam)
        return Self.intervalLabel(minutes)
    }

    static func intervalLabel(_ minutes: Double) -> String {
        if minutes < 60 { return "\(Int(minutes.rounded())) min" }
        if minutes < 1440 { return "\(Int((minutes / 60).rounded())) hr" }
        return "\(Int((minutes / 1440).rounded())) days"
    }
}

struct CardReview: Codable, Equatable {
    var due: Date
    var minutes: Double = 0
    var suspended = false
    var buriedUntil: Date?
    var memory: FSRS.State?
    var ratedAt: Date?
    var introducedAt: Date?
    var lapses: Int?


    func available(at date: Date) -> Bool {
        !suspended && (buriedUntil ?? .distantPast) <= date
    }
}

enum Confidence: String, Codable, CaseIterable {
    case sure = "Sure", maybe = "Maybe", guess = "Guess"
}

struct AnswerEvent: Codable {
    let questionID: UUID
    let subject: String
    let correct: Bool
    let confidence: Confidence?
    var date = Date()
    var mistake: MistakeReason?
    var mistakeUpdatedAt: Date?
}

struct StationProgress: Codable {
    var step = 0
    var restarts = 0
}

struct SubjectProgress: Identifiable {
    let id: String
    let answered: Int
    let right: Int
    var accuracy: Double { Double(right) / Double(max(1, answered)) }
}

struct ActivitySnapshot: Codable {
    var reviews: [UUID: CardReview] = [:]
    var positions: [UUID: Int] = [:]
    var stations: [UUID: StationProgress] = [:]
    var patients: [UUID: PatientAttempt] = [:]
    var quizzes: [UUID: StudySession.Resume] = [:]
    var events: [AnswerEvent] = []
    var flags: Set<UUID> = []
    var rules: [UUID: String] = [:]
    var studyDays: [Date] = []
    var verification: [String: SavedVerification]?
    var seenTranscriptWarmUps: Set<UUID>?
    var reasoningPacks: [UUID: ReasoningPack]?
    var duelPlays: [DuelPlay]?
    var twins: [ScheduledTwin]?

    var subjects: [SubjectProgress] {
        Dictionary(grouping: events, by: \.subject).map { name, answers in
            SubjectProgress(id: name, answered: answers.count, right: answers.filter(\.correct).count)
        }.sorted { a, b in
            a.accuracy == b.accuracy ? a.id < b.id : a.accuracy < b.accuracy
        }
    }

    var weakSubject: String? {
        subjects.first { $0.answered >= 5 && $0.accuracy < 0.75 }?.id
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
