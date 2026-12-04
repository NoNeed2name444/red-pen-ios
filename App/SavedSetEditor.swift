import QuickLook
import SwiftData
import SwiftUI

struct SavedSetEditor: View {
    let entry: LibraryEntry
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title: String
    @State private var subject: String
    @State private var sourceText: String
    @State private var questions: [QuestionDraft]
    @State private var material: Material?
    @State private var message: String?

    init(entry: LibraryEntry) {
        self.entry = entry
        _title = State(initialValue: entry.title)
        _subject = State(initialValue: entry.subject)
        _sourceText = State(initialValue: entry.notes ?? "")
        _questions = State(initialValue: (entry.shared.questions ?? []).map(QuestionDraft.init))
        _material = State(initialValue: entry.shared.material)
    }

    var body: some View {
        NavigationStack {
            StudyPage(title: "Edit set", artwork: .editSet, artPlacement: .active) {
                StudyFormGroup("Set details") {
                    TextField("Name", text: $title).recessedStudyField()
                    TextField("Subject", text: $subject).recessedStudyField()
                }
                StudyFormGroup("Source notes") {
                    TextField("Add or edit source notes", text: $sourceText, axis: .vertical)
                        .lineLimit(3...10).recessedStudyField()
                }
                if entry.mode == .questions {
                    StudyFormGroup("Questions") {
                        ForEach($questions) { $question in
                            let id = question.id
                            NavigationLink {
                                StudyPage(title: "Question") {
                                    TextField("Question", text: $question.stem, axis: .vertical).recessedStudyField()
                                    ForEach(question.options.indices, id: \.self) { index in
                                        TextField("Option \(index + 1)", text: $question.options[index], axis: .vertical)
                                            .recessedStudyField()
                                    }
                                    Picker("Correct answer", selection: $question.key) {
                                        ForEach(question.options.indices, id: \.self) { Text("Option \($0 + 1)").tag($0) }
                                    }.studyPanel(depth: .recessed)
                                    TextField("Explanation", text: $question.explanation, axis: .vertical)
                                        .recessedStudyField()
                                }
                                .scrollDismissesKeyboard(.interactively)
                            } label: { StudyRow(title: question.stem.isEmpty ? "New question" : question.stem, icon: "checklist").lineLimit(2) }
                            .buttonStyle(StudyButtonStyle())
                            .contextMenu {
                                Button("Remove question", systemImage: "trash", role: .destructive) {
                                    questions.removeAll { $0.id == id }
                                }
                            }
                            .accessibilityAction(named: Text("Remove question")) {
                                questions.removeAll { $0.id == id }
                            }
                        }
                        Button("Add question", systemImage: "plus") {
                            questions.append(QuestionDraft(Question(stem: "", options: ["", ""], key: 0, explanation: "")))
                        }.buttonStyle(StudyButtonStyle())
                    }
                } else { materialFields }
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(title.trimmed.isEmpty) }
            }
            .alert("Couldn’t save the set", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(message ?? "") }
        }
    }

    @ViewBuilder private var materialFields: some View {
        switch material {
        case .cards(let cards):
            StudyFormGroup("Cards") {
                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    NavigationLink {
                        StudyPage(title: "Edit card") {
                            TextField("Prompt", text: cardField(index, answer: false), axis: .vertical).recessedStudyField()
                            TextField("Answer", text: cardField(index, answer: true), axis: .vertical).recessedStudyField()
                        }.scrollDismissesKeyboard(.interactively)
                    } label: { StudyRow(title: card.front, icon: "rectangle.stack").lineLimit(2) }
                    .buttonStyle(StudyButtonStyle())
                }
            }
        case .osce(let stations):
            StudyFormGroup("Stations") {
                ForEach(Array(stations.enumerated()), id: \.element.id) { index, station in
                    NavigationLink {
                        StudyPage(title: "Edit station") {
                            TextField("Station name", text: stationField(index, steps: false)).recessedStudyField()
                            TextField("One step per line", text: stationField(index, steps: true), axis: .vertical)
                                .lineLimit(4...12).recessedStudyField()
                        }.scrollDismissesKeyboard(.interactively)
                    } label: { StudyRow(title: station.title, icon: "list.clipboard") }
                    .buttonStyle(StudyButtonStyle())
                }
            }
        case .audio(let lines):
            StudyFormGroup("Transcript") {
                TextField("One line per paragraph", text: Binding(get: {
                    guard case .audio(let current) = material else { return lines.joined(separator: "\n") }
                    return current.joined(separator: "\n")
                }, set: { material = .audio($0.components(separatedBy: .newlines)) }), axis: .vertical)
                .lineLimit(4...14).recessedStudyField()
            }
        case .cases(let cases):
            StudyFormGroup("Cases") {
                ForEach(Array(cases.enumerated()), id: \.element.id) { index, patient in
                    NavigationLink {
                        StudyPage(title: "Edit case") {
                            TextField("Title", text: caseField(index, field: .title)).recessedStudyField()
                            TextField("Presentation", text: caseField(index, field: .presentation), axis: .vertical).recessedStudyField()
                            TextField("Debrief", text: caseField(index, field: .debrief), axis: .vertical).recessedStudyField()
                        }.scrollDismissesKeyboard(.interactively)
                    } label: { StudyRow(title: patient.title, icon: "person.text.rectangle") }
                    .buttonStyle(StudyButtonStyle())
                }
            }
        case nil: EmptyView()
        }
    }

    private func cardField(_ index: Int, answer: Bool) -> Binding<String> {
        Binding(get: {
            guard case .cards(let cards) = material, cards.indices.contains(index) else { return "" }
            return answer ? cards[index].back : cards[index].front
        }, set: { text in
            guard case .cards(var cards) = material, cards.indices.contains(index) else { return }
            let card = cards[index]
            cards[index] = RecallCard(id: card.id, front: answer ? card.front : text, back: answer ? text : card.back,
                                      why: card.why, picture: card.picture, format: card.format)
            material = .cards(cards)
        })
    }

    private func stationField(_ index: Int, steps: Bool) -> Binding<String> {
        Binding(get: {
            guard case .osce(let stations) = material, stations.indices.contains(index) else { return "" }
            return steps ? stations[index].steps.joined(separator: "\n") : stations[index].title
        }, set: { text in
            guard case .osce(var stations) = material, stations.indices.contains(index) else { return }
            let station = stations[index]
            stations[index] = SkillStation(id: station.id, title: steps ? station.title : text,
                                           steps: steps ? text.components(separatedBy: .newlines) : station.steps)
            material = .osce(stations)
        })
    }

    private enum CaseField { case title, presentation, debrief }

    private func caseField(_ index: Int, field: CaseField) -> Binding<String> {
        Binding(get: {
            guard case .cases(let cases) = material, cases.indices.contains(index) else { return "" }
            let item = cases[index]
            switch field {
            case .title: return item.title
            case .presentation: return item.presentation
            case .debrief: return item.teaching
            }
        }, set: { text in
            guard case .cases(var cases) = material, cases.indices.contains(index) else { return }
            let item = cases[index]
            cases[index] = StudyPatient(id: item.id, title: field == .title ? text : item.title,
                presentation: field == .presentation ? text : item.presentation, observations: item.observations,
                actions: item.actions, differential: item.differential, correctDiagnosis: item.correctDiagnosis,
                nextSteps: item.nextSteps, correctStep: item.correctStep,
                teaching: field == .debrief ? text : item.teaching, budget: item.budget,
                priority: item.priority)
            material = .cases(cases)
        })
    }

    private func save() {
        let notes = sourceText.trimmed.isEmpty ? nil : sourceText.trimmed
        do {
            switch entry {
            case .question(let record):
                let items = questions.map(\.question)
                guard LibraryBackup.validQuestions(items) else {
                    message = "Each question needs a prompt, two answers, and a marked correct answer."
                    return
                }
                record.title = title.trimmed
                record.subject = subject.trimmed.isEmpty ? nil : subject.trimmed
                record.questions = items
                record.lectureNotes = notes
            case .material(let record):
                guard let old = record.material, let material else { throw LibraryFileError.invalidSet }
                let set = MaterialSet(id: old.id, title: title.trimmed, subject: subject.trimmed, material: material,
                                      source: old.source, lectureNotes: notes)
                guard LibraryBackup.validMaterial(set) else { throw LibraryFileError.invalidSet }
                record.data = try JSONEncoder().encode(set)
            }
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            message = error.localizedDescription
        }
    }

    private struct QuestionDraft: Identifiable {
        let id: UUID
        var stem: String
        var options: [String]
        var key: Int
        var explanation: String
        var image: Data?

        init(_ question: Question) {
            id = question.id
            stem = question.stem
            options = question.options
            key = question.key
            explanation = question.explanation
            image = question.image
        }

        var question: Question {
            Question(id: id, stem: stem.trimmed, options: options.map(\.trimmed), key: key,
                     explanation: explanation.trimmed, image: image)
        }
    }
}

struct SetSourceScreen: View {
    let entry: LibraryEntry
    var presentsDone = false
    @Environment(\.dismiss) private var dismiss
    @State private var preview: URL?

    var body: some View {
        StudyPage(title: "Source", artwork: .sources, artPlacement: .active) {
            StudyHeading(title: entry.title, icon: "doc.text")
            if let source = entry.source {
                Label(source, systemImage: "doc").font(.subheadline).studyPanel()
            }
            let documents = entry.documents
            if let owner = entry.ownerID, !documents.isEmpty {
                ForEach(documents) { document in
                    Button { preview = StudySourceFiles.url(document, owner: owner) } label: {
                        StudyRow(title: document.title, detail: "Open original file", icon: "doc.richtext")
                    }.buttonStyle(StudyButtonStyle())
                    .contextMenu {
                        ShareLink(item: StudySourceFiles.url(document, owner: owner), preview: SharePreview(document.title))
                    }
                }
            }
            if entry.mode == .audio {
                NavigationLink { entry.studyScreen } label: {
                    StudyRow(title: "Open in Audio", icon: StudyMode.audio.symbol)
                }.buttonStyle(StudyButtonStyle())
            }
            if let notes = entry.sourceText, !notes.trimmed.isEmpty {
                Text(notes).textSelection(.enabled).studyPanel(depth: .recessed)
            } else if documents.isEmpty {
                StudyEmptyState(title: "No notes saved", icon: "doc.text", detail: "Open Edit set to add source notes.")
            }
        }
        .toolbar {
            if presentsDone {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .quickLookPreview($preview)
    }
}

struct SourcesCreditsScreen: View {
    var body: some View {
        StudyPage(title: "Sources and licences", artwork: .sources, artPlacement: .active) {
            StudyHeading(title: "Your material", icon: "doc.text")
            Text("Study sets can keep the text of the material used to create them. Open a set’s source from the library.")
                .studyPanel(depth: .recessed)
            StudyHeading(title: "Credits", icon: "books.vertical")
            Text("Stethoscore’s scheduler, exam catalogue, and accuracy rules draw from the original iOS app.")
                .studyPanel()
            Link(destination: URL(string: "https://www.ankitects.com")!) {
                StudyRow(title: "Anki", detail: "Deck format and spaced-repetition tools", icon: "rectangle.on.rectangle")
            }.buttonStyle(StudyButtonStyle())
            Link(destination: URL(string: "https://github.com/open-spaced-repetition")!) {
                StudyRow(title: "FSRS", detail: "Free Spaced Repetition Scheduler", icon: "calendar")
            }.buttonStyle(StudyButtonStyle())
            VStack(alignment: .leading, spacing: 10) {
                StudyHeading(title: "Anatomical models", icon: "heart", font: .headline)
                Text("Heart, brain and respiratory models are adapted from the NIH HuBMAP Human Reference Atlas. Stethoscore reframed and resurfaced the meshes for its miniatures.")
                    .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                Link("Human Reference Atlas", destination: URL(string: "https://humanatlas.io")!)
                    .buttonStyle(StudyButtonStyle(compact: true))
                Link("Creative Commons Attribution 4.0", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
                    .buttonStyle(StudyButtonStyle(compact: true))
            }.studyPanel()
        }
    }
}
