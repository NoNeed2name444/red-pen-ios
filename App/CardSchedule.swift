import Foundation

enum CardSchedule {
    static let fsrsKey = "review.useFSRS"
    static let newKey = "review.newPerDay"
    static let reviewKey = "review.reviewsPerDay"

    static func startOfDay(_ date: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: date)
        let boundary = calendar.date(bySettingHour: 4, minute: 0, second: 0, of: today) ?? today
        return date >= boundary ? boundary : calendar.date(byAdding: .day, value: -1, to: boundary) ?? today
    }

    struct Allowance {
        var newLeft: Int?
        var reviewLeft: Int?

        init(reviews: [UUID: CardReview], at date: Date, defaults: UserDefaults) {
            let newLimit = defaults.integer(forKey: newKey)
            let reviewLimit = defaults.integer(forKey: reviewKey)
            guard newLimit > 0 || reviewLimit > 0 else { return }
            let start = startOfDay(date)
            var seenNew = 0
            var seenOld = 0
            for review in reviews.values {
                // Schedules written by earlier releases can infer their rating time from their interval.
                guard review.minutes > 0,
                      (review.ratedAt ?? review.due.addingTimeInterval(-review.minutes * 60)) >= start else { continue }
                if let introduced = review.introducedAt, introduced >= start { seenNew += 1 }
                else { seenOld += 1 }
            }
            newLeft = newLimit > 0 ? max(0, newLimit - seenNew) : nil
            reviewLeft = reviewLimit > 0 ? max(0, reviewLimit - seenOld) : nil
        }

        mutating func take(_ card: CardReview?) -> Bool {
            guard let minutes = card?.minutes, minutes > 0 else {
                guard let newLeft else { return true }
                guard newLeft > 0 else { return false }
                self.newLeft = newLeft - 1
                return true
            }
            guard minutes >= 1440, let reviewLeft else { return true }
            guard reviewLeft > 0 else { return false }
            self.reviewLeft = reviewLeft - 1
            return true
        }
    }

    static func next(_ rating: RecallRating, prior: CardReview?, now: Date, exam: Date?, fsrs: Bool) -> CardReview {
        let previous = prior?.minutes ?? 0
        let lastDate = prior?.ratedAt ?? prior?.due.addingTimeInterval(-previous * 60)
        let introduced = previous > 0 ? prior?.introducedAt ?? .distantPast : now
        var memory: FSRS.State?
        var minutes = rating.minutes(prior: previous, due: prior?.due, now: now, exam: exam)
        if fsrs {
            let seed = previous > 0 ? prior?.memory ?? FSRS.estimated(intervalDays: previous / 1440, lapses: prior?.lapses ?? 0) : nil
            let elapsed = max(0, now.timeIntervalSince(lastDate ?? now) / 86400)
            func state(_ grade: Int) -> FSRS.State { FSRS.next(seed, grade: grade, elapsedDays: elapsed) }
            func graduated(_ grade: Int) -> Double { 1440 * max(1, FSRS.intervalDays(stability: state(grade).stability).rounded()) }
            let hard = previous < 1440 ? (previous >= 10 ? 10.0 : 6.0) : graduated(2)
            let good = previous < 10 ? 10 : previous < 1440 ? graduated(3) : max(graduated(3), hard + 1440)
            let easy = max(graduated(4), good < 1440 ? 1440 : good + 1440)
            switch rating {
            case .again: minutes = 1; memory = state(1)
            case .hard: minutes = hard; memory = state(2)
            case .good: minutes = good; memory = state(3)
            case .easy: minutes = easy; memory = state(4)
            }
            minutes = RecallRating.examCapped(minutes, now: now, exam: exam)
        }
        return CardReview(due: now.addingTimeInterval(minutes * 60), minutes: minutes,
                          memory: memory, ratedAt: now, introducedAt: introduced,
                          lapses: (prior?.lapses ?? 0) + (previous >= 1440 && rating == .again ? 1 : 0))
    }
}
