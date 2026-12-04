import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct AccuracyItem: Codable {
    enum Kind: String, Codable { case mcq, card, `case`, osce, page, fact }
    var kind: Kind
    var text = ""
    var source = ""
    var stem = ""
    var options: [String] = []
    var key = -1
    var explanation = ""

    init(_ question: Question, source: String?) {
        kind = .mcq
        stem = question.stem
        options = question.options
        key = question.key
        explanation = question.explanation
        self.source = source ?? ""
    }

    init(kind: Kind, parts: [String], source: String?) {
        self.kind = kind
        text = parts.joined(separator: "\n")
        self.source = source ?? ""
    }

    var checkedText: String {
        guard kind == .mcq else { return text }
        let choices = options.enumerated().map { Self.letter($0.offset) + ". " + $0.element }.joined(separator: "\n")
        let answer = options.indices.contains(key) ? Self.letter(key) + ". " + options[key] : "none"
        return "\(stem)\n\(choices)\nKeyed answer: \(answer)\nExplanation: \(explanation)"
    }

    static func letter(_ index: Int) -> String {
        guard (0..<26).contains(index), let character = UnicodeScalar(65 + index) else { return "?" }
        return String(character)
    }

    static func card(_ card: RecallCard, source: String?) -> Self {
        Self(kind: .card, parts: [card.front, card.back, card.why], source: source)
    }

    static func station(_ station: SkillStation, source: String?) -> Self {
        Self(kind: .osce, parts: [station.title] + station.steps, source: source)
    }

    static func patient(_ patient: StudyPatient, source: String?) -> Self {
        let diagnosis = patient.differential.indices.contains(patient.correctDiagnosis) ? patient.differential[patient.correctDiagnosis] : ""
        let move = patient.nextSteps.indices.contains(patient.correctStep) ? patient.nextSteps[patient.correctStep] : ""
        return Self(kind: .case, parts: [patient.presentation, patient.observations]
            + patient.actions.map { $0.title + ": " + $0.result } + [diagnosis, move, patient.teaching], source: source)
    }

    static func material(_ material: Material, source: String?) -> [Self] {
        switch material {
        case .cards(let cards): cards.map { card($0, source: source) }
        case .cases(let patients): patients.map { patient($0, source: source) }
        case .osce(let stations): stations.map { station($0, source: source) }
        case .audio(let lines): lines.map { Self(kind: .fact, parts: [$0], source: source) }
        }
    }

    var canCheckInBatch: Bool {
        guard source.utf16.count <= 16000,
              let size = (try? JSONEncoder().encode(self))?.count, size <= 64000 else { return false }
        if kind == .mcq {
            return !stem.trimmed.isEmpty && stem.utf16.count <= 7000 && explanation.utf16.count <= 7000
                && (2...10).contains(options.count) && options.indices.contains(key)
                && options.allSatisfy { !$0.trimmed.isEmpty && $0.utf16.count <= 1500 }
        }
        return !text.trimmed.isEmpty && text.utf16.count <= 16000
    }
}

struct VerificationReport: Codable {
    enum Grade: String, Codable {
        case unchecked, check, flagged, checked, verified

        var title: String {
            switch self {
            case .unchecked: "Not checked"
            case .check: "Check this"
            case .flagged: "Flagged"
            case .checked: "Checked"
            case .verified: "Verified"
            }
        }
    }

    struct Finding: Codable, Hashable { let layer: String; let detail: String }
    struct Layer: Codable, Hashable { let name: String; let detail: String }
    struct Reference: Codable, Hashable {
        let title: String; let url: String; let cited: Bool
    }
    struct ProofQuote: Codable, Hashable {
        let passage: String
        let title: String
        let url: String
    }
    struct ModelReview: Codable, Hashable {
        let provider: String
        let independentFamilies: Int
        let requiredFamilies: Int
        let writerFamilyExcluded: Bool
    }

    static let serverVersion = "red-pen-82a00b1.3"
    let version: String
    let grade: Grade
    let risk: Int?
    let issues: [Finding]
    let fromLecture: Bool
    let complete: Bool?
    let layers: [Layer]
    let references: [Reference]
    var reasons: [String]? = nil
    var quotes: [ProofQuote]? = nil
    var cacheHit: Bool? = nil
    var modelReview: ModelReview? = nil

    // The shared service uses only Opus 5.5. Neither a second prompt nor an
    // official source creates another independent model vote.
    var displayGrade: Grade {
        grade == .verified || grade == .checked ? .check : grade
    }

    var displayTitle: String {
        if displayGrade == .check, complete == true, risk == 1,
           issues.allSatisfy({ $0.layer == "Provenance" }) {
            return "Opus reviewed"
        }
        return displayGrade.title
    }

    static func offline(_ item: AccuracyItem) -> Self {
        let hits = AccuracyRules.hits(item)
        return Self(version: "red-pen-rules-82a00b1.offline",
                    grade: hits.contains(where: \.isSevere) ? .flagged : hits.isEmpty ? .unchecked : .check,
                    risk: nil, issues: hits.map { Finding(layer: "Rules", detail: $0.detail) },
                    fromLecture: false, complete: nil, layers: [
                        Layer(name: "On-device rules", detail: hits.isEmpty ? "No configured rule fired" : "\(hits.count) findings")
                    ], references: [])
    }
}

struct HeldDraft: Decodable {
    let position: Int
    let report: VerificationReport
}

struct SavedVerification: Codable {
    let report: VerificationReport
    var date = Date()
}

enum LibraryAccuracyPolicy {
    static let batchSize = 4
    static let reportLifetime: TimeInterval = 7 * 24 * 3600
    static let retryIncomplete: TimeInterval = 4 * 3600
    static let checkInterval: TimeInterval = 30 * 60
    static let idleInterval: TimeInterval = 3600

    static func shouldCheck(_ entry: SavedVerification?, at now: Date) -> Bool {
        guard let entry, entry.report.version == VerificationReport.serverVersion else { return true }
        let elapsed = now.timeIntervalSince(entry.date)
        return elapsed >= reportLifetime || (entry.report.complete != true && elapsed >= retryIncomplete)
    }

    static func nextKeys(_ keys: [String], after cursor: String?) -> [String] {
        let ordered = keys.sorted()
        guard let cursor, let start = ordered.firstIndex(where: { $0 > cursor }) else {
            return Array(ordered.prefix(batchSize))
        }
        return Array((ordered[start...] + ordered[..<start]).prefix(batchSize))
    }
}
