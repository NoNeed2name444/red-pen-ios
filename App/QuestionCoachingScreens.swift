import Accessibility
import SwiftUI

enum QuestionCoachService {
    struct Reply: Decodable {
        let model: String
        let tier: String?
        let reviewModel: String?
        let hint: String?
        let question: Question?
        let verification: VerificationReport?
    }

    private struct Source: Encodable {
        let stem: String
        let options: [String]
        let key: Int
        let explanation: String
    }

    private struct Payload: Encodable {
        let task: String
        let question: Source
        let picked: Int?
        let reason: String?
    }

    private struct Failure: Decodable { let error: String }

    static func send(_ question: Question, picked: Int? = nil, reason: MistakeReason? = nil) async throws -> Reply {
        let source = Source(stem: question.stem, options: question.options,
                            key: question.key, explanation: question.explanation)
        let payload = Payload(task: picked == nil ? "hint" : "twin", question: source,
                              picked: picked, reason: reason?.title)
        var request = URLRequest(url: try await StudyAssistant.authorizedEndpoint("v1/question-coaching"))
        request.httpMethod = "POST"
        request.timeoutInterval = picked == nil ? 30 : 115
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        StudyAssistant.applyTierHeaders(&request)
        request.httpBody = try JSONEncoder().encode(payload)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let failure = try? JSONDecoder().decode(Failure.self, from: data)
            throw StudyServiceError(message: failure?.error ?? "The study server couldn’t complete this request.")
        }
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        guard StudyAssistant.isSupportedModel(reply.model, tier: reply.tier) else {
            throw StudyServiceError(message: "The server didn’t confirm a supported study model.")
        }
        return reply
    }
}

struct QuestionHintControl: View {
    let question: Question
    @State private var requested = false
    @State private var hint: String?
    @State private var fromModel = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !requested {
                Button("Get a hint", systemImage: "lightbulb") { requested = true }
                    .buttonStyle(StudyButtonStyle(compact: true))
                    .accessibilityIdentifier("quiz.hint")
            } else if let hint {
                VStack(alignment: .leading, spacing: 5) {
                    Label(fromModel ? "Reasoning hint" : "Study tip", systemImage: "lightbulb")
                        .font(.subheadline.weight(.semibold))
                    Text(hint).font(.subheadline)
                }
                .studyPanel(depth: .recessed)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("quiz.hint.result")
            } else {
                ProgressView("Finding a clue…").font(.subheadline)
            }
        }
        .task(id: requested) {
            guard requested else { return }
            let result = try? await QuestionCoachService.send(question)
            guard !Task.isCancelled else { return }
            let accepted = result?.hint.flatMap { CoachingHint.accepted($0, for: question) }
            fromModel = accepted != nil
            hint = accepted ?? CoachingHint.fallback
            AccessibilityNotification.Announcement(hint ?? "").post()
        }
    }
}

struct QuestionTwinControl: View {
    let parent: Question
    let subject: String
    let picked: Int
    let confidence: Confidence?
    @Environment(StudyHistory.self) private var history
    @State private var generating = false
    @State private var error: String?

    var body: some View {
        Group {
            if let twin = history.snapshot.pendingTwin(for: parent.id) {
                Label("Twin due \(twin.due.formatted(.dateTime.month(.abbreviated).day()))", systemImage: "calendar.badge.checkmark")
                    .foregroundStyle(StudyPalette.secondaryInk)
                    .accessibilityIdentifier("quiz.twin.scheduled")
            } else if generating {
                HStack {
                    ProgressView("Writing and checking a twin…")
                    Spacer()
                    Button("Cancel", systemImage: "xmark") { generating = false }
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                }
            } else {
                Button("Schedule a question twin", systemImage: "rectangle.on.rectangle") { generating = true }
                    .buttonStyle(StudyButtonStyle(compact: true))
                    .accessibilityIdentifier("quiz.twin.make")
            }
            if let error {
                Text(error).font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }
        }
        .task(id: generating) {
            guard generating else { return }
            error = nil
            do {
                let result = try await QuestionCoachService.send(parent, picked: picked,
                    reason: history.snapshot.latestAnswers[parent.id]?.mistake)
                guard !Task.isCancelled else { return }
                guard let question = result.question, let report = result.verification,
                      report.grade != .flagged, question.options.indices.contains(question.key) else {
                    throw StudyServiceError(message: "The draft couldn’t be scheduled. Try again.")
                }
                let twin = ScheduledTwin(question: question, parentID: parent.id, subject: subject, confidence: confidence)
                var added = false
                history.update { added = $0.schedule(twin) }
                if added { history.record([(AccuracyItem(question, source: nil), report)]) }
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
            }
            if !Task.isCancelled { generating = false }
        }
    }
}

struct QuestionTwinsScreen: View {
    @Environment(StudyHistory.self) private var history
    @State private var start: Route?

    private struct Route: Hashable { let entries: [ScheduledTwin] }

    private var pending: [ScheduledTwin] {
        (history.snapshot.twins ?? []).filter { !$0.completed }
            .filter { history.verification(for: AccuracyItem($0.question, source: nil))?.grade != .flagged }
            .sorted { $0.due < $1.due }
    }

    var body: some View {
        let now = Date.now
        let due = pending.filter { $0.due <= now }
        let upcoming = pending.filter { $0.due > now }
        StudyPage(title: "Question twins", artwork: .questionTwins, artPlacement: .active) {
            StudyHeading(title: "Revisit a missed concept", icon: "rectangle.on.rectangle")
            Text("A twin tests the same concept in a different scenario. Schedule one after a missed question.")
                .font(.subheadline).studyPanel(depth: .recessed)
            if due.isEmpty {
                StudyEmptyState(title: pending.isEmpty ? "No twins scheduled" : "Nothing due today", icon: "calendar")
            } else {
                Button("Practise \(due.count) \(due.count == 1 ? "twin" : "twins")", systemImage: "play.fill") {
                    start = Route(entries: due)
                }
                .buttonStyle(StudyButtonStyle(prominent: true))
                .accessibilityIdentifier("twins.practice")
            }
            if !upcoming.isEmpty {
                StudyHeading(title: "Upcoming", icon: "calendar", font: .headline)
                ForEach(upcoming) { twin in
                    LabeledContent(twin.subject, value: twin.due.formatted(.dateTime.month(.wide).day()))
                        .studyPanel()
                }
            }
        }
        .navigationDestination(item: $start) { route in
            Quiz(title: "Question twins", questions: route.entries.map(\.question),
                 subjectsByQuestion: Dictionary(uniqueKeysWithValues: route.entries.map { ($0.id, $0.subject) }),
                 allowTwins: false)
        }
        .studyMode(.questions)
    }
}
