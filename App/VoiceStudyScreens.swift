import AVFoundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

private struct VoiceTurn: Codable, Identifiable {
    enum Role: String, Codable { case student, patient }

    let role: Role
    let text: String
    var id = UUID()
    private enum CodingKeys: String, CodingKey { case role, text }
}

private enum VoiceFeedbackClient {
    enum Task: String, Codable, Equatable { case explain, patient, station }

    struct Response: Codable {
        struct ReviewCard: Codable {
            let front: String
            let back: String
            let why: String
        }

        let model: String
        let tier: String?
        let reviewModel: String?
        let response: String?
        let feedback: String?
        let score: Int?
        let strengths: [String]?
        let gaps: [String]?
        let nextPractice: String?
        let completed: [Int]?
        let reviewCards: [ReviewCard]?
    }

    private struct Request: Encodable {
        let task: Task
        let topic: String
        let transcript: String
        let material: String
        let turns: [VoiceTurn]
        let criteria: [String]
    }

    private struct Failure: Decodable { let error: String }

    static func send(_ task: Task, topic: String, transcript: String = "", material: String = "",
                     turns: [VoiceTurn] = [], criteria: [String] = []) async throws -> Response {
        var request = URLRequest(url: try await StudyAssistant.authorizedEndpoint("v1/voice"))
        request.httpMethod = "POST"
        request.timeoutInterval = 115
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        StudyAssistant.applyTierHeaders(&request)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpBody = try JSONEncoder().encode(Request(task: task, topic: String(topic.prefix(180)),
            transcript: transcript, material: material, turns: turns, criteria: criteria))
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let status = response as? HTTPURLResponse, status.statusCode == 200 else {
            throw StudyServiceError(message: (try? JSONDecoder().decode(Failure.self, from: data).error)
                ?? "Feedback could not be loaded. Your practice is still here.")
        }
        let result = try JSONDecoder().decode(Response.self, from: data)
        guard StudyAssistant.isSupportedModel(result.model, tier: result.tier) else {
            throw StudyServiceError(message: "The shared server did not confirm a supported study model.")
        }
        return result
    }
}

private struct VoiceAttempt: Identifiable, Codable {
    var id = UUID()
    var date = Date.now
    let kind: VoiceFeedbackClient.Task
    let topic: String
    let criteria: [String]?
    let response: VoiceFeedbackClient.Response
}

enum VoiceLocalFiles {
    static let history = URL.applicationSupportDirectory.appendingPathComponent("StethoscoreVoiceHistory.json")
}

private enum VoiceHistory {
    private static let file = VoiceLocalFiles.history

    static func read() -> [VoiceAttempt] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([VoiceAttempt].self, from: data)) ?? []
    }

    static func record(_ attempt: VoiceAttempt) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(Array(([attempt] + read()).prefix(100))).write(to: file, options: .atomic)
    }
}

private struct VoiceHistoryScreen: View {
    let attempts: [VoiceAttempt]
    let select: (VoiceAttempt) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            StudyPage(title: "Practice history", artwork: .progress, artPlacement: .active) {
                if attempts.isEmpty {
                    StudyEmptyState(title: "No attempts yet", icon: "clock.arrow.circlepath")
                }
                ForEach(attempts) { attempt in
                    Button {
                        select(attempt)
                        dismiss()
                    } label: {
                        StudyRow(title: attempt.topic,
                                 detail: attempt.response.score.map { "\($0) / 100" }
                                    ?? attempt.date.formatted(date: .abbreviated, time: .shortened),
                                 icon: "checkmark.message")
                    }.buttonStyle(StudyButtonStyle()).accessibilityIdentifier("voice.savedAttempt")
                }
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct AudioCaptureScreen: View {
    @Environment(\.modelContext) private var context
    @State private var recorder = VoiceRecorder()
    @State private var operation: Task<Void, Never>?
    @State private var audio: URL?
    @State private var transcript: [VoiceTranscriptBlock] = []
    @State private var title = ""
    @State private var importing = false
    @State private var busy = false
    @State private var starting = false
    @State private var error: String?
    @State private var completed: MaterialSet?

    var body: some View {
        StudyPage(title: "Record or import audio", artwork: .audioRecord) {
            if transcript.isEmpty { captureOptions }
            else { review }
            if let error {
                Label(error, systemImage: "exclamationmark.circle").font(.subheadline).studyPanel(depth: .recessed)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if !transcript.isEmpty {
                StudyActionArea {
                    Button("Save transcript", systemImage: "checkmark", action: save)
                        .buttonStyle(StudyButtonStyle(prominent: true)).disabled(title.trimmed.isEmpty)
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            do {
                let source = try result.get()
                let access = source.startAccessingSecurityScopedResource()
                defer { if access { source.stopAccessingSecurityScopedResource() } }
                let staged = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    .appendingPathExtension(source.pathExtension)
                try FileManager.default.copyItem(at: source, to: staged)
                title = source.deletingPathExtension().lastPathComponent
                transcribe(staged)
            } catch { self.error = error.localizedDescription }
        }
        .navigationDestination(isPresented: Binding(get: { completed != nil }, set: { if !$0 { completed = nil } })) {
            if let completed { MaterialScreen(set: completed) }
        }
        .onDisappear { operation?.cancel(); recorder.cancel(); discardAudio() }
        .studyMode(.audio)
    }

    private var captureOptions: some View {
        VStack(alignment: .leading, spacing: 13) {
            StudyHeading(title: "Turn audio into notes", icon: "waveform", font: .title2.bold())
            Text("Transcription runs on this device. Record a study session or choose an audio file.")
                .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
            if busy {
                ProgressView("Transcribing…")
                Button("Cancel", systemImage: "xmark") {
                    operation?.cancel()
                    busy = false
                    discardAudio()
                }.buttonStyle(StudyButtonStyle(compact: true))
            } else {
                Button(recorder.recording ? "Stop recording" : "Record audio", systemImage: recorder.recording ? "stop.fill" : "mic.fill") {
                    if let file = recorder.stop() { transcribe(file) }
                    else {
                        error = nil
                        starting = true
                        operation = Task {
                            defer { starting = false }
                            do { try await VoiceTranscription.prepare(); try await recorder.start() }
                            catch is CancellationError { }
                            catch { self.error = error.localizedDescription }
                        }
                    }
                }.buttonStyle(StudyButtonStyle(prominent: true)).disabled(starting)
                if !recorder.recording {
                    Button("Import audio", systemImage: "folder") { importing = true }
                        .buttonStyle(StudyButtonStyle())
                }
            }
        }.studyPanel()
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Title", text: $title).recessedStudyField().accessibilityLabel("Transcript title")
            Text("\(transcript.count) sections").font(.headline)
            ForEach(Array(transcript.enumerated()), id: \.offset) { entry in
                Text(entry.element.text).studyPanel(depth: .recessed)
            }
        }
    }

    private func transcribe(_ url: URL) {
        discardAudio()
        audio = url
        error = nil
        busy = true
        operation = Task {
            defer { if !Task.isCancelled { busy = false } }
            do {
                let result = try await VoiceTranscription.read(url)
                try Task.checkCancellation()
                transcript = result
                if title.trimmed.isEmpty { title = "Study recording" }
            } catch is CancellationError { }
            catch { self.error = error.localizedDescription; discardAudio() }
        }
    }

    private func save() {
        guard let audio, !title.trimmed.isEmpty else { return }
        let set = MaterialSet(title: title.trimmed, subject: "Audio", material: .audio(transcript.map(\.text)), source: "Recording")
        do {
            try RecordedLecture.save(id: set.id, audio: audio, blocks: transcript)
            let record = try SavedMaterial(set)
            context.insert(record)
            do { try context.save() } catch { context.delete(record); throw error }
            discardAudio()
            transcript = []
            completed = set
        } catch {
            RecordedLecture.remove(set.id)
            self.error = "The transcript could not be saved. Try again."
        }
    }

    private func discardAudio() {
        if let audio { try? FileManager.default.removeItem(at: audio) }
        audio = nil
    }
}

private struct DictatedResponse: View {
    @Binding var text: String
    let placeholder: String
    var maximum = 10000
    var pauseSpeech: () -> Void = {}
    @State private var recorder = VoiceRecorder()
    @State private var operation: Task<Void, Never>?
    @State private var working = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(placeholder, text: $text, axis: .vertical).lineLimit(2...6)
                .recessedStudyField().accessibilityIdentifier("voice.response")
            if let error { Text(error).font(.footnote).foregroundStyle(StudyPalette.secondaryInk) }
            Button(recorder.recording ? "Use recording" : "Speak", systemImage: recorder.recording ? "stop.fill" : "mic.fill") {
                if let audio = recorder.stop() { use(audio) }
                else { record() }
            }.buttonStyle(StudyButtonStyle(compact: true)).disabled(working)
            if working { ProgressView("Preparing speech…").font(.caption) }
        }
        .onDisappear { operation?.cancel(); recorder.cancel() }
    }

    private func record() {
        pauseSpeech()
        error = nil
        working = true
        operation = Task {
            defer { working = false }
            do {
                try await VoiceTranscription.prepare()
                try await recorder.start(limit: 120)
            } catch is CancellationError { }
            catch { self.error = error.localizedDescription }
        }
    }

    private func use(_ audio: URL) {
        working = true
        operation = Task {
            defer { working = false; try? FileManager.default.removeItem(at: audio) }
            do {
                let blocks = try await VoiceTranscription.read(audio)
                try Task.checkCancellation()
                text = String(([text] + blocks.map(\.text)).filter { !$0.trimmed.isEmpty }.joined(separator: " ").prefix(maximum))
            } catch is CancellationError { }
            catch { self.error = error.localizedDescription }
        }
    }
}

struct ExplainBackScreen: View {
    var material: MaterialSet? = nil
    @Environment(\.modelContext) private var context
    @State private var topic = ""
    @State private var explanation = ""
    @State private var result: VoiceFeedbackClient.Response?
    @State private var submitting = false
    @State private var error: String?
    @State private var history = false
    @State private var cardsSaved = false

    var body: some View {
        StudyPage(title: "Explain it back", artwork: .explainBack) {
            if let result { report(result) }
            else {
                VStack(alignment: .leading, spacing: 12) {
                    StudyHeading(title: "Teach it from memory", icon: "waveform", font: .title3.bold())
                    TextField("Study topic", text: $topic).recessedStudyField().accessibilityIdentifier("voice.topic")
                    if let material { Label(material.title, systemImage: "doc.text").font(.subheadline) }
                    DictatedResponse(text: $explanation, placeholder: "Explain the topic in your own words")
                }.studyPanel()
                Text("Only the written explanation is sent for feedback. Leave out patient identifiers.")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }
            if let error { Label(error, systemImage: "exclamationmark.circle").studyPanel(depth: .recessed) }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Practice history", systemImage: "clock.arrow.circlepath") { history = true }
                    .accessibilityIdentifier("voice.history")
            }
        }
        .sheet(isPresented: $history) {
            VoiceHistoryScreen(attempts: VoiceHistory.read().filter { $0.kind == .explain }) { attempt in
                topic = attempt.topic
                result = attempt.response
                cardsSaved = false
            }
        }
        .safeAreaInset(edge: .bottom) {
            StudyActionArea {
                if result != nil {
                    Button("Try again", systemImage: "arrow.counterclockwise") { result = nil; cardsSaved = false }
                        .buttonStyle(StudyButtonStyle(prominent: true))
                } else if submitting {
                    ProgressView("Reviewing your explanation…")
                } else {
                    Button("Get feedback", systemImage: "checkmark.message") { submitting = true }
                        .buttonStyle(StudyButtonStyle(prominent: true))
                        .disabled(topic.trimmed.isEmpty || explanation.trimmed.isEmpty || explanation.utf16.count > 10000)
                        .accessibilityIdentifier("voice.feedback")
                }
            }
        }
        .onAppear { if topic.isEmpty { topic = material?.title ?? "" } }
        .task(id: submitting) {
            guard submitting else { return }
            defer { submitting = false }
            error = nil
            do {
                let response = try await VoiceFeedbackClient.send(.explain, topic: topic.trimmed, transcript: explanation.trimmed,
                    material: String((material?.material.searchText ?? "").prefix(8000)))
                try Task.checkCancellation()
                result = response
                do { try VoiceHistory.record(.init(kind: .explain, topic: topic.trimmed, criteria: nil, response: response)) }
                catch { self.error = "Your feedback couldn’t be added to practice history." }
            } catch is CancellationError { }
            catch { self.error = error.localizedDescription }
        }
        .studyMode(.audio)
        .studyModeJump()
    }

    private func report(_ result: VoiceFeedbackClient.Response) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            StudyHeading(title: "Your feedback", icon: "checkmark.message")
            if let score = result.score {
                HStack(spacing: 15) {
                    ScoreDial(score: score, total: 100)
                    Text("\(score) / 100").font(.title.bold().monospacedDigit())
                        .accessibilityIdentifier("voice.score")
                }.studyPanel(depth: .recessed)
            }
            if let feedback = result.feedback { Text(feedback).studyPanel() }
            feedbackGroup("What worked", symbol: "checkmark.circle", items: result.strengths ?? [])
            feedbackGroup("Review next", symbol: "arrow.up.right.circle", items: result.gaps ?? [])
            if let nextPractice = result.nextPractice { Text(nextPractice).studyPanel(depth: .recessed) }
            if let cards = result.reviewCards, !cards.isEmpty {
                Button(cardsSaved ? "Cards saved" : "Save cards from gaps", systemImage: cardsSaved ? "checkmark" : "rectangle.on.rectangle") {
                    saveCards(cards)
                }.buttonStyle(StudyButtonStyle()).disabled(cardsSaved)
            }
        }
    }

    private func saveCards(_ cards: [VoiceFeedbackClient.Response.ReviewCard]) {
        let values = cards.map { RecallCard(front: $0.front, back: $0.back, why: $0.why, format: .question) }
        do {
            let deck = MaterialSet(title: "\(topic.trimmed) · Review", subject: material?.subject ?? topic.trimmed,
                                   material: .cards(values), source: "Explain it back")
            let record = try SavedMaterial(deck)
            context.insert(record)
            do { try context.save() } catch { context.delete(record); throw error }
            cardsSaved = true
        } catch { self.error = "These cards could not be saved. Try again." }
    }

    @ViewBuilder private func feedbackGroup(_ title: String, symbol: String, items: [String]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline)
                ForEach(Array(items.enumerated()), id: \.offset) { Label($0.element, systemImage: symbol) }
            }.studyPanel(depth: .recessed)
        }
    }
}

struct SpokenPatientScreen: View {
    let station: SkillStation
    @State private var speaker = LectureSpeaker()
    @State private var turns: [VoiceTurn] = []
    @State private var message = ""
    @State private var report: VoiceFeedbackClient.Response?
    @State private var pending: VoiceFeedbackClient.Task?
    @State private var error: String?
    @State private var history = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { scroll in
            StudyPage(title: "Spoken patient", artwork: .spokenPatient, artPlacement: .active) {
                StudyHeading(title: station.title, icon: "person.wave.2", font: .title3.bold())
                if let report {
                    results(report)
                } else {
                    if turns.isEmpty {
                        Text("Introduce yourself and ask what brought the patient in. You’ll hear a response, just like in a spoken practice station.")
                            .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                    }
                    ForEach(turns) { turn in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(turn.role == .student ? "You" : "Patient").font(.caption.bold())
                            Text(turn.text)
                        }.studyPanel(depth: turn.role == .student ? .recessed : .raised).id(turn.id)
                    }
                    if pending == nil {
                        DictatedResponse(text: $message, placeholder: "What would you say?", maximum: 1800,
                                         pauseSpeech: { speaker.stop() }).id("spoken.entry")
                    }
                }
                if let error { Label(error, systemImage: "exclamationmark.circle").studyPanel(depth: .recessed).id("spoken.error") }
            }
            .onChange(of: turns.last?.id) { _, last in
                if let last { withAnimation(reduceMotion ? nil : StudyMotion.navigation) { scroll.scrollTo(last, anchor: .top) } }
            }
            .onChange(of: error) { _, value in if value != nil { scroll.scrollTo("spoken.error", anchor: .bottom) } }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { StudyActionArea { actions } }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Practice history", systemImage: "clock.arrow.circlepath") { history = true }
            }
        }
        .sheet(isPresented: $history) {
            VoiceHistoryScreen(attempts: VoiceHistory.read().filter { $0.kind == .station && $0.topic == station.title }) { attempt in
                report = attempt.response
            }
        }
        .task(id: pending) { if let pending { await respond(to: pending) } }
        .onDisappear { speaker.stop() }
        .studyMode(.osce)
        .studyModeJump()
    }

    @ViewBuilder private var actions: some View {
        if report != nil {
            Button("Start again", systemImage: "arrow.counterclockwise") {
                report = nil; turns = []; message = ""; error = nil
            }.buttonStyle(StudyButtonStyle(prominent: true))
        } else if pending != nil {
            HStack {
                ProgressView("Working…")
                Spacer()
                Button("Cancel") { pending = nil }.buttonStyle(StudyButtonStyle(compact: true))
            }
        } else {
            HStack(spacing: 8) {
                Button("Feedback", systemImage: "checkmark.message") { pending = .station }
                    .buttonStyle(StudyButtonStyle()).disabled(turns.isEmpty || station.steps.isEmpty)
                Button("Send", systemImage: "arrow.up") { pending = .patient }
                    .buttonStyle(StudyButtonStyle(prominent: true))
                    .disabled(message.trimmed.isEmpty || message.utf16.count > 1800 || turns.count >= 24)
            }
        }
    }

    private func respond(to task: VoiceFeedbackClient.Task) async {
        speaker.stop()
        error = nil
        defer { if pending == task { pending = nil } }
        do {
            let response = try await VoiceFeedbackClient.send(task, topic: station.title,
                transcript: task == .patient ? message.trimmed : "", turns: turns,
                criteria: task == .station ? Array(station.steps.prefix(30)).map { String($0.prefix(450)) } : [])
            try Task.checkCancellation()
            if task == .patient, let answer = response.response {
                turns.append(.init(role: .student, text: message.trimmed))
                turns.append(.init(role: .patient, text: answer))
                message = ""
                speaker.play(answer as NSString, from: 0, speed: 1)
            } else if task == .station {
                report = response
                do { try VoiceHistory.record(.init(kind: .station, topic: station.title, criteria: Array(station.steps.prefix(30)), response: response)) }
                catch { self.error = "The station report couldn’t be added to practice history." }
            }
        } catch is CancellationError { }
        catch { self.error = error.localizedDescription }
    }

    private func results(_ result: VoiceFeedbackClient.Response) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            let completed = Set(result.completed ?? [])
            let criteria = Array(station.steps.prefix(30))
            StudyHeading(title: "\(completed.count) of \(criteria.count) steps", icon: "checkmark.message")
            if let feedback = result.feedback { Text(feedback).studyPanel() }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(criteria.enumerated()), id: \.offset) { item in
                    Label(item.element, systemImage: completed.contains(item.offset) ? "checkmark.circle.fill" : "circle")
                        .accessibilityValue(completed.contains(item.offset) ? "Completed" : "Not demonstrated")
                }
            }.studyPanel(depth: .recessed)
            if let nextPractice = result.nextPractice { Text(nextPractice).studyPanel() }
        }
    }
}

struct CommuteStudyScreen: View {
    let decks: [MaterialSet]
    let questions: [Question]
    @Environment(StudyHistory.self) private var history
    @AppStorage("examDate") private var examStamp = 0.0
    @State private var speaker = LectureSpeaker()
    @State private var recorder = VoiceRecorder()
    @State private var voiceOperation: Task<Void, Never>?
    @State private var includesCards = true
    @State private var includesQuestions = true
    @State private var handsFree = true
    @State private var playlist: [Prompt] = []
    @State private var position = 0
    @State private var stage: Stage = .setup
    @State private var playing = false
    @State private var nextSpeech: (() -> Void)?
    @State private var status = ""
    @State private var feedback = ""
    @State private var right = 0

    private enum Stage { case setup, prompt, rating, review, finished }

    private enum Prompt {
        case card(DeckItem)
        case question(Question)

        var stem: String {
            switch self {
            case .card(let item): item.card.front
            case .question(let question): question.stem
            }
        }
    }

    private static let letters = ["A", "B", "C", "D", "E"]
    private var cards: [DeckItem] { history.due(in: decks, at: .now).filter { $0.card.picture == nil } }
    private var readableQuestions: [Question] {
        questions.filter { $0.image == nil && $0.options.indices.contains($0.key) && $0.options.count <= Self.letters.count }
    }
    private var current: Prompt? { playlist.indices.contains(position) ? playlist[position] : nil }
    private var canStart: Bool { (includesCards && !cards.isEmpty) || (includesQuestions && !readableQuestions.isEmpty) }

    var body: some View {
        StudyPage(title: "Commute", artwork: .commute) {
            if stage == .setup { setup }
            else if stage == .finished {
                StudyHeading(title: "Session finished", icon: "checkmark.circle")
                Text("\(right) correct · \(playlist.count) prompts").studyPanel()
            } else if let current { practice(current) }
            if !status.isEmpty { Label(status, systemImage: "waveform").font(.footnote).studyPanel(depth: .recessed) }
        }
        .safeAreaInset(edge: .bottom) { StudyActionArea { controls } }
        .toolbar {
            if stage != .setup {
                ToolbarItem(placement: .topBarTrailing) { Button("End") { reset() } }
            }
        }
        .onDisappear { stopOutput() }
        .studyMode(.audio)
        .studyModeJump()
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 14) {
            StudyHeading(title: "Listen and recall", icon: "headphones")
            Toggle("Due cards · \(cards.count)", isOn: $includesCards)
                .disabled(cards.isEmpty)
            Toggle("Questions · \(readableQuestions.count)", isOn: $includesQuestions)
                .disabled(readableQuestions.isEmpty)
            Toggle("Hands-free answers", isOn: $handsFree)
            Text("Say the answer letter for questions. For cards, say ‘reveal’, then ‘good’ or ‘again’. Image prompts are skipped.")
                .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
        }.studyPanel()
    }

    private func practice(_ item: Prompt) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            StudyRunProgress(title: "Prompt \(position + 1) of \(playlist.count)", icon: "headphones",
                             value: Double(position), total: Double(playlist.count))
            Text(item.stem).font(.title3.bold()).studyPanel()
            if !feedback.isEmpty { Text(feedback).studyPanel(depth: .recessed) }
            if stage == .prompt, case .question(let question) = item {
                ForEach(question.options.indices, id: \.self) { index in
                    Button { answer(index, for: question) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            AnswerMarker(index: index)
                            Text(question.options[index])
                            Spacer(minLength: 0)
                        }
                    }.buttonStyle(StudyButtonStyle())
                }
            }
        }
    }

    @ViewBuilder private var controls: some View {
        switch stage {
        case .setup:
            Button("Start listening", systemImage: "play.fill", action: start)
                .buttonStyle(StudyButtonStyle(prominent: true)).disabled(!canStart)
        case .finished:
            Button("New session", systemImage: "arrow.clockwise", action: reset)
                .buttonStyle(StudyButtonStyle(prominent: true))
        case .rating:
            if case .card(let card) = current {
                HStack(spacing: 8) {
                    Button("Again", systemImage: "repeat") { rate(.again, item: card) }.buttonStyle(StudyButtonStyle())
                    Button("Good", systemImage: "checkmark") { rate(.good, item: card) }.buttonStyle(StudyButtonStyle(prominent: true))
                }
            }
        case .review:
            Button("Next", systemImage: "chevron.right", action: next).buttonStyle(StudyButtonStyle(prominent: true))
        case .prompt:
            HStack(spacing: 8) {
                Button("Skip", systemImage: "forward.end", action: next).labelStyle(.iconOnly)
                    .buttonStyle(StudyButtonStyle(compact: true))
                Button(playing ? "Pause" : "Read prompt", systemImage: playing ? "pause.fill" : "speaker.wave.2") {
                    if playing { stopOutput(); status = "Paused" }
                    else { promptCurrent() }
                }.labelStyle(.iconOnly).buttonStyle(StudyButtonStyle(compact: true))
                if case .card(let card) = current {
                    Button("Reveal answer", systemImage: "eye") { reveal(card) }.buttonStyle(StudyButtonStyle(prominent: true))
                } else {
                    Button("Listen", systemImage: "mic.fill", action: listen)
                        .buttonStyle(StudyButtonStyle(prominent: true)).disabled(recorder.recording)
                }
            }
        }
    }

    private func start() {
        playlist = (includesCards ? cards.map(Prompt.card) : []) + (includesQuestions ? readableQuestions.map(Prompt.question) : [])
        position = 0
        right = 0
        promptCurrent()
    }

    private func promptCurrent() {
        guard let current else { finish(); return }
        stage = .prompt
        feedback = ""
        let prompt: String
        switch current {
        case .card(let item): prompt = "\(item.card.front). Say reveal when ready."
        case .question(let question):
            prompt = "\(question.stem) " + question.options.enumerated().map { "\(Self.letters[$0.offset]). \($0.element)" }.joined(separator: ". ")
                + ". Say your answer letter."
        }
        say(prompt) { if handsFree { listen() } }
    }

    private func listen() {
        guard stage == .prompt || stage == .rating, !recorder.recording else { return }
        stopOutput()
        let requestedStage = stage
        let requestedPosition = position
        status = "Listening for your answer…"
        voiceOperation = Task {
            do {
                try await VoiceTranscription.prepare()
                try await recorder.start(limit: 8)
                try await Task.sleep(for: .seconds(8))
                guard let file = recorder.stop() else { return }
                defer { try? FileManager.default.removeItem(at: file) }
                let phrase = try await VoiceTranscription.read(file).map(\.text).joined(separator: " ")
                try Task.checkCancellation()
                guard position == requestedPosition, stage == requestedStage else { return }
                handle(phrase)
            } catch is CancellationError { }
            catch {
                status = "Voice answer unavailable. Continue with the controls."
                recorder.cancel()
            }
        }
    }

    private func handle(_ phrase: String) {
        let words = phrase.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        guard let current else { return }
        switch current {
        case .card(let card):
            if stage == .prompt, words.contains("reveal") || words.contains("answer") { reveal(card) }
            else if stage == .rating, words.contains("again") { rate(.again, item: card) }
            else if stage == .rating, words.contains("good") { rate(.good, item: card) }
            else { status = "Heard “\(phrase)”. Use the controls to continue." }
        case .question(let question):
            let spoken = [["a", "ay"], ["b", "bee", "be"], ["c", "see", "sea"], ["d", "dee"], ["e", "ee"]]
            let choices = words.flatMap { word in spoken.indices.filter { spoken[$0].contains(word) } }
            if Set(choices).count == 1, let choice = choices.first, question.options.indices.contains(choice) {
                answer(choice, for: question)
            } else { status = "Heard “\(phrase)”. Choose an answer or tap Listen to try again." }
        }
    }

    private func reveal(_ card: DeckItem) {
        guard stage == .prompt else { return }
        stage = .rating
        feedback = card.card.back
        say("\(card.card.back). Say good or again.") { if handsFree { listen() } }
    }

    private func rate(_ rating: RecallRating, item: DeckItem) {
        guard stage == .rating else { return }
        if rating == .good { right += 1 }
        history.recordReview(item.id, rating: rating, now: .now,
                             exam: examStamp > 0 ? Date(timeIntervalSince1970: examStamp) : nil)
        next()
    }

    private func answer(_ choice: Int, for question: Question) {
        guard stage == .prompt else { return }
        stage = .review
        let correct = choice == question.key
        if correct { right += 1 }
        history.update { $0.events.append(.init(questionID: question.id, subject: "Commute", correct: correct, confidence: nil)) }
        feedback = (correct ? "Correct. " : "Correct answer: \(question.options[question.key]). ") + question.explanation
        say(feedback) { if handsFree { next() } }
    }

    private func say(_ text: String, finished: @escaping () -> Void) {
        stopOutput()
        status = ""
        nextSpeech = finished
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
        speaker.onFinish = {
            playing = false
            let callback = nextSpeech
            nextSpeech = nil
            callback?()
        }
        playing = true
        speaker.play(text as NSString, from: 0, speed: 1)
    }

    private func stopOutput() {
        voiceOperation?.cancel()
        voiceOperation = nil
        recorder.cancel()
        speaker.stop()
        speaker.onFinish = nil
        nextSpeech = nil
        playing = false
    }

    private func next() {
        position += 1
        promptCurrent()
    }

    private func finish() { stopOutput(); stage = .finished; status = "" }
    private func reset() { stopOutput(); stage = .setup; status = ""; playlist = [] }
}
