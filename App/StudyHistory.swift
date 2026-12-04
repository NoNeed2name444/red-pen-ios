import Foundation
import Observation
import SwiftData

@Model
final class SavedMaterial {
    var created = Date()
    var data: Data
    var folderID: UUID? = nil
    var generationJobID: UUID? = nil

    init(_ material: MaterialSet) throws {
        data = try JSONEncoder().encode(material)
    }

    var material: MaterialSet? { try? JSONDecoder().decode(MaterialSet.self, from: data) }
}

@Observable @MainActor
final class StudyHistory {
    private let defaults: UserDefaults
    private let temporary: Bool
    private let key = "stethoscore.study-history"
    private(set) var snapshot: ActivitySnapshot
    private(set) var saved = true

    init(defaults: UserDefaults = .standard, temporary: Bool = false) {
        self.defaults = defaults
        self.temporary = temporary
        let data = temporary ? nil : defaults.data(forKey: key)
        snapshot = data.flatMap { try? JSONDecoder().decode(ActivitySnapshot.self, from: $0) } ?? ActivitySnapshot()
    }

    func update(_ change: (inout ActivitySnapshot) -> Void) {
        change(&snapshot)
        guard !temporary else { return }
        guard let data = try? JSONEncoder().encode(snapshot) else { saved = false; return }
        defaults.set(data, forKey: key)
        saved = true
    }

    func recordReview(_ id: UUID, rating: RecallRating, now: Date, exam: Date?) {
        update { snapshot in
            let prior = snapshot.reviews[id]
            snapshot.reviews[id] = CardSchedule.next(rating, prior: prior, now: now, exam: exam,
                                                      fsrs: defaults.bool(forKey: CardSchedule.fsrsKey))
            snapshot.studyDays.append(now)
        }
    }

    func due(in materials: [MaterialSet], at now: Date) -> [DeckItem] {
        let sorted = cards(in: materials).filter { item in
            if snapshot.verification?.isEmpty == false,
               verification(for: .card(item.card, source: item.lecture))?.grade == .flagged { return false }
            guard let review = snapshot.reviews[item.id] else { return true }
            return review.available(at: now) && review.due <= now
        }.sorted { a, b in
            let left = snapshot.reviews[a.id]?.due ?? .distantPast
            let right = snapshot.reviews[b.id]?.due ?? .distantPast
            return left == right ? a.id.uuidString < b.id.uuidString : left < right
        }
        var allowance = CardSchedule.Allowance(reviews: snapshot.reviews, at: now, defaults: defaults)
        return sorted.filter { allowance.take(snapshot.reviews[$0.id]) }
    }

    func cards(in materials: [MaterialSet]) -> [DeckItem] {
        materials.flatMap { set -> [DeckItem] in
            guard case .cards(let cards) = set.material else { return [] }
            return cards.map { DeckItem(card: $0, deck: set.title, lecture: set.lectureNotes) }
        }
    }

    func studiedToday(now: Date = .now) -> Int {
        let calendar = Calendar.current
        return snapshot.events.filter { calendar.isDate($0.date, inSameDayAs: now) }.count
            + snapshot.studyDays.filter { calendar.isDate($0, inSameDayAs: now) }.count
    }
}

struct DeckItem: Identifiable {
    let card: RecallCard
    let deck: String
    var lecture: String?
    var id: UUID { card.id }
}
