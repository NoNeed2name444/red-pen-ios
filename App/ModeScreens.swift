import SwiftUI

struct StudyPage<Content: View>: View {
    let title: String
    var artwork: StudyIllustration? = nil
    var artPlacement: StudyArtwork.Placement = .hero
    var coachScreen: StudyCoachScreen? = nil
    @ViewBuilder let content: Content
    @Environment(\.studyTheme) private var theme

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let artwork { StudyArtworkPanel(artwork: artwork, placement: artPlacement) }
                    content
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
                .frame(maxWidth: 660).frame(maxWidth: .infinity, alignment: .top)
            }
            .coachScroll(coachScreen, reader: reader)
        }
        .background(theme.canvas.ignoresSafeArea())
        .toolbarBackground(theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
}

extension View {
    func studyPanel(depth: StudyDepth = .raised) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(18).background { StudySurface(depth: depth) }
    }
}

struct StudyFormGroup<Content: View>: View {
    let title: String
    let detail: String?
    @ViewBuilder let content: Content

    init(_ title: String, detail: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.detail = detail
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content
            if let detail {
                Text(detail).font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }
        }.studyPanel()
    }
}

struct StudyRunProgress: View {
    let title: String
    let icon: String
    let value: Double
    let total: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StudyHeading(title: title, icon: icon, font: .subheadline.weight(.semibold))
                .contentTransition(reduceMotion ? .identity : .numericText())
            ProgressView(value: value, total: max(1, total))
                .progressViewStyle(StudyProgressStyle())
                .accessibilityLabel("Progress")
        }
        .animation(reduceMotion ? nil : StudyMotion.selection, value: value)
    }
}

struct StudyRow: View {
    let title: String
    var detail = ""
    let icon: String
    var artwork: StudyIllustration? = nil

    var body: some View {
        HStack(spacing: 14) {
            StudySymbol(name: icon, artwork: artwork)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                if !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(StudyPalette.secondaryInk) }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.forward").font(.footnote.weight(.semibold))
                .foregroundStyle(StudyPalette.secondaryInk).accessibilityHidden(true)
        }
    }
}

struct MaterialScreen: View {
    let set: MaterialSet
    @Environment(StudyCoach.self) private var coach

    var body: some View {
        screen
            .studyMode(set.material.mode)
            .toolbar {
                if let source = set.source {
                    Menu("Source", systemImage: "doc.text") { Text(source) }
                }
            }
    }

    @ViewBuilder private var screen: some View {
        switch set.material {
        case .cards(let items): CardReviewScreen(title: set.title, decks: [set], cards: items.map { DeckItem(card: $0, deck: set.title, lecture: set.lectureNotes) })
        case .osce(let stations):
            StudyPage(title: set.title, artwork: .osce, coachScreen: .stationList) {
                StudyHeading(title: "Stations", icon: StudyMode.osce.symbol)
                ForEach(stations) { station in
                    NavigationLink {
                        StationScreen(station: station, lecture: set.lectureNotes)
                            .onAppear { coach.used("station.open") }
                    } label: {
                        StudyRow(title: station.title, detail: "\(station.steps.count) steps", icon: StudyMode.osce.symbol)
                    }
                    .buttonStyle(StudyButtonStyle())
                    .coachTarget(station.id == stations.first?.id ? "station.open" : station.id.uuidString)
                    NavigationLink {
                        SpokenPatientScreen(station: station)
                    } label: {
                        Label("Practise with a spoken patient", systemImage: "waveform")
                    }
                    .buttonStyle(StudyButtonStyle(compact: true))
                }
            }
            .studyCoach(.stationList)
            .onAppear { coach.returnToList(.stationList) }
            .studyModeJump()
        case .audio(let lines): NarrationScreen(set: set, lines: lines)
        case .cases(let patients):
            StudyPage(title: set.title, artwork: .cases, coachScreen: .caseList) {
                StudyHeading(title: "Patients", icon: StudyMode.cases.symbol)
                ForEach(patients) { patient in
                    NavigationLink {
                        PatientScreen(patient: patient, lecture: set.lectureNotes)
                            .onAppear { coach.used("case.open") }
                    } label: {
                        StudyRow(title: patient.title, detail: patient.presentation, icon: StudyMode.cases.symbol)
                    }
                    .buttonStyle(StudyButtonStyle())
                    .coachTarget(patient.id == patients.first?.id ? "case.open" : patient.id.uuidString)
                }
            }
            .studyCoach(.caseList)
            .onAppear { coach.returnToList(.caseList) }
            .studyModeJump()
        }
    }
}

struct CardReviewScreen: View {
    private struct CaseImage: Identifiable {
        let id = UUID()
        let data: Data
    }
    let title: String
    let decks: [MaterialSet]
    var cards: [DeckItem]? = nil
    var includeSelectedNotDue = false
    @Environment(StudyHistory.self) private var history
    @Environment(StudyCoach.self) private var coach
    @AppStorage("examDate") private var examStamp = 0.0
    @AppStorage(CardSchedule.fsrsKey) private var fsrs = false
    @State private var queue: [DeckItem]?
    @State private var revealed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicType
    private var theme: StudyTheme { StudyMode.cards.theme }
    @State private var reviewed = 0
    @State private var previous: (item: DeckItem, record: CardReview?, studyDate: Date)?
    @State private var studyAhead = false
    @State private var caseImage: CaseImage?
    @State private var issue: StudyIssue?
    @State private var pendingCase: CreatedStudySet?
    @State private var caseToStudy: CreatedStudySet?
    @AccessibilityFocusState private var focused: ReadingPoint?
    private enum ReadingPoint: Hashable { case card, answer }

    private var exam: Date? { examStamp > 0 ? Date(timeIntervalSince1970: examStamp) : nil }
    private var hidden: [DeckItem] {
        history.cards(in: decks).filter { history.snapshot.reviews[$0.id]?.suspended == true }
    }
    private var canStudyAhead: Bool {
        !studyAhead && history.cards(in: decks).contains { history.snapshot.reviews[$0.id]?.available(at: .now) ?? true }
    }

    var body: some View {
        ScrollViewReader { reader in
            StudyPage(title: title) {
                if let item = queue?.first {
                    VStack(alignment: .leading, spacing: 14) {
                        cardFace(item)
                            .id(ReadingPoint.card)
                            .rotation3DEffect(.degrees(!reduceMotion && revealed ? -2.5 : 0),
                                              axis: (x: 1, y: 0, z: 0), perspective: 0.45)
                        if revealed {
                            cardAnswer(item)
                                .id(ReadingPoint.answer)
                                .transition(reduceMotion ? .identity : .asymmetric(
                                    insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .top)).combined(with: .offset(y: 10)),
                                    removal: .opacity
                                ))
                        }
                    }
                    .id(item.id)
                    .transition(StudyMotion.page(backwards: false, reduceMotion: reduceMotion))
                } else if queue != nil {
                    StudyEmptyState(title: reviewed == 0 ? "Nothing due today" : "Review complete",
                                    icon: reviewed == 0 ? "calendar.badge.clock" : "checkmark.circle",
                                    detail: reviewed == 0 ? nil : "Reviewed \(reviewed) cards.", artwork: .cards)
                        .studyPanel()
                        .transition(StudyMotion.page(backwards: false, reduceMotion: reduceMotion))
                }
            }
            .onChange(of: revealed) { _, isRevealed in
                if isRevealed {
                    withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
                        reader.scrollTo(ReadingPoint.answer, anchor: .bottom)
                    }
                    focused = .answer
                }
            }
            .onChange(of: queue?.first?.id) { _, _ in
                let point: ReadingPoint = revealed ? .answer : .card
                reader.scrollTo(point, anchor: revealed ? .bottom : .top)
                focused = point
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let queue, !queue.isEmpty {
                StudyRunProgress(title: "\(queue.count) left · \(reviewed) reviewed", icon: StudyMode.cards.symbol,
                                 value: Double(reviewed), total: Double(queue.count + reviewed))
                    .frame(maxWidth: 620)
                    .padding(.horizontal, 20).padding(.vertical, 8)
                    .frame(maxWidth: .infinity).background(theme.canvas)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { reviewShelf }
        .studyCoach(.cards)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { reviewOptions } }
        .studyModeJump()
        .sheet(item: $issue) { StudyIssueScreen(issue: $0).studyMode(.cards) }
        .sheet(item: $caseImage, onDismiss: { caseToStudy = pendingCase; pendingCase = nil }) { image in
            NewStudySet(initial: .cases, caseImage: image.data, manualQuestions: {}) { _, set in pendingCase = set }
        }
        .navigationDestination(item: $caseToStudy) { route in
            if case .material(let set) = route.content { MaterialScreen(set: set) }
        }
        .background(theme.canvas.ignoresSafeArea())
        .toolbarBackground(theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .studyMode(.cards)
        .onAppear {
            if queue == nil {
                let due = history.due(in: decks, at: .now)
                if let cards {
                    if includeSelectedNotDue { queue = cards }
                    else {
                        let selectedIDs = Set(cards.map(\.id))
                        queue = due.filter { selectedIDs.contains($0.id) }
                    }
                }
                else { queue = due }
            }
        }
    }

    private func cardFace(_ item: DeckItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if item.deck != title {
                Text(item.deck).font(.subheadline.weight(.semibold)).foregroundStyle(theme.ink)
            }
            StudyArtworkHeader(artwork: .cards) {
                Text(item.card.front).font(.title2.bold())
                    .accessibilityAddTraits(.isHeader).accessibilityFocused($focused, equals: .card)
            }
            if let picture = item.card.picture, revealed || !picture.answerOnly {
                StudyPicture(data: picture.data, covers: picture.otherCovers,
                             activeCover: revealed ? nil : picture.cover)
            }
        }.studyPanel()
    }

    private func cardAnswer(_ item: DeckItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 7) {
                Label("Answer", systemImage: "checkmark.circle")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(theme.ink)
                Text(item.card.back).font(.title3.weight(.semibold))
                if !item.card.why.isEmpty { Text(item.card.why).foregroundStyle(StudyPalette.secondaryInk) }
            }
            .studyPanel(depth: .recessed)
            .accessibilityElement(children: .combine)
            .accessibilityFocused($focused, equals: .answer)
            AccuracyControl(item: .card(item.card, source: item.lecture))
        }
    }

    @ViewBuilder private var reviewShelf: some View {
        if let item = queue?.first {
            StudyActionArea {
                if revealed {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text("How well did you remember?").font(.subheadline.weight(.semibold))
                            Spacer(minLength: 4)
                            if previous != nil { undoButton }
                        }
                        Group {
                            if dynamicType.isAccessibilitySize {
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                                    ratings(for: item)
                                }
                            } else {
                                HStack(spacing: 6) { ratings(for: item) }
                            }
                        }
                        .coachTarget("card.ratings.group", radius: StudyCornerRadius.button)
                    }
                } else {
                    HStack(spacing: 8) {
                        if previous != nil { undoButton }
                        Button("Reveal answer", systemImage: "eye") {
                            withAnimation(reduceMotion ? nil : StudyMotion.selection) { revealed = true }
                            coach.used("card.reveal")
                        }.buttonStyle(StudyButtonStyle(prominent: true))
                            .coachTarget("card.reveal")
                    }
                }
            }
        } else if queue != nil && (previous != nil || canStudyAhead) {
            StudyActionArea {
                HStack(spacing: 8) {
                    if previous != nil { undoButton }
                    if canStudyAhead {
                        Button("Study ahead", systemImage: "forward.end") {
                            studyAhead = true
                            queue = history.cards(in: decks).filter { history.snapshot.reviews[$0.id]?.available(at: .now) ?? true }
                        }.buttonStyle(StudyButtonStyle(prominent: true))
                    }
                }
            }
        }
    }

    private var undoButton: some View {
        Button {
            undo()
            coach.used("card.undo")
        } label: {
            Label("Undo last rating", systemImage: "arrow.uturn.backward").labelStyle(.iconOnly).frame(minWidth: 22)
        }
        .buttonStyle(StudyButtonStyle(compact: true))
        .accessibilityIdentifier("cards.undo")
        .coachTarget("card.undo")
    }

    private func ratings(for item: DeckItem) -> some View {
        let review = history.snapshot.reviews[item.id]
        return ForEach(RecallRating.allCases, id: \.self) { rating in
            Button {
                rate(rating, item: item)
                coach.used("card.ratings")
            } label: {
                StudyChoiceLabel(title: rating.rawValue, icon: rating.symbol,
                    detail: RecallRating.intervalLabel(CardSchedule.next(rating, prior: review, now: .now, exam: exam, fsrs: fsrs).minutes))
            }
            .buttonStyle(StudyButtonStyle(compact: true))
            .accessibilityIdentifier("cards.rating.\(rating.rawValue.lowercased())")
            .coachTarget("card.ratings", when: rating == .again)
        }
    }

    @ViewBuilder private var reviewOptions: some View {
        let suspended = hidden
        if queue?.first != nil || !suspended.isEmpty || decks.count == 1 {
            Menu("Review options", systemImage: "ellipsis.circle") {
                if decks.count == 1, let deck = decks.first, case .cards = deck.material {
                    NavigationLink {
                        DeckQuizScreen(set: deck)
                    } label: { Label("Make a quiz from this deck", systemImage: "list.bullet.rectangle") }
                }
                if let item = queue?.first {
                    Button("Report card", systemImage: "exclamationmark.bubble") {
                        issue = StudyIssue(card: item.card)
                    }
                    if let picture = item.card.picture {
                        Button("Make case from image", systemImage: "person.text.rectangle") {
                            if let image = StudyImageEncoding.jpeg(picture.data, maximumBytes: 360_000) {
                                caseImage = CaseImage(data: image)
                            }
                        }
                    }
                    Button("Hide until tomorrow", systemImage: "moon") { hold(item, suspend: false) }
                    Button("Suspend card", systemImage: "pause.circle") { hold(item, suspend: true) }
                }
                if !suspended.isEmpty {
                    Menu("Suspended cards", systemImage: "pause.circle") {
                        ForEach(suspended) { item in
                            Button("Restore \(item.card.front)", systemImage: "arrow.uturn.backward") {
                                history.update { $0.reviews[item.id]?.suspended = false }
                                let due = history.due(in: decks, at: .now)
                                if let card = due.first(where: { $0.id == item.id }) { queue?.append(card) }
                            }
                        }
                    }
                }
            }
        }
    }

    private func rate(_ rating: RecallRating, item: DeckItem) {
        guard queue?.first?.id == item.id, revealed else { return }
        let now = Date()
        previous = (item, history.snapshot.reviews[item.id], now)
        history.recordReview(item.id, rating: rating, now: now, exam: exam)
        reviewed += 1
        advance()
    }

    private func undo() {
        guard let previous else { return }
        history.update {
            $0.reviews[previous.item.id] = previous.record
            if let i = $0.studyDays.lastIndex(of: previous.studyDate) { $0.studyDays.remove(at: i) }
        }
        queue?.insert(previous.item, at: 0)
        reviewed -= 1
        revealed = true
        self.previous = nil
    }

    private func hold(_ item: DeckItem, suspend: Bool) {
        history.update {
            var record = $0.reviews[item.id] ?? CardReview(due: .now)
            if suspend { record.suspended = true }
            else { record.buriedUntil = Calendar.current.date(byAdding: .day, value: 1, to: CardSchedule.startOfDay(.now)) }
            $0.reviews[item.id] = record
        }
        advance()
    }

    private func advance() {
        withAnimation(reduceMotion ? nil : StudyMotion.selection) {
            queue?.removeFirst()
            revealed = false
        }
    }
}

private extension RecallRating {
    var symbol: String {
        switch self {
        case .again: "arrow.counterclockwise"
        case .hard: "exclamationmark.circle"
        case .good: "checkmark.circle"
        case .easy: "bolt"
        }
    }
}

struct StationScreen: View {
    let station: SkillStation
    var lecture: String?
    @Environment(StudyHistory.self) private var history
    @Environment(StudyCoach.self) private var coach
    @State private var revealed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicType
    private var theme: StudyTheme { StudyMode.osce.theme }
    @State private var deadline: Date?
    @AccessibilityFocusState private var stepFocused: Bool

    private var progress: StationProgress { history.snapshot.stations[station.id] ?? StationProgress() }
    private var inProgress: Bool { station.steps.indices.contains(progress.step) }

    var body: some View {
        StudyPage(title: station.title) {
            if inProgress {
                StudyArtworkHeader(artwork: .osce) {
                    if revealed {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Expected step", systemImage: "checkmark.circle")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(theme.ink)
                            Text(station.steps[progress.step]).font(.title2.bold())
                                .accessibilityFocused($stepFocused)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            StudyHeading(title: "What comes next?", icon: "waveform")
                            Text("Say the step aloud, then reveal it.")
                                .foregroundStyle(StudyPalette.secondaryInk)
                        }
                    }
                }
                .studyPanel(depth: .recessed)
                .transition(reduceMotion ? .identity : .opacity)
                StudyLiveEcgRibbon(rhythm: .sinus)
            } else {
                StudyEmptyState(title: "Station complete", icon: "checkmark.seal",
                                detail: "\(station.steps.count) steps · \(progress.restarts) restarts", artwork: .trophy3d)
                    .studyPanel()
                AccuracyControl(item: .station(station, source: lecture))
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if inProgress {
                VStack(alignment: .leading, spacing: 5) {
                    StudyRunProgress(title: "Step \(progress.step + 1) of \(station.steps.count)", icon: StudyMode.osce.symbol,
                                     value: Double(progress.step), total: Double(station.steps.count))
                    if let deadline { timer(until: deadline) }
                }
                .frame(maxWidth: 620).padding(.horizontal, 20).padding(.vertical, 8)
                .frame(maxWidth: .infinity).background(theme.canvas)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { stationShelf }
        .studyCoach(.station)
        .background(theme.canvas.ignoresSafeArea())
        .toolbarBackground(theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .studyModeJump()
        .studyMode(.osce)
        .onAppear {
            if coach.step?.target == "station.reveal", !inProgress { reset(restarts: 0) }
        }
        .onChange(of: revealed) { _, isRevealed in
            if isRevealed { stepFocused = true }
        }
    }

    private func timer(until deadline: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
            Group {
                if tick.date < deadline {
                    Label {
                        Text(timerInterval: tick.date...deadline, countsDown: true).monospacedDigit()
                    } icon: { Image(systemName: "timer").accessibilityHidden(true) }
                } else { Label("Time’s up", systemImage: "bell") }
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(theme.ink)
        }
    }

    private var stationShelf: some View {
        StudyActionArea {
            if !inProgress {
                Button("Practise again", systemImage: "arrow.counterclockwise") {
                    reset(restarts: 0)
                    deadline = nil
                }.buttonStyle(StudyButtonStyle(prominent: true))
            } else {
                let layout = dynamicType.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 7)) : AnyLayout(HStackLayout(spacing: 7))
                layout {
                    stationOptions
                    if revealed {
                        Button("Redo step", systemImage: "repeat") {
                            withAnimation(reduceMotion ? nil : StudyMotion.selection) { revealed = false }
                            coach.used("station.redo")
                        }.buttonStyle(StudyButtonStyle(compact: true))
                            .coachTarget("station.redo")
                        Button("Next step", systemImage: "checkmark", action: completeStep)
                            .buttonStyle(StudyButtonStyle(prominent: true))
                            .accessibilityIdentifier("I got it")
                            .coachTarget("station.next")
                    } else {
                        let target = coach.step?.target == "station.revealAgain" ? "station.revealAgain" : "station.reveal"
                        Button("Reveal step", systemImage: "eye") {
                            withAnimation(reduceMotion ? nil : StudyMotion.selection) { revealed = true }
                            coach.used(target)
                        }.buttonStyle(StudyButtonStyle(prominent: true))
                            .coachTarget("station.reveal")
                    }
                }
            }
        }
    }

    private var stationOptions: some View {
        Menu {
            if deadline == nil {
                Button("Start 15 min", systemImage: "timer") {
                    deadline = .now.addingTimeInterval(900)
                }
            }
            Button("Start over", systemImage: "arrow.counterclockwise") {
                reset(restarts: progress.restarts + 1)
            }
        } label: {
            Label("Station options", systemImage: "ellipsis").labelStyle(.iconOnly).frame(minWidth: 22)
        }
        .buttonStyle(StudyButtonStyle(compact: true))
        .coachTarget("station.options", radius: StudyCornerRadius.compactButton)
    }

    private func completeStep() {
        let advanced = StationProgress(step: progress.step + 1, restarts: progress.restarts)
        withAnimation(reduceMotion ? nil : StudyMotion.selection) {
            history.update {
                $0.stations[station.id] = advanced
                $0.studyDays.append(.now)
            }
            revealed = false
        }
        coach.used("station.next", replacingControls: true)
    }

    private func reset(restarts: Int) {
        history.update { $0.stations[station.id] = StationProgress(restarts: restarts) }
        revealed = false
    }
}

struct PatientScreen: View {
    let patient: StudyPatient
    var lecture: String?
    @Environment(StudyHistory.self) private var history
    @Environment(StudyCoach.self) private var coach
    @State private var decision = false

    private var attempt: PatientAttempt { history.snapshot.patients[patient.id] ?? PatientAttempt() }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicType
    private var theme: StudyTheme { StudyMode.cases.theme }
    private var phase: Int { attempt.finished ? 2 : decision ? 1 : 0 }

    var body: some View {
        ZStack {
            StudyPage(title: patient.title, artwork: phase == 2 ? .cases : nil, coachScreen: .patient) {
                if !attempt.finished && !decision {
                    StudyLiveEcgRibbon(rhythm: .sinus)
                }
                if attempt.finished { debrief }
                else if decision { decisionForm }
                else { chart }
            }
            .id(phase)
            .transition(coach.lesson == .cases
                ? StudyMotion.guidePage(backwards: phase == 0, reduceMotion: reduceMotion)
                : StudyMotion.page(backwards: phase == 0, reduceMotion: reduceMotion))
        }
        .clipped()
        .safeAreaInset(edge: .top, spacing: 0) { caseStatus }
        .safeAreaInset(edge: .bottom, spacing: 0) { caseShelf }
        .studyCoach(.patient)
        .background(theme.canvas.ignoresSafeArea())
        .toolbarBackground(theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .studyModeJump()
        .studyMode(.cases)
        .onChange(of: phase, initial: true) { _, phase in
            if phase == 2 { coach.show("case.debrief") }
            if phase == 0 && !attempt.findings.isEmpty { coach.show("case.decide") }
        }
    }

    private var caseStatus: some View {
        VStack(alignment: .leading, spacing: 7) {
            StudyStepBar(titles: ["Chart", "Decide", "Debrief"], current: phase,
                         selectPrevious: phase == 1 ? { _ in goToChart() } : nil)
                .frame(maxWidth: .infinity)
            if !attempt.finished {
                let minutes = patient.minutesUsed(attempt)
                StudyRunProgress(title: "\(minutes) of \(patient.budget) min", icon: "clock",
                                 value: Double(min(minutes, patient.budget)), total: Double(patient.budget))
            }
        }
        .frame(maxWidth: 620).padding(.horizontal, 20).padding(.bottom, 8)
        .frame(maxWidth: .infinity).background(theme.canvas)
    }

    private var caseShelf: some View {
        StudyActionArea {
            if attempt.finished {
                Button("Practise again", systemImage: "arrow.counterclockwise", action: restart)
                    .buttonStyle(StudyButtonStyle(prominent: true))
            } else if decision {
                let layout = dynamicType.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 7)) : AnyLayout(HStackLayout(spacing: 7))
                layout {
                    Button("Chart", systemImage: "arrow.left", action: goToChart)
                        .buttonStyle(StudyButtonStyle(compact: true))
                    Button("Confirm and debrief", systemImage: "checkmark", action: finish)
                        .buttonStyle(StudyButtonStyle(prominent: true))
                        .disabled(attempt.next == nil || attempt.ranked.isEmpty)
                        .accessibilityIdentifier("case.finish")
                        .coachTarget("case.finish")
                }
            } else {
                Button("Make a decision", systemImage: "arrow.right", action: nextPhase)
                    .buttonStyle(StudyButtonStyle(prominent: true))
                    .accessibilityIdentifier("case.decision")
                    .coachTarget("case.decide")
            }
        }
    }

    private func nextPhase() {
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) { decision = true }
        coach.used("case.decide", replacingControls: true)
    }

    private func restart() {
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
            change { $0 = PatientAttempt() }
            decision = false
        }
    }

    private func goToChart() {
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) { decision = false }
        coach.revisit(attempt.findings.isEmpty ? "case.assess" : "case.decide")
    }

    private func finish() {
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
            change { patient.finish(&$0) }
        }
        coach.used("case.finish")
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                StudyArtworkHeader(artwork: .cases, placement: .hero) {
                    VStack(alignment: .leading, spacing: 7) {
                        if let priority = patient.priority {
                            Label(priority.deadline > 0 ? "Time-critical case" : "Stable case",
                                  systemImage: priority.deadline > 0 ? "waveform.path.ecg" : "heart.text.clipboard")
                                .font(.caption.bold()).foregroundStyle(theme.ink)
                        }
                        StudyHeading(title: "On arrival", icon: StudyMode.cases.symbol, font: .headline)
                    }
                }
                Text(patient.presentation).font(.title3.bold())
                Text(patient.observations)
            }.studyPanel()
            StudyHeading(title: "Assess the patient", icon: "magnifyingglass")
            ForEach(patient.actions) { action in
                if attempt.findings.contains(action.id) {
                    VStack(alignment: .leading, spacing: 5) {
                        Label(action.title, systemImage: "checkmark.circle").bold()
                        Text(action.result)
                    }.studyPanel(depth: .recessed)
                } else {
                    Button {
                        withAnimation(reduceMotion ? nil : StudyMotion.selection) {
                            change { patient.perform(action, in: &$0) }
                        }
                        coach.used("case.assess")
                    } label: {
                        StudyRow(title: action.title, detail: "\(action.minutes) min", icon: "doc.text.magnifyingglass")
                    }.buttonStyle(StudyButtonStyle())
                        .coachTarget(action.id == patient.actions.first?.id ? "case.assess" : action.id.uuidString)
                }
            }
        }
    }

    private var decisionForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            StudyHeading(title: "Likely diagnoses", icon: "list.number")
            Text("Rank up to three. Tap again to remove.")
                .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
            ForEach(patient.differential.indices, id: \.self) { index in
                let rank = attempt.ranked.firstIndex(of: index)
                Button {
                    change { run in
                        if let rank = run.ranked.firstIndex(of: index) { run.ranked.remove(at: rank) }
                        else if run.ranked.count < 3 { run.ranked.append(index) }
                    }
                    coach.used("case.rank")
                } label: {
                    Label(patient.differential[index], systemImage: rank.map { "\($0 + 1).circle.fill" } ?? "circle")
                }.buttonStyle(StudyButtonStyle(selected: rank != nil))
                    .accessibilityValue(rank.map { "Rank \($0 + 1)" } ?? "Unranked")
                    .coachTarget(index == 0 ? "case.rank" : "case.rank.\(index)")
            }
            StudyHeading(title: "Best next step", icon: "arrow.right.circle")
                .padding(.top, 4)
            ForEach(patient.nextSteps.indices, id: \.self) { step in
                Button {
                    change { $0.next = step }
                    coach.used("case.next")
                } label: {
                    HStack(spacing: 10) {
                        AnswerMarker(index: step)
                        Text(patient.nextSteps[step])
                    }
                }
                .buttonStyle(StudyButtonStyle(selected: attempt.next == step))
                .accessibilityAddTraits(attempt.next == step ? .isSelected : [])
                .coachTarget(step == 0 ? "case.next" : "case.next.\(step)")
            }
        }
    }

    private var debrief: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudyHeading(title: "Discharge summary", icon: "doc.text")
                .coachTarget("case.debrief", radius: 12)
            if let outcome = attempt.outcome {
                let details = outcomeDetails(outcome)
                VStack(alignment: .leading, spacing: 8) {
                    Label(details.title, systemImage: details.icon).font(.headline)
                    if outcome == .fatalDelay, let priority = patient.priority,
                       patient.actions.indices.contains(priority.firstAction) {
                        let critical = patient.actions[priority.firstAction]
                        Text("Critical action: \(critical.title)")
                        Text("Deadline: \(priority.deadline) min · Elapsed: \(patient.minutesUsed(attempt)) min")
                            .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                    }
                }.studyPanel()
            }
            HStack(spacing: 18) {
                ScoreDial(score: patient.total(attempt), total: 100)
                Text("\(patient.total(attempt)) / 100").font(.largeTitle.bold())
            }
            let marks = patient.marks(attempt)
            VStack(spacing: 10) {
                ForEach(marks.indices, id: \.self) { index in
                    HStack {
                        Text(marks[index].0)
                        Spacer()
                        Text("\(marks[index].1) / \(marks[index].2)").monospacedDigit()
                    }
                }
            }.studyPanel()
            let missed = patient.actions.filter { $0.redFlag && !attempt.findings.contains($0.id) }
            if !missed.isEmpty {
                Label("Missed red flags", systemImage: "exclamationmark.triangle")
                    .font(.headline).foregroundStyle(StudyMode.cases.theme.ink)
                ForEach(missed) { action in
                    VStack(alignment: .leading) { Text(action.title).bold(); Text(action.result) }
                        .studyPanel(depth: .recessed)
                }
            }
            Text(patient.differential[patient.correctDiagnosis]).font(.title3.bold())
            StudyHeading(title: "Best next step", icon: "arrow.right.circle", font: .headline)
            Text(patient.nextSteps[patient.correctStep])
            Text(patient.teaching)
            if let priority = patient.priority {
                StudyHeading(title: "What to prioritize", icon: "list.number", font: .headline)
                Text(priority.rationale)
            }
            AccuracyControl(item: .patient(patient, source: lecture))
        }
    }

    private func outcomeDetails(_ outcome: PatientAttempt.Outcome) -> (title: String, icon: String) {
        switch outcome {
        case .managed: ("Patient managed", "checkmark.circle")
        case .needsReview: ("Review your decisions", "arrow.turn.up.left")
        case .fatalDelay: ("Patient died after a critical delay", "heart.slash")
        case .fatalDecision: ("The chosen action led to a fatal outcome", "heart.slash")
        }
    }

    private func change(_ body: (inout PatientAttempt) -> Void) {
        history.update {
            var run = $0.patients[patient.id] ?? PatientAttempt()
            let wasFinished = run.finished
            body(&run)
            $0.patients[patient.id] = run
            if !wasFinished && run.finished { $0.studyDays.append(.now) }
        }
    }
}


struct StudyPicture: View {
    let data: Data
    var covers: [CardPicture.Cover] = []
    var activeCover: CardPicture.Cover? = nil
    @Environment(\.studyTheme) private var theme

    var body: some View {
        if let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable().scaledToFit()
                .overlay {
                    GeometryReader { geometry in
                        ForEach(Array(covers.enumerated()), id: \.offset) { _, cover in
                            bar(cover, in: geometry.size, active: false)
                        }
                        if let activeCover { bar(activeCover, in: geometry.size, active: true) }
                    }.allowsHitTesting(false)
                }
                .accessibilityLabel(covers.isEmpty && activeCover == nil ? "Study image" : "Study image with labels covered")
        }
    }

    private func bar(_ cover: CardPicture.Cover, in size: CGSize, active: Bool) -> some View {
        Rectangle().fill(.black)
            .overlay { if active { Rectangle().strokeBorder(theme.rim, lineWidth: 2) } }
            .frame(width: size.width * cover.w, height: size.height * cover.h)
            .position(x: (cover.x + cover.w / 2) * size.width, y: (cover.y + cover.h / 2) * size.height)
    }
}
