import SwiftData
import SwiftUI

struct ExamStudyLibrary {
    let questions: [ExamQuestion]
    let materials: [MaterialSet]

    init(sets: [QuestionSet], materials: [MaterialSet], examples: Bool) {
        var indexed = sets.flatMap { set in
            set.questions.map { ExamQuestion(question: $0, subject: set.subject ?? set.title, notes: set.lectureNotes) }
        }
        if examples {
            indexed += StudyExamples.questions.map { ExamQuestion(question: $0, subject: "Anatomy") }
        }
        var seen = Set<UUID>()
        questions = indexed.filter { seen.insert($0.question.id).inserted }
        self.materials = materials + (examples ? StudyExamples.materials : [])
    }

    @MainActor
    func eligibleQuestions(_ history: StudyHistory) -> [ExamQuestion] {
        questions.filter {
            history.verification(for: AccuracyItem($0.question, source: $0.notes))?.grade != .flagged
        }
    }

    var subjects: [String] {
        Set(questions.map(\.subject) + materials.map(\.subject)).sorted()
    }

    var coverageItems: [CoverageEngine.Item] {
        let practice = questions.map {
            let question = $0.question
            let answer = question.options.indices.contains(question.key) ? question.options[question.key] : ""
            return CoverageEngine.item("\(question.stem) \(answer) \(question.explanation)",
                                       practice: true, question: question.id)
        }
        var seenNotes = Set<String>()
        let notes = (questions.compactMap(\.notes) + materials.compactMap(\.lectureNotes))
            .filter { seenNotes.insert($0).inserted }
            .flatMap { $0.components(separatedBy: "\n\n") }
            .map { CoverageEngine.item($0, practice: false) }
        let items = materials.flatMap { set -> [CoverageEngine.Item] in
            switch set.material {
            case .cards(let cards):
                return cards.map { CoverageEngine.item("\($0.front) \($0.back) \($0.why)", practice: true) }
            case .cases(let patients):
                return patients.map { patient in
                    CoverageEngine.item("\(patient.presentation) \(patient.teaching) \(patient.actions.map(\.result).joined(separator: " "))",
                                        practice: true)
                }
            case .osce(let stations):
                return stations.map { CoverageEngine.item("\($0.title) \($0.steps.joined(separator: " "))", practice: true) }
            case .audio(let lines):
                return stride(from: 0, to: lines.count, by: 20).map { start in
                    CoverageEngine.item(lines[start..<min(start + 20, lines.count)].joined(separator: " "), practice: false)
                }
            }
        }
        return practice + notes + items
    }

    func matching(_ topic: SyllabusSubtopic) -> [ExamQuestion] {
        let keys = topic.keywords.map(CoverageEngine.Keyword.init)
        return questions.filter { entry in
            let question = entry.question
            let answer = question.options.indices.contains(question.key) ? question.options[question.key] : ""
            let item = CoverageEngine.item("\(question.stem) \(answer) \(question.explanation)", practice: true)
            return keys.contains { $0.matches(item) }
        }
    }
}

struct ExamPrepScreen: View {
    @Query(sort: \QuestionSet.created, order: .reverse) private var sets: [QuestionSet]
    @Query(sort: \SavedMaterial.created, order: .reverse) private var records: [SavedMaterial]
    @AppStorage("showExamples") private var examples = true
    @AppStorage(StudyExamSettings.primaryKey) private var examID = ""
    @AppStorage(StudyExamSettings.secondaryKey) private var secondaryID = ""
    @Environment(StudyHistory.self) private var history

    private var library: ExamStudyLibrary {
        ExamStudyLibrary(sets: sets, materials: records.compactMap(\.material), examples: examples)
    }

    var body: some View {
        let library = library
        let exam = ExamCatalog.exam(examID)
        let secondary = ExamCatalog.exam(secondaryID)
        StudyPage(title: "Exam prep", artwork: .exam) {
            examGroup("Plan") {
                NavigationLink { ExamTrackScreen() } label: {
                    StudyRow(title: "Your exam", detail: exam?.name ?? "General revision", icon: "graduationcap")
                }
                .accessibilityIdentifier("exam.track")
                NavigationLink { RevisionPlanScreen(presentsDone: false, showsExamLink: false) } label: {
                    StudyRow(title: "Focus & goals", detail: "Timer, exam date and daily target", icon: "timer")
                }
            }
            examGroup("Practice") {
                NavigationLink { TimedPaperScreen(questions: [], entries: library.eligibleQuestions(history)) } label: {
                    StudyRow(title: "Mock paper", detail: "Timed sections with saved progress", icon: "timer")
                }
                .accessibilityIdentifier("exam.mock")
                NavigationLink { CustomStudySessionScreen(library: library) } label: {
                    StudyRow(title: "Custom session", detail: "Filter questions or cards", icon: "line.3.horizontal.decrease.circle")
                }
                NavigationLink { SymptomBlockScreen(questions: library.eligibleQuestions(history)) } label: {
                    StudyRow(title: "Symptom blocks", detail: "Practise similar presentations", icon: "stethoscope")
                }
            }
            examGroup("Readiness") {
                NavigationLink { SyllabusCoverageScreen(library: library, exam: exam, secondary: secondary) } label: {
                    StudyRow(title: "Syllabus", detail: "Find gaps and practise a topic", icon: "list.bullet.rectangle")
                }
                .accessibilityIdentifier("exam.syllabus")
                NavigationLink { ExamPacingScreen(exam: exam) } label: {
                    StudyRow(title: "Exam-day pacing", detail: "See time checkpoints", icon: "speedometer")
                }
                ExamReadinessCard(library: library)
            }
            examGroup("Reference") {
                NavigationLink { WardPocketScreen(initial: .labs) } label: {
                    StudyRow(title: "Ward Pocket", detail: "Check exam reference ranges", icon: "cross.case")
                }
            }
        }
        .studyMode(.questions)
    }

    private func examGroup<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content()
        }
        .buttonStyle(StudyButtonStyle())
    }
}

private struct ExamTrackScreen: View {
    @AppStorage(StudyExamSettings.primaryKey) private var examID = ""
    @AppStorage(StudyExamSettings.secondaryKey) private var secondaryID = ""
    @AppStorage(ExamTrack.storageKey) private var track = ExamTrack.general.rawValue

    var body: some View {
        StudyPage(title: "Your exam", artwork: .examTarget, artPlacement: .active) {
            examButton(nil)
            ForEach(ExamCatalog.byRegion) { group in
                StudyHeading(title: group.region.title, icon: "globe", font: .headline)
                ForEach(group.exams) { exam in examButton(exam) }
            }
            if !examID.isEmpty {
                Picker("Second exam (optional)", selection: $secondaryID) {
                    Text("None").tag("")
                    ForEach(ExamCatalog.all.filter { $0.id != examID }) { exam in
                        Text(exam.name).tag(exam.id)
                    }
                }.studyPanel(depth: .recessed)
            }
        }
    }

    private func examButton(_ exam: TargetExam?) -> some View {
        let selected = examID == (exam?.id ?? "")
        return Button {
            let id = exam?.id ?? ""
            if id.isEmpty || id == secondaryID { secondaryID = "" }
            examID = id
            track = exam?.family.rawValue ?? ExamTrack.general.rawValue
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(exam?.name ?? "General revision").font(.headline)
                    if let exam {
                        let pace = exam.sections.first.map { "\($0.questions) questions · \($0.minutes) min" }
                        if let pace { Text(pace).font(.subheadline).foregroundStyle(StudyPalette.secondaryInk) }
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").accessibilityHidden(true)
            }
        }.buttonStyle(StudyButtonStyle(selected: selected))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ExamReadinessCard: View {
    let library: ExamStudyLibrary
    @Environment(StudyHistory.self) private var history
    @Environment(\.studyTheme) private var theme
    @AppStorage(StudyExamSettings.primaryKey) private var examID = ""

    var body: some View {
        let recent = Array(history.snapshot.events.sorted { $0.date > $1.date }.prefix(Readiness.window))
        VStack(alignment: .leading, spacing: 10) {
            StudyHeading(title: "Readiness estimate", icon: "gauge", font: .headline)
            if let estimate = estimate(recent) {
                Text("\(percent(estimate.low))–\(percent(estimate.high))")
                    .font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(theme.ink)
                Text("Practice estimate from \(estimate.answers) recent answers and your review queue.")
                    .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                if !estimate.levers.isEmpty {
                    Text("Practise next").font(.subheadline.bold())
                    ForEach(estimate.levers) { lever in
                        let picks = library.eligibleQuestions(history).filter { $0.subject == lever.subject }
                        if !picks.isEmpty {
                            NavigationLink {
                                Quiz(title: lever.subject, questions: Array(picks.prefix(20)).map(\.question), subject: lever.subject)
                            } label: {
                                Label(lever.subject, systemImage: "scope")
                            }.buttonStyle(StudyButtonStyle(compact: true))
                        }
                    }
                }
            } else {
                Text("Answer \(Readiness.minimumAnswers - recent.count) more questions to see an estimate.")
                    .foregroundStyle(StudyPalette.secondaryInk)
                ProgressView(value: Double(recent.count), total: Double(Readiness.minimumAnswers))
                    .progressViewStyle(StudyProgressStyle())
                    .accessibilityLabel("Answers for estimate")
                    .accessibilityValue("\(recent.count) of \(Readiness.minimumAnswers)")
            }
        }.studyPanel()
    }

    private func estimate(_ recent: [AnswerEvent]) -> ReadinessEstimate? {
        let history = Dictionary(grouping: recent, by: \.subject)
        let groups = Dictionary(grouping: library.questions, by: \.subject)
        let stats = groups.map { subject, questions in
            let answers = history[subject] ?? []
            return ExamSubjectStats(subject: subject, questions: questions.count, answered: answers.count,
                                    right: answers.filter(\.correct).count)
        }
        let due = self.history.due(in: library.materials, at: .now).count
        let exam = ExamCatalog.exam(examID)
        return Readiness.estimate(recent: recent.map(\.correct), subjects: stats, dueCards: due,
                                  passMark: exam?.passMark ?? 0.60)
    }

    private func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }
}

private struct SyllabusCoverageScreen: View {
    let library: ExamStudyLibrary
    let exam: TargetExam?
    let secondary: TargetExam?
    @Environment(StudyHistory.self) private var history
    @State private var coverage: [AreaCoverage]?
    @State private var gapsOnly = true
    @State private var search = ""

    var body: some View {
        StudyPage(title: "Syllabus", artwork: .syllabus, artPlacement: .active) {
            if let coverage {
                let topics = coverage.flatMap(\.subtopics)
                VStack(alignment: .leading, spacing: 9) {
                    StudyHeading(title: exam?.shortName ?? "General revision", icon: "list.bullet.rectangle", font: .headline)
                    Text("\(topics.filter { $0.status == .covered }.count) covered · \(topics.filter { $0.status == .thin }.count) thin · \(topics.filter { $0.status == .notCovered }.count) missing")
                        .font(.subheadline.weight(.semibold))
                    Text("Keyword estimate from \(exam?.blueprintSource ?? Syllabus.blueprint(for: .general)).")
                        .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                    Picker("Show topics", selection: $gapsOnly) {
                        Text("Gaps only").tag(true)
                        Text("All topics").tag(false)
                    }.pickerStyle(.segmented)
                }.studyPanel()
                let areas = filtered(coverage)
                if areas.isEmpty {
                    StudyEmptyState(title: "No matching topics", icon: "magnifyingglass")
                }
                ForEach(areas) { area in
                    DisclosureGroup {
                        VStack(spacing: 8) {
                            ForEach(area.subtopics) { topic in
                                NavigationLink {
                                    GapDrillScreen(topic: topic, exam: exam, library: library)
                                } label: {
                                    StudyRow(title: topic.subtopic.name, detail: detail(topic), icon: "scope")
                                }.buttonStyle(StudyButtonStyle())
                            }
                        }.padding(.top, 9)
                    } label: {
                        Text(area.area.name).font(.headline)
                    }.studyPanel(depth: .recessed)
                }
            } else { ProgressView("Checking your library…") }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a topic")
        .task {
            let areas = exam.map { ExamBlueprint.syllabus(ExamBlueprint.plan(primary: $0, secondary: secondary)) }
                ?? Syllabus.areas(for: .general)
            let history = Dictionary(grouping: self.history.snapshot.events, by: \.questionID)
                .mapValues { $0.map(\.correct) }
            let items = library.coverageItems
            let latest = await Task.detached(priority: .userInitiated) {
                CoverageEngine.assess(items: items, history: history, areas: areas)
            }.value
            if !Task.isCancelled { coverage = latest }
        }
    }

    private func filtered(_ areas: [AreaCoverage]) -> [AreaCoverage] {
        let query = search.trimmed
        return areas.compactMap { area in
            let topics = area.subtopics.filter { topic in
                let matches = query.isEmpty || area.area.name.localizedCaseInsensitiveContains(query)
                    || topic.subtopic.name.localizedCaseInsensitiveContains(query)
                return matches && (!gapsOnly || topic.status != .covered)
            }
            return topics.isEmpty ? nil : AreaCoverage(area: area.area, subtopics: topics)
        }
    }

    private func detail(_ topic: SubtopicCoverage) -> String {
        var parts = [topic.status.label, "\(topic.practice) practice items"]
        if let accuracy = topic.accuracy, topic.answered >= CoverageEngine.weakAnswers {
            parts.append(accuracy.formatted(.percent.precision(.fractionLength(0))) + " right")
        }
        return parts.joined(separator: " · ")
    }
}

private struct GapDrillScreen: View {
    let topic: SubtopicCoverage
    let exam: TargetExam?
    let library: ExamStudyLibrary
    @Environment(StudyHistory.self) private var history
    @Environment(\.modelContext) private var store
    @Environment(GenerationQueue.self) private var jobs
    @Environment(\.dismiss) private var dismiss
    @State private var notes = ""
    @State private var error: String?
    @State private var request: UUID?
    @State private var submitting = false
    @State private var draft: [Question] = []
    @State private var draftSource: String?
    @State private var saved = false
    @State private var held = 0

    var body: some View {
        let found = library.matching(topic.subtopic)
            .filter { history.verification(for: AccuracyItem($0.question, source: $0.notes))?.grade != .flagged }
        StudyPage(title: "Topic drill", artwork: .questions, artPlacement: .active) {
            VStack(alignment: .leading, spacing: 8) {
                StudyHeading(title: topic.subtopic.name, icon: "scope")
                Text("\(topic.area) · \(topic.status.label)")
                    .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                if !found.isEmpty {
                    NavigationLink {
                        Quiz(title: topic.subtopic.name, questions: found.map(\.question), subject: topic.area,
                             subjectsByQuestion: Dictionary(uniqueKeysWithValues: found.map { ($0.question.id, $0.subject) }))
                    } label: {
                        Label("Practise \(found.count) saved questions", systemImage: "play.fill")
                    }.buttonStyle(StudyButtonStyle())
                }
            }.studyPanel()
            if draft.isEmpty {
                TextField("Add study material (optional)", text: $notes, axis: .vertical)
                    .lineLimit(4...8)
                    .recessedStudyField()
                    .accessibilityIdentifier("exam.gapMaterial")
                if let job = jobs.ticket(request) {
                    StudyMotionClip(.generation, playing: job.phase != .failed && job.phase != .ready)
                        .frame(maxWidth: .infinity).frame(height: 112)
                    Text(job.message ?? job.phase.label).font(.headline)
                }
            } else {
                StudyHeading(title: "Review the draft", icon: "checklist", font: .headline)
                if held > 0 {
                    Label("\(held) items held by accuracy checks", systemImage: "exclamationmark.shield")
                        .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                }
                ForEach(draft) { question in
                    DisclosureGroup {
                        Text(question.options[question.key]).font(.headline)
                        if !question.explanation.isEmpty { Text(question.explanation) }
                    } label: {
                        Text(question.stem)
                    }.studyPanel(depth: .recessed)
                    AccuracyControl(item: AccuracyItem(question, source: draftSource))
                }
            }
            if let error { Label(error, systemImage: "exclamationmark.circle") }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StudyActionArea {
                if draft.isEmpty {
                    if request == nil {
                        Button("Generate drill", systemImage: "sparkles") { beginDrill() }
                            .buttonStyle(StudyButtonStyle(prominent: true))
                            .disabled(submitting)
                            .accessibilityIdentifier("exam.generateGap")
                    } else {
                        Button("Keep studying", systemImage: "chevron.backward") { dismiss() }
                            .buttonStyle(StudyButtonStyle(prominent: true))
                        Button("Edit material", systemImage: "pencil") {
                            if let request { try? jobs.discard(request) }
                            request = nil
                        }
                            .buttonStyle(StudyButtonStyle())
                    }
                } else {
                    HStack(spacing: 8) {
                        Button(saved ? "Saved" : "Save", systemImage: "tray.and.arrow.down", action: save)
                            .buttonStyle(StudyButtonStyle(compact: true))
                            .disabled(saved)
                        NavigationLink {
                            Quiz(title: topic.subtopic.name, questions: draft, subject: topic.area, lecture: draftSource)
                        } label: {
                            Label("Start drill", systemImage: "play.fill")
                        }.buttonStyle(StudyButtonStyle(prominent: true))
                    }
                }
            }
        }
        .onChange(of: jobs.ticket(request)?.phase, initial: true) { _, phase in
            guard let id = request, phase == .ready else { return }
            do {
                let payload = try jobs.setup(id).payload
                let reply = try jobs.result(id, for: payload)
                guard let generated = reply.draft else { return }
                let prepared = try generated.prepare(for: .questions, questionLimit: 8)
                draft = prepared.questions ?? []
                held = reply.held?.count ?? 0
                draftSource = payload.input
                history.record(Array(zip(draft.map { AccuracyItem($0, source: payload.input) }, reply.verification ?? [])))
            } catch { self.error = error.localizedDescription }
        }
    }

    private func beginDrill() {
        guard !submitting else { return }
        error = nil
        let outline = "Syllabus topic: \(topic.subtopic.name). Area: \(topic.area). Related concepts: \(topic.subtopic.keywords.joined(separator: ", "))."
        let material = [outline, notes.trimmed].filter { !$0.isEmpty }.joined(separator: "\n\n")
        guard material.utf16.count <= StudyAssistant.inputLimit else {
            error = "Shorten your study material and try again."
            request = nil
            return
        }
        let style = exam.map { "Match \($0.name)'s level and conventions. \($0.conventions)." } ?? ""
        let options = MCQGenerationOptions(count: 8, difficulty: .medium,
            customPrompt: "Build a focused drill on \(topic.subtopic.name). \(style)")
        let payload = StudyAssistant.payload(task: .generate, input: material, mode: .questions, mcq: options)
        let setup = GenerationSetup(payload: payload, name: topic.subtopic.name, subject: topic.area,
                                    customText: options.customPrompt ?? "")
        submitting = true
        Task {
            defer { submitting = false }
            do { request = try await jobs.enqueue(setup) }
            catch { self.error = error.localizedDescription }
        }
    }

    private func save() {
        do {
            if let request, try CreatedStudySet.saved(job: request, mode: .questions, in: store) != nil {
                try jobs.discard(request)
            } else {
                let set = QuestionSet(title: topic.subtopic.name, questions: draft)
                set.libraryID = request
                set.subject = topic.area
                set.lectureNotes = draftSource
                store.insert(set)
                try store.save()
                if let request { try? jobs.discard(request) }
            }
            saved = true
        } catch {
            store.rollback()
            self.error = "Couldn’t save this drill."
        }
    }
}

private struct ExamPacingScreen: View {
    let exam: TargetExam?

    var body: some View {
        let paper = exam.flatMap { MockFormat.papers(for: $0, blocks: 1).first } ?? MockFormat.papers(for: .general)[0]
        StudyPage(title: "Exam-day pacing", artwork: .pacing, artPlacement: .active) {
            VStack(alignment: .leading, spacing: 8) {
                StudyHeading(title: exam?.name ?? paper.title, icon: "speedometer")
                Text(paper.note).foregroundStyle(StudyPalette.secondaryInk)
            }.studyPanel()
            ForEach(Array(paper.sections.enumerated()), id: \.offset) { _, section in
                VStack(alignment: .leading, spacing: 10) {
                    StudyHeading(title: section.title, icon: "timer", font: .headline)
                    ForEach(checkpoints(section), id: \.self) { minute in
                        HStack {
                            Text("By \(minute) min")
                            Spacer()
                            Text("Question \(MockPacing.target(elapsed: Double(minute * 60), questions: section.questions, minutes: section.minutes))")
                                .font(.subheadline.bold().monospacedDigit())
                        }
                    }
                }.studyPanel(depth: .recessed)
            }
            Label(MockMarking.guessAdvice(exam: exam?.shortName ?? "This practice paper", marking: exam?.negativeMarking,
                                         options: exam?.options ?? 4), systemImage: "lightbulb")
                .studyPanel()
        }
    }

    private func checkpoints(_ section: MockSectionSpec) -> [Int] {
        let spacing = max(5, (section.minutes / 4 / 5) * 5)
        return Array(stride(from: spacing, to: section.minutes, by: spacing)) + [section.minutes]
    }
}

private struct SymptomBlockScreen: View {
    let questions: [ExamQuestion]

    var body: some View {
        let index = Dictionary(questions.map { ($0.question.id, $0) }, uniquingKeysWith: { first, _ in first })
        let items = index.values.compactMap { entry -> SymptomBlocks.Item? in
            let question = entry.question
            guard question.options.indices.contains(question.key) else { return nil }
            return SymptomBlocks.Item(id: question.id, stem: question.stem, answer: question.options[question.key])
        }
        let blocks = SymptomBlocks.blocks(items, includeThin: true)
        StudyPage(title: "Symptom blocks", artwork: .symptomBlocks, artPlacement: .active) {
            Text("Compare different causes of the same symptom across your questions.")
                .foregroundStyle(StudyPalette.secondaryInk)
            if blocks.isEmpty {
                StudyEmptyState(title: "No symptom blocks yet", icon: "stethoscope",
                    detail: "A block needs six questions with at least three different answers.")
            }
            ForEach(blocks) { block in
                let ready = block.ids.count >= SymptomBlocks.minimumQuestions && block.causes >= SymptomBlocks.minimumCauses
                let description = "\(block.ids.count) questions · \(block.causes) answers"
                if ready {
                    NavigationLink {
                        let ids = Set(block.ids)
                        let picked = SymptomBlocks.interleaved(items.filter { ids.contains($0.id) }).compactMap { index[$0.id] }
                        Quiz(title: block.presentation.blockTitle, questions: picked.map(\.question),
                            subjectsByQuestion: Dictionary(uniqueKeysWithValues: picked.map { ($0.question.id, $0.subject) }))
                    } label: {
                        StudyRow(title: block.presentation.name, detail: description, icon: block.presentation.symbol)
                    }.buttonStyle(StudyButtonStyle())
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(block.presentation.name, systemImage: block.presentation.symbol).font(.headline)
                        Text("\(description) · Needs 6 questions and 3 different answers")
                            .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                    }.studyPanel(depth: .recessed)
                }
            }
        }
    }
}

private struct CustomStudySessionScreen: View {
    private enum Include: String, CaseIterable {
        case both = "Both", questions = "Questions", cards = "Cards"
    }

    let library: ExamStudyLibrary
    @Environment(StudyHistory.self) private var history
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var include = Include.both
    @State private var topic = ""
    @State private var subject = ""
    @State private var recentMisses = false
    @State private var myFlags = false
    @State private var accuracyFlags = false
    @State private var dueOnly = false
    @State private var limit = 20

    var body: some View {
        let session = buildSession()
        StudyPage(title: "Custom session", artwork: .customSession, artPlacement: .active) {
            VStack(alignment: .leading, spacing: 11) {
                StudyHeading(title: "Study material", icon: "line.3.horizontal.decrease.circle", font: .headline)
                Picker("Include", selection: $include) {
                    ForEach(Include.allCases, id: \.self) { type in Text(type.rawValue).tag(type) }
                }.pickerStyle(.segmented)
                TextField("Search your material", text: $topic).recessedStudyField()
                Picker("Subject", selection: $subject) {
                    Text("All subjects").tag("")
                    ForEach(library.subjects, id: \.self) { subject in Text(subject).tag(subject) }
                }
                Stepper(value: $limit, in: 5...60, step: 5) { Text("Up to \(limit) items") }
            }.studyPanel()
            VStack(alignment: .leading, spacing: 10) {
                StudyHeading(title: "Filters", icon: "line.3.horizontal.decrease", font: .headline)
                if include != .cards {
                    Toggle("Missed questions this week", isOn: $recentMisses)
                    Toggle("Questions I flagged", isOn: $myFlags)
                }
                if include != .questions { Toggle("Only cards due now", isOn: $dueOnly) }
                Toggle("Accuracy flagged or needs checking", isOn: $accuracyFlags)
            }.studyPanel(depth: .recessed)
            if session.questions.isEmpty && session.cards.isEmpty {
                StudyEmptyState(title: "No matching material", icon: "magnifyingglass",
                                detail: "Change a filter or add material to your library.")
            }
        }
        .onChange(of: include) { _, value in
            if value == .cards { recentMisses = false; myFlags = false }
            if value == .questions { dueOnly = false }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !session.questions.isEmpty || !session.cards.isEmpty {
                StudyActionArea {
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                    layout {
                        if !session.questions.isEmpty {
                            NavigationLink {
                                Quiz(title: "Custom quiz", questions: session.questions.map(\.question),
                                     subjectsByQuestion: Dictionary(uniqueKeysWithValues: session.questions.map { ($0.question.id, $0.subject) }))
                            } label: {
                                Label("Quiz · \(session.questions.count)", systemImage: "play.fill")
                            }.buttonStyle(StudyButtonStyle(prominent: true))
                        }
                        if !session.cards.isEmpty {
                            NavigationLink {
                                CardReviewScreen(title: "Custom review", decks: library.materials, cards: session.cards,
                                                 includeSelectedNotDue: !dueOnly)
                            } label: {
                                Label("Cards · \(session.cards.count)", systemImage: "rectangle.on.rectangle")
                            }.buttonStyle(StudyButtonStyle(prominent: session.questions.isEmpty))
                        }
                    }
                }
            }
        }
    }

    private func buildSession() -> (questions: [ExamQuestion], cards: [DeckItem]) {
        let words = topic.split(whereSeparator: \.isWhitespace).map(String.init)
        let now = Date.now
        let misses = Dictionary(history.snapshot.events.filter {
            !$0.correct && now.timeIntervalSince($0.date) <= 7 * 86_400
        }.map { ($0.questionID, $0.date) }, uniquingKeysWith: { max($0, $1) })

        let questions = include == .cards ? [] : library.questions.filter { entry in
            let question = entry.question
            let text = "\(entry.subject) \(question.stem) \(question.options.joined(separator: " ")) \(question.explanation)"
            return (subject.isEmpty || entry.subject == subject)
                && matches(text, words: words)
                && (!recentMisses || misses[question.id] != nil)
                && (!myFlags || history.snapshot.flags.contains(question.id))
                && accepts(AccuracyItem(question, source: entry.notes))
        }.sorted { left, right in
            let a = misses[left.question.id] ?? .distantPast
            let b = misses[right.question.id] ?? .distantPast
            return a == b ? left.question.id.uuidString < right.question.id.uuidString : a > b
        }

        let materials = library.materials.filter { subject.isEmpty || $0.subject == subject }
        var seen = Set<UUID>()
        let cards = include == .questions ? [] : history.cards(in: materials).filter { card in
            let review = history.snapshot.reviews[card.id]
            let text = "\(card.deck) \(card.card.front) \(card.card.back) \(card.card.why)"
            return (review?.available(at: now) ?? true)
                && (!dueOnly || (review?.due ?? .distantPast) <= now)
                && matches(text, words: words) && accepts(.card(card.card, source: card.lecture))
                && seen.insert(card.id).inserted
        }
        let questionLimit = min(questions.count, max(limit / 2, limit - cards.count))
        return (Array(questions.prefix(questionLimit)), Array(cards.prefix(limit - questionLimit)))
    }

    private func matches(_ text: String, words: [String]) -> Bool {
        words.allSatisfy { text.localizedCaseInsensitiveContains($0) }
    }

    private func accepts(_ item: AccuracyItem) -> Bool {
        let grade = history.verification(for: item)?.grade
        return accuracyFlags ? grade == .flagged || grade == .check : grade != .flagged
    }
}
