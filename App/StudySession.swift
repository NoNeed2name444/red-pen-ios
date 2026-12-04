import Foundation

struct Question: Codable, Identifiable, Hashable {
    var id = UUID()
    let stem: String
    let options: [String]
    let key: Int
    let explanation: String
    var image: Data?
}

struct StudySession {
    let questions: [Question]
    private let repeatsMisses: Bool
    private(set) var position = 0
    private(set) var selection: Int?
    private(set) var checked: [Int] = []
    private var pending: [Int] = []
    private var secondAnswer: Int?

    private var activeRepeat: Int? {
        guard let index = pending.first, min(index + 4, questions.count) <= position else { return nil }
        return index
    }

    var isSecondTry: Bool { activeRepeat != nil }
    var current: Question? {
        let index = activeRepeat ?? position
        return questions.indices.contains(index) ? questions[index] : nil
    }
    var revealed: Bool { isSecondTry ? secondAnswer != nil : checked.count > position }
    var misses: [Question] {
        zip(questions, checked).compactMap { question, answer in question.key == answer ? nil : question }
    }
    var score: Int { checked.count - misses.count }

    var optionOrder: [Int] {
        guard let current else { return [] }
        let indices = Array(current.options.indices)
        guard isSecondTry, indices.count > 1 else { return indices }
        return Array(indices.dropFirst()) + [indices[0]]
    }

    var hasMoreAfterAnswer: Bool {
        if isSecondTry { return position < questions.count || pending.count > 1 }
        return position + 1 < questions.count || !pending.isEmpty
    }

    init(_ questions: [Question], repeatsMisses: Bool = false) {
        self.questions = questions
        self.repeatsMisses = repeatsMisses
    }

    mutating func choose(_ index: Int) {
        guard !revealed, current?.options.indices.contains(index) == true else { return }
        selection = index
    }

    mutating func check() {
        guard let current, let selection, !revealed else { return }
        if isSecondTry { secondAnswer = selection }
        else {
            checked.append(selection)
            if repeatsMisses, selection != current.key { pending.append(position) }
        }
    }

    mutating func advance() {
        guard revealed else { return }
        if isSecondTry {
            pending.removeFirst()
            secondAnswer = nil
        } else { position += 1 }
        selection = nil
    }
}

extension StudySession {
    struct Resume: Codable {
        let ids: [UUID]
        let position: Int
        let selection: Int?
        let checked: [Int]
        var confidence: Confidence?
        var pending: [Int]?
        var secondAnswer: Int?
    }

    var resume: Resume {
        Resume(ids: questions.map(\.id), position: position, selection: selection, checked: checked,
               pending: pending.isEmpty ? nil : pending, secondAnswer: secondAnswer)
    }

    init(_ questions: [Question], resume: Resume?, repeatsMisses: Bool = false) {
        self.init(questions, repeatsMisses: repeatsMisses)
        guard let resume, resume.ids == questions.map(\.id),
              (0...questions.count).contains(resume.position),
              (resume.position...min(resume.position + 1, questions.count)).contains(resume.checked.count),
              zip(questions, resume.checked).allSatisfy({ $0.0.options.indices.contains($0.1) }) else { return }
        let queue = repeatsMisses ? resume.pending ?? [] : []
        guard queue == Array(Set(queue)).sorted(), queue.allSatisfy({ index in
            resume.checked.indices.contains(index) && resume.checked[index] != questions[index].key
        }) else { return }
        let repeatIndex = queue.first.flatMap { min($0 + 4, questions.count) <= resume.position ? $0 : nil }
        let slot = repeatIndex ?? resume.position
        guard questions.indices.contains(slot),
              resume.selection.map({ questions[slot].options.indices.contains($0) }) ?? true,
              resume.secondAnswer == nil || (repeatIndex != nil && resume.secondAnswer == resume.selection),
              repeatIndex == nil || resume.checked.count == resume.position else { return }
        position = resume.position
        selection = resume.selection
        checked = resume.checked
        pending = queue
        secondAnswer = resume.secondAnswer
    }
}

/// Grounded warm-up questions for a transcript. The full line is the explanation,
/// and every choice is a term that occurs in the supplied material.
enum TranscriptWarmUp {
    private static let terms = #/\b[\p{L}]{5,}(?:-[\p{L}]+)*\b/#
    private static let commonWords = Set("""
        about above after again against allowed along already although always among another because before being
        below between called common could different during either enough every example first follows found further
        given going however important include includes instead itself known later might often other others patient
        patients people rather really second should since still study their there these those though through under
        until useful usually where whether which while within without would
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    static func questions(from lines: [String], seed id: UUID) -> [Question] {
        let sentences = lines.flatMap { line in
            line.replacingOccurrences(of: #"([.!?])[^\S\r\n]+(?=\p{Lu})"#, with: "$1\n", options: .regularExpression)
                .split(whereSeparator: \.isNewline)
        }.map { String($0).trimmed }.filter {
            let length = $0.split(whereSeparator: \.isWhitespace).count
            return (8...40).contains(length)
        }
        let words = sentences.map { sentence in
            sentence.matches(of: terms).map { String($0.output).lowercased() }
        }
        let frequencies = words.reduce(into: [String: Int]()) { frequencies, words in
            for term in Set(words) where !commonWords.contains(term) && !term.hasSuffix("ing") && !term.hasSuffix("ed") {
                frequencies[term, default: 0] += 1
            }
        }
        let pool = frequencies.keys.filter { frequencies[$0, default: 0] >= 2 }
        guard pool.count >= 5 else { return [] }

        let limit = 5
        var used = Set<String>()
        var questions: [Question] = []
        let stride = max(1, (sentences.count + limit - 1) / limit)
        let seed = id.uuidString.utf8.reduce(UInt64(14_695_981_039_346_656_037)) {
            ($0 ^ UInt64($1)) &* 1_099_511_628_211
        }
        for start in Swift.stride(from: 0, to: sentences.count, by: stride) {
            for index in start..<min(start + stride, sentences.count) {
                let inSentence = Set(words[index])
                let distractors = pool.filter { !inSentence.contains($0) }
                guard distractors.count >= 4 else { continue }
                let first = words[index].first
                let candidates = inSentence.compactMap { term -> (term: String, score: Int)? in
                    guard let count = frequencies[term], count >= 2, !used.contains(term) else { return nil }
                    return (term, count * 10 + term.count - (term == first ? 15 : 0))
                }
                guard let key = candidates.max(by: { a, b in
                    a.score == b.score ? a.term > b.term : a.score < b.score
                })?.term else { continue }
                let original = sentences[index]
                var stem = original
                for match in original.matches(of: terms).reversed() where match.output.lowercased() == key {
                    stem.replaceSubrange(match.range, with: "_____")
                }
                let ranked = distractors.sorted { left, right in
                    let leftDistance = abs(left.count - key.count)
                    let rightDistance = abs(right.count - key.count)
                    return leftDistance == rightDistance ? left < right : leftDistance < rightDistance
                }
                var options = Array(ranked.prefix(4))
                let correctIndex = Int((seed &+ UInt64(index) &* 7) % 5)
                options.insert(key, at: correctIndex)
                questions.append(Question(stem: stem, options: options, key: correctIndex, explanation: original))
                used.insert(key)
                break
            }
        }
        return questions
    }
}
