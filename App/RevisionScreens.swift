import SwiftData
import SwiftUI

struct RevisionPlanScreen: View {
    var presentsDone = true
    var showsExamLink = true
    @AppStorage("dailyGoal") private var goal = 30
    @AppStorage("examDate") private var examStamp = 0.0
    @AppStorage("showExamples") private var showExamples = true
    @AppStorage("focusDeadline") private var focusDeadline = 0.0
    @AppStorage("focusRemaining") private var paused = 0.0
    @AppStorage("focusBlock") private var block = 1
    @AppStorage("focusBreak") private var resting = false
    @AppStorage("focusMinutes") private var workMinutes = 25
    @AppStorage("breakMinutes") private var breakMinutes = 5
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studyTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var exam: Date {
        examStamp > 0 ? Date(timeIntervalSince1970: examStamp) : .now
    }

    private var focusing: Bool { focusDeadline > 0 || paused > 0 }

    var body: some View {
        StudyPage(title: "Exam plan", artwork: .focus) {
            if focusing { focus }
            else { focusSetup }
            planSettings
            if showsExamLink {
                NavigationLink { ExamPrepScreen() } label: {
                    StudyRow(title: "Exam prep", detail: "Syllabus, pacing and mock papers", icon: "graduationcap")
                }.buttonStyle(StudyButtonStyle())
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StudyActionArea { focusActions }
        }
        .toolbar {
            if presentsDone {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private var days: Int {
        let calendar = Calendar.current
        return max(0, calendar.dateComponents([.day], from: calendar.startOfDay(for: .now),
                                             to: calendar.startOfDay(for: exam)).day ?? 0)
    }

    private var focusSetup: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudyHeading(title: "Focus timer", icon: "timer")
            VStack(alignment: .leading, spacing: 7) {
                Text("Focus block").font(.subheadline.weight(.semibold))
                Picker("Focus block", selection: $workMinutes) {
                    Text("25 min").tag(25)
                    Text("50 min").tag(50)
                }.pickerStyle(.segmented)
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("Break").font(.subheadline.weight(.semibold))
                Picker("Break", selection: $breakMinutes) {
                    Text("5 min").tag(5)
                    Text("10 min").tag(10)
                }.pickerStyle(.segmented)
            }
        }.studyPanel()
    }

    private var planSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            StudyHeading(title: examStamp > 0 ? examHeading : "Study goals", icon: "calendar", font: .headline)
            DatePicker(selection: Binding(get: { exam }, set: { examStamp = $0.timeIntervalSince1970 }),
                       displayedComponents: .date) {
                Text("Exam date")
            }
            if examStamp > 0 {
                Button("Clear date", systemImage: "xmark.circle") { examStamp = 0 }
                    .buttonStyle(StudyButtonStyle(compact: true))
                    .accessibilityLabel("Clear exam date")
            }
            Divider()
            Stepper(value: $goal, in: 5...200, step: 5) { Text("Daily goal · \(goal)") }
            Toggle("Show example sets", isOn: $showExamples)
        }.studyPanel(depth: .recessed)
    }

    private var examHeading: String {
        if days == 0 { return "Exam day" }
        if days == 1 { return "Exam tomorrow" }
        return "Exam in \(days) days"
    }

    private var focus: some View {
        VStack(alignment: .leading, spacing: 12) {
            StudyHeading(title: paused > 0 ? "Paused" : resting ? "On a break" : "Focus timer",
                         icon: resting ? "moon" : "timer", font: .title3.bold())
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = remainingTime(at: context.date)
                let duration = max(1, (resting ? breakMinutes : workMinutes) * 60)
                let elapsedFraction = Double(max(0, duration - remaining)) / Double(duration)
                HStack(spacing: 16) {
                    StudyFocusOrbitalRing(progress: elapsedFraction, active: paused == 0 && focusing, size: 96)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(format: "%02d:%02d", remaining / 60, remaining % 60))
                            .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(theme.ink)
                            .accessibilityLabel("Time remaining")
                            .accessibilityValue("\(remaining / 60) minutes, \(remaining % 60) seconds")
                        ProgressView(value: Double(max(0, duration - remaining)), total: Double(duration))
                            .progressViewStyle(StudyProgressStyle()).accessibilityHidden(true)
                    }
                }
            }
            Text("Block \(block) of 4").font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
        }.studyPanel(depth: .recessed)
    }

    @ViewBuilder private var focusActions: some View {
        if focusing {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                Menu {
                    Button(role: .destructive) { animate { stop() } } label: {
                        Label("Stop session", systemImage: "stop.circle")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.headline).frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Focus options")
                Button { animate { next() } } label: {
                    StudyChoiceLabel(title: resting ? "Next block" : "End block", icon: "forward.end")
                }.buttonStyle(StudyButtonStyle())
                Button { animate { togglePause() } } label: {
                    StudyChoiceLabel(title: paused > 0 ? "Resume" : "Pause", icon: paused > 0 ? "play.fill" : "pause.fill")
                }.buttonStyle(StudyButtonStyle(prominent: true))
            }
        } else {
            Button("Start focus", systemImage: "play.fill") { animate { start(minutes: workMinutes) } }
                .buttonStyle(StudyButtonStyle(prominent: true))
                .accessibilityIdentifier("Start block 1")
        }
    }

    private func animate(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : StudyMotion.selection, change)
    }

    private func remainingTime(at date: Date) -> Int {
        Int(max(0, (focusDeadline == 0 ? paused : focusDeadline - date.timeIntervalSince1970)).rounded(.up))
    }

    private func togglePause() {
        if paused > 0 {
            focusDeadline = Date.now.timeIntervalSince1970 + paused
            paused = 0
        } else {
            paused = max(1, focusDeadline - Date.now.timeIntervalSince1970)
            focusDeadline = 0
        }
    }

    private func start(minutes: Int) {
        paused = 0
        focusDeadline = Date.now.addingTimeInterval(Double(minutes * 60)).timeIntervalSince1970
    }

    private func next() {
        if resting {
            resting = false
            block += 1
            start(minutes: workMinutes)
        } else if block < 4 {
            resting = true
            start(minutes: breakMinutes)
        } else { stop() }
    }

    private func stop() {
        focusDeadline = 0
        paused = 0
        block = 1
        resting = false
    }
}

struct ProgressScreen: View {
    @Query(sort: \QuestionSet.created, order: .reverse) private var sets: [QuestionSet]
    @Query(sort: \SavedMaterial.created, order: .reverse) private var records: [SavedMaterial]
    @AppStorage("showExamples") private var examples = true
    @Environment(StudyHistory.self) private var history
    @Environment(\.studyTheme) private var theme

    var body: some View {
        StudyPage(title: "Progress by subject", artwork: .progress) {
            let events = history.snapshot.events
            overview(events)
            let library = ExamStudyLibrary(sets: sets, materials: records.compactMap(\.material), examples: examples)
            ExamReadinessCard(library: library)
            NavigationLink { QuestionTwinsScreen() } label: {
                StudyRow(title: "Question twins", detail: "Revisit a missed concept in a new scenario", icon: "rectangle.on.rectangle", artwork: .questionTwins)
            }.buttonStyle(StudyButtonStyle())
            mistakes(library: library)
            if !history.snapshot.subjects.isEmpty {
                StudyHeading(title: "Subjects", icon: "chart.bar", font: .headline)
                ForEach(history.snapshot.subjects) { subject in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(subject.id).font(.headline)
                            Spacer(minLength: 8)
                            Text("\(subject.right)/\(subject.answered)")
                                .font(.subheadline.monospacedDigit()).foregroundStyle(StudyPalette.secondaryInk)
                                .accessibilityLabel("\(subject.right) of \(subject.answered) correct")
                        }
                        ProgressView(value: subject.accuracy).progressViewStyle(StudyProgressStyle())
                            .accessibilityHidden(true)
                    }.studyPanel(depth: .recessed)
                }
            }
            if events.contains(where: { $0.confidence != nil }) {
                confidenceBreakdown(events)
            }
        }
    }

    private func mistakes(library: ExamStudyLibrary) -> some View {
        let latest = history.snapshot.latestAnswers
        let eligible = library.eligibleQuestions(history)
        let missed = eligible.compactMap { entry -> (MistakeReason, ExamQuestion)? in
            guard let answer = latest[entry.question.id], !answer.correct, let reason = answer.mistake else { return nil }
            return (reason, entry)
        }
        return VStack(alignment: .leading, spacing: 10) {
            StudyHeading(title: "Why you miss questions", icon: "lightbulb", font: .headline)
            if missed.isEmpty {
                Text("After a wrong answer, choose a reason to practise similar mistakes together.")
                    .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
            }
            ForEach(MistakeReason.allCases) { reason in
                let group = missed.filter { $0.0 == reason }.map(\.1)
                if !group.isEmpty {
                    NavigationLink {
                        Quiz(title: reason.title, questions: group.map(\.question),
                             subjectsByQuestion: Dictionary(uniqueKeysWithValues: group.map { ($0.question.id, $0.subject) }),
                             sourcesByQuestion: Dictionary(uniqueKeysWithValues: group.compactMap { entry in
                                 entry.notes.map { (entry.question.id, $0) }
                             }))
                    } label: {
                        StudyRow(title: reason.title, detail: "\(group.count) \(group.count == 1 ? "question" : "questions")", icon: reason.symbol)
                    }
                    .buttonStyle(StudyButtonStyle())
                }
            }
        }.studyPanel(depth: .recessed)
    }

    private func overview(_ events: [AnswerEvent]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            StudyHeading(title: "Practice accuracy", icon: "gauge", font: .headline)
            if events.count >= 20 {
                let accuracy = Double(events.filter(\.correct).count) / Double(events.count)
                Text(accuracy.formatted(.percent.precision(.fractionLength(0))))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(theme.ink)
                Text("\(events.count) questions answered")
                    .foregroundStyle(StudyPalette.secondaryInk)
            } else {
                Text("Answer \(20 - events.count) more to see your accuracy.")
                    .foregroundStyle(StudyPalette.secondaryInk)
                ProgressView(value: Double(events.count), total: 20).progressViewStyle(StudyProgressStyle())
                    .accessibilityLabel("Questions answered")
                    .accessibilityValue("\(events.count) of 20")
            }
            if let weak = history.snapshot.weakSubject {
                Divider()
                Label("Focus next · \(weak)", systemImage: "scope").font(.subheadline.bold())
                    .foregroundStyle(theme.ink)
            }
        }.studyPanel()
    }

    private func confidenceBreakdown(_ events: [AnswerEvent]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            StudyHeading(title: "Confidence", icon: "gauge", font: .headline)
            ForEach(Confidence.allCases, id: \.self) { confidence in
                let answered = events.filter { $0.confidence == confidence }
                HStack {
                    Label(confidence.rawValue, systemImage: confidence.symbol)
                    Spacer()
                    Text(answered.isEmpty ? "No answers yet" : "\(answered.filter(\.correct).count) of \(answered.count) right")
                        .foregroundStyle(StudyPalette.secondaryInk)
                }
            }
        }.studyPanel(depth: .recessed)
    }
}

struct RulesScreen: View {
    let questions: [Question]
    @Environment(StudyHistory.self) private var history
    @State private var query = ""

    var body: some View {
        StudyPage(title: "Rule sheet", artwork: .ruleBook) {
            if history.snapshot.rules.isEmpty {
                StudyEmptyState(title: "No rules yet", icon: "doc.text",
                                detail: "Use Add a rule after a missed question.")
            } else {
                let rules = history.snapshot.rules.sorted { $0.value < $1.value }
                let matching = rules.filter { query.trimmed.isEmpty || $0.value.localizedCaseInsensitiveContains(query) }
                if matching.isEmpty {
                    StudyEmptyState(title: "No matching rules", icon: "magnifyingglass")
                }
                ForEach(matching, id: \.key) { id, rule in
                    VStack(alignment: .leading, spacing: 8) {
                        Label(rule, systemImage: "doc.text").font(.headline)
                        if let question = questions.first(where: { $0.id == id }) {
                            Text(question.stem).foregroundStyle(StudyPalette.secondaryInk)
                        }
                    }.studyPanel()
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a rule")
    }
}

struct TimedPaperScreen: View {
    let questions: [Question]
    var title = "Mock paper"
    var subject = "Mock paper"
    var entries: [ExamQuestion]? = nil
    var scoped = false
    @Environment(StudyHistory.self) private var history
    private var theme: StudyTheme { StudyMode.questions.theme }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(StudyExamSettings.primaryKey) private var examID = ""
    @State private var sitting: ExamSitting?
    @State private var active = false
    @State private var loaded = false
    @State private var clockSample: Date?
    @State private var paperID = ""
    @State private var blocks = 2
    @State private var confirm = false
    @State private var replacing = false
    @State private var navigator = false
    @State private var showExamLabs = false
    @State private var highlighting = false
    @State private var error: String?
    private let store = ExamSittingStore()

    private var exam: TargetExam? { ExamCatalog.exam(examID) }
    private var minimum: Int { scoped ? 1 : MockAssembler.minimumQuestions }
    private var pool: [ExamQuestion] {
        var seen = Set<UUID>()
        return (entries ?? questions.map { ExamQuestion(question: $0, subject: subject) }).filter { entry in
            seen.insert(entry.question.id).inserted &&
                history.verification(for: AccuracyItem(entry.question, source: entry.notes))?.grade != .flagged
        }
    }
    private var papers: [MockPaperSpec] {
        if scoped {
            let pace = exam?.secondsPerQuestion ?? ExamTrack.general.secondsPerQuestion
            let minutes = max(1, Int((Double(pool.count) * Double(pace) / 60).rounded(.up)))
            let section = MockSectionSpec(title: "Practice", questions: pool.count, minutes: minutes)
            return [MockPaperSpec(id: "practice", title: title, sections: [section], note: "Answers appear at the end.")]
        }
        return exam.map { MockFormat.papers(for: $0, blocks: blocks) } ?? MockFormat.papers(for: .general)
    }
    private var paper: MockPaperSpec? { papers.first { $0.id == paperID } ?? papers.first }
    private var running: Bool {
        active && scenePhase == .active && sitting.map { !$0.finished && !$0.checkpoint.onBreak } == true
    }

    var body: some View {
        ScrollViewReader { scroll in
            StudyPage(title: active ? sitting?.paper.title ?? title : title) {
                VStack(alignment: .leading, spacing: 14) {
                    if !active || sitting?.finished == true || sitting?.checkpoint.onBreak == true {
                        if sitting?.finished == true {
                            StudyMotionClip(.results)
                                .frame(height: 132)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background {
                                    StudySurface(depth: .recessed, radius: 22, fill: theme.wash, outline: theme.rim.opacity(0.42))
                                }
                        } else {
                            let artwork: StudyIllustration = !active ? .mockPaper : .examBreak
                            StudyArtworkPanel(artwork: artwork, placement: active ? .active : .hero)
                        }
                    }
                    if active, let sitting {
                        if sitting.finished { results(sitting) }
                        else if sitting.checkpoint.onBreak { sectionBreak(sitting) }
                        else { questionBody(sitting) }
                    } else {
                        introduction
                    }
                }.id("paper.content")
            }
            .onChange(of: sitting?.current.id) { _, _ in
                highlighting = false
                scroll.scrollTo("paper.content", anchor: .top)
            }
            .onChange(of: sitting?.finished) { _, _ in scroll.scrollTo("paper.content", anchor: .top) }
            .onChange(of: active) { _, _ in scroll.scrollTo("paper.content", anchor: .top) }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if active, let sitting, !sitting.finished, !sitting.checkpoint.onBreak {
                paperStatus(sitting)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StudyActionArea { paperActions }
        }
        .toolbar {
            if active, let sitting, !sitting.finished, !sitting.checkpoint.onBreak {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Lab values", systemImage: "testtube.2") { showExamLabs = true }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .sheet(isPresented: $showExamLabs) { WardPocketSheet(initial: .labs) }
        .sheet(isPresented: $navigator) {
            if let sitting { questionNavigator(sitting) }
        }
        .confirmationDialog("Finish this section?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Finish section", action: closeSection)
        } message: {
            if let sitting {
                Text("\(sitting.section.items.count - sitting.answeredInSection) unanswered. A finished section is locked.")
            }
        }
        .confirmationDialog("Replace the unfinished paper?", isPresented: $replacing, titleVisibility: .visible) {
            Button("Replace paper", role: .destructive, action: start)
        } message: {
            Text("Its saved answers and position will be removed.")
        }
        .alert("Mock paper", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) { error = nil }
        } message: { Text(error ?? "") }
        .task {
            if !loaded {
                loaded = true
                do {
                    sitting = try store.load()
                    if let sitting, sitting.finished { record(sitting) }
                } catch { self.error = "The saved paper couldn’t be opened." }
            }
        }
        .task(id: running) {
            guard running else { return }
            clockSample = .now
            while !Task.isCancelled && running {
                do { try await Task.sleep(for: .seconds(1)) }
                catch { return }
                tick()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { stopClock() }
        }
        .onDisappear(perform: stopClock)
        .background(theme.canvas.ignoresSafeArea())
        .toolbarBackground(theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .studyModeJump()
        .studyMode(.questions)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let sitting {
                VStack(alignment: .leading, spacing: 8) {
                    StudyHeading(title: sitting.finished ? "Last paper" : "Saved paper", icon: "bookmark", font: .headline)
                    Text(sitting.paper.title).font(.headline)
                    if sitting.finished {
                        Text("\(sitting.result.correct) of \(sitting.result.total) right")
                    } else {
                        Text("\(sitting.checkpoint.selected.count) of \(sitting.paper.items.count) answered")
                        Text("The timer waits while you’re away.")
                            .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                    }
                }.studyPanel(depth: .recessed)
            }
            if let paper {
                VStack(alignment: .leading, spacing: 10) {
                    StudyHeading(title: exam?.name ?? "General revision", icon: "timer")
                    if papers.count > 1 {
                        Picker("Paper", selection: Binding(get: { paper.id }, set: { paperID = $0 })) {
                            ForEach(papers) { option in Text(option.title).tag(option.id) }
                        }
                    }
                    if !scoped, let exam, exam.sitsBlockwise {
                        Stepper(value: $blocks, in: 1...max(1, exam.sections.count)) {
                            Text("\(blocks) timed \(blocks == 1 ? "block" : "blocks")")
                        }
                    }
                    Text("\(paper.questionCount) questions · \(paper.minutes) min").font(.headline)
                    Text(paper.note).foregroundStyle(StudyPalette.secondaryInk)
                    if pool.count < minimum {
                        Text("Add at least \(minimum - pool.count) more questions to start a mock.")
                            .foregroundStyle(theme.ink)
                    } else if pool.count < paper.questionCount {
                        Text("Your library has \(pool.count) usable questions. This shorter paper keeps the selected exam’s pace.")
                            .foregroundStyle(StudyPalette.secondaryInk)
                    }
                }.studyPanel()
            }
        }
    }

    private func sectionBreak(_ sitting: ExamSitting) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            StudyHeading(title: "Section complete", icon: "flag.checkered")
            Text("Next: \(sitting.section.title)").font(.headline)
            Text("\(sitting.section.items.count) questions · \(clock(sitting.section.seconds))")
                .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
        }.studyPanel()
    }

    private func results(_ sitting: ExamSitting) -> some View {
        let result = sitting.result
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 9) {
                StudyHeading(title: "Your score", icon: "checklist", font: .headline)
                ScoreDial(score: result.correct, total: result.total)
                Text("\(result.correct) of \(result.total) right").font(.title.bold()).accessibilityAddTraits(.isHeader)
                Label("\(result.unanswered) unanswered", systemImage: "circle.dashed")
                    .foregroundStyle(StudyPalette.secondaryInk)
                if sitting.paper.penalty > 0 {
                    Text("Score after penalties: \(result.fraction.formatted(.percent.precision(.fractionLength(0))))").font(.subheadline)
                }
                if let pass = sitting.paper.passMark {
                    Text("Practice benchmark: \(pass.formatted(.percent.precision(.fractionLength(0))))")
                        .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                }
                Text("Average time: \(clock(result.secondsPerQuestion)) per question")
                    .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
            }.studyPanel()
            if !result.bySubject.isEmpty {
                StudyHeading(title: "By subject", icon: "chart.bar", font: .headline)
                ForEach(result.bySubject) { row in
                    HStack {
                        Text(row.subject)
                        Spacer()
                        Text("\(row.correct)/\(row.total)").monospacedDigit()
                    }.studyPanel(depth: .recessed)
                }
            }
        }
    }

    private func paperStatus(_ sitting: ExamSitting) -> some View {
        let displayed = sitting.checkpoint.position + 1
        let total = sitting.section.items.count
        let share = 1 - sitting.checkpoint.remaining / sitting.section.seconds
        let pace = min(total, max(0, Int(Double(total) * share)))
        return VStack(alignment: .leading, spacing: 7) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("\(sitting.section.title) · \(displayed) of \(total)").fixedSize()
                    Spacer(minLength: 7)
                    timer(sitting.checkpoint.remaining).fixedSize()
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(sitting.section.title) · \(displayed) of \(total)")
                    timer(sitting.checkpoint.remaining)
                }
            }.font(.subheadline.bold())
            ProgressView(value: Double(sitting.answeredInSection), total: Double(total))
                .progressViewStyle(StudyProgressStyle())
                .accessibilityLabel("Answers in this section")
                .accessibilityValue("\(sitting.answeredInSection) of \(total)")
            if pace > 1 {
                Text("Pace target: question \(pace)").font(.caption).foregroundStyle(StudyPalette.secondaryInk)
            }
        }
        .frame(maxWidth: 620).padding(.horizontal, 20).padding(.vertical, 8)
        .frame(maxWidth: .infinity).background(theme.canvas)
    }

    private func timer(_ seconds: TimeInterval) -> some View {
        Label(clock(seconds), systemImage: "timer").monospacedDigit().foregroundStyle(theme.ink)
            .accessibilityLabel("Section time remaining")
            .accessibilityValue(clock(seconds))
            .accessibilityIdentifier("exam.mockClock")
    }

    private func questionBody(_ sitting: ExamSitting) -> some View {
        let item = sitting.current
        let marked = sitting.checkpoint.highlights[item.id, default: []]
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                if sitting.checkpoint.flagged.contains(item.id) {
                    Label("Flagged", systemImage: "flag.fill").font(.caption.bold()).foregroundStyle(theme.ink)
                }
                if highlighting {
                    Text("Tap a passage to highlight it.").font(.caption).foregroundStyle(StudyPalette.secondaryInk)
                    ForEach(Array(item.stemPieces.enumerated()), id: \.offset) { index, piece in
                        Button { change { $0.toggleHighlight(index) } } label: {
                            Text(piece.trimmed).frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(StudyButtonStyle(selected: marked.contains(index)))
                    }
                } else {
                    StudyArtworkHeader(artwork: .exam) {
                        Text(highlightedStem(item, marked: marked)).font(.title3.bold())
                            .accessibilityAddTraits(.isHeader)
                    }
                }
                if let image = item.question.image { StudyPicture(data: image) }
            }.studyPanel()
            ForEach(Array(item.optionOrder.enumerated()), id: \.offset) { index, original in
                let crossed = sitting.checkpoint.struck[item.id, default: []].contains(original)
                Button { change { $0.choose(original) } } label: {
                    HStack(spacing: 10) {
                        AnswerMarker(index: index)
                        Text(item.question.options[original]).strikethrough(crossed)
                            .foregroundStyle(crossed ? StudyPalette.secondaryInk : Color.primary)
                        Spacer(minLength: 0)
                    }
                }
                .buttonStyle(StudyButtonStyle(selected: sitting.checkpoint.selected[item.id] == original))
                .accessibilityAddTraits(sitting.checkpoint.selected[item.id] == original ? .isSelected : [])
                .accessibilityValue(crossed ? "Eliminated" : "")
                .accessibilityIdentifier("exam.mockOption.\(index)")
                .contextMenu {
                    Button(crossed ? "Restore option" : "Cross out", systemImage: crossed ? "arrow.uturn.backward" : "strikethrough") {
                        change { $0.toggleStrike(original) }
                    }
                }
            }
        }
    }

    private func highlightedStem(_ item: ExamPaperItem, marked: Set<Int>) -> AttributedString {
        var result = AttributedString()
        for (index, piece) in item.stemPieces.enumerated() {
            var text = AttributedString(piece)
            if marked.contains(index) { text.backgroundColor = theme.wash }
            result += text
        }
        return result
    }

    @ViewBuilder private var paperActions: some View {
        if active, let sitting {
            if sitting.finished {
                let missed = sitting.paper.items.filter { sitting.checkpoint.selected[$0.id] != $0.question.key }
                if missed.isEmpty {
                    Button("Done", systemImage: "checkmark") { active = false }
                        .buttonStyle(StudyButtonStyle(prominent: true))
                } else {
                    NavigationLink {
                        Quiz(title: "Review paper", questions: missed.map(\.question),
                             subjectsByQuestion: Dictionary(uniqueKeysWithValues: missed.map { ($0.id, $0.subject) }))
                    } label: {
                        Label("Practise missed questions", systemImage: "arrow.counterclockwise")
                    }.buttonStyle(StudyButtonStyle(prominent: true))
                }
            } else if sitting.checkpoint.onBreak {
                Button("Start next section", systemImage: "play.fill") { change { $0.beginSection() } }
                    .buttonStyle(StudyButtonStyle(prominent: true))
            } else {
                HStack(spacing: 8) {
                    Menu {
                        Button("Question list", systemImage: "square.grid.3x3") { navigator = true }
                        Button(sitting.checkpoint.flagged.contains(sitting.current.id) ? "Remove flag" : "Flag question",
                               systemImage: "flag") { change { $0.toggleFlag() } }
                        Button(highlighting ? "Done highlighting" : "Highlight stem", systemImage: "highlighter") {
                            highlighting.toggle()
                        }
                        Button("Pause and exit", systemImage: "pause") { stopClock(); active = false }
                        Button("Finish section", systemImage: "checkmark") { confirm = true }
                    } label: {
                        Label("Paper options", systemImage: "ellipsis.circle").labelStyle(.iconOnly).frame(minWidth: 22)
                    }.buttonStyle(StudyButtonStyle(compact: true))
                    Button("Previous question", systemImage: "chevron.left") {
                        change { $0.jump(to: $0.checkpoint.position - 1) }
                    }.labelStyle(.iconOnly).buttonStyle(StudyButtonStyle(compact: true))
                        .disabled(sitting.checkpoint.position == 0)
                    let isLast = sitting.checkpoint.position == sitting.section.items.count - 1
                    Button(isLast ? "Finish section" : "Next",
                           systemImage: isLast ? "checkmark" : "chevron.right") {
                        if isLast { confirm = true }
                        else { change { $0.jump(to: $0.checkpoint.position + 1) } }
                    }.buttonStyle(StudyButtonStyle(prominent: true))
                }
            }
        } else {
            HStack(spacing: 8) {
                if let sitting {
                    Button(sitting.finished ? "Last results" : "Resume", systemImage: sitting.finished ? "chart.bar" : "play.fill") {
                        active = true
                    }.buttonStyle(StudyButtonStyle(prominent: !sitting.finished))
                        .accessibilityIdentifier("exam.resumeMock")
                }
                if sitting?.finished != false || pool.count >= minimum {
                    Button(sitting == nil ? (scoped ? "Start timed practice" : "Start mock") : "New paper",
                           systemImage: sitting == nil ? "play.fill" : "plus") {
                        if sitting?.finished == false { replacing = true }
                        else { start() }
                    }.buttonStyle(StudyButtonStyle(prominent: sitting?.finished != false))
                        .disabled(!loaded || pool.count < minimum)
                        .accessibilityIdentifier("exam.startMock")
                }
            }
        }
    }

    private func questionNavigator(_ sitting: ExamSitting) -> some View {
        NavigationStack {
            StudyPage(title: "Questions in this section", artwork: .exam, artPlacement: .active) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 8)], spacing: 8) {
                    ForEach(Array(sitting.section.items.enumerated()), id: \.offset) { index, item in
                        let answered = sitting.checkpoint.selected[item.id] != nil
                        let flagged = sitting.checkpoint.flagged.contains(item.id)
                        Button {
                            change { $0.jump(to: index) }
                            navigator = false
                        } label: {
                            StudyChoiceLabel(title: "\(index + 1)", icon: flagged ? "flag.fill" : answered ? "checkmark.circle" : "circle")
                        }
                        .buttonStyle(StudyButtonStyle(selected: index == sitting.checkpoint.position, compact: true))
                        .accessibilityLabel("Question \(index + 1)")
                        .accessibilityValue(flagged ? (answered ? "Answered, flagged" : "Unanswered, flagged") : answered ? "Answered" : "Unanswered")
                    }
                }
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { navigator = false } } }
        }
    }

    private func start() {
        guard let paper, let newPaper = ExamPaper.assemble(spec: paper, pool: pool, exam: exam, minimum: minimum) else { return }
        let new = ExamSitting(paper: newPaper)
        do {
            try store.start(new)
            withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
                sitting = new
                active = true
            }
        } catch { self.error = "The paper couldn’t be saved. Free some storage and try again." }
    }

    private func closeSection() {
        change { $0.closeSection(at: .now) }
        navigator = false
    }

    private func stopClock() {
        tick()
        clockSample = nil
    }

    private func tick() {
        guard clockSample != nil else { return }
        change { _ in }
    }

    private func change(_ update: (inout ExamSitting) -> Void) {
        guard let current = sitting, !current.finished else { return }
        var next = current
        let now = Date.now
        if let clockSample {
            next.elapse(max(0, now.timeIntervalSince(clockSample)), now: now)
            self.clockSample = next.finished || next.checkpoint.onBreak ? nil : now
        }
        // A clock expiry locks the previous section before another action can be applied.
        if next.checkpoint.section == current.checkpoint.section, !next.finished { update(&next) }
        guard next.checkpoint != current.checkpoint else { return }
        do {
            try store.save(next.checkpoint, replacing: current.checkpoint)
            if next.finished || next.checkpoint.onBreak {
                withAnimation(reduceMotion ? nil : StudyMotion.navigation) { sitting = next }
                navigator = false
                confirm = false
                clockSample = nil
                if next.finished { record(next) }
            } else {
                sitting = next
            }
        } catch {
            active = false
            clockSample = nil
            self.error = "The paper changed or couldn’t be saved. Open Mock paper again to restore the last saved position."
        }
    }

    private func record(_ sitting: ExamSitting) {
        guard let stamp = sitting.checkpoint.finishedAt else { return }
        let posted = Set(history.snapshot.events.filter { $0.date == stamp }.map(\.questionID))
        let events = sitting.result.marks.compactMap { mark -> AnswerEvent? in
            guard mark.picked != nil, !posted.contains(mark.questionId) else { return nil }
            return AnswerEvent(questionID: mark.questionId, subject: mark.subject, correct: mark.correct, confidence: nil, date: stamp)
        }
        guard !events.isEmpty else { return }
        history.update { $0.events.append(contentsOf: events) }
    }

    private func clock(_ value: TimeInterval) -> String {
        let seconds = max(0, Int(value.rounded(.up)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
