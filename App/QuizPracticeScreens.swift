import SwiftData
import SwiftUI

struct DeckQuizScreen: View {
    let set: MaterialSet
    @Environment(StudyHistory.self) private var history
    @Environment(\.modelContext) private var store
    @AppStorage(StudyExamSettings.primaryKey) private var examID = ""
    @State private var questions: [Question] = []
    @State private var skipped = 0
    @State private var loaded = false
    @State private var title: String
    @State private var saved = false
    @State private var failure = false

    init(set: MaterialSet) {
        self.set = set
        _title = State(initialValue: set.title + " · Quiz")
    }

    var body: some View {
        StudyPage(title: "Quiz from cards", artwork: .cardQA, artPlacement: .active) {
            if !loaded { ProgressView("Building quiz…").studyPanel() }
            else if questions.isEmpty {
                StudyEmptyState(title: "More compatible cards needed", icon: "rectangle.on.rectangle",
                    detail: "Use a deck with several distinct answers. Single-answer Q&A cards and single-blank cloze cards work here.")
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    StudyHeading(title: "\(questions.count) questions", icon: StudyMode.questions.symbol)
                        .accessibilityIdentifier("deckQuiz.count")
                    Text("Every answer choice comes from this deck.")
                        .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                    if skipped > 0 {
                        Text("\(skipped) \(skipped == 1 ? "card skipped" : "cards skipped")")
                            .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                    }
                    TextField("Quiz name", text: $title).recessedStudyField().disabled(saved)
                }.studyPanel()
                LazyVStack(spacing: 12) {
                    ForEach(questions) { question in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(question.stem).font(.headline)
                                ForEach(question.options.indices, id: \.self) { index in
                                    Label(question.options[index], systemImage: index == question.key ? "checkmark.circle" : "circle")
                                        .font(.subheadline)
                                }
                            }
                            Spacer(minLength: 4)
                            Button {
                                questions.removeAll { $0.id == question.id }
                            } label: {
                                Image(systemName: "minus.circle").frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .disabled(saved)
                            .accessibilityLabel("Remove question")
                        }.studyPanel(depth: .recessed)
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !questions.isEmpty {
                StudyActionArea {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { actions }
                        VStack(spacing: 8) { actions }
                    }
                }
            }
        }
        .task {
            guard !loaded, case .cards(let cards) = set.material else { loaded = true; return }
            let usable = cards.filter { history.verification(for: .card($0, source: set.lectureNotes))?.grade != .flagged }
            let choices = ExamCatalog.exam(examID)?.options ?? 4
            let draft = await Task.detached(priority: .userInitiated) {
                DeckQuiz.build(from: usable, choiceCount: choices)
            }.value
            guard !Task.isCancelled else { return }
            questions = draft.questions
            skipped = draft.skippedCount + cards.count - usable.count
            loaded = true
        }
        .alert("Couldn’t save the quiz", isPresented: $failure) {
            Button("OK", role: .cancel) {}
        }
        .studyMode(.questions)
    }

    @ViewBuilder private var actions: some View {
        NavigationLink {
            Quiz(title: title.trimmed.isEmpty ? set.title : title.trimmed,
                 questions: questions, subject: set.subject, resumable: saved, lecture: set.lectureNotes)
        } label: { Label("Practise now", systemImage: "play.fill") }
            .buttonStyle(StudyButtonStyle(prominent: true))
        Button(saved ? "Quiz saved" : "Save quiz", systemImage: saved ? "checkmark" : "tray.and.arrow.down", action: save)
            .buttonStyle(StudyButtonStyle())
            .disabled(saved || title.trimmed.isEmpty)
            .accessibilityIdentifier("deckQuiz.save")
    }

    private func save() {
        let quiz = QuestionSet(title: title.trimmed, questions: questions)
        quiz.subject = set.subject
        quiz.lectureNotes = set.lectureNotes
        store.insert(quiz)
        do {
            try store.save()
            saved = true
        } catch {
            store.rollback()
            failure = true
        }
    }
}

struct StudyIssueScreen: View {
    let issue: StudyIssue
    @Environment(\.dismiss) private var dismiss
    @State private var reason = StudyIssueReason.wrongAnswer
    @State private var note = ""
    @State private var includeItem = true
    @State private var ticket: String?
    @State private var failure: String?
    @State private var sending = false
    @FocusState private var editing: Bool

    var body: some View {
        NavigationStack {
            StudyPage(title: "Report a problem", artwork: .report, artPlacement: .active) {
                if let ticket {
                    StudyHeading(title: "Report sent", icon: "checkmark.circle")
                    Text("Reference \(ticket)").font(.subheadline.monospaced()).textSelection(.enabled)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("Reason", selection: $reason) {
                            ForEach(StudyIssueReason.allCases) { item in Text(item.title).tag(item) }
                        }
                        TextField("Add a note (optional)", text: $note, axis: .vertical)
                            .lineLimit(3...7).recessedStudyField().focused($editing)
                        Text("Leave out patient or contact details.").font(.footnote)
                            .foregroundStyle(StudyPalette.secondaryInk)
                    }.studyPanel()
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Include \(issue.label.lowercased()) text", isOn: $includeItem)
                        if includeItem {
                            Text(message).font(.footnote).textSelection(.enabled)
                                .accessibilityIdentifier("studyIssue.messagePreview")
                        }
                    }.studyPanel(depth: .recessed)
                    if let failure { Label(failure, systemImage: "exclamationmark.circle").font(.subheadline) }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                StudyActionArea {
                    if ticket != nil {
                        Button("Done") { dismiss() }.buttonStyle(StudyButtonStyle(prominent: true))
                    } else {
                        Button(sending ? "Sending…" : "Send report", systemImage: "paperplane", action: send)
                            .buttonStyle(StudyButtonStyle(prominent: true))
                            .disabled(sending || note.utf16.count > 800)
                    }
                }
            }
            .toolbar {
                if ticket == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(sending) }
                }
            }
            .interactiveDismissDisabled(sending)
        }
    }

    private var message: String { issue.message(reason: reason, note: note, includeItem: includeItem) }

    private func send() {
        guard !sending else { return }
        editing = false
        failure = nil
        sending = true
        let message = message
        Task {
            defer { sending = false }
            do { ticket = try await AccountAPI.report(category: .question, message: message, diagnostics: nil) }
            catch { failure = error.localizedDescription }
        }
    }
}
