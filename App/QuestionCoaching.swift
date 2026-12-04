import Foundation

struct ScheduledTwin: Codable, Identifiable, Hashable {
    let question: Question
    let parentID: UUID
    let subject: String
    private(set) var due: Date
    private(set) var updatedAt: Date
    private(set) var attempts = 0
    private(set) var completed = false

    var id: UUID { question.id }

    init(question: Question, parentID: UUID, subject: String, confidence: Confidence?,
         now: Date = .now, calendar: Calendar = .current) {
        self.question = question
        self.parentID = parentID
        self.subject = subject
        updatedAt = now
        let days = confidence == .sure ? 1 : confidence == .guess ? 3 : 2
        due = Self.reviewDate(after: now, days: days, calendar: calendar)
    }

    mutating func record(correct: Bool, now: Date, calendar: Calendar = .current) {
        guard !completed, due <= now else { return }
        attempts += 1
        updatedAt = now
        completed = correct || attempts >= 2
        if !completed { due = Self.reviewDate(after: now, days: 1, calendar: calendar) }
    }

    private static func reviewDate(after now: Date, days: Int, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: now))
            ?? now.addingTimeInterval(Double(days) * 86_400)
    }
}

extension ActivitySnapshot {
    func pendingTwin(for parent: UUID) -> ScheduledTwin? {
        twins?.first { $0.parentID == parent && !$0.completed }
    }

    mutating func schedule(_ twin: ScheduledTwin) -> Bool {
        guard pendingTwin(for: twin.parentID) == nil else { return false }
        twins = (twins ?? []) + [twin]
        return true
    }

    mutating func answerTwin(_ id: UUID, correct: Bool, at date: Date) {
        guard let index = twins?.firstIndex(where: { $0.id == id }) else { return }
        twins?[index].record(correct: correct, now: date)
    }

    func dueTwins(at date: Date) -> [ScheduledTwin] {
        (twins ?? []).filter { !$0.completed && $0.due <= date }.sorted { $0.due < $1.due }
    }

    mutating func mergeTwins(_ imported: [ScheduledTwin]) {
        let byID = Dictionary(((twins ?? []) + imported).map { ($0.id, $0) }, uniquingKeysWith: { first, later in
            first.updatedAt >= later.updatedAt ? first : later
        })
        // Separate offline devices may have made a twin for the same miss.
        let ordered = byID.values.sorted {
            $0.updatedAt == $1.updatedAt ? $0.id.uuidString < $1.id.uuidString : $0.updatedAt > $1.updatedAt
        }
        var pendingParents = Set<UUID>()
        twins = ordered.filter { $0.completed || pendingParents.insert($0.parentID).inserted }
    }
}

enum CoachingHint {
    static let fallback = "Pick the most specific clue in the question. Eliminate any choice that can’t account for it."

    private static let commonTerms = Set("""
        acute chronic disease syndrome with without from into that this which the and primary secondary left right
        type deficiency infection failure test level levels blood oral intravenous dose start give refer urgent normal
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    private static func words(_ source: String) -> [String] {
        source.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    static func accepted(_ hint: String, for question: Question) -> String? {
        let hint = hint.trimmed
        guard (12...400).contains(hint.count), question.options.indices.contains(question.key) else { return nil }
        let answer = words(question.options[question.key])
        guard !answer.isEmpty else { return nil }
        let hintWords = words(hint)
        let hintLine = " " + hintWords.joined(separator: " ") + " "
        let answerLine = " " + answer.joined(separator: " ") + " "
        guard !hintLine.contains(answerLine),
              hint.range(of: #"\b(?:option|choice|answer|letter)\s*[:(]?\s*[A-J]\b"#,
                         options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        let known = Set(words(question.stem) + question.options.enumerated().filter { $0.offset != question.key }
            .flatMap { words($0.element) })
        for term in answer where term.count > 3 && !commonTerms.contains(term) && !known.contains(term) {
            if hintWords.contains(term) { return nil }
            if term.count >= 7, hintWords.contains(where: { $0.hasPrefix(term.prefix(7)) }) { return nil }
        }
        return hint
    }
}
