import SwiftData
import SwiftUI

struct Quiz: View {
    let title: String
    let subject: String
    let resumable: Bool
    let lecture: String?
    let subjectsByQuestion: [UUID: String]
    let sourcesByQuestion: [UUID: String]
    let allowTwins: Bool
    @State private var session: StudySession
    @State private var assistant: AssistantLaunch?
    @State private var issue: StudyIssue?
    @State private var showLabs = false
    @Environment(StudyHistory.self) private var history
    @Environment(StudyCoach.self) private var coach
    @Environment(\.modelContext) private var store
    @State private var confidence: Confidence?
    @State private var loaded = false
    @State private var retrying = false
    @State private var rule = ""
    @State private var addingRule = false
    @State private var notice: String?
    @Environment(\.dismiss) private var dismiss
    private let theme = StudyMode.questions.theme

    init(title: String, questions: [Question], subject: String? = nil, resumable: Bool = false, lecture: String? = nil,
         subjectsByQuestion: [UUID: String] = [:], sourcesByQuestion: [UUID: String] = [:], allowTwins: Bool = true) {
        self.allowTwins = allowTwins
        self.lecture = lecture
        self.subjectsByQuestion = subjectsByQuestion
        self.sourcesByQuestion = sourcesByQuestion
        self.subject = subject ?? title
        self.resumable = resumable
        self.title = title
        _session = State(initialValue: StudySession(questions, repeatsMisses: allowTwins))
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.dynamicTypeSize) private var dynamicType
    @AccessibilityFocusState private var focused: ReadingPoint?
    private enum ReadingPoint: Hashable { case heading, feedback }

    private var showsSideBySide: Bool { width == .regular && !dynamicType.isAccessibilitySize }
    private var guided: Bool { coach.lesson == .quiz }
    private var guidedReview: Bool { guided && session.revealed }

    var body: some View {
        VStack(spacing: 0) {
            if guided { questionProgress }
            quizScroll
                .id(guidedReview)
                .transition(StudyMotion.guidePage(backwards: !guidedReview, reduceMotion: reduceMotion))
                .clipped()
            if guided { actionShelf }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !guided { questionProgress }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !guided { actionShelf }
        }
        .studyCoach(.quiz)
        .studyModeJump()
        .studyTheme(theme)
        .animation(reduceMotion ? nil : StudyMotion.guideNavigation, value: guidedReview)
    }

    @ViewBuilder private var questionProgress: some View {
        if session.current != nil {
            StudyRunProgress(title: session.isSecondTry ? "Second try" : "Question \(session.position + 1) of \(session.questions.count)",
                             icon: StudyMode.questions.symbol, value: Double(session.checked.count),
                             total: Double(session.questions.count))
                .frame(maxWidth: 620).padding(.horizontal, 20).padding(.vertical, 8)
                .frame(maxWidth: .infinity).background(theme.canvas)
        }
    }

    private var quizScroll: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 16) {
                        if let question = session.current {
                            if guidedReview {
                                feedback(for: question)
                                Text(question.stem)
                                    .font(.subheadline.weight(.semibold))
                                    .studyPanel(depth: .recessed)
                            } else {
                                questionContent(question)
                                    .id(question.id)
                                    .transition(StudyMotion.page(backwards: false, reduceMotion: reduceMotion))
                            }
                        } else {
                            results
                                .transition(StudyMotion.page(backwards: false, reduceMotion: reduceMotion))
                        }
                    }
                    .frame(maxWidth: showsSideBySide && session.current != nil ? 1040 : 640, alignment: .leading)
                    .padding(.horizontal, 20).padding(.vertical, 14)
                    .frame(maxWidth: .infinity)

                }
            }
            .coachScroll(.quiz, reader: reader)
            .onChange(of: session.revealed) { _, revealed in
                if revealed {
                    if !showsSideBySide && !guided {
                        withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
                            reader.scrollTo(StudyCoachAnchor(key: "quiz.feedback"), anchor: .top)
                        }
                    }
                    focused = .feedback
                }
            }
            .onChange(of: session.position) { _, _ in
                reader.scrollTo(ReadingPoint.heading, anchor: .top)
                focused = .heading
            }
            .onChange(of: session.current?.id) { _, _ in
                reader.scrollTo(ReadingPoint.heading, anchor: .top)
                focused = .heading
            }
        }
        .background(theme.canvas.ignoresSafeArea())
        .toolbarBackground(theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(item: $assistant) { AssistantSheet(launch: $0) }
        .sheet(isPresented: $showLabs) {
            WardPocketSheet(initial: .labs)
        }
        .sheet(item: $issue) { StudyIssueScreen(issue: $0).studyMode(.questions) }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !loaded, resumable, let id = session.questions.first?.id, let resume = history.snapshot.quizzes[id] {
                session = StudySession(session.questions, resume: resume, repeatsMisses: allowTwins)
                confidence = resume.confidence
            }
            loaded = true
        }
        .toolbar {
            Menu("Practice options", systemImage: "ellipsis.circle") {
                if let question = session.current, session.revealed {
                    let isFlagged = history.snapshot.flags.contains(question.id)
                    Button(isFlagged ? "Remove flag" : "Flag question", systemImage: isFlagged ? "flag.slash" : "flag") {
                        toggleFlag(question.id)
                    }
                }
                if let question = session.current {
                    Button("Report question", systemImage: "exclamationmark.bubble") {
                        issue = StudyIssue(question: question)
                    }
                }
                Button("Lab values", systemImage: "testtube.2") { showLabs = true }
                NavigationLink {
                    TimedPaperScreen(questions: [], title: title, entries: session.questions.map {
                        ExamQuestion(question: $0, subject: subjectsByQuestion[$0.id] ?? subject, notes: source(for: $0))
                    }, scoped: true)
                } label: {
                    Label("Timed practice", systemImage: "timer")
                }
                Button("Turn into cards", systemImage: StudyMode.cards.symbol, action: convertToCards)
            }
        }
        .alert("Add a rule", isPresented: $addingRule) {
            TextField("One line to remember", text: $rule)
            Button("Save") {
                if let id = session.current?.id, !rule.trimmed.isEmpty {
                    history.update { $0.rules[id] = rule.trimmed }
                }
            }.disabled(rule.trimmed.isEmpty)
            Button("Cancel", role: .cancel) {}
        }
        .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("OK", role: .cancel) { notice = nil }
        }
    }

    private func questionContent(_ question: Question) -> some View {
        let layout = showsSideBySide && session.revealed
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 18))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 13))
        return layout {
            questionChoices(question)
                .frame(maxWidth: .infinity, alignment: .leading)
            if session.revealed {
                feedback(for: question)
                    .frame(maxWidth: showsSideBySide ? 370 : .infinity, alignment: .leading)
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    private func questionChoices(_ question: Question) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 12) {
                StudyArtworkHeader(artwork: .questions) {
                    Text(question.stem).font(.title3.bold())
                        .accessibilityAddTraits(.isHeader).accessibilityFocused($focused, equals: .heading)
                }
                if let image = question.image { StudyPicture(data: image) }
            }
            .studyPanel(depth: .recessed)
            .id(ReadingPoint.heading)
            if session.isSecondTry {
                Label("A quick retry to reinforce the answer", systemImage: "arrow.counterclockwise")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }
            if !session.revealed {
                QuestionHintControl(question: question).id(question.id)
            }
            VStack(spacing: 9) {
                ForEach(Array(session.optionOrder.enumerated()), id: \.offset) { slot, index in
                    answer(question, index: index, slot: slot)
                        .coachTarget("quiz.answers", when: slot == 0)
                }
            }
            .coachTarget("quiz.answers.group", radius: StudyCornerRadius.button)
        }
    }

    private func feedback(for question: Question) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                Label(session.selection == question.key ? "Correct" : "Incorrect",
                      systemImage: session.selection == question.key ? "checkmark.circle.fill" : "xmark.circle")
                    .font(.headline).foregroundStyle(theme.ink)
                Text("Answer: \(question.options[question.key])").bold()
                if !question.explanation.isEmpty { Text(question.explanation) }
            }
            .studyPanel()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("quiz.feedback")
            .accessibilityFocused($focused, equals: .feedback)
            .coachTarget("quiz.feedback", radius: 22)
            if let notes = source(for: question)?.trimmed, !notes.isEmpty {
                DisclosureGroup("Study material used") {
                    Text(String(notes.prefix(650)) + (notes.count > 650 ? "…" : ""))
                        .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                        .textSelection(.enabled).padding(.top, 5)
                }
                .studyPanel(depth: .recessed)
            }
            let rows = dynamicType.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            rows {
                AccuracyControl(item: AccuracyItem(question, source: source(for: question)))
                Button {
                    let choice = session.selection.map { question.options[$0] } ?? ""
                    assistant = AssistantLaunch(task: .explain, prompt: "What clue points to the correct answer?",
                        context: "Practice question: \(question.stem)\nAnswer options: \(question.options.joined(separator: ", "))\nCorrect answer: \(question.options[question.key])\nStudent selected: \(choice)\nExisting rationale: \(question.explanation)")
                } label: {
                    Label("Ask tutor", systemImage: "text.bubble")
                }
                .buttonStyle(StudyButtonStyle(compact: true))
                .accessibilityIdentifier("Walk me through this")
            }
            if session.selection != question.key && !session.isSecondTry {
                mistakePicker(for: question)
                if allowTwins, question.image == nil, let picked = session.selection {
                    QuestionTwinControl(parent: question, subject: subjectsByQuestion[question.id] ?? subject,
                                        picked: picked, confidence: confidence)
                        .id(question.id)
                }
                Button("Add a rule", systemImage: "doc.text") {
                    rule = history.snapshot.rules[question.id] ?? ""
                    addingRule = true
                }.buttonStyle(StudyButtonStyle(compact: true))
            }
        }
    }

    private func mistakePicker(for question: Question) -> some View {
        let latest = history.snapshot.latestAnswers[question.id]
        let reason = latest?.mistake
        return Menu {
            ForEach(MistakeReason.allCases) { choice in
                Button(choice.title, systemImage: reason == choice ? "checkmark" : choice.symbol) {
                    history.update { $0.setMistake(choice, for: question.id) }
                }
            }
            if reason != nil {
                Button("Clear reason", systemImage: "xmark") { history.update { $0.setMistake(nil, for: question.id) } }
            }
        } label: {
            Label(reason?.title ?? "Why did you miss it?", systemImage: reason?.symbol ?? "lightbulb")
        }
        .buttonStyle(StudyButtonStyle(compact: true))
        .disabled(latest?.correct != false)
        .accessibilityIdentifier("quiz.mistake")
    }

    private func source(for question: Question) -> String? { sourcesByQuestion[question.id] ?? lecture }

    private var results: some View {
        VStack(alignment: .leading, spacing: 14) {
            StudyArtworkHeader(artwork: .questions, placement: .hero, motion: .results) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { resultsSummary }
                    VStack(alignment: .leading, spacing: 10) { resultsSummary }
                }
            }
            .studyPanel()
            .id(ReadingPoint.heading)
            if !session.misses.isEmpty {
                StudyHeading(title: "Missed questions", icon: "doc.text.magnifyingglass", font: .headline)
                ForEach(session.misses) { question in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(question.stem).bold()
                        Text("Answer: \(question.options[question.key])")
                    }
                    .studyPanel(depth: .recessed)
                }
            }
        }
    }

    @ViewBuilder private var resultsSummary: some View {
        ScoreDial(score: session.score, total: session.questions.count)
        VStack(alignment: .leading, spacing: 5) {
            Label("Results", systemImage: "chart.bar.xaxis")
                .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
            Text("\(session.score) of \(session.questions.count) right")
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focused, equals: .heading)
        }
    }

    private var actionShelf: some View {
        StudyActionArea {
            VStack(spacing: 7) {
                if let question = session.current, !session.revealed {
                    HStack(spacing: 7) {
                        if !session.isSecondTry {
                            HStack(spacing: 7) { confidenceControls }
                                .coachTarget("quiz.confidence.group", radius: StudyCornerRadius.compactButton)
                        }
                        flagButton(for: question)
                    }
                }
                let action = primaryButton
                if session.current == nil && !session.misses.isEmpty {
                    let layout = dynamicType.isAccessibilitySize
                        ? AnyLayout(VStackLayout(spacing: 7)) : AnyLayout(HStackLayout(spacing: 7))
                    layout {
                        Button("Practise mistakes", systemImage: "arrow.counterclockwise", action: retryMisses)
                            .buttonStyle(StudyButtonStyle())
                        Button(action.title, systemImage: action.symbol, action: primaryAction)
                            .buttonStyle(StudyButtonStyle(prominent: true))
                            .accessibilityIdentifier("quiz.primary")
                    }
                } else {
                    Button(action.title, systemImage: action.symbol, action: primaryAction)
                        .buttonStyle(StudyButtonStyle(prominent: true))
                        .disabled(session.current != nil && session.selection == nil)
                        .accessibilityIdentifier("quiz.primary")
                        .coachTarget(session.revealed ? "quiz.next" : "quiz.check")
                }
            }
        }
    }

    @ViewBuilder private var confidenceControls: some View {
        if dynamicType.isAccessibilitySize {
            Menu {
                ForEach(Confidence.allCases, id: \.self) { item in
                    Button(item.rawValue, systemImage: confidence == item ? "checkmark" : item.symbol) {
                        chooseConfidence(item)
                    }
                }
            } label: {
                Label(confidence?.rawValue ?? "Confidence", systemImage: "gauge")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(StudyButtonStyle(compact: true))
            .accessibilityLabel("Confidence")
            .accessibilityValue(confidence?.rawValue ?? "None selected")
            .coachTarget("quiz.confidence", radius: StudyCornerRadius.compactButton)
        } else {
            ForEach(Confidence.allCases, id: \.self) { item in
                Button { chooseConfidence(item) } label: {
                    StudyChoiceLabel(title: item.rawValue, icon: item.symbol)
                }
                .buttonStyle(StudyButtonStyle(selected: confidence == item, compact: true))
                .accessibilityAddTraits(confidence == item ? .isSelected : [])
                .accessibilityHint("Sets answer confidence")
                .coachTarget("quiz.confidence", when: item == .maybe)
                .accessibilityIdentifier("quiz.confidence.\(item.rawValue.lowercased())")
            }
        }
    }

    private func chooseConfidence(_ item: Confidence) {
        withAnimation(reduceMotion ? nil : StudyMotion.selection) {
            confidence = confidence == item ? nil : item
        }
        persist()
        coach.used("quiz.confidence")
    }

    private func flagButton(for question: Question) -> some View {
        let isFlagged = history.snapshot.flags.contains(question.id)
        return Button {
            toggleFlag(question.id)
            coach.used("quiz.flag")
        } label: {
            Label("Flag", systemImage: isFlagged ? "flag.fill" : "flag").labelStyle(.iconOnly).frame(minWidth: 22)
        }
        .buttonStyle(StudyButtonStyle(selected: isFlagged, compact: true))
        .accessibilityAddTraits(isFlagged ? .isSelected : [])
        .accessibilityIdentifier("quiz.flag")
        .coachTarget("quiz.flag")
    }

    private func toggleFlag(_ id: UUID) {
        history.update {
            if !$0.flags.insert(id).inserted { $0.flags.remove(id) }
        }
    }

    private func retryMisses() {
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
            retrying = true
            confidence = nil
            session = StudySession(session.misses)
        }
    }

    private func answer(_ question: Question, index: Int, slot: Int) -> some View {
        let selected = session.selection == index
        let correct = session.revealed && question.key == index
        let wrong = session.revealed && selected && !correct
        let symbol = correct ? "checkmark.circle.fill" : wrong ? "xmark.circle" : selected ? "largecircle.fill.circle" : "circle"
        let markerColor = selected || correct ? theme.ink : StudyPalette.secondaryInk
        let label = HStack(spacing: 12) {
            AnswerMarker(index: slot)
            Text(question.options[index])
            Spacer(minLength: 6)
            Image(systemName: symbol)
                .foregroundStyle(markerColor)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .accessibilityHidden(true)
        }
        return Button {
            withAnimation(reduceMotion ? nil : StudyMotion.selection) { session.choose(index) }
            persist()
            coach.used("quiz.answers")
        } label: { label }
        .buttonStyle(StudyButtonStyle(selected: selected))
        .accessibilityIdentifier("quiz.option.\(index)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(correct ? "Correct answer" : wrong ? "Incorrect answer" : "")
        .disabled(session.revealed)
    }

    private var primaryButton: (title: String, symbol: String) {
        guard session.current != nil else { return ("Done", "checkmark") }
        if !session.revealed { return ("Check answer", "checkmark.circle") }
        return session.hasMoreAfterAnswer ? ("Next question", "arrow.right") : ("See results", "chart.bar.xaxis")
    }

    private func primaryAction() {
        guard let question = session.current else { dismiss(); return }
        if session.revealed {
            withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
                session.advance()
                confidence = nil
            }
            persist()
            coach.used("quiz.next", replacingControls: true)
        } else if let selected = session.selection {
            let secondTry = session.isSecondTry
            withAnimation(reduceMotion ? nil : StudyMotion.selection) {
                session.check()
            }
            coach.used("quiz.check", replacingControls: true)
            if secondTry { persist(); return }
            history.update { snapshot in
                if !allowTwins { snapshot.answerTwin(question.id, correct: selected == question.key, at: .now) }
                snapshot.events.append(AnswerEvent(questionID: question.id, subject: subjectsByQuestion[question.id] ?? subject,
                                                   correct: selected == question.key, confidence: confidence))
                remember(in: &snapshot)
            }
        }
    }

    private func persist() {
        guard resumable, !retrying else { return }
        history.update { remember(in: &$0) }
    }

    private func remember(in snapshot: inout ActivitySnapshot) {
        guard resumable, !retrying, let id = session.questions.first?.id else { return }
        if session.current == nil { snapshot.quizzes[id] = nil }
        else {
            var saved = session.resume
            saved.confidence = confidence
            snapshot.quizzes[id] = saved
        }
    }

    private func convertToCards() {
        let cards = session.questions.compactMap(StudySetConversion.card(from:))
        guard !cards.isEmpty else { return }
        do {
            store.insert(try SavedMaterial(MaterialSet(title: title + " · Cards", subject: subject, material: .cards(cards), lectureNotes: lecture)))
            try store.save()
            notice = "Saved \(cards.count) cards"
        } catch {
            store.rollback()
            notice = "Couldn’t create the deck."
        }
    }

}

struct ScoreDial: View {
    let score: Int
    let total: Int
    @Environment(\.studyTheme) private var theme

    var body: some View {
        let fraction = total > 0 ? Double(score) / Double(total) : 0
        ZStack {
            StudySurface(radius: 42)
            StudySurface(depth: .recessed, radius: 33).padding(9)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(theme.rim, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(12)
            Text(fraction, format: .percent.precision(.fractionLength(0)))
                .font(.subheadline.bold()).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.65).padding(12)
        }
        .frame(width: 84, height: 84)
        .accessibilityHidden(true)
    }
}
