import SwiftData
import SwiftUI

@Model
final class QuestionSet {
    var title: String
    var created: Date
    var questions: [Question]
    var subject: String? = nil
    var lectureNotes: String? = nil
    var libraryID: UUID? = nil
    var folderID: UUID? = nil

    init(title: String, questions: [Question]) {
        self.title = title
        self.created = .now
        self.questions = questions
    }
}

@main
struct Stethoscore: App {
    @UIApplicationDelegateAdaptor(StudyNotificationDelegate.self) private var studyNotifications
    @State private var history = StudyHistory()

    @State private var scanner = LibraryAccuracyScanner()
    @State private var coach = StudyCoach()
    private let storage = StudyLibraryStore()
    @AppStorage(StudyAppearance.key) private var appearance: StudyAppearance = .system

    var body: some Scene {
        WindowGroup {
            LibraryOpening(store: storage)
                .environment(history).environment(scanner).environment(GenerationQueue.shared).environment(coach)
                .preferredColorScheme(appearance.colorScheme)
        }
        .backgroundTask(.appRefresh(LibraryAccuracyScanner.taskIdentifier)) {
            if let container = try? await storage.open() {
                await scanner.refreshInBackground(container: container, history: history)
            }
        }
    }
}

@MainActor
private final class StudyLibraryStore {
    private var opening: Task<ModelContainer, Error>?

    func open() async throws -> ModelContainer {
        if let opening { return try await opening.value }
        let task = Task { () throws -> ModelContainer in
            #if DEBUG
            if let transcript = ProcessInfo.processInfo.environment["STUDY_TEST_TRANSCRIPT"] {
                let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
                let container = try ModelContainer(for: QuestionSet.self, SavedMaterial.self, StudyFolder.self,
                                                   configurations: configuration)
                let set = MaterialSet(title: "Gas exchange notes", subject: "Physiology",
                                      material: .audio(transcript.split(whereSeparator: \.isNewline).map(String.init)))
                container.mainContext.insert(try SavedMaterial(set))
                try container.mainContext.save()
                return container
            }
            #endif
            return try await Task.detached(priority: .userInitiated) {
                try ModelContainer(for: QuestionSet.self, SavedMaterial.self, StudyFolder.self)
            }.value
        }
        opening = task
        return try await task.value
    }
}

private struct LibraryOpening: View {
    let store: StudyLibraryStore
    @State private var result: Result<ModelContainer, Error>?
    @State private var incomingFiles: [IncomingStudyFile] = []
    @State private var openingFinished = false

    var body: some View {
        ZStack {
            switch result {
            case .success(let container):
                StudySystemRoot(incomingFiles: $incomingFiles, openingFinished: openingFinished) {
                    Library().automaticLibraryAccuracy()
                }
                .modelContainer(container)
            case .failure:
                ContentUnavailableView("Library unavailable", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text("Your library could not open. Check available storage and reopen Stethoscore."))
            case nil:
                StudyTheme.menu.canvas.ignoresSafeArea()
                    .accessibilityElement(children: .ignore).accessibilityLabel("Opening your library")
                    .onOpenURL { url in
                        if let route = StudySystemRoute(url: url) {
                            UserDefaults.standard.set(route.rawValue, forKey: StudyNotificationDelegate.routeKey)
                        } else if let file = IncomingStudyFile(url) {
                            incomingFiles.append(file)
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .openingDesk(ready: result != nil, finished: $openingFinished)
        .task {
            guard result == nil else { return }
            do { result = .success(try await store.open()) }
            catch { incomingFiles.removeAll(); result = .failure(error) }
        }
    }
}

private enum LibraryTab: String, CaseIterable {
    case today = "Today", study = "Study", create = "Create", tools = "Tools"

    var symbol: String {
        switch self {
        case .today: "house"
        case .study: "books.vertical"
        case .create: "plus"
        case .tools: "slider.horizontal.3"
        }
    }
}

struct Library: View {
    @Query(sort: \QuestionSet.created, order: .reverse) private var sets: [QuestionSet]
    @Query(sort: \SavedMaterial.created, order: .reverse) private var records: [SavedMaterial]
    @Environment(StudyHistory.self) private var history
    @Environment(StudyCoach.self) private var coach
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @Namespace private var dockSelection
    @Namespace private var libraryFilterSelection
    @AppStorage("examDate") private var examStamp = 0.0
    @AppStorage("dailyGoal") private var dailyGoal = 30
    @AppStorage("showExamples") private var showExamples = true
    @State private var search = ""
    @FocusState private var searching: Bool
    @State private var tab = LibraryTab.today
    @State private var mode: StudyMode?
    @State private var homeLibraryFilter: StudyMode? = nil
    @State private var creatingMode: StudyMode?
    @State private var switchingBack = false
    @State private var navigationSession = UUID()
    @State private var wordmarkCollapse: CGFloat = 0
    @State private var assistant: AssistantLaunch?
    @State private var sheet: Sheet?
    @Environment(GenerationQueue.self) private var jobs
    @State private var reviewingJob: GenerationTicket?
    @State private var pendingEditor = false
    @AppStorage(StudyWalkthrough.pendingKey) private var walkthroughPending = false
    @AppStorage(StudyCoach.checkpointKey) private var walkthroughChapter = ""
    @State private var guide: GuidePresentation?
    @State private var guideFromSettings = false
    @State private var guideDestination: StudyGuideDestination?
    @State private var guideTool: StudyTool?
    @State private var pendingStart: CreatedStudySet?
    @State private var starting: CreatedStudySet?
    @State private var setAction: SetAction?

    private enum GuidePresentation: String, Identifiable {
        case reference
        var id: Self { self }
    }

    private struct SetAction: Identifiable {
        enum Kind { case edit, source, convert }
        let id = UUID()
        let entry: LibraryEntry
        let kind: Kind
    }

    private enum Sheet: String, Identifiable {
        case newSet, newDeck, generateQuestions, questions, plan, dailyQuestion, bedtime, morning
        var id: Self { self }
    }

    private var theme: StudyTheme { mode?.theme ?? .menu }
    private var canvas: Color { theme.canvas }
    private static let scrollSpace = "library.scroll"
    private var compactWordmark: CGFloat {
        let progress = search.trimmed.isEmpty ? wordmarkCollapse : 1
        return progress * progress * (3 - 2 * progress)
    }
    private var materials: [MaterialSet] { records.compactMap(\.material) + (showExamples ? StudyExamples.materials : []) }
    private var libraryEntries: [LibraryEntry] {
        (sets.map(LibraryEntry.question) + records.filter { $0.material != nil }.map(LibraryEntry.material))
            .sorted { $0.created > $1.created }
    }

    private var due: Int { history.due(in: materials, at: .now).count }
    private var allQuestions: [Question] { sets.flatMap(\.questions) + (showExamples ? StudyExamples.questions : []) }
    private var mockPool: [ExamQuestion] {
        ExamStudyLibrary(sets: sets, materials: [], examples: showExamples).eligibleQuestions(history)
    }

    private var accuracySets: [AccuracySet] {
        let questions = sets.map { set in
            (set.created, AccuracySet(title: set.title, mode: .questions,
                                      items: set.questions.map { AccuracyItem($0, source: set.lectureNotes) }))
        }
        let other = records.compactMap { record -> (Date, AccuracySet)? in
            guard let set = record.material else { return nil }
            return (record.created, AccuracySet(title: set.title, mode: set.material.mode,
                                               items: AccuracyItem.material(set.material, source: set.lectureNotes)))
        }
        return (questions + other).sorted { $0.0 > $1.0 }.map { $0.1 }
    }
    private var misses: [Question] {
        let latest = history.snapshot.latestAnswers
        return allQuestions.filter { latest[$0.id]?.correct == false }
    }

    var body: some View {
        StudyCoachStage(theme: (coach.lesson?.mode ?? mode)?.theme ?? .menu) {
            if let lesson = walkthroughPage {
                NavigationStack { walkthroughScreen(lesson) }
                    .id(coach.chapterRun)
                    .transition(StudyMotion.guidePage(backwards: false, reduceMotion: reduceMotion))
            } else {
                libraryStack.id(navigationSession)
                    .transition(coach.lesson == .tools
                        ? StudyMotion.guidePage(backwards: false, reduceMotion: reduceMotion) : .identity)
            }
        }
        .animation(reduceMotion ? nil : StudyMotion.guideNavigation, value: walkthroughPage)
        .onOpenURL(perform: openStudyURL)
        .task(id: walkthroughPending) {
            guard walkthroughPending else { return }
            walkthroughPending = false
            beginWalkthrough()
        }
        .onChange(of: coach.step?.target) { previous, _ in
            if previous == "search" {
                searching = false
                search = ""
            }
            if coach.lesson == .tools { selectTab(.tools) }
            if coach.lesson == .home { showTourTab(for: coach.step?.target) }
        }
        .onChange(of: coach.chapterRun) { _, _ in
            if walkthroughPage == nil {
                starting = nil
                navigationSession = UUID()
            }
        }
        .environment(\.endStudyWalkthrough, endWalkthrough)
        .environment(\.switchStudyMode) { newMode in
            coach.end()
            jumpToMode(newMode)
        }
        .tint(Color.primary)
    }

    private var libraryStack: some View {
        NavigationStack {
            ZStack { libraryContent.id(tab.rawValue + (mode?.rawValue ?? "")) }
            .background(canvas.ignoresSafeArea())
            .navigationTitle(mode?.title ?? (tab == .today ? "" : tab.rawValue))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .scrollDismissesKeyboard(coach.step?.target == "search" ? .never : .interactively)
            .safeAreaInset(edge: .top, spacing: 0) { searchIsland }
            .toolbar {
                if tab == .today {
                    ToolbarItem(placement: .principal) {
                        Color.clear
                            .frame(width: StudyWordmark.compactSize.width, height: StudyWordmark.compactSize.height)
                            .overlay {
                                if compactWordmark > 0 {
                                    StudyWordmark(compact: true)
                                        .opacity(compactWordmark)
                                        .scaleEffect(reduceMotion ? 1 : 0.84 + 0.16 * compactWordmark)
                                        .offset(y: reduceMotion ? 0 : 7 * (1 - compactWordmark))
                                        .accessibilityIdentifier(compactWordmark >= 0.5 ? "home.compactWordmark" : "")
                                        .accessibilityHidden(compactWordmark < 0.5)
                                        .transition(.identity)
                                }
                            }
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Study guide", systemImage: "questionmark.circle") {
                        guideFromSettings = false
                        guide = .reference
                    }
                        .accessibilityIdentifier("home.guide")
                }
                if tab == .today {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink { settingsPage } label: {
                            Label("Settings", systemImage: "gearshape")
                        }.accessibilityIdentifier("home.settings")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("New set", systemImage: "plus") { selectTab(.create) }
                    }
                } else if mode != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            LibraryManagementScreen(mode: mode)
                        } label: {
                            Label("Library", systemImage: "folder")
                        }
                        .accessibilityIdentifier("shelf.library")
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 1) {
                    if !jobs.visible.isEmpty && !searching && coach.lesson == nil {
                        if jobs.visible.count == 1, let job = jobs.visible.first {
                            Button { reviewingJob = job } label: {
                                Label("\(job.mode.title) · \(job.phase.label)", systemImage: job.phase == .ready ? "tray.full" : "square.stack.3d.up")
                                    .lineLimit(1).frame(maxWidth: .infinity)
                            }.buttonStyle(StudyButtonStyle(compact: true)).accessibilityIdentifier("generation.inbox")
                                .padding(.horizontal)
                        } else {
                            Menu {
                                ForEach(jobs.visible) { job in
                                    Button("\(job.title) · \(job.phase.label)") { reviewingJob = job }
                                }
                            } label: { Label("Generation drafts (\(jobs.visible.count))", systemImage: "tray.2") }
                            .buttonStyle(StudyButtonStyle(compact: true)).accessibilityIdentifier("generation.inbox")
                        }
                    }
                    if let mode, search.trimmed.isEmpty, !searching { shelfActions(mode) }
                    if !searching { dock }
                }
                .background { canvas.ignoresSafeArea(edges: .bottom) }
            }
            .studyCoach(.library)
            .sheet(item: $sheet, onDismiss: openPending) { item in
                switch item {
                case .questions: SetEditor().studyMode(.questions)
                case .newSet, .newDeck, .generateQuestions:
                    NewStudySet(initial: creatingMode ?? mode ?? .questions,
                                onlyMCQ: item == .generateQuestions, directDeck: item == .newDeck, manualQuestions: {
                        pendingEditor = true
                        sheet = nil
                    }, saved: { mode, set in
                        pendingStart = set
                        changeMode(mode)
                    })
                case .plan: NavigationStack { RevisionPlanScreen() }
                case .dailyQuestion, .bedtime, .morning: reminderScreen(item)
                }
            }
            .sheet(item: $reviewingJob, onDismiss: openPending) { job in
                if let setup = try? jobs.setup(job.id) {
                    NewStudySet(initial: job.mode, onlyMCQ: job.mode == .questions, directDeck: job.mode == .cards,
                                resume: (job, setup), manualQuestions: {}) { mode, set in
                        pendingStart = set
                        changeMode(mode)
                    }
                } else {
                    ContentUnavailableView {
                        Label("Draft unavailable", systemImage: "doc.badge.ellipsis")
                    } description: {
                        Text("The saved material could not be opened.")
                    } actions: {
                        Button("Remove draft") { try? jobs.discard(job.id); reviewingJob = nil }
                    }
                }
            }
            .sheet(item: $assistant) { AssistantSheet(launch: $0) }
            .sheet(item: $setAction) { action in
                switch action.kind {
                case .edit: SavedSetEditor(entry: action.entry).studyMode(action.entry.mode)
                case .source: NavigationStack { SetSourceScreen(entry: action.entry, presentsDone: true).studyMode(action.entry.mode) }
                case .convert:
                    SetConversionScreen(entries: libraryEntries, initial: action.entry) { _, target in
                        changeMode(target)
                    }
                }
            }
            .sheet(item: $guide, onDismiss: openGuideDestination) { _ in
                StudyGuide { guideDestination = $0 }
            }
            .navigationDestination(item: $guideTool) { toolScreen($0).studyTheme(.menu) }
            .navigationDestination(item: $starting) { route in
                switch route.content {
                case .questions(let title, let subject, let questions, let lecture):
                    Quiz(title: title, questions: questions, subject: subject, resumable: true, lecture: lecture)
                case .material(let set): MaterialScreen(set: set)
                }
            }
            .studyTheme(theme)
        }
    }

    private func openStudyURL(_ url: URL) {
        guard let route = StudySystemRoute(url: url) else { return }
        assistant = nil
        setAction = nil
        sheet = nil
        guideDestination = nil
        guide = nil
        guideTool = nil
        coach.suspend()
        switch route {
        case .cards: jumpToMode(.cards)
        case .focus:
            jumpToMode(nil)
            sheet = .plan
        case .home: jumpToMode(nil)
        case .question, .bedtime, .morning:
            jumpToMode(nil)
            sheet = route == .question ? .dailyQuestion : route == .bedtime ? .bedtime : .morning
        }
    }

    private func endWalkthrough() {
        coach.end()
        changeMode(nil)
    }

    private var walkthroughPage: StudyCoachLesson? {
        guard let lesson = coach.lesson, lesson != .home && lesson != .tools else { return nil }
        return lesson
    }

    @ViewBuilder private func walkthroughScreen(_ lesson: StudyCoachLesson) -> some View {
        switch lesson {
        case .creation:
            NewStudySet(initial: .questions, onlyMCQ: true, walkthroughExit: endWalkthrough, manualQuestions: {
                endWalkthrough()
                sheet = .questions
            }, saved: { _, set in
                if let set { starting = set }
            })
        case .settings: settingsPage.studyTheme(.menu)
        default:
            if let mode = lesson.mode { StudyCoachPractice(mode: mode).studyMode(mode) }
        }
    }

    private var libraryContent: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if !search.trimmed.isEmpty {
                        searchResults
                    } else if let mode {
                        Button("All study modes", systemImage: "chevron.left") { selectTab(.study) }
                            .buttonStyle(StudyButtonStyle(compact: true))
                        if mode == .questions { questionShelf }
                        else { modeShelf(for: mode) }
                    } else {
                        switch tab {
                        case .today: mainMenu
                        case .study: studyLanding
                        case .create: createLanding
                        case .tools: toolsLanding
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 22)
                .frame(maxWidth: mode == nil && search.trimmed.isEmpty ? 1020 : 680)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .coachScroll(.library, reader: reader)
        }
        .coordinateSpace(name: Self.scrollSpace)
        .accessibilityIdentifier("library.scroll")
        .transition(coach.lesson == nil
            ? StudyMotion.page(backwards: switchingBack, reduceMotion: reduceMotion)
            : StudyMotion.guidePage(backwards: switchingBack, reduceMotion: reduceMotion))
    }

    private func reminderScreen(_ kind: Sheet) -> some View {
        let today = Date.now
        let calendar = Calendar.current
        let day = kind == .morning ? calendar.date(byAdding: .day, value: -1, to: today) ?? today : today
        let latest = Dictionary(history.snapshot.events.filter { calendar.isDate($0.date, inSameDayAs: day) }
            .map { ($0.questionID, $0.correct) }, uniquingKeysWith: { _, last in last })
        let available: [Question]
        if kind == .dailyQuestion {
            let candidates = mockPool.filter { $0.subject == history.snapshot.weakSubject }.map(\.question)
            let library = candidates.isEmpty ? mockPool.map(\.question) : candidates
            let index = max(0, calendar.ordinality(of: .day, in: .era, for: today) ?? 0)
            available = library.isEmpty ? [] : [library[index % library.count]]
        } else {
            available = Array(mockPool.map(\.question).filter { latest[$0.id] == false }.prefix(12))
        }
        let title = kind == .dailyQuestion ? "Question of the day" : kind == .bedtime ? "Today’s misses" : "Morning check"
        return NavigationStack {
            Group {
                if available.isEmpty {
                    StudyPage(title: title, artwork: .focus, artPlacement: .active) {
                        StudyEmptyState(title: kind == .dailyQuestion ? "No questions ready" : "Nothing to retry",
                                        icon: kind == .morning ? "sunrise" : "checkmark.circle")
                    }
                } else {
                    Quiz(title: title, questions: available)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { sheet = nil } }
            }
        }.studyMode(.questions)
    }

    private func openPending() {
        if pendingEditor {
            pendingEditor = false
            sheet = .questions
        } else if let pendingStart {
            starting = pendingStart
            self.pendingStart = nil
        }
    }

    private func openGuideDestination() {
        let fromSettings = guideFromSettings
        guideFromSettings = false
        guard let destination = guideDestination else { return }
        guideDestination = nil
        switch destination {
        case .mode(let mode): jumpToMode(mode)
        case .tool(let tool):
            if tool != .settings || !fromSettings { guideTool = tool }
        case .create: selectTab(.create)
        case .tutor: assistant = AssistantLaunch(task: .ask)
        case .live: beginWalkthrough()
        }
    }

    private func beginWalkthrough(resuming: Bool = false) {
        guideTool = nil
        jumpToMode(nil)
        coach.start(resuming: resuming)
        if coach.lesson == .tools { selectTab(.tools) }
    }

    private func changeMode(_ new: StudyMode?) {
        selectTab(new == nil ? .today : .study, mode: new)
    }

    private func selectTab(_ new: LibraryTab, mode newMode: StudyMode? = nil) {
        searching = false
        search = ""
        guard tab != new || mode != newMode else { return }
        switchingBack = (LibraryTab.allCases.firstIndex(of: new) ?? 0) <
            (LibraryTab.allCases.firstIndex(of: tab) ?? 0) || (tab == new && newMode == nil)
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
            wordmarkCollapse = 0
            tab = new
            mode = newMode
        }
    }

    private func jumpToMode(_ new: StudyMode?) {
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
            starting = nil
            navigationSession = UUID()
        }
        changeMode(new)
    }

    private func openCreator(for item: StudyMode) {
        creatingMode = item
        switch item {
        case .questions: sheet = .generateQuestions
        case .cards: sheet = .newDeck
        case .cases, .osce, .audio: sheet = .newSet
        }
    }

    private func tourDockTarget(_ tab: LibraryTab) -> String {
        tab == .today ? "dock.home" : "dock.\(tab.rawValue.lowercased())"
    }

    private func showTourTab(for target: String?) {
        switch target {
        case "search", "today.plan", "dock.study": selectTab(.today)
        case "dock.mcq", "dock.anki", "dock.cases", "dock.osce", "dock.narrate", "dock.create":
            selectTab(.study)
        case "create.mcq", "dock.tools":
            selectTab(.create)
        case "tool.settings":
            selectTab(.tools)
        default: break
        }
    }

    private var searchIsland: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(theme.ink).accessibilityHidden(true)
            TextField("Search sets and tools", text: $search)
                .font(.subheadline).textFieldStyle(.plain).autocorrectionDisabled()
                .focused($searching).submitLabel(.search)
                .simultaneousGesture(TapGesture().onEnded {
                    if coach.step?.target == "search" { searching = true }
                })
                .onSubmit {
                    searching = false
                    coach.used("search")
                }
                .accessibilityIdentifier("library.search")
            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                }.buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 16).padding(.trailing, search.isEmpty ? 16 : 4)
        .frame(minHeight: 46)
        .frame(maxWidth: 640)
        .background { StudySurface(depth: .recessed, radius: StudyCornerRadius.search, fill: canvas,
                                   outline: theme.rim.opacity(searching ? 1 : 0.56)) }
        .coachTarget("search", radius: StudyCornerRadius.search)
        .padding(.horizontal, 19).padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) {
            LinearGradient(stops: [.init(color: canvas, location: 0),
                                   .init(color: canvas.opacity(0.94), location: 0.43),
                                   .init(color: canvas.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.bottom, -20)
                .allowsHitTesting(false)
        }
    }

    private var dock: some View {
        HStack(spacing: 2) {
            ForEach(LibraryTab.allCases, id: \.self) { dockButton($0) }
        }
        .padding(5)
        .frame(maxWidth: 510)
        .background { StudySurface(radius: StudyCornerRadius.island, fill: theme.surface, outline: theme.rim.opacity(0.43)) }
        .padding(.horizontal, 12)
        .padding(.top, 4).padding(.bottom, 7)
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : StudyMotion.navigation, value: tab)
    }

    private func dockButton(_ item: LibraryTab) -> some View {
        let selected = tab == item
        return Button {
            selectTab(item)
            coach.used(tourDockTarget(item))
        } label: {
            VStack(spacing: 4) {
                Image(systemName: item.symbol).font(.body.weight(.semibold)).accessibilityHidden(true)
                Text(item.rawValue).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .foregroundStyle(selected ? theme.ink : StudyPalette.secondaryInk)
            .background {
                if selected {
                    let highlight = StudySurface(depth: .recessed, radius: 15, fill: theme.wash,
                                                 outline: theme.rim.opacity(0.8), strongOutline: true)
                    if reduceMotion { highlight }
                    else { highlight.matchedGeometryEffect(id: "active-mode", in: dockSelection) }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(item == .today ? "mode.home" : "tab.\(item.rawValue.lowercased())")
        .coachTarget(tourDockTarget(item), radius: StudyCornerRadius.dock)
    }

    private var mainMenu: some View {
        VStack(alignment: .leading, spacing: 20) {
            StudyArtworkHeader(artwork: .home, placement: .hero, motion: .launch) {
                StudyWordmark()
                    .opacity(1 - compactWordmark)
                    .scaleEffect(reduceMotion ? 1 : 1 - 0.19 * compactWordmark, anchor: .topLeading)
                    .accessibilityIdentifier(compactWordmark < 0.5 ? "home.wordmark" : "")
                    .accessibilityHidden(compactWordmark >= 0.5)
                    .onGeometryChange(for: CGFloat.self) { geometry in
                        let frame = geometry.frame(in: .named(Self.scrollSpace))
                        return min(1, max(0, (14 - frame.minY) / max(1, frame.height * 0.74)))
                    } action: { progress in
                        wordmarkCollapse = progress
                    }
            }
            if coach.lesson == nil && !walkthroughChapter.isEmpty {
                Button("Resume walkthrough", systemImage: "hand.tap") { beginWalkthrough(resuming: true) }
                    .buttonStyle(StudyButtonStyle())
                    .accessibilityIdentifier("home.resumeWalkthrough")
            }
            revision.studyStagger(0)
            homeLibrary.studyStagger(1)
            studyMetrics.studyStagger(2)
            homeShortcuts.studyStagger(3)
            toolGroup("Clinical studio", [.ward, .reasoning, .lens, .progress]).studyStagger(4)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.mainMenu")
    }

    private var homeLibrary: some View {
        let filteredEntries = libraryEntries.filter { entry in
            homeLibraryFilter == nil || entry.mode == homeLibraryFilter
        }
        let filteredExamples: [MaterialSet] = showExamples
            ? StudyExamples.materials.filter { homeLibraryFilter == nil || $0.material.mode == homeLibraryFilter }
            : []
        let showWarmup = showExamples && (homeLibraryFilter == nil || homeLibraryFilter == .questions)
        let totalCount = filteredEntries.count + filteredExamples.count + (showWarmup ? 1 : 0)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                StudyArtwork(artwork: .library, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your Library")
                        .font(.title3.bold())
                        .foregroundStyle(theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(totalCount) study \(totalCount == 1 ? "set" : "sets") ready")
                        .font(.footnote)
                        .foregroundStyle(StudyPalette.secondaryInk)
                }
                Spacer(minLength: 0)
            }

            // Animated sliding mode filter pills (consistent height & crisp typography)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    homeLibraryPill(title: "All", mode: nil, artwork: .library)
                    ForEach(StudyMode.allCases) { item in
                        homeLibraryPill(
                            title: item == .questions ? "Quiz" : item.title,
                            mode: item,
                            artwork: StudyIllustration(mode: item)
                        )
                    }
                }
                .padding(.vertical, 2)
            }

            // Library items directly accessible from Main Menu
            VStack(alignment: .leading, spacing: 10) {
                if totalCount == 0 {
                    VStack(spacing: 10) {
                        StudyArtwork(artwork: homeLibraryFilter.map(StudyIllustration.init) ?? .library, size: 72)
                            .studyKineticFloat(amplitude: 2.5, period: 3.4)
                        Text("No \(homeLibraryFilter?.title.lowercased() ?? "study sets") yet")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(StudyPalette.secondaryInk)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                } else {
                    ForEach(filteredEntries) { entry in
                        savedSetRow(entry)
                    }
                    if showWarmup {
                        warmupLink
                    }
                    ForEach(filteredExamples) { sample in
                        materialLink(sample)
                            .studyMode(sample.material.mode)
                    }
                }
            }
            .animation(reduceMotion ? nil : StudyMotion.selection, value: homeLibraryFilter)

            // Balanced 50%/50% equal-width action footer (never wraps or squeezes the header)
            HStack(spacing: 10) {
                NavigationLink { LibraryManagementScreen() } label: {
                    Label("Manage", systemImage: "folder")
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(StudyButtonStyle(compact: true))
                .accessibilityIdentifier("home.libraryManage")

                Button {
                    if let target = homeLibraryFilter { openCreator(for: target) }
                    else { selectTab(.create) }
                } label: {
                    Label(homeLibraryFilter == nil ? "New set" : "New", systemImage: "plus")
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(StudyButtonStyle(prominent: true, compact: true))
                .accessibilityIdentifier("home.libraryNew")
            }
        }
        .padding(16)
        .background { StudySurface(radius: 22, fill: theme.surface, outline: theme.rim.opacity(0.42)) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.library")
    }

    private func homeLibraryPill(title: String, mode filterMode: StudyMode?, artwork: StudyIllustration) -> some View {
        let selected = homeLibraryFilter == filterMode
        let pillTheme = filterMode?.theme ?? StudyTheme.menu
        return Button {
            withAnimation(reduceMotion ? nil : StudyMotion.selection) {
                homeLibraryFilter = filterMode
            }
        } label: {
            HStack(spacing: 6) {
                StudyArtwork(artwork: artwork, size: 22)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? pillTheme.ink : StudyPalette.secondaryInk)
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            .background {
                if selected {
                    let pill = StudySurface(depth: .recessed, radius: 14, fill: pillTheme.wash,
                                            outline: pillTheme.rim.opacity(0.85), strongOutline: true)
                    if reduceMotion { pill }
                    else { pill.matchedGeometryEffect(id: "library-filter", in: libraryFilterSelection) }
                } else {
                    StudySurface(depth: .raised, radius: 14, fill: theme.canvas, outline: theme.rim.opacity(0.28))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("home.library.filter.\(filterMode?.rawValue ?? "all")")
    }

    private var upcomingExam: Date? {
        guard examStamp > 0 else { return nil }
        let date = Date(timeIntervalSince1970: examStamp)
        let calendar = Calendar.current
        return calendar.startOfDay(for: date) >= calendar.startOfDay(for: .now) ? date : nil
    }

    private var revision: some View {
        let calendar = Calendar.current
        let days = upcomingExam.flatMap {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: calendar.startOfDay(for: $0)).day
        }
        let heading = days.map { $0 == 0 ? "Exam today" : $0 == 1 ? "1 day to your exam" : "\($0) days to your exam" }
            ?? "Today’s study plan"
        let suggestedQuestions = misses.isEmpty ? allQuestions : misses
        let cardsDue = due
        let completed = history.studiedToday()
        let goalProgress = Double(completed) / Double(max(1, dailyGoal))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                        .font(.footnote.weight(.medium)).foregroundStyle(StudyPalette.secondaryInk)
                    Text(heading).font(.title2.bold()).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                    if let date = upcomingExam {
                        Text(date.formatted(.dateTime.weekday(.abbreviated).month(.wide).day()))
                            .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                    }
                }
                Spacer(minLength: 4)
                StudyMasteryRing(
                    progress: goalProgress,
                    valueText: "\(completed)/\(dailyGoal)",
                    caption: "Daily",
                    size: 74
                )
            }
            if cardsDue > 0 || !suggestedQuestions.isEmpty {
                NavigationLink {
                    if cardsDue > 0 { CardReviewScreen(title: "Due today", decks: materials) }
                    else { Quiz(title: misses.isEmpty ? "Quick practice" : "Recent mistakes",
                                questions: Array(suggestedQuestions.prefix(12))) }
                } label: {
                    homeShortcut(cardsDue > 0 ? "Review cards" : misses.isEmpty ? "Quick quiz" : "Retry mistakes",
                                 icon: cardsDue > 0 ? StudyMode.cards.symbol : "bolt.fill")
                }
                .buttonStyle(StudyButtonStyle(prominent: true))
                .accessibilityIdentifier("home.review")
            } else {
                Button { selectTab(.create) } label: { homeShortcut("Make your first set", icon: "plus") }
                    .buttonStyle(StudyButtonStyle(prominent: true))
            }

            let actionColumns = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            actionColumns {
                Button { sheet = .plan } label: {
                    revisionAction(upcomingExam == nil ? "Exam date" : "Exam plan", icon: "calendar")
                }
                .buttonStyle(StudyButtonStyle(compact: true))

                NavigationLink { toolScreen(.mock) } label: {
                    revisionAction("Mock paper", icon: "timer")
                }
                .buttonStyle(StudyButtonStyle(compact: true))
                .accessibilityIdentifier(StudyTool.mock.accessibilityID)
                .coachTarget("tool.mock")

                if cardsDue > 0 && !suggestedQuestions.isEmpty {
                    NavigationLink {
                        Quiz(title: misses.isEmpty ? "Quick practice" : "Recent mistakes",
                             questions: Array(suggestedQuestions.prefix(12)))
                    } label: {
                        revisionAction(misses.isEmpty ? "Quick quiz" : "Mistakes", icon: "bolt.fill")
                    }
                    .buttonStyle(StudyButtonStyle(compact: true))
                    .accessibilityIdentifier("home.quickQuiz")
                }
            }

            if let weak = history.snapshot.weakSubject {
                let subjectQuestions = sets.filter { ($0.subject ?? $0.title) == weak }.flatMap(\.questions)
                let questions = subjectQuestions.isEmpty && weak == "Anatomy" ? StudyExamples.questions : subjectQuestions
                if !questions.isEmpty {
                    NavigationLink { Quiz(title: weak, questions: questions, subject: weak) } label: {
                        Label("Focus next · \(weak)", systemImage: "scope")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(StudyButtonStyle(compact: true))
                }
            }
        }
        .padding(17)
        .background { StudySurface(depth: .recessed, radius: 22, fill: theme.canvas, outline: theme.rim.opacity(0.56)) }
        .studyGlassSheen(radius: 22)
        .coachTarget("today.plan", radius: 22)
    }

    @ViewBuilder private func revisionAction(_ title: String, icon: String) -> some View {
        if textSize.isAccessibilitySize {
            Label(title, systemImage: icon)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(spacing: 4) {
                Image(systemName: icon).accessibilityHidden(true)
                Text(title).font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var studyMetrics: some View {
        let ids = Set(allQuestions.map(\.id))
        let answers = history.snapshot.latestAnswers.values.filter { ids.contains($0.questionID) }
        let correct = answers.filter(\.correct).count
        let completed = history.studiedToday()
        let accuracy = answers.isEmpty ? "—" : "\(Int((100 * Double(correct) / Double(answers.count)).rounded()))%"
        return LazyVGrid(columns: [.init(.adaptive(minimum: textSize.isAccessibilitySize ? 255 : 148), spacing: 10)], spacing: 10) {
            studyMetric("Answered", value: "\(answers.count)", detail: "of \(ids.count) in library", artwork: .questions)
            studyMetric("Quiz accuracy", value: accuracy, detail: "\(correct) correct", artwork: .heart3d)
            studyMetric("Cards due", value: "\(due)", detail: "Ready to review", artwork: .brain3d)
            studyMetric("Daily goal", value: "\(completed)/\(dailyGoal)", detail: "Studied today", artwork: .streakFlame3d)
        }
    }

    private func studyMetric(_ title: String, value: String, detail: String, artwork: StudyIllustration) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            StudyArtwork(artwork: artwork, size: 36)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.85)
            Text(value)
                .font(.title2.bold()).monospacedDigit()
                .foregroundStyle(theme.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
            Text(detail)
                .font(.caption)
                .foregroundStyle(StudyPalette.secondaryInk)
                .lineLimit(1).minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, minHeight: 118, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
        .background { StudySurface(radius: 22, fill: theme.surface, outline: theme.rim.opacity(0.38)) }
        .accessibilityElement(children: .combine)
    }

    private var studyLanding: some View {
        VStack(alignment: .leading, spacing: 15) {
            modeGrid(creating: false)
            toolLink(.library)
            toolGroup("Practice and review", [.progress, .rules, .twins, .exam, .mock])
        }
    }

    private var createLanding: some View {
        VStack(alignment: .leading, spacing: 15) {
            modeGrid(creating: true)
            Button("Write a quiz", systemImage: "square.and.pencil") { sheet = .questions }
                .buttonStyle(StudyButtonStyle()).studyMode(.questions)
                .accessibilityIdentifier("library.create.manual")
            toolLink(.record)
            NavigationLink { LibraryManagementScreen() } label: {
                StudyRow(title: "Import a saved set", detail: "Open a deck or study file", icon: "square.and.arrow.down")
            }.buttonStyle(StudyButtonStyle())
        }
    }

    private var toolsLanding: some View {
        VStack(alignment: .leading, spacing: 15) {
            NavigationLink { settingsPage } label: {
                homeShortcut("Settings", icon: "gearshape")
            }.buttonStyle(StudyButtonStyle()).accessibilityIdentifier("home.settings")
                .coachTarget("tool.settings")
            homeShortcuts
            toolGroup("Review", [.progress, .rules, .twins])
            toolGroup("Clinical tools", [.lens, .reasoning, .ward])
            toolGroup("Library", [.library, .sources, .accuracy])
            toolGroup("Exam", [.exam, .mock])
        }
    }

    private func modeGrid(creating: Bool) -> some View {
        LazyVGrid(columns: [.init(.adaptive(minimum: textSize.isAccessibilitySize ? 255 : 148), spacing: 10)], spacing: 10) {
            ForEach(StudyMode.allCases) { item in
                Button {
                    if creating {
                        if coach.lesson == .home { coach.used("create.\(item.rawValue)") }
                        else { openCreator(for: item) }
                    } else {
                        changeMode(item)
                        coach.used("dock.\(item.rawValue)")
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        StudyArtwork(artwork: StudyIllustration(mode: item), size: 52)
                        Text(creating ? creationTitle(item) : item == .questions ? "Quiz" : item.title)
                            .font(.headline)
                            .lineLimit(1).minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(modeDetail(item))
                            .font(.caption)
                            .foregroundStyle(StudyPalette.secondaryInk)
                            .lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
                    .padding(.vertical, 2)
                }
                .buttonStyle(StudyButtonStyle(prominent: true))
                .studyMode(item)
                .accessibilityIdentifier(creating ? "create.\(item.rawValue)" : "mode.\(item.rawValue)")
                .coachTarget(creating ? "create.\(item.rawValue)" : "dock.\(item.rawValue)")
            }
        }
    }

    private func modeDetail(_ item: StudyMode) -> String {
        switch item {
        case .questions: "Multiple choice"
        case .cards: "Spaced review"
        case .cases: "Clinical decisions"
        case .osce: "Practical stations"
        case .audio: "Listen and review"
        }
    }

    private var homeShortcuts: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button {
                sheet = .plan
            } label: {
                homeShortcut("Focus & goals", icon: "timer")
            }
            .buttonStyle(StudyButtonStyle())
            .accessibilityIdentifier("home.plan")
            .coachTarget("home.plan")

            Button {
                assistant = AssistantLaunch(task: .ask)
            } label: {
                homeShortcut("Ask tutor", icon: "bubble.left")
            }
            .buttonStyle(StudyButtonStyle())
            .accessibilityIdentifier("home.tutor")
            .coachTarget("home.tutor")
        }
    }

    private func homeShortcut(_ name: String, icon: String, artwork: StudyIllustration? = nil) -> some View {
        HStack(spacing: 10) {
            if let artwork = artwork ?? StudyIllustration.feature(for: icon) {
                StudyArtwork(artwork: artwork, size: 30)
            } else {
                Image(systemName: icon).symbolVariant(.none).font(.body.weight(.semibold))
                    .foregroundStyle(theme.ink).accessibilityHidden(true)
            }
            Text(name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.84)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func toolGroup(_ title: String, _ tools: [StudyTool]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [
                GridItem(.adaptive(minimum: textSize.isAccessibilitySize ? 255 : 148), spacing: 10)
            ], spacing: 10) {
                ForEach(tools) { toolLink($0) }
            }
        }
    }

    private func toolLink(_ tool: StudyTool) -> some View {
        NavigationLink {
            toolScreen(tool)
        } label: {
            homeShortcut(tool.title, icon: tool.icon, artwork: tool.artwork)
                .frame(minHeight: 34)
        }
        .buttonStyle(StudyButtonStyle(compact: true))
        .accessibilityIdentifier(tool.accessibilityID)
        .coachTarget("tool.\(tool.rawValue)")
    }

    @ViewBuilder private func toolScreen(_ tool: StudyTool) -> some View {
        switch tool {
        case .progress: ProgressScreen()
        case .rules: RulesScreen(questions: allQuestions)
        case .twins: QuestionTwinsScreen()
        case .exam: ExamPrepScreen()
        case .mock: TimedPaperScreen(questions: [], entries: mockPool)
        case .library: LibraryManagementScreen()
        case .sources: LibrarySourcesScreen(entries: libraryEntries)
        case .accuracy: LibraryAccuracyScreen(sets: accuracySets)
        case .lens: StudyLensScreen()
        case .reasoning: ReasoningScreen()
        case .ward: WardPocketScreen()
        case .reviewSettings: ReviewSettingsScreen()
        case .commute: CommuteStudyScreen(decks: materials, questions: allQuestions)
        case .explain: ExplainBackScreen()
        case .record: AudioCaptureScreen()
        case .focus: RevisionPlanScreen(presentsDone: false)
        case .settings: settingsPage
        }
    }

    private var settingsPage: some View {
        StudySettings { walkthrough in
            if walkthrough { beginWalkthrough() }
            else {
                guideFromSettings = true
                guide = .reference
            }
        }
    }

    private var questionShelf: some View {
        let flagged = allQuestions.filter { history.snapshot.flags.contains($0.id) }
        return VStack(alignment: .leading, spacing: 14) {
            StudyArtworkHeader(artwork: .questions) {
                Text("Your quizzes").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            }
            .studyPanel(depth: .recessed)
            ForEach(sets) { set in savedSetRow(.question(set)) }
            if showExamples {
                warmupLink
            } else if sets.isEmpty {
                StudyEmptyState(title: "No quizzes yet", icon: StudyMode.questions.symbol,
                                detail: "Generate a quiz from your material or write one.")
            }
            toolGroup("Practice tools", [.mock, .lens])
            if !flagged.isEmpty || !misses.isEmpty {
                Text("More practice").font(.headline).accessibilityAddTraits(.isHeader).padding(.top, 6)
                if !flagged.isEmpty {
                    NavigationLink { Quiz(title: "Flagged questions", questions: flagged) } label: {
                        StudyRow(title: "Flagged", detail: countLabel(flagged.count, "question"), icon: "flag")
                    }.buttonStyle(StudyButtonStyle())
                }
                if !misses.isEmpty {
                    NavigationLink { Quiz(title: "Recent mistakes", questions: misses) } label: {
                        StudyRow(title: "Retry mistakes", detail: countLabel(misses.count, "question"), icon: "arrow.counterclockwise")
                    }.buttonStyle(StudyButtonStyle())
                }

            }
        }
    }

    private func modeShelf(for mode: StudyMode) -> some View {
        let saved = records.filter { $0.material?.material.mode == mode }
        let examples = showExamples ? StudyExamples.materials.filter { $0.material.mode == mode } : []
        return VStack(alignment: .leading, spacing: 14) {
            switch mode {
            case .audio: toolGroup("Practise by voice", [.commute, .explain])
            case .cases, .osce: toolGroup("Clinical tools", [.ward, .reasoning])
            default: EmptyView()
            }
            if mode == .cards && due > 0 {
                NavigationLink { CardReviewScreen(title: "Due today", decks: materials) } label: {
                    StudyRow(title: "Due today", detail: countLabel(due, "card"), icon: "calendar.badge.clock")
                }.buttonStyle(StudyButtonStyle(prominent: true))
            }
            if saved.isEmpty && examples.isEmpty {
                StudyEmptyState(title: "No \(shelfTitle(mode).lowercased()) yet", icon: mode.symbol)
            } else {
                StudyArtworkHeader(artwork: StudyIllustration(mode: mode)) {
                    Text(shelfTitle(mode)).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                }
                .studyPanel(depth: .recessed)
                ForEach(saved) { savedSetRow(.material($0)) }
                ForEach(examples) { materialLink($0) }
            }
            if mode == .cards { toolLink(.reviewSettings) }
        }
    }

    private func shelfTitle(_ mode: StudyMode) -> String {
        switch mode {
        case .questions: "Quizzes"
        case .cards: "Decks"
        case .cases: "Case sets"
        case .osce: "Station sets"
        case .audio: "Transcripts"
        }
    }

    private func shelfActions(_ mode: StudyMode) -> some View {
        HStack(spacing: 9) {
            if mode == .questions {
                Button("Write", systemImage: "square.and.pencil") { sheet = .questions }
                    .buttonStyle(StudyButtonStyle(compact: true))
                    .accessibilityLabel("Write a quiz")
                    .accessibilityIdentifier("library.create.manual")
            }
            if mode == .audio { toolLink(.record) }
            Button {
                openCreator(for: mode)
            } label: {
                Label(creationTitle(mode), systemImage: mode == .questions ? "sparkles" : "plus")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(StudyButtonStyle(prominent: true))
            .accessibilityIdentifier("library.create")
            .coachTarget("shelf.create.\(mode.rawValue)")
        }
        .frame(maxWidth: 510).padding(.horizontal, 14).padding(.top, 3).padding(.bottom, 5)
        .frame(maxWidth: .infinity)
    }

    private func creationTitle(_ mode: StudyMode) -> String {
        switch mode {
        case .questions: "Generate quiz"
        case .cards: "New deck"
        case .cases: "New case"
        case .osce: "New station"
        case .audio: "New transcript"
        }
    }

    @ViewBuilder private var searchResults: some View {
        let query = search.trimmed
        let sampleMatches = showExamples && ("Anatomy warm-up".localizedCaseInsensitiveContains(query) ||
            StudyExamples.questions.contains { $0.stem.localizedCaseInsensitiveContains(query) })
        let matches = sets.filter { set in
            set.title.localizedStandardContains(query) || (set.subject?.localizedStandardContains(query) ?? false)
                || set.questions.contains { $0.stem.localizedStandardContains(query) }
        }
        let matchingSets = records.filter { $0.material.map { matchesSearch($0, query: query) } ?? false }
        let sampleSets = showExamples ? StudyExamples.materials.filter { matchesSearch($0, query: query) } : []
        let tools = StudyTool.allCases.filter { $0.matches(query) }
        let hasSets = !matches.isEmpty || !matchingSets.isEmpty || !sampleSets.isEmpty || sampleMatches
        if !hasSets && tools.isEmpty {
            StudyEmptyState(title: "No matches", icon: "magnifyingglass", detail: "Try a set name or a tool such as mock paper.")
        }
        if !tools.isEmpty { toolGroup("Tools", tools) }
        if hasSets {
            StudyHeading(title: "Study sets", icon: "square.stack", font: .title3.bold())
            ForEach(matches) { savedSetRow(.question($0)) }
            if sampleMatches { warmupLink }
            ForEach(matchingSets) { savedSetRow(.material($0)) }
            ForEach(sampleSets) { materialLink($0) }
        }
    }

    private var warmupLink: some View {
        NavigationLink {
            Quiz(title: "Anatomy warm-up", questions: StudyExamples.questions, subject: "Anatomy", resumable: true)
        } label: {
            StudyRow(title: "Anatomy warm-up", detail: "3 questions · Example", icon: StudyMode.questions.symbol)
        }
        .buttonStyle(StudyButtonStyle())
        .accessibilityIdentifier("library.warmup")
    }

    private func matchesSearch(_ set: MaterialSet, query: String) -> Bool {
        set.title.localizedStandardContains(query)
            || set.subject.localizedStandardContains(query)
            || set.material.searchText.localizedStandardContains(query)
    }

    private func savedSetRow(_ entry: LibraryEntry) -> some View {
        HStack(spacing: 6) {
            NavigationLink { entry.studyScreen } label: {
                StudyRow(title: entry.title, detail: entry.subtitle, icon: entry.mode.symbol)
            }
            .buttonStyle(StudyButtonStyle())
            Menu {
                Button("Edit set", systemImage: "pencil") { setAction = SetAction(entry: entry, kind: .edit) }
                Button("Source material", systemImage: "doc.text") { setAction = SetAction(entry: entry, kind: .source) }
                Button("Turn into…", systemImage: "square.on.square") {
                    setAction = SetAction(entry: entry, kind: .convert)
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold)).frame(width: 44, height: 44)
                    .background { StudySurface(radius: 14) }
            }
            .accessibilityLabel("Actions for \(entry.title)")
            .accessibilityIdentifier("shelf.setActions")
        }
        .studyMode(entry.mode)
    }

    private func materialLink(_ set: MaterialSet, detail: String? = nil) -> some View {
        NavigationLink {
            MaterialScreen(set: set)
        } label: {
            StudyRow(title: set.title, detail: detail ?? countLabel(set.material.count, set.material.mode.item), icon: set.material.mode.symbol)
        }.buttonStyle(StudyButtonStyle())
    }

    private func countLabel(_ count: Int, _ item: String) -> String { "\(count) \(item)\(count == 1 ? "" : "s")" }
}


enum StudyTool: String, CaseIterable, Identifiable {
    case progress, rules, twins, exam, mock, library, sources, accuracy
    case lens, reasoning, ward, reviewSettings, commute, explain, record, focus, settings

    var artwork: StudyIllustration? {
        switch self {
        case .progress: .progress
        case .rules: .ruleBook
        case .twins: .questionTwins
        case .exam: .exam
        case .mock: .mockPaper
        case .library: .library
        case .sources: .dna3d
        case .accuracy: .accuracy
        case .lens: .lens
        case .reasoning: .brain3d
        case .ward: .ward
        case .reviewSettings: .cards
        case .record: .audioRecord
        case .commute: .commute
        case .explain: .explainBack
        case .focus: .focus
        case .settings: .settings
        }
    }

    var id: Self { self }

    var title: String { info.title }
    var icon: String { info.icon }

    var accessibilityID: String {
        switch self {
        case .library: "home.manage"
        case .accuracy: "library.accuracy"
        default: "home.\(rawValue)"
        }
    }

    func matches(_ query: String) -> Bool {
        let description = "\(title) \(info.terms)"
        return query.split(whereSeparator: \.isWhitespace).allSatisfy {
            description.localizedStandardContains(String($0))
        }
    }

    private var info: (title: String, icon: String, terms: String) {
        switch self {
        case .progress: ("Progress", "chart.bar.xaxis", "history readiness results confidence mistakes")
        case .rules: ("Rules", "doc.text", "notes takeaways rule sheet")
        case .twins: ("Question twins", "rectangle.on.rectangle", "scheduled similar questions review due")
        case .exam: ("Exam prep", "graduationcap", "syllabus coverage pacing schools custom session symptom blocks")
        case .mock: ("Mock paper", "timer", "timed exam practice")
        case .library: ("Manage library", "folder", "sets decks folders file import export backup anki sharing")
        case .sources: ("Sources", "books.vertical", "source notes lectures documents credits licences")
        case .accuracy: ("Accuracy", "checkmark.shield", "verification review checks scan")
        case .lens: ("Study Lens", "viewfinder", "scan photograph camera question OCR")
        case .reasoning: ("Clinical reasoning", "arrow.left.arrow.right", "lookalike duels disease scripts")
        case .ward: ("Ward Pocket", "cross.case", "labs lab values reference ranges calculators clinical scores")
        case .reviewSettings: ("Card review", "rectangle.stack", "FSRS scheduling classic limits")
        case .commute: ("Commute mode", "headphones", "listen audio practice")
        case .explain: ("Explain it back", "waveform", "speak recall audio practice")
        case .record: ("Record or import audio", "mic", "voice lecture transcription microphone")
        case .focus: ("Focus & goals", "timer", "daily goal planning exam date study block pomodoro")
        case .settings: ("Settings", "gearshape", "account sync reminders notifications security lock subscription")
        }
    }
}
