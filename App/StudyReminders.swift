import SwiftUI
import UserNotifications

enum StudyReminderKind: String, CaseIterable, Codable, Identifiable {
    case study, cards, exam, focus, question, bedtime, morning

    var id: String { "stethoscore.reminder.\(rawValue)" }

    var label: String {
        switch self {
        case .study: "Daily study"
        case .cards: "Cards due"
        case .exam: "Day before the exam"
        case .focus: "Focus block ends"
        case .question: "Question of the day"
        case .bedtime: "Bedtime review"
        case .morning: "Morning check"
        }
    }
}

struct StudyReminderPreferences: Codable, Equatable {
    var enabled: Set<StudyReminderKind> = []
    var hour = 18
    var minute = 0

    var time: Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }
}

struct StudyReminderPlan: Equatable {
    let preferences: StudyReminderPreferences
    let nextReview: Date?
    let exam: Date?
    let focusDeadline: Date?
    let isBreak: Bool
}

@Observable @MainActor
final class StudyReminderCenter {
    private let key = "stethoscore.reminders"
    private let center = UNUserNotificationCenter.current()
    private(set) var preferences = StudyReminderPreferences()
    private(set) var status: UNAuthorizationStatus = .notDetermined
    private(set) var message: String?

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(StudyReminderPreferences.self, from: data) {
            preferences = saved
        }
    }

    var needsSettings: Bool { status == .denied }

    func updateAuthorization() async {
        status = await center.notificationSettings().authorizationStatus
    }

    func set(_ kind: StudyReminderKind, enabled: Bool) async {
        message = nil
        if enabled {
            await updateAuthorization()
            if status == .notDetermined {
                do {
                    _ = try await center.requestAuthorization(options: [.alert, .sound])
                    await updateAuthorization()
                } catch { message = "Couldn't turn on notifications." }
            }
            guard allowed else { return }
            preferences.enabled.insert(kind)
        } else {
            preferences.enabled.remove(kind)
        }
        save()
    }

    func setTime(_ date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        preferences.hour = parts.hour ?? 18
        preferences.minute = parts.minute ?? 0
        save()
    }

    func refresh(_ plan: StudyReminderPlan) async {
        await updateAuthorization()
        guard !Task.isCancelled else { return }
        center.removePendingNotificationRequests(withIdentifiers: StudyReminderKind.allCases.map(\.id))
        guard allowed else { return }
        let now = Date.now
        let calendar = Calendar.current
        let time = DateComponents(hour: plan.preferences.hour, minute: plan.preferences.minute)

        for kind in plan.preferences.enabled {
            guard !Task.isCancelled else { return }
            let request: UNNotificationRequest?
            switch kind {
            case .study:
                request = reminder(kind, title: "A little study today", body: "Open Stethoscore to keep up with your goal.",
                                   trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: true))
            case .question, .bedtime, .morning:
                let clock = kind == .bedtime ? DateComponents(hour: 21, minute: 30) :
                    kind == .morning ? DateComponents(hour: 8, minute: 0) : time
                let message = kind == .bedtime ? "Take another look at today’s missed questions." :
                    kind == .morning ? "Try yesterday’s missed questions again." : "Try a quick question from your library."
                request = reminder(kind, title: kind.label, body: message,
                                   trigger: UNCalendarNotificationTrigger(dateMatching: clock, repeats: true))
            case .cards:
                if let review = plan.nextReview, let slot = calendar.nextDate(after: max(now, review.addingTimeInterval(-1)),
                    matching: time, matchingPolicy: .nextTime) {
                    request = reminder(kind, title: "Cards ready to review", body: "Open Stethoscore to review your due cards.",
                                       trigger: oneTime(slot, calendar: calendar))
                } else { request = nil }
            case .exam:
                if let exam = plan.exam, let eve = calendar.date(byAdding: .day, value: -1, to: exam),
                   let date = calendar.date(bySettingHour: plan.preferences.hour, minute: plan.preferences.minute, second: 0, of: eve),
                   date > now {
                    request = reminder(kind, title: "Your exam is tomorrow", body: "Open Stethoscore to check your plan.",
                                       trigger: oneTime(date, calendar: calendar))
                } else { request = nil }
            case .focus:
                if let deadline = plan.focusDeadline, deadline.timeIntervalSince(now) >= 1 {
                    request = reminder(kind, title: plan.isBreak ? "Break complete" : "Focus block complete",
                                       body: "Open Stethoscore to see the next block.",
                                       trigger: oneTime(deadline, calendar: calendar))
                } else { request = nil }
            }
            if let request {
                do { try await center.add(request) }
                catch { message = "A reminder couldn't be scheduled." }
            }
        }
    }

    private var allowed: Bool { [.authorized, .provisional, .ephemeral].contains(status) }

    private func save() {
        if let encoded = try? JSONEncoder().encode(preferences) { UserDefaults.standard.set(encoded, forKey: key) }
    }

    private func oneTime(_ date: Date, calendar: Calendar) -> UNCalendarNotificationTrigger {
        UNCalendarNotificationTrigger(dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date),
                                      repeats: false)
    }

    private func reminder(_ kind: StudyReminderKind, title: String, body: String,
                          trigger: UNNotificationTrigger) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let route: StudySystemRoute
        switch kind {
        case .cards: route = .cards
        case .focus: route = .focus
        case .question: route = .question
        case .bedtime: route = .bedtime
        case .morning: route = .morning
        default: route = .home
        }
        content.userInfo = ["studyRoute": route.rawValue]
        return UNNotificationRequest(identifier: kind.id, content: content, trigger: trigger)
    }
}
