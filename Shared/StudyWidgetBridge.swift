import ActivityKit
import Foundation

enum StudySystemRoute: String {
    case home, cards, focus, question, bedtime, morning

    var url: URL { URL(string: "stethoscore://\(rawValue)")! }

    init?(url: URL) {
        guard url.scheme == "stethoscore", let host = url.host, url.path.isEmpty else { return nil }
        self.init(rawValue: host)
    }
}

/// Only aggregate study data crosses into the widget extension.
struct StudyWidgetSnapshot: Codable, Equatable {
    struct ReviewTime: Codable, Equatable {
        let date: Date
        let count: Int
    }

    var studyDate = Date.distantPast
    var completed = 0
    var goal = 30
    var due = 0
    var upcoming: [ReviewTime] = []
    var exam: Date?
    var streak = 0
    var mostRecentStudy: Date?

    func completed(on date: Date, calendar: Calendar = .current) -> Int {
        calendar.isDate(studyDate, inSameDayAs: date) ? completed : 0
    }

    func due(at date: Date) -> Int {
        due + upcoming.lazy.filter { $0.date <= date }.reduce(0) { $0 + $1.count }
    }

    func activeStreak(on date: Date, calendar: Calendar = .current) -> Int {
        guard let mostRecentStudy, let yesterday = calendar.date(byAdding: .day, value: -1, to: date),
              mostRecentStudy >= calendar.startOfDay(for: yesterday) else { return 0 }
        return streak
    }

    func examDays(from date: Date, calendar: Calendar = .current) -> Int? {
        guard let exam, exam >= calendar.startOfDay(for: date) else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                       to: calendar.startOfDay(for: exam)).day
    }
}

enum StudyWidgetStore {
    static let group = "group.app.stethoscore.rebuild"
    static let kind = "com.stethoscore.study"
    private static let key = "widget.study.snapshot"

    private static var defaults: UserDefaults? {
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil else { return nil }
        return UserDefaults(suiteName: group)
    }

    static func read() -> StudyWidgetSnapshot? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(StudyWidgetSnapshot.self, from: $0) }
    }

    @discardableResult
    static func publish(_ snapshot: StudyWidgetSnapshot) -> Bool {
        guard let defaults, read() != snapshot,
              let data = try? JSONEncoder().encode(snapshot) else { return false }
        defaults.set(data, forKey: key)
        return true
    }
}

struct StudyFocusAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var block: Int
        var isBreak: Bool
        var deadline: Date?
        var pausedSeconds: Int
    }
}
