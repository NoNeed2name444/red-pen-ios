import ImageIO
import PhotosUI
import SwiftData
import SwiftUI
import Vision
import VisionKit

struct StudyLensScreen: View {
    @State private var photo: PhotosPickerItem?
    @State private var importing = false
    @State private var scanning = false
    @State private var text = ""
    @State private var questions: [DetectedQuestion] = []
    @State private var selected: DetectedQuestion?
    @State private var problem: String?
    @FocusState private var editing: Bool

    private var cameraAvailable: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    var body: some View {
        StudyPage(title: "Study Lens", artwork: .lens) {
            Text("Find an exam question in a photo, a live scan, or pasted text.")
                .font(.subheadline).studyPanel(depth: .recessed)
            if cameraAvailable {
                Button {
                    scanning = true
                } label: {
                    StudyRow(title: "Scan with camera", detail: "Read printed questions as you point the camera", icon: "viewfinder")
                }.buttonStyle(StudyButtonStyle())
            }
            PhotosPicker(selection: $photo, matching: .images) {
                StudyRow(title: "Choose a photo", detail: "Read a screenshot or an exam page", icon: "photo")
            }.buttonStyle(StudyButtonStyle())
            if importing { ProgressView("Reading text on this device…").studyPanel() }
            VStack(alignment: .leading, spacing: 10) {
                StudyHeading(title: "Paste or type a question", icon: "text.viewfinder", font: .headline)
                TextEditor(text: $text)
                    .frame(minHeight: 135)
                    .padding(.horizontal, 7)
                    .scrollContentBackground(.hidden)
                    .focused($editing)
                    .accessibilityLabel("Question text")
                    .accessibilityIdentifier("lens.input")
                    .background { StudySurface(depth: .recessed) }
                Button("Find questions", systemImage: "magnifyingglass") {
                    editing = false
                    questions = QuestionDetector.pasted(text)
                }
                .buttonStyle(StudyButtonStyle(prominent: true))
                .disabled(text.trimmed.isEmpty || text.utf16.count > 16000)
                .accessibilityIdentifier("lens.find")
            }
            if !questions.isEmpty {
                StudyHeading(title: "Questions found", icon: "list.bullet.rectangle", font: .headline)
                ForEach(questions) { question in
                    Button { selected = question } label: {
                        StudyRow(title: question.preview, detail: question.type.title, icon: question.type.symbol)
                    }.buttonStyle(StudyButtonStyle())
                        .accessibilityIdentifier("lens.question")
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { editing = false }.accessibilityIdentifier("lens.keyboardDone")
            }
        }
        .task(id: photo) {
            guard let photo else { return }
            importing = true
            defer { if photo == self.photo { importing = false; self.photo = nil } }
            do {
                guard let data = try await photo.loadTransferable(type: Data.self) else {
                    throw StudyServiceError(message: "This photo couldn’t be opened.")
                }
                let blocks = try await recognize(data)
                guard !Task.isCancelled else { return }
                accept(blocks)
            } catch {
                guard !Task.isCancelled else { return }
                problem = error.localizedDescription
            }
        }
        .sheet(isPresented: $scanning) {
            LensScanSheet { blocks in
                scanning = false
                accept(blocks)
            }
        }
        .sheet(item: $selected) { question in
            NavigationStack {
                LensQuestionScreen(question: question)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Done") { selected = nil } }
                    }
            }.studyTheme(.menu)
        }
        .alert("Study Lens", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) { problem = nil }
        } message: { Text(problem ?? "") }
        .studyTheme(.menu)
    }

    private func accept(_ blocks: [LensTextBlock]) {
        questions = QuestionDetector.detect(blocks)
        text = QuestionDetector.columns(blocks.compactMap(QuestionDetector.clean))
            .flatMap(QuestionDetector.rows).map(\.text).joined(separator: "\n")
        if questions.isEmpty, !text.isEmpty { questions = QuestionDetector.pasted(text) }
        if questions.isEmpty { problem = "No question text was found. Try a clearer image or paste the question." }
    }

    private func recognize(_ image: Data) async throws -> [LensTextBlock] {
        try await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            let properties = CGImageSourceCreateWithData(image as CFData, nil)
                .flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [String: Any] }
            let orientation = (properties?[kCGImagePropertyOrientation as String] as? UInt32)
                .flatMap(CGImagePropertyOrientation.init(rawValue:)) ?? .up
            try VNImageRequestHandler(data: image, orientation: orientation).perform([request])
            return (request.results ?? []).compactMap { observation in
                guard let candidate = observation.topCandidates(1).first else { return nil }
                let rect = observation.boundingBox
                return LensTextBlock(candidate.string, x: rect.minX, y: 1 - rect.maxY, w: rect.width, h: rect.height)
            }
        }.value
    }
}

private struct LensScanSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var blocks: [LensTextBlock] = []
    @State private var failure: String?
    let select: ([LensTextBlock]) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if let failure {
                    StudyPage(title: "Scan questions", artwork: .scanPreview, artPlacement: .active) {
                        StudyEmptyState(title: "Camera unavailable", icon: "viewfinder", detail: failure)
                    }
                } else {
                    LensLiveScanner(update: { blocks = $0 }, failure: { failure = $0 })
                        .navigationTitle("Scan questions").navigationBarTitleDisplayMode(.inline)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                StudyActionArea {
                    Button("Use text", systemImage: "text.viewfinder") { select(blocks) }
                        .buttonStyle(StudyButtonStyle(prominent: true)).disabled(blocks.isEmpty || failure != nil)
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }.studyTheme(.menu)
    }
}

private struct LensLiveScanner: UIViewControllerRepresentable {
    var update: ([LensTextBlock]) -> Void
    var failure: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(update: update, failure: failure) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.text()], qualityLevel: .balanced,
                                                recognizesMultipleItems: true, isHighFrameRateTrackingEnabled: true,
                                                isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        Task { @MainActor [weak scanner] in
            do { try scanner?.startScanning() }
            catch { failure("Allow camera access in Settings, or choose a photo.") }
        }
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        context.coordinator.update = update
        context.coordinator.failure = failure
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
        controller.delegate = nil
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var update: ([LensTextBlock]) -> Void
        var failure: (String) -> Void
        init(update: @escaping ([LensTextBlock]) -> Void, failure: @escaping (String) -> Void) {
            self.update = update
            self.failure = failure
        }

        func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            publish(scanner, items: allItems)
        }

        func dataScanner(_ scanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            publish(scanner, items: allItems)
        }

        func dataScanner(_ scanner: DataScannerViewController, didRemove removedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            publish(scanner, items: allItems)
        }

        func dataScanner(_ scanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            failure("Try a photo or paste the question instead.")
        }

        private func publish(_ scanner: DataScannerViewController, items: [RecognizedItem]) {
            let size = scanner.view.bounds.size
            guard size.width > 0, size.height > 0 else { return }
            update(items.compactMap { item in
                guard case .text(let value) = item else { return nil }
                let b = value.bounds
                let corners = [b.topLeft, b.topRight, b.bottomLeft, b.bottomRight]
                let x = corners.map(\.x)
                let y = corners.map(\.y)
                let left = x.min() ?? 0, top = y.min() ?? 0
                return LensTextBlock(value.transcript, x: left / size.width, y: top / size.height,
                                     w: ((x.max() ?? left) - left) / size.width,
                                     h: ((y.max() ?? top) - top) / size.height)
            })
        }
    }
}

private struct LensQuestionScreen: View {
    let question: DetectedQuestion
    @Environment(StudyHistory.self) private var history
    @State private var attempt: UUID?
    @State private var answer: LensWorkedAnswer?
    @State private var report: VerificationReport?
    @State private var error: String?
    @State private var showingSave = false

    var body: some View {
        StudyPage(title: answer == nil ? "Review question" : "Worked answer", artwork: .scanPreview, artPlacement: .active) {
            StudyHeading(title: question.type.title, icon: question.type.symbol)
            Text(question.stem).font(.headline).textSelection(.enabled).studyPanel()
            ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                VStack(alignment: .leading, spacing: 5) {
                    Label("\(LensHash.letter(index)). \(option.text)",
                          systemImage: answer?.correctIndex == index ? "checkmark.circle.fill" : "circle")
                        .font(.subheadline.weight(.semibold))
                    if let notes = answer?.optionNotes, notes.indices.contains(index) {
                        Text(notes[index]).font(.subheadline)
                    }
                }.studyPanel(depth: answer?.correctIndex == index ? .recessed : .raised)
            }
            if let answer {
                if answer.answered { StudyHeading(title: answer.answer, icon: "lightbulb", font: .headline) }
                Text(answer.explanation).studyPanel(depth: .recessed)
                ForEach(Array((answer.steps + answer.keyPoints).enumerated()), id: \.offset) { _, point in
                    Text(point).studyPanel()
                }
                if answer.answered { AccuracyControl(item: item(answer)) }
                else if report != nil {
                    Label("Answer held by accuracy checks", systemImage: "exclamationmark.shield").studyPanel()
                }
            } else {
                Text("Only this question’s text and choices are sent to the study server. Use de-identified exam material.")
                    .font(.footnote).studyPanel(depth: .recessed)
            }
            if attempt != nil { ProgressView("Working through the question…").studyPanel() }
            if let error { Text(error).studyPanel(depth: .recessed) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StudyActionArea {
                if attempt != nil {
                    Button("Cancel request", systemImage: "xmark.circle") { attempt = nil }.buttonStyle(StudyButtonStyle())
                } else if let answer, answer.answered {
                    Button("Add to library", systemImage: "plus") { showingSave = true }
                        .buttonStyle(StudyButtonStyle(prominent: true))
                        .accessibilityIdentifier("lens.save")
                } else {
                    Button(answer == nil ? "Get explanation" : "Ask again", systemImage: "sparkles") { attempt = UUID() }
                        .buttonStyle(StudyButtonStyle(prominent: true))
                        .accessibilityIdentifier("lens.explain")
                }
            }
        }
        .task(id: attempt) {
            guard let id = attempt else { return }
            error = nil
            do {
                let result = try await ClinicalStudyService.answer(question)
                guard !Task.isCancelled, attempt == id else { return }
                guard let worked = result.lens else {
                    throw StudyServiceError(message: "The server didn’t return an answer for this question.")
                }
                answer = worked
                report = result.verification?.first
                if worked.answered, let report { history.record([(item(worked), report)]) }
            } catch {
                guard !Task.isCancelled, attempt == id else { return }
                self.error = error.localizedDescription
            }
            if id == attempt { attempt = nil }
        }
        .sheet(isPresented: $showingSave) {
            if let answer {
                LensSaveScreen(question: question, answer: answer, report: report)
            }
        }
    }

    private func item(_ worked: LensWorkedAnswer) -> AccuracyItem {
        if let quizQuestion = worked.question(from: question) { return AccuracyItem(quizQuestion, source: nil) }
        return AccuracyItem(kind: question.type == .osce ? .osce : .fact,
                            parts: [question.stem, worked.answer, worked.rationale], source: nil)
    }
}

private struct LensSaveScreen: View {
    let question: DetectedQuestion
    let answer: LensWorkedAnswer
    let report: VerificationReport?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var store
    @Environment(StudyHistory.self) private var history
    @Query(sort: \QuestionSet.created, order: .reverse) private var questionSets: [QuestionSet]
    @Query(sort: \SavedMaterial.created, order: .reverse) private var materialSets: [SavedMaterial]
    @State private var mode: StudyMode = .cards
    @State private var selection: PersistentIdentifier?
    @State private var title = "Study Lens captures"
    @State private var error: String?
    @State private var saved = false

    private var modes: [StudyMode] {
        (answer.question(from: question) == nil ? [] : [.questions]) + [.cards, .audio] +
            (question.type == .osce && !answer.steps.isEmpty ? [.osce] : [])
    }

    private var library: [LibraryEntry] {
        if mode == .questions { return questionSets.map(LibraryEntry.question) }
        return materialSets.filter { $0.material?.material.mode == mode }.map(LibraryEntry.material)
    }

    var body: some View {
        NavigationStack {
            StudyPage(title: saved ? "Saved to your library" : "Add to library", artwork: .library, artPlacement: .active) {
                if saved {
                    StudyEmptyState(title: "Ready to study", icon: "checkmark.circle",
                                    detail: "Open your \(mode.title.lowercased()) shelf to find the capture.")
                } else {
                    Picker("Add as", selection: $mode) {
                        ForEach(modes) { option in Text(option.title).tag(option) }
                    }
                    .studyPanel()
                    Picker("Save to", selection: $selection) {
                        Text("New set").tag(nil as PersistentIdentifier?)
                        ForEach(library) { entry in
                            switch entry {
                            case .question(let record): Text(entry.title).tag(Optional(record.persistentModelID))
                            case .material(let record): Text(entry.title).tag(Optional(record.persistentModelID))
                            }
                        }
                    }.studyPanel()
                    if selection == nil {
                        TextField("Set name", text: $title).recessedStudyField()
                    }
                    if let error { Text(error).studyPanel(depth: .recessed) }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                StudyActionArea {
                    Button(saved ? "Done" : "Save", systemImage: saved ? "checkmark" : "plus") {
                        if saved { dismiss() } else { save() }
                    }
                    .buttonStyle(StudyButtonStyle(prominent: true))
                    .disabled(!saved && selection == nil && title.trimmed.isEmpty)
                    .accessibilityIdentifier("lens.confirmSave")
                }
            }
            .toolbar {
                if !saved {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                }
            }
            .onChange(of: mode) { _, _ in selection = nil }
        }.studyTheme(.menu)
    }

    private func save() {
        guard answer.answered, !saved else { return }
        do {
            if mode == .questions, let item = answer.question(from: question) {
                if let selection {
                    guard let existing = questionSets.first(where: { $0.persistentModelID == selection }) else {
                        throw StudyServiceError(message: "That set is no longer available. Choose a different set.")
                    }
                    existing.questions.append(item)
                } else {
                    store.insert(QuestionSet(title: title.trimmed, questions: [item]))
                }
                try store.save()
                if let report { history.record([(AccuracyItem(item, source: nil), report)]) }
            } else {
                try saveMaterial()
            }
            saved = true
        } catch {
            store.rollback()
            self.error = error.localizedDescription
        }
    }

    private func saveMaterial() throws {
        let old: (record: SavedMaterial, set: MaterialSet)?
        if let selection {
            guard let record = materialSets.first(where: { $0.persistentModelID == selection }),
                  let set = record.material, set.material.mode == mode else {
                throw StudyServiceError(message: "That set is no longer available. Choose a different set.")
            }
            old = (record, set)
        } else { old = nil }

        let material: Material
        switch mode {
        case .audio:
            let lines = [question.stem, answer.answer, answer.explanation] + answer.steps + answer.keyPoints
            if case .audio(let existing) = old?.set.material { material = .audio(existing + lines) }
            else { material = .audio(lines) }
        case .osce:
            let station = SkillStation(title: answer.answer, steps: answer.steps)
            if case .osce(let existing) = old?.set.material { material = .osce(existing + [station]) }
            else { material = .osce([station]) }
        case .cards:
            let card = RecallCard(front: question.fullText, back: answer.answer, why: answer.rationale)
            if case .cards(let existing) = old?.set.material { material = .cards(existing + [card]) }
            else { material = .cards([card]) }
        case .cases, .questions:
            throw StudyServiceError(message: "Choose a supported format.")
        }
        let next = MaterialSet(id: old?.set.id ?? UUID(), title: old?.set.title ?? title.trimmed,
            subject: old?.set.subject ?? "Study Lens", material: material,
            source: old?.set.source ?? "Study Lens", lectureNotes: old?.set.lectureNotes)
        let encoded = try SavedMaterial(next)
        if let old { old.record.data = encoded.data }
        else { store.insert(encoded) }
        try store.save()
    }
}
