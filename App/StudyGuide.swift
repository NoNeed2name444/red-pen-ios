import Observation
import SwiftUI
import UIKit

/// In-app instructions are searchable by action as well as by mode.
struct StudyGuide: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var search = ""
    @State private var expanded: String?
    @State private var walkthrough = false
    let open: (StudyGuideDestination) -> Void

    private struct Topic: Identifiable {
        let id: String
        let title: String
        var mode: StudyMode? = nil
        var icon = "book.closed"
        let instructions: [(String, String)]

        func matching(_ query: String) -> [(String, String)] {
            let term = query.trimmed
            if term.isEmpty || title.localizedCaseInsensitiveContains(term) { return instructions }
            return instructions.filter { ($0.0 + " " + $0.1).localizedCaseInsensitiveContains(term) }
        }
    }

    var body: some View {
        NavigationStack {
            if walkthrough {
                StudyWalkthrough(showGuide: { walkthrough = false }, open: { destination in
                    open(destination)
                    dismiss()
                }, finish: { dismiss() })
            } else {
                StudyPage(title: "Study guide") {
                    if search.trimmed.isEmpty {
                        Button { open(.live); dismiss() } label: {
                            StudyRow(title: "Start walkthrough", detail: "Practise on the real screens, from Today through Settings.", icon: "hand.tap")
                        }
                        .buttonStyle(StudyButtonStyle(prominent: true))
                        .accessibilityIdentifier("guide.live")
                        Button { walkthrough = true } label: {
                            StudyRow(title: "Illustrated guide", detail: "Look up a feature with illustrated examples.", icon: "play.rectangle")
                        }
                        .buttonStyle(StudyButtonStyle())
                        .accessibilityIdentifier("guide.walkthrough")
                    }
                    if Self.topics.allSatisfy({ $0.matching(search).isEmpty }) {
                        StudyEmptyState(title: "No results", icon: "magnifyingglass", detail: "Try cards, focus, or import.")
                    } else {
                        ForEach(Self.topics) { topic in
                            let matches = topic.matching(search)
                            if !matches.isEmpty { topicCard(topic, instructions: matches) }
                        }
                    }
                }
                .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search the guide")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            }
        }
        .studyTheme(.menu)
    }

    private func topicCard(_ topic: Topic, instructions: [(String, String)]) -> some View {
        let browsing = search.trimmed.isEmpty
        let opened = !browsing || expanded == topic.id
        return VStack(alignment: .leading, spacing: 13) {
            if browsing {
                Button {
                    withAnimation(reduceMotion ? nil : StudyMotion.selection) {
                        expanded = opened ? nil : topic.id
                    }
                } label: {
                    HStack(spacing: 11) {
                        StudySymbol(name: topic.mode?.symbol ?? topic.icon, size: 34)
                        Text(topic.title).font(.headline)
                        Spacer(minLength: 8)
                        Image(systemName: opened ? "chevron.up" : "chevron.down")
                            .font(.footnote.weight(.semibold)).accessibilityHidden(true)
                    }
                }
                .buttonStyle(StudyButtonStyle(selected: opened))
                .accessibilityIdentifier("guide.topic.\(topic.id)")
                .accessibilityValue(opened ? "Expanded" : "Collapsed")
            } else {
                StudyHeading(title: topic.title, icon: topic.mode?.symbol ?? topic.icon, font: .headline)
            }
            if opened {
                VStack(alignment: .leading, spacing: 13) {
                    ForEach(instructions, id: \.0) { title, explanation in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(title).font(.subheadline.bold())
                            Text(explanation).font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                        }
                    }
                    if let mode = topic.mode {
                        Button("Open \(mode.title)", systemImage: "arrow.right") { open(.mode(mode)); dismiss() }
                            .buttonStyle(StudyButtonStyle(compact: true))
                            .accessibilityIdentifier("guide.open.\(mode.rawValue)")
                    }
                }.studyPanel(depth: .recessed).transition(.opacity)
            }
        }
    }

    private static let topics = [
        Topic(id: "navigation", title: "Find your way around", icon: "square.grid.2x2", instructions: [
            ("Today", "See your exam countdown, start a practice session, or check what’s due."),
            ("Study", "Open a mode to see its saved sets. Manage library shows your folders and sets together."),
            ("Create", "Choose what to make from your material, write a quiz, or import a saved set."),
            ("Tools", "Find your progress, clinical tools, library settings, and exam preparation.")
        ]),
        Topic(id: "mcq", title: "Questions", mode: .questions, instructions: [
            ("Practise", "Choose an answer and check it. You can record how sure you are. Saved sets remember your place."),
            ("Review a mistake", "Choose why you missed it and open Progress to retry questions with the same reason. You can also ask for an explanation or save a rule."),
            ("Flag or time a set", "Flag questions to come back to them. The options menu opens timed practice or turns the set into cards."),
            ("Sit a mock", "Mock paper is available when you have at least ten questions. See your marks and misses at the end.")
        ]),
        Topic(id: "anki", title: "Cards", mode: .cards, instructions: [
            ("Review a deck", "Recall the answer, reveal it, then rate it. Each rating shows when the card returns."),
            ("Generate cards", "Choose Q&A, cloze, image occlusion or mixed. Add a labelled image to practise one covered region at a time."),
            ("Manage review", "Use review options to bury or suspend a card. Undo a rating or use Study ahead when your queue is empty."),
            ("Quiz a saved deck", "Open Review options and choose Make a quiz from this deck. Preview the questions, practise them, or save the quiz.")
        ]),
        Topic(id: "cases", title: "Cases", mode: .cases, instructions: [
            ("Assess the patient", "Open a patient, read the chart and choose assessments. Each one uses simulated time."),
            ("Decide and debrief", "Rank likely diagnoses and choose the next step. Your score reflects what you prioritized. A critical delay or unsafe choice can end the case.")
        ]),
        Topic(id: "osce", title: "OSCE", mode: .osce, instructions: [
            ("Rehearse a station", "Say each step aloud, then reveal it. Repeat the step or move on. The timer is optional."),
            ("Practise with a spoken patient", "Open a station’s spoken practice to talk or type. Request feedback to see which checklist steps you covered."),
            ("Resume practice", "Reopen a station to continue. After finishing, practise it again whenever you need.")
        ]),
        Topic(id: "narrate", title: "Audio", mode: .audio, instructions: [
            ("Listen and read", "Use Listen for the player or open Transcript and tap a word to play from there. You can switch views while listening. Reopening restores your place."),
            ("Record audio", "From Audio, record or open a file and transcribe it on your iPhone. Open the transcript menu to edit a line or jump to a section."),
            ("Practise aloud", "Use Commute mode for spoken review or Explain it back for feedback on a topic.")
        ]),
        Topic(id: "sets", title: "Make or import a set", icon: "doc.badge.plus", instructions: [
            ("Generate a set", "Choose a mode, add material and review the draft before saving. Save and study opens it immediately."),
            ("Write or import", "Choose Write to enter your own material. Open a PDF with selectable text, a Word or PowerPoint file, a text file, or a compatible Stethoscore set."),
            ("Assistant and accuracy", "Ask the assistant for help or a recall check. Use Accuracy to check individual items or saved sets.")
        ]),
        Topic(id: "library", title: "Manage your library", icon: "folder", instructions: [
            ("Organize sets", "Open Tools, then Manage library. Create a folder, then select the sets to move."),
            ("Edit a saved set", "Use a set’s options to rename it or edit the content."),
            ("Move your library", "Open Library actions to make a backup, restore one or import an Anki package. Account and sync is in Settings.")
        ]),
        Topic(id: "plan", title: "Plan and track study", icon: "calendar.badge.clock", instructions: [
            ("Start a session", "Start from Today. Due cards come first, then recent misses or questions from your library."),
            ("Plan your time", "Set an exam date, daily goal and focus timer in Exam plan."),
            ("Find your work", "Search for material from any mode. Open Progress for accuracy by subject or Rule sheet for saved reminders."),
            ("Prepare for an exam", "Choose an exam in Exam prep to see its syllabus, pacing and mock papers. Use Custom session to practise selected material.")
        ]),
        Topic(id: "clinical", title: "Clinical study tools", icon: "cross.case", instructions: [
            ("Study Lens", "Scan or paste a practice question. Review the extracted text before asking for an answer."),
            ("Clinical reasoning", "Compare lookalike conditions or read an illness script. Use your own study material or open an example."),
            ("Ward Pocket", "Look up reference ranges, calculators and clinical scores for study.")
        ]),
        Topic(id: "settings", title: "Settings and support", icon: "gearshape", instructions: [
            ("Study preferences", "Set goals, reminders, card scheduling and daily limits under Study. Toggle example sets there too."),
            ("Account and privacy", "Sync with Apple or pair a device. Review AI sharing, set up App Lock or delete your account."),
            ("Appearance and support", "Choose System, Light or Dark. Replay the walkthrough or send a support report.")
        ])
    ]
}

enum StudyGuideDestination {
    case mode(StudyMode)
    case tool(StudyTool)
    case create, tutor
    case live
}

struct StudyWalkthrough: View {
    static let pendingKey = "study.walkthrough.pending"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    @State private var artIndex = 0
    @State private var backwards = false
    @State private var replay = 0
    @State private var revealed = false
    @State private var answer: Int?
    @State private var showChapters = false
    @State private var returnToGuide = false
    let showGuide: () -> Void
    let open: (StudyGuideDestination) -> Void
    let finish: () -> Void

    private struct Art: Identifiable {
        let id: String
        var title: String { id }
        var illustration: StudyIllustration? = nil
        var scene: MiniatureSequence? = nil

        init(_ title: String, _ illustration: StudyIllustration) {
            id = title
            self.illustration = illustration
        }

        init(_ title: String, scene: MiniatureSequence) {
            id = title
            self.scene = scene
        }
    }

    private struct Action: Identifiable {
        let id: String
        let destination: StudyGuideDestination

        init(_ title: String, _ destination: StudyGuideDestination) {
            id = title
            self.destination = destination
        }
    }

    private struct Chapter {
        let title: String
        let path: String
        let guidance: [String]
        let artwork: [Art]
        var mode: StudyMode? = nil
        var actions: [Action] = []
    }

    private var chapter: Chapter { Self.chapters[index] }
    private var chapterTheme: StudyTheme { chapter.mode?.theme ?? .menu }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Chapter \(index + 1) of \(Self.chapters.count)")
                    .font(.caption.weight(.semibold)).foregroundStyle(chapterTheme.ink)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                ProgressView(value: Double(index + 1), total: Double(Self.chapters.count))
                    .progressViewStyle(StudyProgressStyle())
                    .accessibilityLabel("Walkthrough progress")
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            ZStack {
                StudyPage(title: "Walkthrough") {
                    gallery
                    VStack(alignment: .leading, spacing: 13) {
                        Text(chapter.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("walkthrough.chapter")
                        Label(chapter.path, systemImage: "arrow.turn.down.right")
                            .font(.footnote.weight(.semibold)).foregroundStyle(chapterTheme.ink)
                        ForEach(chapter.guidance.indices, id: \.self) { offset in
                            Text(chapter.guidance[offset]).font(.body)
                        }
                    }.studyPanel()
                    practice
                    ForEach(chapter.actions) { action in
                        Button(action.id, systemImage: "arrow.up.right") { open(action.destination) }
                            .buttonStyle(StudyButtonStyle())
                    }
                }
                .id(index)
                .transition(StudyMotion.page(backwards: backwards, reduceMotion: reduceMotion))
            }
            StudyActionArea {
                HStack(spacing: 10) {
                    if index > 0 {
                        Button("Back", systemImage: "chevron.left") { move(to: index - 1) }
                            .buttonStyle(StudyButtonStyle(compact: true))
                    }
                    Button(index == Self.chapters.count - 1 ? "Finish tour" : "Next",
                           systemImage: index == Self.chapters.count - 1 ? "checkmark" : "chevron.right") {
                        if index == Self.chapters.count - 1 { finish() }
                        else { move(to: index + 1) }
                    }
                    .buttonStyle(StudyButtonStyle(prominent: true))
                    .accessibilityIdentifier("walkthrough.next")
                }
            }
        }
        .background(chapterTheme.canvas.ignoresSafeArea())
        .navigationTitle("Walkthrough").navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(chapterTheme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Chapters", systemImage: "list.bullet") { showChapters = true }
                    .accessibilityIdentifier("walkthrough.chapters")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Close") { finish() }
                    .accessibilityIdentifier("walkthrough.close")
            }
        }
        .sheet(isPresented: $showChapters, onDismiss: {
            if returnToGuide {
                returnToGuide = false
                showGuide()
            }
        }) {
            NavigationStack {
                StudyPage(title: "Chapters") {
                    ForEach(Self.chapters.indices, id: \.self) { position in
                        Button {
                            move(to: position)
                            showChapters = false
                        } label: {
                            StudyRow(title: Self.chapters[position].title, detail: Self.chapters[position].path,
                                     icon: Self.chapters[position].mode?.symbol ?? "book.closed")
                        }
                        .buttonStyle(StudyButtonStyle(selected: position == index))
                        .accessibilityAddTraits(position == index ? .isSelected : [])
                    }
                    Button("Search the study guide", systemImage: "magnifyingglass") {
                        returnToGuide = true
                        showChapters = false
                    }.buttonStyle(StudyButtonStyle())
                }
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showChapters = false } } }
            }
            .studyTheme(.menu)
        }
        .studyTheme(chapterTheme)
    }

    private var gallery: some View {
        let artwork = chapter.artwork[min(artIndex, chapter.artwork.count - 1)]
        return VStack(alignment: .leading, spacing: 8) {
            Group {
                if let scene = artwork.scene {
                    StudyMotionClip(scene)
                        .id(replay)
                        .frame(width: 148, height: 148)
                } else if let illustration = artwork.illustration {
                    StudyArtwork(artwork: illustration, size: 148)
                }
            }
            .frame(maxWidth: .infinity)
            .background { StudySurface(depth: .recessed, fill: chapterTheme.wash) }

            HStack {
                Text(artwork.title).font(.caption.weight(.semibold)).foregroundStyle(chapterTheme.ink)
                Spacer(minLength: 6)
                if let scene = artwork.scene, !scene.loops, !reduceMotion {
                    Button("Replay", systemImage: "arrow.counterclockwise") { replay += 1 }
                        .buttonStyle(StudyButtonStyle(compact: true))
                }
            }
            if chapter.artwork.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(chapter.artwork.indices, id: \.self) { selection in
                            Button(chapter.artwork[selection].title) {
                                withAnimation(reduceMotion ? nil : StudyMotion.selection) { artIndex = selection }
                            }
                            .buttonStyle(StudyButtonStyle(selected: artIndex == selection, compact: true))
                            .accessibilityAddTraits(artIndex == selection ? .isSelected : [])
                        }
                    }.padding(2)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    @ViewBuilder private var practice: some View {
        switch chapter.mode {
        case .questions:
            VStack(alignment: .leading, spacing: 10) {
                Text("Try a question").font(.headline)
                Text("Which vessels carry blood from the lungs to the left atrium?")
                Button("Pulmonary arteries") { answer = 0 }.buttonStyle(StudyButtonStyle(selected: answer == 0))
                    .accessibilityAddTraits(answer == 0 ? .isSelected : [])
                Button("Pulmonary veins") { answer = 1 }.buttonStyle(StudyButtonStyle(selected: answer == 1))
                    .accessibilityAddTraits(answer == 1 ? .isSelected : [])
                if let answer {
                    Label(answer == 1 ? "Correct. The pulmonary veins return blood to the left atrium." :
                            "Try again. Pulmonary arteries carry blood towards the lungs.",
                          systemImage: answer == 1 ? "checkmark.circle" : "arrow.counterclockwise")
                        .font(.subheadline)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }.studyPanel(depth: .recessed)
        case .cards:
            VStack(alignment: .leading, spacing: 10) {
                Text("Try a flashcard").font(.headline)
                Text("Which chamber pumps blood into the aorta?")
                if revealed { Text("The left ventricle.").font(.subheadline.weight(.semibold)) }
                Button(revealed ? "Hide answer" : "Reveal answer", systemImage: revealed ? "eye.slash" : "eye") {
                    withAnimation(reduceMotion ? nil : StudyMotion.selection) { revealed.toggle() }
                }.buttonStyle(StudyButtonStyle())
                    .accessibilityIdentifier("walkthrough.reveal")
            }.studyPanel(depth: .recessed)
        default:
            EmptyView()
        }
    }

    private func move(to next: Int) {
        guard next != index, Self.chapters.indices.contains(next) else { return }
        backwards = next < index
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
            artIndex = 0
            revealed = false
            answer = nil
            index = next
        }
    }

    private static let chapters: [Chapter] = [
        Chapter(title: "Find your way around", path: "Today and the dock", guidance: [
            "Today shows your next review and exam date. Open Study for Quiz, Cards, Cases, OSCE and Audio.",
            "Search above the page for sets or tools. In a study session, use the mode switch to go straight to another shelf."
        ], artwork: [Art("Study desk", scene: .launch), Art("Home miniature", .home), Art("Setup planner", scene: .setup)]),
        Chapter(title: "Make a study set", path: "Create", guidance: [
            "Choose a mode, then paste material or import a file. Choose Write to make your own set. Card generation also accepts images.",
            "Choose instructions and generate. You can keep studying while it runs. Reopen the draft above the dock, check it and save it."
        ], artwork: [Art("Paper feeder", scene: .generation), Art("Material tray", .importTray), Art("Instructions", .generationSettings), Art("Draft review", .draftReview)],
                actions: [Action("Open Create", .create)]),
        Chapter(title: "Practise questions", path: "Questions → Anatomy warm-up", guidance: [
            "Choose an answer, record your confidence if you like, and tap Check answer. Read the feedback before moving on.",
            "Flag a question to revisit it. Use the set menu for timed practice or to turn a quiz into cards."
        ], artwork: [Art("Question set", .questions), Art("Quiz results", scene: .results), Art("Report a question", .report)], mode: .questions,
                actions: [Action("Open Questions", .mode(.questions))]),
        Chapter(title: "Review with cards", path: "Cards → Due today or a saved deck", guidance: [
            "Recall the answer before revealing it. Again, Hard, Good and Easy set when the card comes back.",
            "Make Q&A, cloze or image occlusion cards, or mix the formats. Open Review options to study ahead, adjust review or make a quiz."
        ], artwork: [Art("Flashcards", .cards), Art("Q&A", .cardQA), Art("Cloze deletion", .cloze), Art("Image occlusion", .imageOcclusion)], mode: .cards,
                actions: [Action("Open Cards", .mode(.cards)), Action("Open Card review", .tool(.reviewSettings))]),
        Chapter(title: "Prioritize in a case", path: "Cases → Open a patient", guidance: [
            "Read the chart and choose assessments. Each action spends simulated time.",
            "Rank possible diagnoses, choose the next step, then compare your decisions with the debrief."
        ], artwork: [Art("Patient monitor", .cases), Art("Symptom blocks", .symptomBlocks)], mode: .cases, actions: [Action("Open Cases", .mode(.cases))]),
        Chapter(title: "Rehearse an OSCE", path: "OSCE → Open a station", guidance: [
            "Say the next step aloud before you reveal it. Use Redo step to practise it again.",
            "Use the timer for exam pacing, or open spoken practice to work through a station with a simulated patient."
        ], artwork: [Art("Station practice", .osce), Art("Spoken patient", .spokenPatient)], mode: .osce, actions: [Action("Open OSCE", .mode(.osce))]),
        Chapter(title: "Listen and practise aloud", path: "Audio → Record or import audio", guidance: [
            "Play a transcript or tap a word to start there. Adjust speed or set a sleep timer. The highlighted words follow playback.",
            "Use Commute mode for hands-free review. Explain it back gives feedback on a topic and can turn missed points into cards."
        ], artwork: [Art("Audio", .audio), Art("Recorder", .audioRecord), Art("Commute", .commute), Art("Explain it back", .explainBack)], mode: .audio,
                actions: [Action("Open Audio", .mode(.audio)), Action("Record or import audio", .tool(.record)),
                          Action("Open Commute mode", .tool(.commute)), Action("Open Explain it back", .tool(.explain))]),
        Chapter(title: "Plan your study", path: "Tools → Focus & goals or Exam prep", guidance: [
            "Set your daily goal and exam date, then start a focus block. Custom sessions let you practise selected material.",
            "Choose an exam to see coverage and pacing. Open Mock paper for a timed sitting, then review what you missed."
        ], artwork: [Art("Focus timer", .focus), Art("Exam prep", .exam), Art("Mock paper", .mockPaper), Art("Exam break", .examBreak), Art("Mock results", .examResults),
                     Art("Exam target", .examTarget), Art("Syllabus", .syllabus), Art("Pacing", .pacing), Art("Custom session", .customSession)],
                actions: [Action("Open Focus & goals", .tool(.focus)), Action("Open Exam prep", .tool(.exam)), Action("Open Mock paper", .tool(.mock))]),
        Chapter(title: "Learn from your attempts", path: "Tools → Progress or Rules", guidance: [
            "Progress shows how you're doing by subject. After a miss, record why it happened so you can revisit similar mistakes.",
            "Save short takeaways in Rules. Question twins give you another version of a concept to try later."
        ], artwork: [Art("Study progress", .progress), Art("Rule sheet", .ruleBook), Art("Question twins", .questionTwins)],
                actions: [Action("Open Progress", .tool(.progress)), Action("Open Rules", .tool(.rules)), Action("Open Question twins", .tool(.twins))]),
        Chapter(title: "Organize your library", path: "Tools → Manage library", guidance: [
            "Create folders and move related sets into them. Open a set’s menu to edit, share or convert it.",
            "Open Sources to revisit imported material. Library actions lets you import Anki decks, export a backup or restore one."
        ], artwork: [Art("Library", .library), Art("Sources", .sources), Art("Edit set", .editSet),
                     Art("Folder", .folder), Art("Backup", .backup), Art("Turn into", .convertSet)],
                actions: [Action("Open Manage library", .tool(.library)), Action("Open Sources", .tool(.sources))]),
        Chapter(title: "Ask and check", path: "Tools → Ask tutor, Accuracy or Study Lens", guidance: [
            "Ask the tutor to explain an answer or check your recall. Use Accuracy to see the result and supporting references.",
            "Study Lens extracts text from a practice question. Review it before asking for help. AI tools ask your permission to share study material."
        ], artwork: [Art("Tutor", .tutor), Art("Accuracy", .accuracy), Art("Study Lens", .lens), Art("Scan preview", .scanPreview)],
                actions: [Action("Open Ask tutor", .tutor), Action("Open Accuracy", .tool(.accuracy)), Action("Open Study Lens", .tool(.lens))]),
        Chapter(title: "Use clinical study tools", path: "Tools → Clinical tools", guidance: [
            "Open Clinical reasoning to compare lookalikes and review illness scripts. Try the examples before adding your own material.",
            "Ward Pocket brings together reference ranges, calculators and scores for learning."
        ], artwork: [Art("Clinical reasoning", .reasoning), Art("Ward Pocket", .ward), Art("Lookalike duel", .duel), Art("Disease script", .diseaseScript),
                     Art("Calculator", .calculator), Art("Lab values", .labValues), Art("Clinical score", .clinicalScore)],
                actions: [Action("Open Clinical reasoning", .tool(.reasoning)), Action("Open Ward Pocket", .tool(.ward))]),
        Chapter(title: "Make it yours", path: "Tools → Settings", guidance: [
            "Choose the appearance and review schedule that suit you. Adjust reminders, daily goals, example sets and App Lock.",
            "Account sync is optional. Manage your account, AI sharing and support here. Reopen the walkthrough any time from Help."
        ], artwork: [Art("Settings", .settings), Art("Account", .account), Art("Reminders", .reminders),
                     Art("Privacy", .privacy), Art("Pair devices", .devicePair), Art("Support", .support)],
                actions: [Action("Open Settings", .tool(.settings))])
    ]
}

enum StudyCoachScreen: Hashable {
    case library, quiz, cards, caseList, patient, stationList, station, audio, creator, settings
}

enum StudyCoachLesson: String, CaseIterable, Identifiable {
    case home, quiz, cards, cases, osce, audio, creation, tools, settings

    var id: Self { self }

    var title: String {
        switch self {
        case .home: "Find your way around"
        case .quiz: "Answer a question"
        case .cards: "Review a flashcard"
        case .cases: "Work through a case"
        case .osce: "Practise an OSCE station"
        case .audio: "Use the audio player"
        case .creation: "Create a quiz"
        case .tools: "Your study tools"
        case .settings: "Find your settings"
        }
    }

    var mode: StudyMode? {
        switch self {
        case .home, .tools, .settings: nil
        case .quiz, .creation: .questions
        case .cards: .cards
        case .cases: .cases
        case .osce: .osce
        case .audio: .audio
        }
    }

    var artwork: StudyIllustration {
        if self == .creation { return .importTray }
        if self == .settings { return .settings }
        return mode.map(StudyIllustration.init(mode:)) ?? .home
    }

    struct Step: Identifiable {
        let screen: StudyCoachScreen
        let target: String
        let title: String
        let tip: String
        let requiresAction: Bool
        var id: String { target }
        var anchor: String {
            switch target {
            case "station.revealAgain": "station.reveal"
            case "audio.play", "audio.pause": "audio.playback"
            case "creator.materialNext", "creator.coverageNext": "creator.continue"
            default: target
            }
        }
        var spotlightAnchor: String {
            switch target {
            case "quiz.answers", "quiz.confidence", "card.ratings": anchor + ".group"
            default: anchor
            }
        }

        init(_ screen: StudyCoachScreen, _ target: String, _ title: String, _ tip: String, readOnly: Bool = false) {
            self.screen = screen
            self.target = target
            self.title = title
            self.tip = tip
            requiresAction = !readOnly
        }
    }

    var steps: [Step] { Self.stepsByLesson[self] ?? [] }

    private static let stepsByLesson: [StudyCoachLesson: [Step]] = [
        .home: [
            Step(.library, "search", "Find a set or tool", "Try typing a topic or a name like Mock paper. Next step closes the keyboard and clears this practice search.", readOnly: true),
            Step(.library, "today.plan", "See what’s next today", "Start with cards due or a quick quiz. Set an exam date to see a countdown, or open Mock paper when you want timed practice.", readOnly: true),
            Step(.library, "dock.study", "Open your study modes", "Tap Study to open the five study modes and their saved sets."),
            Step(.library, "dock.anki", "Pick a way to study", "Quiz tests what you know, Cards schedules a review, Cases lets you make decisions, OSCE rehearses steps, and Audio reads your material aloud.", readOnly: true),
            Step(.library, "dock.create", "Bring in your own material", "Tap Create to choose what to make. You can also write a quiz, record audio, or import a saved set here."),
            Step(.library, "create.mcq", "Choose your starting point", "Choose Generate quiz to turn your material into practice questions. We’ll try the creator with sample material later.", readOnly: true),
            Step(.library, "dock.tools", "Find the rest in Tools", "Tap Tools for your exam plan, progress, tutor, clinical references, and settings. Next we’ll practise on a sample quiz.")
        ],
        .quiz: [
            Step(.quiz, "quiz.answers", "Pick an answer", "Choose an option on this practice question. Your answers in the tour stay separate from your study history."),
            Step(.quiz, "quiz.confidence", "Tell us how sure you are", "Choose Sure, Maybe, or Guess. Tracking uncertainty helps you see the difference between remembering and guessing."),
            Step(.quiz, "quiz.flag", "Save it for another look", "Tap the flag to mark this question for another look. You’ll find flagged questions on the Quiz shelf."),
            Step(.quiz, "quiz.check", "Check your reasoning", "Tap Check answer to see the correct option and its explanation."),
            Step(.quiz, "quiz.feedback", "Read the explanation", "Compare your choice with the reasoning. Use Accuracy to check the item or Ask tutor to explore the explanation.", readOnly: true),
            Step(.quiz, "quiz.next", "Keep practising", "Tap Next question to move on. At the end of a quiz, Results shows what you got right and gives you a way to retry misses.")
        ],
        .cards: [
            Step(.cards, "card.reveal", "Try to recall it first", "Say or think of the answer, then tap Reveal answer to compare."),
            Step(.cards, "card.ratings", "Choose when the card returns", "Choose how well you recalled the answer. Each rating shows when you’ll see the card again."),
            Step(.cards, "card.undo", "Change your last rating", "Tap Undo last rating, the curved arrow, to bring the last card back and choose again.")
        ],
        .cases: [
            Step(.caseList, "case.open", "Open Jordan’s chart", "Start with the first patient. Read what brought Jordan in and look at the observations."),
            Step(.patient, "case.assess", "Collect a finding", "Try asking about fluid intake and losses. Assessments use simulated time, so pick the information that could change your next decision."),
            Step(.patient, "case.decide", "Move from findings to a decision", "Tap Make a decision when you have enough information to make a call."),
            Step(.patient, "case.rank", "Rank your differential", "Put the diagnosis you think is most likely first. You can rank up to three and tap a diagnosis again to remove it."),
            Step(.patient, "case.next", "Choose what you’d do next", "Consider which action matters most for this patient right now, then select it."),
            Step(.patient, "case.finish", "Finish the case", "Tap Confirm and debrief to submit your diagnosis and next step."),
            Step(.patient, "case.debrief", "Learn from the debrief", "Review your diagnosis, next step, and timing. Read the missed findings to see what you would check on a second attempt.", readOnly: true)
        ],
        .osce: [
            Step(.stationList, "station.open", "Open a practice station", "Pick the highlighted station to work through its checklist."),
            Step(.station, "station.reveal", "Say the step, then check it", "Say what you would do first, then tap Reveal step to compare with the checklist."),
            Step(.station, "station.redo", "Give the same step another try", "Tap Redo step to hide the answer and recall it again."),
            Step(.station, "station.revealAgain", "Check your second try", "Tap Reveal step again when you’re ready to compare."),
            Step(.station, "station.next", "Move through the checklist", "Tap Next step to move on. Each station keeps your place, so you can come back to the checklist later."),
            Step(.station, "station.options", "Practise against the clock", "Station options has Start 15 min when you want a timed run. You can also start the station over here.", readOnly: true)
        ],
        .audio: [
            Step(.audio, "audio.play", "Listen to your material", "Use Play to hear the sample. Skip between sections with the arrows or use Sleep to stop listening automatically.", readOnly: true),
            Step(.audio, "audio.transcriptTab", "Follow along with Transcript", "Tap Transcript. Words are highlighted during playback. Tap a word to start from that point."),
            Step(.audio, "audio.speed", "Find a comfortable pace", "Use the speed control to slow a tricky section down or listen faster on review.", readOnly: true),
            Step(.audio, "audio.listenTab", "Return to the player", "Tap Listen to go back to the player. The audio keeps its place as you switch views.")
        ],
        .creation: [
            Step(.creator, "creator.sample", "Start with some material", "Tap Try sample to try the flow. For your own set, you can paste material or import a file."),
            Step(.creator, "creator.materialNext", "Move to coverage", "Tap Continue once you have material. The next screen controls what the quiz covers."),
            Step(.creator, "creator.difficulty", "Set the challenge", "Choose Easy for recall, Medium for practice, or Hard to connect several clues."),
            Step(.creator, "creator.count", "Decide how many questions you want", "Type the number you want, or leave it blank to cover as much of the material as possible, one concept per question.", readOnly: true),
            Step(.creator, "creator.coverageNext", "Continue to instructions", "Tap Continue to choose what the generated questions should focus on."),
            Step(.creator, "creator.prompt", "Tell the quiz what to focus on", "Select any combination of presets. You can also write your own instructions, such as focusing on one topic or using short question stems.", readOnly: true),
            Step(.creator, "creator.generate", "Start generation when you’re ready", "In your own set, Generate questions starts a draft that you can review before saving. In the tour this sample stays on your device.", readOnly: true)
        ],
        .tools: [
            Step(.library, "home.plan", "Focus & goals", "Open Focus & goals to set your exam date or daily goal, or start a timed focus block.", readOnly: true),
            Step(.library, "home.tutor", "Ask tutor", "Ask for an explanation or work through a sticking point in your material.", readOnly: true),
            Step(.library, "tool.progress", "Progress", "See your study activity, confidence and accuracy by subject to decide what to review next.", readOnly: true),
            Step(.library, "tool.rules", "Rules", "Find short takeaways you’ve saved from practice. Use them for a quick refresher.", readOnly: true),
            Step(.library, "tool.twins", "Question twins", "Try a different question on a concept you missed and see if the reasoning sticks.", readOnly: true),
            Step(.library, "tool.lens", "Study Lens", "Scan or paste a practice question to explore the answer and reasoning.", readOnly: true),
            Step(.library, "tool.reasoning", "Clinical reasoning", "Compare lookalike conditions side by side or use disease scripts to learn how a condition presents.", readOnly: true),
            Step(.library, "tool.ward", "Ward Pocket", "Look up lab ranges, calculators and clinical scores while studying.", readOnly: true),
            Step(.library, "tool.library", "Manage library", "Organise sets into folders, bring material in, share a set or keep a backup here.", readOnly: true),
            Step(.library, "tool.sources", "Sources", "Find the uploaded material behind your study sets when you want to check the original context.", readOnly: true),
            Step(.library, "tool.accuracy", "Accuracy", "Review verification results or run an accuracy check on your study material.", readOnly: true),
            Step(.library, "tool.exam", "Exam prep", "Choose an exam, see the topics you’ve covered, or build a session for the areas you want to practise.", readOnly: true),
            Step(.library, "tool.mock", "Mock paper", "Start a timed paper when you want to practise pacing and get your results at the end.", readOnly: true)
        ],
        .settings: [
            Step(.settings, "settings.goals", "Focus & goals", "Change your study target or exam date as your plans evolve.", readOnly: true),
            Step(.settings, "settings.cards", "Card review", "Choose how cards are scheduled and set daily limits that fit your time.", readOnly: true),
            Step(.settings, "settings.reminders", "Reminders", "Pick which study nudges you want, and when you’d like them.", readOnly: true),
            Step(.settings, "settings.examples", "Example sets", "Keep the examples while finding your feet. Hide them whenever you want to see just your own sets.", readOnly: true),
            Step(.settings, "settings.appearance", "Appearance", "Follow your device theme with System, or choose Light or Dark.", readOnly: true),
            Step(.settings, "settings.account", "Account and sync", "Sign in, pair another device, manage sync or delete your account here.", readOnly: true),
            Step(.settings, "settings.privacy", "Privacy and AI", "Review what’s shared when you use an AI feature and adjust your choice.", readOnly: true),
            Step(.settings, "settings.lock", "App Lock", "Protect the study library using your device’s screen lock.", readOnly: true),
            Step(.settings, "settings.support", "Support", "Open Support for help or to send feedback. Tap Next step to finish, then Done to return to Today.", readOnly: true)
        ]
    ]
}

@Observable @MainActor
final class StudyCoach {
    nonisolated static let checkpointKey = "study.walkthrough.chapter"

    private(set) var lesson: StudyCoachLesson?
    private(set) var index = 0
    private(set) var finishedOn: StudyCoachScreen?
    private(set) var chapterRun = UUID()
    private var displayedScreens: [UUID: StudyCoachScreen] = [:]

    var step: StudyCoachLesson.Step? {
        guard let lesson, lesson.steps.indices.contains(index) else { return nil }
        return lesson.steps[index]
    }

    private(set) var placement: StudyCoachPlacement?

    func place(_ placement: StudyCoachPlacement) {
        guard step?.target == placement.step, self.placement != placement else { return }
        self.placement = placement
    }

    func leave(_ screen: StudyCoachScreen, reporter: UUID) {
        if step?.screen == screen && placement?.reporter == reporter { placement = nil }
    }

    func screenAppeared(_ screen: StudyCoachScreen, reporter: UUID) {
        displayedScreens[reporter] = screen
    }

    func screenDisappeared(_ screen: StudyCoachScreen, reporter: UUID) {
        displayedScreens.removeValue(forKey: reporter)
        leave(screen, reporter: reporter)
    }

    var needsChapterReturn: Bool {
        guard let step else { return false }
        return !displayedScreens.values.contains(step.screen)
    }
    private let order = StudyCoachLesson.allCases

    var count: Int { order.reduce(0) { $0 + $1.steps.count } }
    var progress: Double { Double(min(position, count)) / Double(count) }
    var position: Int {
        order.prefix { $0 != lesson }.reduce(0) { $0 + $1.steps.count } + index + 1
    }

    func start(resuming: Bool = false) {
        placement = nil
        let checkpoint = UserDefaults.standard.string(forKey: Self.checkpointKey)
        let chapter = resuming ? checkpoint.flatMap(StudyCoachLesson.init(rawValue:)) : nil
        begin(chapter ?? .home)
    }

    private func begin(_ lesson: StudyCoachLesson) {
        index = 0
        finishedOn = nil
        self.lesson = lesson
        placement = nil
        chapterRun = UUID()
        UserDefaults.standard.set(lesson.rawValue, forKey: Self.checkpointKey)
    }

    func restartChapter() {
        if let lesson { begin(lesson) }
    }

    func show(_ target: String) {
        guard let lesson, step != nil,
              let next = lesson.steps[index...].firstIndex(where: { $0.target == target }) else { return }
        index = next
    }

    func revisit(_ target: String) {
        guard let step, let lesson, let previous = lesson.steps.firstIndex(where: {
            $0.screen == step.screen && $0.target == target
        }), previous < index else { return }
        index = previous
    }

    func used(_ target: String, replacingControls: Bool = false) {
        if replacingControls { show(target) }
        guard step?.target == target else { return }
        advance()
    }

    func returnToList(_ screen: StudyCoachScreen) {
        guard let step, step.screen != screen, lesson?.steps.first?.screen == screen else { return }
        index = 0
    }

    func advance() {
        guard let step, let lesson else { return }
        if index + 1 < lesson.steps.count { index += 1 }
        else { finishSection(on: step.screen) }
    }

    func skipSection() {
        guard let lesson, step != nil else { return }
        finishSection(on: step?.screen ?? lesson.steps.last?.screen ?? .library)
    }

    private func finishSection(on screen: StudyCoachScreen) {
        guard let lesson, let chapter = order.firstIndex(of: lesson) else { return }
        if chapter + 1 < order.count { begin(order[chapter + 1]) }
        else {
            index = lesson.steps.count
            finishedOn = screen
            placement = nil
        }
    }

    func end() {
        if lesson != nil { UserDefaults.standard.removeObject(forKey: Self.checkpointKey) }
        suspend()
    }

    func suspend() {
        lesson = nil
        index = 0
        finishedOn = nil
        placement = nil
    }
}

private struct StudyCoachOutline {
    let anchor: Anchor<CGRect>
    let radius: CGFloat
    let fromButtonStyle: Bool
    var scrollBounds: Anchor<CGRect>? = nil
}

private struct StudyCoachAnchors: PreferenceKey {
    static var defaultValue: [String: StudyCoachOutline] { [:] }

    static func reduce(value: inout [String: StudyCoachOutline], nextValue: () -> [String: StudyCoachOutline]) {
        value.merge(nextValue()) { previous, next in
            previous.fromButtonStyle && !next.fromButtonStyle ? previous : next
        }
    }
}

private struct StudyCoachOutlineID: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    var studyCoachOutlineID: String? {
        get { self[StudyCoachOutlineID.self] }
        set { self[StudyCoachOutlineID.self] = newValue }
    }
}

private struct EndStudyWalkthroughKey: EnvironmentKey {
    static let defaultValue: (@MainActor () -> Void)? = nil
}

extension EnvironmentValues {
    var endStudyWalkthrough: (@MainActor () -> Void)? {
        get { self[EndStudyWalkthroughKey.self] }
        set { self[EndStudyWalkthroughKey.self] = newValue }
    }
}

struct StudyCoachAnchor: Hashable {
    let key: String
}

extension View {
    func coachTarget(_ key: String, radius: CGFloat? = nil) -> some View {
        anchorPreference(key: StudyCoachAnchors.self, value: .bounds) {
            [key: StudyCoachOutline(anchor: $0, radius: radius ?? StudyCornerRadius.button, fromButtonStyle: false)]
        }
        .environment(\.studyCoachOutlineID, radius == nil ? key : nil)
        .id(StudyCoachAnchor(key: key))
    }

    @ViewBuilder
    func coachTarget(_ key: String, when condition: Bool) -> some View {
        if condition { coachTarget(key) }
        else { self }
    }

    func coachButtonOutline(_ key: String?, radius: CGFloat) -> some View {
        anchorPreference(key: StudyCoachAnchors.self, value: .bounds) { anchor in
            guard let key else { return [:] }
            return [key: StudyCoachOutline(anchor: anchor, radius: radius, fromButtonStyle: true)]
        }
    }

    func studyCoach(_ screen: StudyCoachScreen) -> some View {
        modifier(StudyCoachOverlay(screen: screen))
    }
}

struct StudyCoachPlacement: Equatable {
    let step: String
    let reporter: UUID
    let frame: CGRect
    let viewport: CGRect
    let radius: CGFloat
}

/// Gives the guide its own layout space. The active screen can scroll and
/// handle the keyboard normally inside the remaining viewport.
struct StudyCoachStage<Content: View>: View {
    let theme: StudyTheme
    @ViewBuilder let content: Content
    @Environment(StudyCoach.self) private var coach

    var body: some View {
        GeometryReader { proxy in
            let isSideBySide = coach.lesson != nil && proxy.size.width >= 580
                && proxy.size.width > proxy.size.height * 1.3
            let layout = isSideBySide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            let maximumHeight = isSideBySide ? proxy.size.height : min(190, proxy.size.height * 0.38)
            layout {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .contentShape(Rectangle())
                    .overlay {
                        if coach.step != nil {
                            StudyCoachSpotlightLayer()
                                .studyTheme(theme)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                if coach.lesson != nil {
                    StudyCoachPanel(maximumHeight: maximumHeight)
                        .studyTheme(theme)
                        .frame(width: isSideBySide ? min(320, proxy.size.width * 0.38) : nil)
                }
            }
        }
        .background(theme.canvas.ignoresSafeArea())
    }
}

private struct StudyCoachSpotlightLayer: View {
    @Environment(StudyCoach.self) private var coach
    @Environment(\.studyTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    private var currentPlacement: StudyCoachPlacement? {
        guard let placement = coach.placement, placement.step == coach.step?.id else { return nil }
        return placement
    }

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            if let placement = currentPlacement {
                let content = CGRect(origin: .zero, size: proxy.size)
                let viewport = placement.viewport.offsetBy(dx: -frame.minX, dy: -frame.minY).intersection(content)
                if !viewport.isEmpty {
                    spotlight(placement, frame: frame, viewport: viewport)
                }
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func spotlight(_ placement: StudyCoachPlacement, frame: CGRect, viewport: CGRect) -> some View {
        let bounds = placement.frame.offsetBy(dx: -frame.minX, dy: -frame.minY)
        let outline = RoundedRectangle(cornerRadius: placement.radius + 2, style: .continuous)
            .path(in: bounds.insetBy(dx: -2, dy: -2))
        let viewportPath = Path(viewport)
        // Retain the true corner radius even where the target meets a scroll edge.
        let clipped = !viewport.insetBy(dx: -0.5, dy: -0.5).contains(bounds)
        return Canvas { context, _ in
            var shaded = context
            shaded.clip(to: viewportPath)
            var shade = viewportPath
            shade.addPath(outline)
            shaded.fill(shade, with: .color(colorScheme == .dark ? .black.opacity(0.29) : theme.canvas.opacity(0.38)),
                        style: FillStyle(eoFill: true))

            var rim = context
            if clipped { rim.clip(to: viewportPath) }
            rim.stroke(outline, with: .color(theme.ink), lineWidth: 2.5)
            rim.stroke(outline, with: .color((colorScheme == .dark ? Color.white : theme.wash).opacity(0.88)),
                       lineWidth: 0.9)
        }
        .allowsHitTesting(false)
        .overlay {
            StudyCoachGlow(outline: outline.cgPath, accent: UIColor(theme.rim),
                           clip: clipped ? viewport : nil, pulses: !reduceMotion && scenePhase == .active)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Animate the halo in the compositor so the guide doesn't redraw on each pulse.
private struct StudyCoachGlow: UIViewRepresentable {
    let outline: CGPath
    let accent: UIColor
    let clip: CGRect?
    let pulses: Bool

    final class GlowView: UIView {
        override class var layerClass: AnyClass { CAShapeLayer.self }
        let viewportMask = CAShapeLayer()

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            viewportMask.frame = bounds
            CATransaction.commit()
        }
    }

    func makeUIView(context: Context) -> GlowView {
        let view = GlowView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ view: GlowView, context: Context) {
        guard let halo = view.layer as? CAShapeLayer else { return }
        let color = accent.resolvedColor(with: view.traitCollection)
        let pulseKey = "walkthroughGlow"
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        halo.path = outline
        halo.fillColor = UIColor.clear.cgColor
        halo.lineWidth = 5
        halo.strokeColor = color.withAlphaComponent(0.28).cgColor
        halo.shadowPath = outline.copy(strokingWithWidth: 7, lineCap: .round, lineJoin: .round, miterLimit: 1)
        halo.shadowColor = color.cgColor
        halo.shadowRadius = 5
        halo.shadowOpacity = 0.9
        halo.shadowOffset = .zero
        halo.opacity = 0.74
        view.viewportMask.frame = view.bounds
        view.viewportMask.path = clip.map { CGPath(rect: $0, transform: nil) }
        halo.mask = clip == nil ? nil : view.viewportMask
        CATransaction.commit()

        if !pulses {
            halo.removeAnimation(forKey: pulseKey)
        } else if halo.animation(forKey: pulseKey) == nil {
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 0.30
            pulse.toValue = 1.0
            pulse.duration = 1.2
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            halo.add(pulse, forKey: pulseKey)
        }
    }
}

private struct StudyCoachOverlay: ViewModifier {
    let screen: StudyCoachScreen
    @Environment(StudyCoach.self) private var coach
    @State private var reporter = UUID()

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(StudyCoachAnchors.self) { anchors in
            if let step = coach.step, step.screen == screen {
                GeometryReader { proxy in
                    let placement = (anchors[step.spotlightAnchor] ?? anchors[step.anchor])
                        .flatMap { outline -> StudyCoachPlacement? in
                        let viewport = CGRect(origin: .zero, size: proxy.size)
                        let visible = outline.scrollBounds.map { viewport.intersection(proxy[$0]) } ?? viewport
                        let bounds = proxy[outline.anchor]
                        let intersection = bounds.intersection(visible)
                        guard !intersection.isEmpty, intersection.width >= 12, intersection.height >= 18 else { return nil }
                        let origin = proxy.frame(in: .global).origin
                        return StudyCoachPlacement(step: step.id, reporter: reporter,
                                                   frame: bounds.offsetBy(dx: origin.x, dy: origin.y),
                                                   viewport: visible.offsetBy(dx: origin.x, dy: origin.y),
                                                   radius: min(outline.radius, min(bounds.width, bounds.height) / 2))
                    }
                    Color.clear.onChange(of: placement, initial: true) { _, value in
                        if let value { coach.place(value) }
                        else { coach.leave(screen, reporter: reporter) }
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .onAppear { coach.screenAppeared(screen, reporter: reporter) }
        .onDisappear { coach.screenDisappeared(screen, reporter: reporter) }
    }
}

private struct StudyCoachPanel: View {
    let maximumHeight: CGFloat
    @Environment(\.endStudyWalkthrough) private var finishWalkthrough
    @Environment(StudyCoach.self) private var coach
    @Environment(\.studyTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showReturn = false

    var body: some View {
        VStack(spacing: 5) {
            if let step = coach.step {
                ViewThatFits(in: .vertical) {
                    instructions(step).fixedSize(horizontal: false, vertical: true)
                    ScrollView { instructions(step) }
                        .defaultScrollAnchor(.top)
                        .id(step.id)
                }
                HStack(spacing: 8) {
                    Text("\(coach.position) of \(coach.count)")
                        .font(.caption.monospacedDigit()).foregroundStyle(StudyPalette.secondaryInk)
                        .accessibilityLabel("Step \(coach.position) of \(coach.count)")
                    Spacer(minLength: 0)
                    Button(showReturn ? "Resume chapter" : step.requiresAction ? "Skip chapter" : "Next step") {
                        dismissKeyboard()
                        if showReturn { coach.restartChapter() }
                        else if step.requiresAction { coach.skipSection() }
                        else { coach.advance() }
                    }
                    .buttonStyle(StudyButtonStyle(prominent: !step.requiresAction, compact: true))
                    .accessibilityIdentifier("coach.advance")
                    endButton
                }
            } else if coach.finishedOn != nil {
                ViewThatFits(in: .vertical) {
                    completion.fixedSize(horizontal: false, vertical: true)
                    ScrollView { completion }
                }
                Button("Done", action: endWalkthrough)
                    .buttonStyle(StudyButtonStyle(prominent: true, compact: true))
                    .accessibilityIdentifier("coach.done")
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: 500)
        .background { StudySurface(radius: 21, fill: theme.surface, outline: theme.rim, strongOutline: true) }
        .padding(.horizontal, 8).padding(.bottom, 5)
        .frame(maxWidth: .infinity, maxHeight: maximumHeight)
        .background(theme.canvas)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach.tip")
        .task(id: coach.needsChapterReturn) {
            showReturn = false
            guard coach.needsChapterReturn else { return }
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            showReturn = coach.needsChapterReturn
        }
        .task(id: coach.step?.id) {
            if let step = coach.step, UIAccessibility.isVoiceOverRunning {
                UIAccessibility.post(notification: .announcement, argument: "\(step.title). \(step.tip)")
            }
        }
    }

    private func instructions(_ step: StudyCoachLesson.Step) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 7) {
                if let lesson = coach.lesson { StudyArtwork(artwork: lesson.artwork, size: 26) }
                Text(step.title).font(.headline).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("coach.title")
            }
            Text(step.tip).font(.subheadline)
                .accessibilityIdentifier("coach.instruction")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentTransition(reduceMotion ? .identity : .opacity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: step.id)
    }

    private var endButton: some View {
        Button {
            dismissKeyboard()
            endWalkthrough()
        } label: {
            Image(systemName: "xmark").font(.subheadline.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("End walkthrough")
        .accessibilityIdentifier("coach.end")
    }

    private var completion: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label("Walkthrough complete", systemImage: "checkmark.circle.fill")
                .font(.headline).accessibilityIdentifier("coach.complete")
            Text("Start with whatever you’d like to practise today.").font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func endWalkthrough() {
        if let finishWalkthrough { finishWalkthrough() }
        else { coach.end() }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

struct StudyCoachPractice: View {
    let mode: StudyMode
    @State private var history = StudyHistory(temporary: true)

    var body: some View {
        Group {
            if mode == .questions {
                Quiz(title: "Anatomy warm-up", questions: StudyExamples.questions, subject: "Anatomy")
            } else if let sample = StudyExamples.materials.first(where: { $0.material.mode == mode }) {
                MaterialScreen(set: sample)
            }
        }
        .environment(history)
    }
}

private struct StudyCoachScroll: ViewModifier {
    let screen: StudyCoachScreen?
    let reader: ScrollViewProxy
    @Environment(StudyCoach.self) private var coach
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var target: String? {
        guard let screen, let step = coach.step, step.screen == screen else { return nil }
        return step.spotlightAnchor
    }

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(StudyCoachAnchors.self) { anchors in
            GeometryReader { proxy in
                let bounds = target.flatMap { anchors[$0] }.map { proxy[$0.anchor] }
                let laidOutTarget = bounds == nil ? nil : target
                Color.clear.task(id: laidOutTarget) {
                    guard let laidOutTarget, let bounds else { return }
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    let viewport = CGRect(origin: .zero, size: proxy.size).insetBy(dx: 0, dy: 8)
                    if viewport.contains(bounds) { return }
                    let scrollAnchor: UnitPoint = bounds.height > viewport.height ? .top : .center
                    withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
                        reader.scrollTo(StudyCoachAnchor(key: laidOutTarget), anchor: scrollAnchor)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .transformAnchorPreference(key: StudyCoachAnchors.self, value: .bounds) { targets, bounds in
            guard target != nil else { return }
            for key in Array(targets.keys) where targets[key]?.scrollBounds == nil {
                targets[key]?.scrollBounds = bounds
            }
        }
    }
}

extension View {
    func coachScroll(_ screen: StudyCoachScreen?, reader: ScrollViewProxy) -> some View {
        modifier(StudyCoachScroll(screen: screen, reader: reader))
    }
}
