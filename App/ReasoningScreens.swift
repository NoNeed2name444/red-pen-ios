import SwiftData
import SwiftUI

private struct ReasoningSource: Identifiable {
    let id: UUID
    let title: String
    let material: String
    var example = false
}

struct ReasoningScreen: View {
    @Query(sort: \QuestionSet.created, order: .reverse) private var quizzes: [QuestionSet]
    @Query(sort: \SavedMaterial.created, order: .reverse) private var sets: [SavedMaterial]
    @Environment(\.modelContext) private var context
    @State private var selected: ReasoningSource?
    @State private var query = ""
    @State private var problem = false

    var body: some View {
        StudyPage(title: "Clinical reasoning", artwork: .reasoning) {
            Button {
                selected = ReasoningSource(id: ReasoningExamples.setId, title: "Worked examples",
                                           material: "", example: true)
            } label: {
                StudyRow(title: "Worked examples", detail: "Compare diagnoses or read a disease script",
                         icon: "stethoscope")
            }.buttonStyle(StudyButtonStyle()).accessibilityIdentifier("reasoning.examples")
            StudyHeading(title: "Your study sets", icon: "books.vertical", font: .headline)
            if quizzes.isEmpty && sets.isEmpty {
                Text("Create a study set to make duels and scripts from your material.")
                    .studyPanel(depth: .recessed)
            }
            ForEach(quizzes.filter { matches($0.title) }) { quiz in
                Button { open(quiz) } label: {
                    StudyRow(title: quiz.title, detail: StudyMode.questions.title, icon: StudyMode.questions.symbol)
                }.buttonStyle(StudyButtonStyle())
            }
            ForEach(sets.compactMap(\.material).filter { matches($0.title) }) { set in
                Button {
                    let notes = set.lectureNotes?.trimmed ?? ""
                    selected = ReasoningSource(id: set.id, title: set.title,
                        material: notes.isEmpty ? set.material.searchText : notes)
                } label: {
                    StudyRow(title: set.title, detail: set.material.mode.title, icon: set.material.mode.symbol)
                }.buttonStyle(StudyButtonStyle())
            }
        }
        .searchable(text: $query, prompt: "Find a set")
        .navigationDestination(item: $selected) { ReasoningSetScreen(source: $0) }
        .alert("Couldn’t open the set", isPresented: $problem) {
            Button("OK", role: .cancel) {}
        }
        .studyTheme(.menu)
    }

    private func matches(_ title: String) -> Bool {
        query.trimmed.isEmpty || title.localizedStandardContains(query.trimmed)
    }

    private func open(_ quiz: QuestionSet) {
        let id = quiz.libraryID ?? UUID()
        if quiz.libraryID == nil {
            quiz.libraryID = id
            do { try context.save() }
            catch { quiz.libraryID = nil; problem = true; return }
        }
        let notes = quiz.lectureNotes?.trimmed ?? ""
        let material = notes.isEmpty ? quiz.questions.compactMap { item in
            guard item.options.indices.contains(item.key) else { return nil }
            return [item.stem, item.options[item.key], item.explanation].joined(separator: "\n")
        }.joined(separator: "\n\n") : notes
        selected = ReasoningSource(id: id, title: quiz.title, material: material)
    }
}

extension ReasoningSource: Hashable {}

private struct ReasoningSetScreen: View {
    let source: ReasoningSource

    var body: some View {
        StudyPage(title: source.title, artwork: .reasoning, artPlacement: .active) {
            ForEach(ReasoningTool.allCases) { tool in
                NavigationLink { ReasoningCollectionScreen(source: source, tool: tool) } label: {
                    StudyRow(title: tool.title, detail: tool.blurb, icon: tool.symbol, artwork: tool == .duels ? .duel : .diseaseScript)
                }.buttonStyle(StudyButtonStyle()).accessibilityIdentifier("reasoning.\(tool.rawValue)")
            }
        }
        .studyTheme(.menu)
    }
}

private struct ReasoningCollectionScreen: View {
    let source: ReasoningSource
    let tool: ReasoningTool
    @Environment(StudyHistory.self) private var history
    @State private var writing: UUID?
    @State private var error: String?
    @State private var status: String?
    @State private var showMaterial = false
    @State private var material = ""

    private var pack: ReasoningPack {
        source.example ? ReasoningExamples.pack : history.snapshot.reasoningPacks?[source.id] ?? ReasoningPack(setId: source.id)
    }

    var body: some View {
        StudyPage(title: tool.title, artwork: tool == .duels ? .duel : .diseaseScript, artPlacement: .active) {
            if let status { Label(status, systemImage: "info.circle").studyPanel(depth: .recessed) }
            if writing != nil { ProgressView("Writing and checking the draft…").studyPanel() }
            if pack.count(of: tool) == 0 {
                StudyEmptyState(title: "No \(tool.title.lowercased()) yet", icon: tool.symbol, detail: tool.blurb)
            }
            if tool == .duels {
                ForEach(pack.duels) { pair in
                    let last = history.snapshot.duelPlays?.last { $0.pairId == pair.id }
                    NavigationLink { LookalikeDuelScreen(pair: pair, source: source) } label: {
                        StudyRow(title: "\(pair.a) vs \(pair.b)",
                                 detail: last.map { "Last score \($0.right) of \($0.total)" } ?? "\(pair.features.count) findings",
                                 icon: tool.symbol)
                    }.buttonStyle(StudyButtonStyle()).accessibilityIdentifier("duel.open")
                }
            } else {
                ForEach(pack.scripts) { script in
                    NavigationLink { IllnessScriptScreen(script: script, source: source) } label: {
                        StudyRow(title: script.disease, detail: script.who, icon: tool.symbol)
                    }.buttonStyle(StudyButtonStyle()).accessibilityIdentifier("script.open")
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !source.example {
                StudyActionArea {
                    if writing != nil {
                        Button("Cancel", systemImage: "xmark.circle") { writing = nil }
                            .buttonStyle(StudyButtonStyle())
                    } else {
                        Button("Generate \(tool.rawValue)", systemImage: "sparkles") {
                            material = source.material
                            showMaterial = true
                        }.buttonStyle(StudyButtonStyle(prominent: true))
                    }
                }
            }
        }
        .sheet(isPresented: $showMaterial) {
            NavigationStack {
                StudyPage(title: "Review study material", artwork: .reasoning, artPlacement: .active) {
                    Text("Only this text is sent to the study server. Remove identifying information before continuing.")
                        .font(.subheadline)
                    TextEditor(text: $material)
                        .frame(minHeight: 220)
                        .padding(8)
                        .background { StudySurface(depth: .recessed) }
                        .accessibilityLabel("Study material")
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    StudyActionArea {
                        Button("Generate \(tool.rawValue)", systemImage: "sparkles") {
                            showMaterial = false
                            writing = UUID()
                        }
                        .buttonStyle(StudyButtonStyle(prominent: true))
                        .disabled(material.trimmed.isEmpty || material.utf16.count > StudyAssistant.inputLimit)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showMaterial = false } }
                }
            }.studyTheme(.menu)
        }
        .task(id: writing) {
            guard let job = writing else { return }
            status = nil
            let excerpt = material.trimmed
            do {
                let result = try await ClinicalStudyService.generate(tool, material: excerpt)
                guard !Task.isCancelled, writing == job else { return }
                guard (tool == .duels ? result.duels?.isEmpty == false : result.scripts?.isEmpty == false) else {
                    throw StudyServiceError(message: "The server didn’t return the requested study activity.")
                }
                save(result)
            } catch {
                guard !Task.isCancelled, writing == job else { return }
                self.error = error.localizedDescription
            }
            if writing == job { writing = nil }
        }
        .alert("Clinical reasoning", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) { error = nil }
        } message: { Text(error ?? "") }
        .studyTheme(.menu)
    }

    private func save(_ result: ClinicalStudyReply) {
        let duels = result.duels ?? []
        let scripts = result.scripts ?? []
        history.update { snapshot in
            var packs = snapshot.reasoningPacks ?? [:]
            var pack = packs[source.id] ?? ReasoningPack(setId: source.id)
            var pairKeys = Set(pack.duels.map(\.pairKey))
            var conditions = Set(pack.scripts.map { $0.disease.trimmed.lowercased() })
            pack.duels += duels.filter { pairKeys.insert($0.pairKey).inserted }
            pack.scripts += scripts.filter { conditions.insert($0.disease.trimmed.lowercased()).inserted }
            pack.updatedAt = .now
            packs[source.id] = pack
            snapshot.reasoningPacks = packs
        }
        let items = duels.map(\.accuracyItem) + scripts.map(\.accuracyItem)
        history.record(Array(zip(items, result.verification ?? [])))
        if let held = result.heldCount, held > 0 {
            status = "\(held) draft \(held == 1 ? "item was" : "items were") held by the accuracy checks."
        }
    }
}

private extension LookalikePair {
    var pairKey: [String] { [a, b].map { $0.trimmed.lowercased() }.sorted() }
    var accuracyItem: AccuracyItem {
        AccuracyItem(kind: .fact, parts: [bottomLine] + features.map { finding in
            let name = switch finding.side { case .a: a; case .b: b; case .both: "\(a) and \(b)" }
            return "\(name): \(finding.text). \(finding.why)"
        }, source: nil)
    }

    func label(for side: LookalikeSide) -> String {
        switch side { case .a: a; case .b: b; case .both: "Both" }
    }
}

private extension IllnessScript {
    var accuracyItem: AccuracyItem {
        let parts = [disease, who, timeCourse] + keyFeatures + examSigns + [decisiveTest, firstLine]
        return AccuracyItem(kind: .fact, parts: parts, source: nil)
    }
}

private struct LookalikeDuelScreen: View {
    let pair: LookalikePair
    let source: ReasoningSource
    @Environment(StudyHistory.self) private var history
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = 0
    @State private var picks: [LookalikeSide] = []
    @State private var showComparison = false
    @State private var dragOffset: CGSize = .zero

    private var current: LookalikeFeature? { pair.features.indices.contains(position) ? pair.features[position] : nil }
    private var answered: Bool { picks.indices.contains(position) }
    private var score: Int { zip(picks, pair.features).filter { $0.0 == $0.1.side }.count }

    var body: some View {
        StudyPage(title: "Lookalike duel", artwork: .duel, artPlacement: .active) {
            StudyHeading(title: "\(pair.a) vs \(pair.b)", icon: "arrow.left.arrow.right")
            if let current {
                StudyRunProgress(title: "Finding \(position + 1) of \(pair.features.count)", icon: "list.number",
                                 value: Double(picks.count), total: Double(pair.features.count))
                Text(current.text).font(.title2.weight(.semibold)).studyPanel()
                    .id(current.id)
                    .offset(x: reduceMotion ? 0 : dragOffset.width * 0.45,
                            y: reduceMotion ? 0 : min(18, abs(dragOffset.height) * 0.25))
                    .rotationEffect(.degrees(reduceMotion ? 0 : Double(dragOffset.width) / 22))
                    .transition(StudyMotion.page(backwards: false, reduceMotion: reduceMotion))
                    .accessibilityIdentifier("duel.finding")
                    .gesture(DragGesture(minimumDistance: 10)
                        .onChanged { gesture in
                            if !answered { dragOffset = gesture.translation }
                        }
                        .onEnded { gesture in
                            withAnimation(reduceMotion ? nil : StudyMotion.selection) { dragOffset = .zero }
                            if let side = LookalikeSide.swiped(width: gesture.translation.width, height: gesture.translation.height) {
                                choose(side)
                            }
                        })
                    .accessibilityHint("Choose a diagnosis or Both using the buttons below.")
                if answered {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(picks[position] == current.side ? "Correct" : "Answer",
                              systemImage: picks[position] == current.side ? "checkmark.circle" : "xmark.circle")
                            .font(.subheadline.weight(.semibold))
                        Text(pair.label(for: current.side)).font(.headline)
                        Text(current.why)
                    }
                    .studyPanel(depth: .recessed)
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .bottom)))
                    .accessibilityIdentifier("duel.feedback")
                }
            } else {
                StudyHeading(title: "\(score) of \(pair.features.count) right", icon: "checkmark.seal")
                Text(pair.bottomLine).studyPanel()
                if !source.example { AccuracyControl(item: pair.accuracyItem) }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Compare", systemImage: "tablecells") { showComparison = true }
            }
        }
        .sheet(isPresented: $showComparison) {
            NavigationStack {
                StudyPage(title: "Comparison", artwork: .duel, artPlacement: .active) {
                    ForEach([LookalikeSide.a, .b, .both]) { side in
                        let features = pair.features.filter { $0.side == side }
                        if !features.isEmpty {
                            StudyHeading(title: pair.label(for: side), icon: "list.bullet", font: .headline)
                            ForEach(features) { finding in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(finding.text).font(.headline)
                                    Text(finding.why).font(.subheadline)
                                }.studyPanel()
                            }
                        }
                    }
                    Text(pair.bottomLine).studyPanel(depth: .recessed)
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { showComparison = false } }
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: pair.comparisonText)
                    }
                }
            }.studyTheme(.menu)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StudyActionArea {
                if current == nil {
                    Button("Play again", systemImage: "arrow.counterclockwise") {
                        withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
                            position = 0
                            picks = []
                        }
                    }.buttonStyle(StudyButtonStyle(prominent: true))
                } else if answered {
                    Button(position + 1 == pair.features.count ? "See results" : "Next finding",
                           systemImage: "arrow.right", action: advance)
                        .buttonStyle(StudyButtonStyle(prominent: true))
                } else {
                    VStack(spacing: 5) {
                        ForEach(LookalikeSide.buttonOrder) { side in
                            Button(pair.label(for: side)) { choose(side) }
                                .buttonStyle(StudyButtonStyle())
                                .accessibilityIdentifier("duel.choice.\(side.rawValue)")
                        }
                    }
                }
            }
        }
        .studyTheme(.menu)
    }

    private func choose(_ side: LookalikeSide) {
        guard current != nil, !answered else { return }
        withAnimation(reduceMotion ? nil : StudyMotion.selection) { picks.append(side) }
    }

    private func advance() {
        guard answered else { return }
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
            position += 1
        }
        if current == nil {
            history.update { state in
                let attempt = DuelPlay(pairId: pair.id, setId: source.id, right: score, total: pair.features.count)
                state.duelPlays = (state.duelPlays ?? []) + [attempt]
                state.studyDays.append(attempt.date)
            }
        }
    }
}

private struct IllnessScriptScreen: View {
    let script: IllnessScript
    let source: ReasoningSource
    @Environment(\.modelContext) private var store
    @State private var saved = false
    @State private var saveError = false

    var body: some View {
        StudyPage(title: "Disease script", artwork: .diseaseScript, artPlacement: .active) {
            StudyHeading(title: script.disease, icon: "stethoscope")
            summary("Who gets it", icon: "person.2", values: [script.who])
            summary("Time course", icon: "clock", values: [script.timeCourse])
            summary("Key features", icon: "list.bullet", values: script.keyFeatures)
            summary("Examination", icon: "checklist", values: script.examSigns)
            summary("Decisive investigation", icon: "testtube.2", values: [script.decisiveTest])
            summary("First-line approach", icon: "cross.case", values: [script.firstLine])
            summary("Lookalikes", icon: "arrow.left.arrow.right", values: script.lookalikes)
            if !source.example { AccuracyControl(item: script.accuracyItem) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StudyActionArea {
                Button(saved ? "Cards saved" : "Save as cards", systemImage: saved ? "checkmark" : StudyMode.cards.symbol,
                       action: saveCards)
                    .buttonStyle(StudyButtonStyle(prominent: true))
                    .disabled(saved)
            }
        }
        .alert("Couldn’t save cards", isPresented: $saveError) { Button("OK", role: .cancel) {} }
        .studyTheme(.menu)
    }

    private func summary(_ title: String, icon: String, values: [String]) -> some View {
        let content = values.filter { !$0.trimmed.isEmpty }
        return Group {
            if !content.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    StudyHeading(title: title, icon: icon, font: .headline)
                    ForEach(Array(content.enumerated()), id: \.offset) { _, value in Text(value) }
                }.studyPanel()
            }
        }
    }

    private func saveCards() {
        let fields = [("Who typically gets it?", [script.who]), ("What is the typical time course?", [script.timeCourse]),
                      ("What are the key features?", script.keyFeatures), ("What are the key examination signs?", script.examSigns),
                      ("Which investigation helps confirm it?", [script.decisiveTest]),
                      ("Which diagnoses can look similar?", script.lookalikes)]
        let cards = fields.compactMap { prompt, values -> RecallCard? in
            let back = values.filter { !$0.trimmed.isEmpty }.joined(separator: "\n")
            guard !back.isEmpty else { return nil }
            return RecallCard(front: "\(script.disease). \(prompt)", back: back)
        }
        do {
            store.insert(try SavedMaterial(MaterialSet(title: "\(script.disease) · Script",
                subject: script.disease, material: .cards(cards), source: source.title)))
            try store.save()
            saved = true
        } catch { store.rollback(); saveError = true }
    }
}
