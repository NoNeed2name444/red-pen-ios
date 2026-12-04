import Foundation

enum MistakeReason: String, Codable, CaseIterable, Identifiable {
    case didntKnow, misread, changedAnswer, outOfTime, lookalikes

    var id: Self { self }

    var title: String {
        switch self {
        case .didntKnow: "Didn’t know it"
        case .misread: "Misread the question"
        case .changedAnswer: "Changed my answer"
        case .outOfTime: "Ran out of time"
        case .lookalikes: "Mixed up similar answers"
        }
    }

    var symbol: String {
        switch self {
        case .didntKnow: "book.closed"
        case .misread: "eye"
        case .changedAnswer: "arrow.uturn.backward"
        case .outOfTime: "timer"
        case .lookalikes: "square.on.square"
        }
    }
}

extension ActivitySnapshot {
    var latestAnswers: [UUID: AnswerEvent] {
        Dictionary(events.map { ($0.questionID, $0) }, uniquingKeysWith: { left, right in
            left.date > right.date ? left : right
        })
    }

    mutating func setMistake(_ reason: MistakeReason?, for question: UUID, now: Date = .now) {
        guard let index = events.indices.filter({ events[$0].questionID == question }).max(by: { first, second in
            events[first].date == events[second].date ? first < second : events[first].date < events[second].date
        }), !events[index].correct else { return }
        events[index].mistake = reason
        events[index].mistakeUpdatedAt = now
    }
}

/// Uses compatible, single-answer cards and draws every choice from the same deck.
enum DeckQuiz {
    struct Draft {
        let questions: [Question]
        let skippedCount: Int
    }

    private struct Item {
        let stem: String
        let answer: String
        let explanation: String
        let tokens: Set<String>
        let numeric: Bool
    }

    private static let fillerWords: Set<String> = ["a", "an", "the", "of", "and", "or", "in", "to"]

    static func build(from cards: [RecallCard], choiceCount: Int = 4) -> Draft {
        var generator = SystemRandomNumberGenerator()
        guard (4...5).contains(choiceCount) else { return Draft(questions: [], skippedCount: cards.count) }
        let items = cards.compactMap(item(for:))
        var questions: [Question] = []
        for item in items {
            let stemWords = words(item.stem)
            guard !item.tokens.isSubset(of: stemWords) else { continue }
            let sameShape = items.filter { candidate in
                candidate.numeric == item.numeric && !similar(candidate.tokens, item.tokens) &&
                    !candidate.tokens.isSubset(of: stemWords)
            }
            let scores: [(position: Int, item: Item, score: Int)] = sameShape.enumerated().map { position, candidate in
                (position, candidate, candidate.tokens.intersection(stemWords).count)
            }
            let ranked = scores.sorted { left, right in
                left.score == right.score ? left.position < right.position : left.score > right.score
            }
            var wrong: [Item] = []
            for entry in ranked {
                guard wrong.allSatisfy({ !similar(entry.item.tokens, $0.tokens) }) else { continue }
                wrong.append(entry.item)
                if wrong.count == choiceCount - 1 { break }
            }
            guard wrong.count == choiceCount - 1 else { continue }
            let answer = item.answer
            let options = (wrong.map(\.answer) + [answer]).shuffled(using: &generator)
            guard let key = options.firstIndex(of: answer) else { continue }
            let question = Question(stem: item.stem, options: options, key: key, explanation: item.explanation)
            guard !AccuracyRules.hits(AccuracyItem(question, source: nil)).contains(where: \.isSevere) else { continue }
            questions.append(question)
        }
        return Draft(questions: questions, skippedCount: cards.count - questions.count)
    }

    private static func item(for card: RecallCard) -> Item? {
        guard card.picture == nil else { return nil }
        let stem = card.front.trimmed
        guard stem.split(whereSeparator: \.isWhitespace).count >= 3 else { return nil }
        let answer: String
        switch card.kind {
        case .question:
            guard stem.hasSuffix("?") else { return nil }
            answer = card.back.trimmed
        case .cloze:
            let parts = stem.components(separatedBy: "____")
            guard parts.count == 2, card.back.hasPrefix(parts[0]), card.back.hasSuffix(parts[1]),
                  card.back.count > parts[0].count + parts[1].count else { return nil }
            answer = String(card.back.dropFirst(parts[0].count).dropLast(parts[1].count)).trimmed
        case .occlusion: return nil
        }
        let tokens = words(answer)
        guard !tokens.isEmpty, answer.count <= 100,
              answer.split(whereSeparator: \.isWhitespace).count <= 12,
              !answer.contains(where: { $0.isNewline || "•;".contains($0) }),
              !answer.hasPrefix("- ") else { return nil }
        return Item(stem: stem, answer: answer, explanation: card.why, tokens: tokens, numeric: isValue(answer))
    }

    private static func words(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)).subtracting(fillerWords)
    }

    private static func similar(_ first: Set<String>, _ second: Set<String>) -> Bool {
        Double(first.intersection(second).count) / Double(min(first.count, second.count)) >= 0.8
    }

    private static func isValue(_ text: String) -> Bool {
        text.drop { $0.isWhitespace || "<>≤≥~≈−-+".contains($0) }.first?.isNumber == true
    }
}

enum StudyIssueReason: String, CaseIterable, Identifiable {
    case wrongAnswer, wrongExplanation, unclear, outdated, other

    var id: Self { self }
    var title: String {
        switch self {
        case .wrongAnswer: "Wrong answer"
        case .wrongExplanation: "Wrong explanation"
        case .unclear: "Typo or unclear wording"
        case .outdated: "Out of date"
        case .other: "Something else"
        }
    }
}

struct StudyIssue: Identifiable {
    let id = UUID()
    let itemID: UUID
    let label: String
    let preview: String

    init(question: Question) {
        itemID = question.id
        label = "Question"
        let choices = question.options.enumerated().map { "\(AccuracyItem.letter($0.offset)). \($0.element)" }
        let answer = question.options.indices.contains(question.key) ? question.options[question.key] : ""
        preview = ([question.stem] + choices + [answer.isEmpty ? "" : "Key: \(answer)", question.explanation])
            .filter { !$0.trimmed.isEmpty }.joined(separator: "\n")
    }

    init(card: RecallCard) {
        itemID = card.id
        label = "Card"
        preview = [card.front, "Answer: \(card.back)", card.why].filter { !$0.trimmed.isEmpty }.joined(separator: "\n")
    }

    func message(reason: StudyIssueReason, note: String, includeItem: Bool) -> String {
        let head = "\(label) issue – \(reason.title)\nItem \(itemID.uuidString)"
        let report = [head, note.trimmed].filter { !$0.isEmpty }.joined(separator: "\n")
        guard includeItem else { return report }
        let excerpt = "\n\n" + preview
        var available = max(0, 2000 - report.utf16.count)
        let used = excerpt.prefix { character in
            available -= String(character).utf16.count
            return available >= 0
        }
        return report + used
    }
}
