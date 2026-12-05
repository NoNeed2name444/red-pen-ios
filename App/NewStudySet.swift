import PDFKit
import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct CreatedStudySet: Hashable {
    enum Content {
        case questions(String, String, [Question], String?)
        case material(MaterialSet)
    }
    let id = UUID()
    let content: Content
    @MainActor static func saved(job: UUID, mode: StudyMode, in context: ModelContext) throws -> Self? {
        let key: UUID? = job
        if mode == .questions {
            var query = FetchDescriptor<QuestionSet>(predicate: #Predicate { $0.libraryID == key })
            query.fetchLimit = 1
            return try context.fetch(query).first.map { set in
                Self(content: .questions(set.title, set.subject ?? set.title, set.questions, set.lectureNotes))
            }
        }
        var query = FetchDescriptor<SavedMaterial>(predicate: #Predicate { $0.generationJobID == key })
        query.fetchLimit = 1
        return try context.fetch(query).first?.material.map { Self(content: .material($0)) }
    }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum StudyEditorField: Hashable {
    case material, questionCount, instructions, name, subject, cardQuestion, cardAnswer, cardCloze
}

struct SetConversionParent {
    let folder: UUID?
    let sourceOwner: UUID?
}

struct NewStudySet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var store
    @Environment(StudyHistory.self) private var history
    @Environment(StudyCoach.self) private var coach
    @State private var mode: StudyMode
    @State private var title = ""
    @State private var subject = ""
    @State private var input = ""
    @State private var source: String?
    @State private var sourceDocument: (StudySourceDocument, Data)?
    @State private var shared: SharedSet?
    @State private var reports: [VerificationReport] = []
    @State private var held: [HeldDraft] = []
    @State private var generatedFrom: String?
    @State private var opening = false
    private let officeTypes = ["docx", "pptx"].compactMap { UTType(filenameExtension: $0) }
    @Environment(GenerationQueue.self) private var jobs
    @State private var request: UUID?
    @State private var submitting = false
    @State private var error: String?
    @State private var useAI = true
    @State private var saving = false
    @State private var step = CreationStep.source
    @State private var countText = ""
    @State private var coverage: MCQCoverage?
    @State private var difficulty = MCQDifficulty.medium
    @State private var customPrompt = ""
    @State private var presets: Set<String> = []
    @State private var authoredCards: [RecallCard] = []
    @State private var cardFormat = CardGenerationFormat.question
    @State private var sourceImages: [Data] = []
    @State private var sourcePhotos: [PhotosPickerItem] = []
    @State private var loadingPhotos = false
    @State private var addingCards = false
    @State private var showBulkCards = false
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var movingBack = false
    @FocusState private var editing: StudyEditorField?
    private let onlyMCQ: Bool
    private let directDeck: Bool
    private let imageCase: Bool
    private let conversion: SetConversionParent?
    private let walkthroughExit: (() -> Void)?
    let manualQuestions: () -> Void
    let saved: (StudyMode, CreatedStudySet?) -> Void

    init(initial: StudyMode, onlyMCQ: Bool = false, directDeck: Bool = false, caseImage: Data? = nil,
         prefill: (title: String, subject: String, input: String)? = nil, conversion: SetConversionParent? = nil, resume: (GenerationTicket, GenerationSetup)? = nil,
         walkthroughExit: (() -> Void)? = nil, manualQuestions: @escaping () -> Void,
         saved: @escaping (StudyMode, CreatedStudySet?) -> Void) {
        _mode = State(initialValue: initial)
        if let prefill {
            _title = State(initialValue: prefill.title)
            _subject = State(initialValue: prefill.subject)
            _input = State(initialValue: prefill.input)
        }
        _sourceImages = State(initialValue: caseImage.map { [$0] } ?? [])
        self.onlyMCQ = onlyMCQ
        self.directDeck = directDeck
        self.imageCase = caseImage != nil
        if let (job, form) = resume {
            _request = State(initialValue: job.id)
            _input = State(initialValue: form.payload.input)
            _title = State(initialValue: form.name)
            _subject = State(initialValue: form.subject)
            _source = State(initialValue: form.filename)
            if let document = form.document, let bytes = form.documentBytes { _sourceDocument = State(initialValue: (document, bytes)) }
            _sourceImages = State(initialValue: form.payload.images ?? [])
            _cardFormat = State(initialValue: form.payload.cardFormat ?? .question)
            _countText = State(initialValue: form.payload.mcq?.count.map(String.init) ?? "")
            _difficulty = State(initialValue: form.payload.mcq?.difficulty ?? .medium)
            _customPrompt = State(initialValue: form.customText)
            _presets = State(initialValue: form.presets)
            _step = State(initialValue: .instructions)
            self.conversion = form.folder == nil && form.sourceOwner == nil ? nil : .init(folder: form.folder, sourceOwner: form.sourceOwner)
        } else { self.conversion = conversion }
        self.walkthroughExit = walkthroughExit
        self.manualQuestions = manualQuestions
        self.saved = saved
    }

    private var steps: [CreationStep] { mode == .questions ? [.source, .coverage, .instructions] : [.source, .instructions] }
    private var currentStep: Int { steps.firstIndex(of: step) ?? 0 }
    private var page: CreatorPage {
        if shared != nil { return .review }
        if request != nil { return .generating }
        return useAI ? .setup(step) : .write
    }
    private var isMCQGeneration: Bool { mode == .questions && useAI }
    private var sourceTooLong: Bool { input.trimmed.utf16.count > StudyAssistant.inputLimit }
    private var questionCount: Int? { Int(countText.trimmed) }
    private var validCount: Bool {
        countText.trimmed.isEmpty || (questionCount ?? 0) > 0
    }
    private var instructions: String {
        let templates = mode.promptPresets.filter { presets.contains($0.id) }.map(\.instruction)
        let custom = customPrompt.trimmed
        return (templates + (custom.isEmpty ? [] : [custom])).joined(separator: "\n")
    }
    private var promptTooLong: Bool { instructions.utf16.count > MCQGenerationOptions.promptLimit }
    private var supportsImages: Bool { useAI && (mode == .cards || mode == .cases) }
    private var hasSource: Bool {
        if sourceTooLong || loadingPhotos { return false }
        if mode == .cards, cardFormat == .occlusion { return !sourceImages.isEmpty }
        return !input.trimmed.isEmpty || (supportsImages && !sourceImages.isEmpty)
    }
    private var canGenerate: Bool { hasSource && !promptTooLong && (!isMCQGeneration || validCount) }

    var body: some View {
        Group {
            if walkthroughExit != nil { editor }
            else { NavigationStack { editor } }
        }
        .studyMode(mode)
        .task(id: sourcePhotos) { await loadPhotos() }
        .onChange(of: jobs.ticket(request)?.phase, initial: true) { _, phase in
            guard phase == .ready, let id = request, shared == nil else { return }
            do {
                let payload = try jobs.setup(id).payload
                let response = try jobs.result(id, for: payload)
                held = response.held ?? []
                reports = response.verification ?? []
                let prepared = try response.draft?.prepare(for: mode, questionLimit: payload.mcq == nil ? 3 : .max, images: payload.images ?? [])
                coverage = response.coverage
                generatedFrom = payload.input
                shared = prepared
                if title.trimmed.isEmpty { title = prepared?.title ?? "" }
            } catch {
                self.error = held.isEmpty ? error.localizedDescription : "Every item was held for review. Adjust your material and try again."
            }
        }
    }


    private var editor: some View {
        VStack(spacing: 0) {
            if case .setup = page {
                StudyStepBar(titles: steps.map(\.title), current: currentStep) { advance(to: steps[$0]) }
                    .padding(.horizontal, 22)
                    .frame(maxWidth: .infinity)
            }
            ZStack {
                StudyPage(title: pageTitle, coachScreen: .creator) {
                    if let error {
                        Label(error, systemImage: "exclamationmark.circle")
                            .font(.subheadline).foregroundStyle(mode.theme.ink)
                            .studyPanel(depth: .recessed)
                            .accessibilityIdentifier("creator.error")
                    }
                    if let shared { preview(shared) }
                    else if request != nil { generationProgress }
                    else { composer }
                    if shared == nil && !held.isEmpty { heldItems }
                }
                .accessibilityIdentifier("creator.scroll")
                .id(page)
                .transition(walkthroughExit != nil
                    ? StudyMotion.guidePage(backwards: movingBack, reduceMotion: reduceMotion)
                    : StudyMotion.page(backwards: movingBack, reduceMotion: reduceMotion))
                .scrollDismissesKeyboard(.interactively)
            }
            .clipped()
            footer
        }
        .studyCoach(.creator)
        .animation(reduceMotion ? nil : StudyMotion.navigation, value: page)
        .background(mode.theme.canvas.ignoresSafeArea())
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(request == nil ? "Cancel" : "Close", action: leaveEditor) }
            if page == .review {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(useAI ? "Edit setup" : "Edit material", action: editDraft)
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                endEditingButton
            }
        }
        .fileImporter(isPresented: $opening, allowedContentTypes: officeTypes + (supportsImages ? [.plainText, .pdf, .json, .image] : [.plainText, .pdf, .json, .data])) { load($0) }
        .onAppear {
            if input.isEmpty, source == nil,
               let pdfPath = ProcessInfo.processInfo.environment["STUDY_TEST_PDF_PATH"],
               !pdfPath.isEmpty {
                load(.success(URL(fileURLWithPath: pdfPath)))
            }
        }
        .sheet(isPresented: $addingCards) {
            NavigationStack {
                StudyPage(title: "Add cards", artwork: .cards, artPlacement: .active) { CardComposer(cards: $authoredCards, focus: $editing) }
                    .scrollDismissesKeyboard(.interactively)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                editing = nil
                                addingCards = false
                            }
                        }
                        ToolbarItemGroup(placement: .keyboard) {
                            Spacer()
                            endEditingButton
                        }
                    }
            }.studyMode(.cards)
        }
    }

    private func leaveEditor() {
        if let walkthroughExit { walkthroughExit() }
        else { dismiss() }
    }

    private var pageTitle: String {
        if directDeck { return "New deck" }
        if imageCase { return "Generate a case" }
        return isMCQGeneration ? "Generate MCQs" : "New set"
    }

    private var endEditingButton: some View {
        Button("Done") { editing = nil }
            .accessibilityIdentifier("creator.keyboardDone")
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 16) {
            if conversion == nil && !onlyMCQ && !imageCase && (!useAI || step == .source) { creationMethod }
            if useAI { guidedComposer }
            else { standardComposer }
        }
    }

    @ViewBuilder private var creationMethod: some View {
        if !directDeck { modePicker }
        if mode != .cases {
            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 9))
            layout {
                methodButton("Generate", icon: "sparkles", generated: true)
                methodButton("Write", icon: "pencil.line", generated: false)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Creation method")
        }
    }

    private func methodButton(_ title: String, icon: String, generated: Bool) -> some View {
        let selected = generated == useAI
        return Button {
            guard !selected else { return }
            editing = nil
            movingBack = !generated
            error = nil
            useAI = generated
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(StudyButtonStyle(selected: selected, compact: true))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var modePicker: some View {
        Menu {
            ForEach(StudyMode.allCases) { choice in
                Button(choice.title, systemImage: choice.symbol) {
                    editing = nil
                    mode = choice
                    if choice == .cases { useAI = true }
                    step = .source
                    presets = []
                    error = nil
                }
            }
        } label: {
            HStack(spacing: 10) {
                StudySymbol(name: mode.symbol, size: 30)
                Text(mode.title).font(.headline).foregroundStyle(.primary)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold)).foregroundStyle(mode.theme.ink)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 13).padding(.vertical, 8)
            .background { StudySurface(radius: 17) }
        }
        .accessibilityLabel("Study mode")
        .accessibilityValue(mode.title)
        .accessibilityIdentifier("creator.mode")
    }

    private var materialArtwork: StudyIllustration {
        guard mode == .cards else { return .importTray }
        switch cardFormat {
        case .question: return .cardQA
        case .cloze: return .cloze
        case .occlusion: return .imageOcclusion
        case .mixed: return .cards
        }
    }

    private var guidedComposer: some View {
        VStack(alignment: .leading, spacing: 13) {
            let artwork: StudyIllustration = switch step {
            case .source: materialArtwork
            case .coverage: StudyIllustration(mode: mode)
            case .instructions: .generationSettings
            }
            StudyArtworkHeader(artwork: artwork, placement: step == .source ? .active : .compact) {
                Text(step.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
            }
            switch step {
            case .source: materialStep
            case .coverage: mcqCoverage
            case .instructions: instructionsStep
            }
        }
    }

    private var materialStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            if mode == .cards {
                HStack(spacing: 10) {
                    Label("Card type", systemImage: "rectangle.on.rectangle").font(.subheadline.weight(.semibold))
                    Spacer(minLength: 6)
                    Picker("Card type", selection: $cardFormat) {
                        ForEach(CardGenerationFormat.allCases) { type in Text(type.title).tag(type) }
                    }.pickerStyle(.menu).accessibilityIdentifier("creator.cardFormat")
                }
                .padding(.leading, 13).padding(.trailing, 4).padding(.vertical, 4)
                .frame(minHeight: 48)
                .background { StudySurface(radius: 16) }
            }
            if mode == .cards && cardFormat == .occlusion {
                Text("Add a labelled image to make one card per useful region.")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }
            sourceActions
            if supportsImages && (loadingPhotos || !sourceImages.isEmpty) { imageAttachments }
            materialField(prompt: mode == .cards && cardFormat == .occlusion ? "Add notes (optional)" : "Paste or type notes")
            if let source {
                Label(source, systemImage: "doc.text").font(.subheadline)
                    .lineLimit(1).truncationMode(.middle)
            }
            if sourceTooLong {
                Text("Notes must be 16,000 characters or fewer.").font(.footnote).foregroundStyle(mode.theme.ink)
            }
            Label("Leave out patient identifiers.", systemImage: "lock")
                .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
        }
    }

    private var sourceActions: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button {
                editing = nil
                opening = true
            } label: {
                StudyChoiceLabel(title: "Open file", icon: "folder")
            }
            .buttonStyle(StudyButtonStyle(compact: true))
            if supportsImages && sourceImages.count < 6 {
                PhotosPicker(selection: $sourcePhotos, maxSelectionCount: 6 - sourceImages.count, matching: .images) {
                    StudyChoiceLabel(title: "Add images", icon: "photo.on.rectangle")
                }
                .buttonStyle(StudyButtonStyle(compact: true)).disabled(loadingPhotos)
                    .accessibilityLabel("Add study images")
                    .accessibilityIdentifier("creator.studyImages")
            }
            if input.isEmpty && !(mode == .cards && cardFormat == .occlusion) {
                Button {
                    editing = nil
                    input = Self.sample
                    sourceDocument = nil
                    source = nil
                    coach.used("creator.sample")
                } label: {
                    StudyChoiceLabel(title: "Try sample", icon: "doc.text")
                }
                .buttonStyle(StudyButtonStyle(compact: true))
                .accessibilityLabel("Use sample anatomy notes")
                .coachTarget("creator.sample")
            }
        }
    }

    private var imageAttachments: some View {
        VStack(alignment: .leading, spacing: 4) {
            if loadingPhotos { ProgressView("Preparing images…") }
            ForEach(sourceImages.indices, id: \.self) { index in
                HStack {
                    if let image = UIImage(data: sourceImages[index]) {
                        Image(uiImage: image).resizable().scaledToFill().frame(width: 44, height: 38)
                            .clipShape(.rect(cornerRadius: 6)).accessibilityHidden(true)
                    }
                    Text("Study image \(index + 1)").font(.subheadline)
                    Spacer()
                    Button("Remove image \(index + 1)", systemImage: "xmark.circle") {
                        sourceImages.remove(at: index)
                    }.labelStyle(.iconOnly).buttonStyle(StudyButtonStyle(compact: true))
                }
                .padding(.leading, 8).padding(.trailing, 4).padding(.vertical, 3)
                .background { StudySurface(depth: .recessed, radius: 14) }
            }
        }
    }

    private func loadPhotos() async {
        guard !sourcePhotos.isEmpty else { return }
        loadingPhotos = true
        defer { loadingPhotos = false }
        for photo in sourcePhotos {
            guard sourceImages.count < 6, !Task.isCancelled else { break }
            let data = try? await photo.loadTransferable(type: Data.self)
            guard !Task.isCancelled else { return }
            addSourceImage(data)
        }
        sourcePhotos = []
    }

    private func addSourceImage(_ data: Data?) {
        guard sourceImages.count < 6 else { error = "Choose up to six study images."; return }
        guard let data, let image = StudyImageEncoding.jpeg(data, maximumBytes: 360_000) else {
            error = "This image couldn’t be prepared. Choose a clearer image or smaller crop."
            return
        }
        sourceImages.append(image)
    }

    private var mcqCoverage: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                StudyHeading(title: "Difficulty", icon: "gauge", font: .headline)
                let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    ForEach(MCQDifficulty.allCases, id: \.self) { level in
                        difficultyButton(level)
                            .accessibilityIdentifier("creator.difficulty.\(level.rawValue)")
                            .coachTarget("creator.difficulty", when: level == .medium)
                    }
                }
                Text(difficulty.description).font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }
            .studyPanel()
            VStack(alignment: .leading, spacing: 10) {
                StudyHeading(title: "Question count", icon: "number", font: .headline)
                TextField("Automatic", text: $countText)
                    .keyboardType(.numberPad).recessedStudyField().focused($editing, equals: .questionCount)
                    .accessibilityLabel("Number of questions").accessibilityIdentifier("creator.count")
                    .coachTarget("creator.count", radius: StudyCornerRadius.field)
                Text(validCount ? "Leave blank for one question per concept." : "Enter a positive whole number.")
                    .font(.footnote).foregroundStyle(validCount ? StudyPalette.secondaryInk : mode.theme.ink)
            }
            .studyPanel()
        }
    }

    private var instructionsStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pick presets, add a note, or generate as is.")
                .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
            ForEach(mode.promptPresets) { preset in
                let selected = presets.contains(preset.id)
                Button {
                    withAnimation(reduceMotion ? nil : StudyMotion.selection) {
                        if selected { presets.remove(preset.id) }
                        else { presets.insert(preset.id) }
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: preset.icon)
                            .font(.subheadline.weight(.semibold)).foregroundStyle(mode.theme.ink)
                            .frame(width: 22).accessibilityHidden(true)
                        Text(preset.title).font(.subheadline.weight(.semibold))
                        Spacer(minLength: 4)
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle").accessibilityHidden(true)
                    }
                }
                .buttonStyle(StudyButtonStyle(selected: selected, compact: true))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("creator.preset.\(preset.id)")
            }
            StudyHeading(title: "Your note", icon: "pencil.line", font: .headline)
                .padding(.top, 4)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $customPrompt)
                    .scrollContentBackground(.hidden)
                    .focused($editing, equals: .instructions)
                    .accessibilityLabel("Custom instructions")
                    .accessibilityIdentifier("creator.prompt")
                if customPrompt.isEmpty {
                    Text(isMCQGeneration ? "Optional. For example, focus on circulation." : "Optional. For example, focus on exam topics.")
                        .foregroundStyle(StudyPalette.secondaryInk)
                        .padding(.horizontal, 5).padding(.top, 8)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .frame(height: textSize.isAccessibilitySize ? 210 : 126)
            .recessedStudyField()
            .coachTarget("creator.prompt", radius: StudyCornerRadius.field)
            if promptTooLong {
                Text("Use up to 16,000 characters across presets and your prompt.")
                    .font(.footnote).foregroundStyle(mode.theme.ink)
            }
            if isMCQGeneration, let questionCount {
                Text("Question target: \(questionCount)")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }
        }
    }

    @ViewBuilder private var footer: some View {
        switch page {
        case .setup:
            StudyActionArea { creationNavigation }
        case .generating:
            StudyActionArea {
                if jobs.ticket(request)?.phase == .failed || error != nil {
                    Button("Edit and retry", systemImage: "pencil") { editDraft() }.buttonStyle(StudyButtonStyle(prominent: true))
                } else {
                    Button("Keep studying", systemImage: "arrow.down.right.and.arrow.up.left", action: leaveEditor)
                        .buttonStyle(StudyButtonStyle(prominent: true))
                        .accessibilityIdentifier("creator.keepStudying")
                    Button("Stop generation", systemImage: "stop.circle") { editDraft() }
                        .buttonStyle(StudyButtonStyle(compact: true))
                }
            }
        case .review:
            StudyActionArea { reviewActions }
        case .write:
            if mode != .questions && editing == nil {
                StudyActionArea {
                    Button(mode == .cards ? "Save deck" : "Save set", systemImage: "tray.and.arrow.down") { save() }
                        .buttonStyle(StudyButtonStyle())
                        .disabled(title.trimmed.isEmpty || (mode == .cards ? authoredCards.isEmpty : input.trimmed.isEmpty))
                }
            }
        }
    }

    private var reviewActions: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button { save() } label: {
                Label("Save", systemImage: "tray.and.arrow.down").font(.subheadline.weight(.semibold))
            }
            .buttonStyle(StudyButtonStyle(compact: true))
            .accessibilityLabel(mode == .questions ? "Save question set" : mode == .cards ? "Save deck" : "Save set")
            Button("Save and study", systemImage: "play.fill") { save(andStudy: true) }
                .buttonStyle(StudyButtonStyle(prominent: true))
        }
        .disabled(title.trimmed.isEmpty || saving)
    }

    private func editDraft() {
        if let request {
            do { try jobs.discard(request); self.request = nil }
            catch { self.error = error.localizedDescription; return }
        }
        editing = nil
        movingBack = true
        shared = nil
        error = nil
        reports = []
        held = []
        generatedFrom = nil
        coverage = nil
    }

    private var creationNavigation: some View {
        HStack(spacing: 10) {
            if currentStep > 0 {
                Button("Back", systemImage: "chevron.left") {
                    advance(to: steps[currentStep - 1])
                }.buttonStyle(StudyButtonStyle(compact: true))
            }
            if step == .instructions {
                generationButton
            } else {
                Button("Continue", systemImage: "chevron.right") {
                    let target = step == .source ? "creator.materialNext" : "creator.coverageNext"
                    advance(to: steps[currentStep + 1])
                    coach.used(target, replacingControls: true)
                }
                .buttonStyle(StudyButtonStyle(prominent: true))
                .disabled(step == .source ? !hasSource : !validCount)
                .accessibilityIdentifier("creator.continue")
                .coachTarget("creator.continue")
            }
        }
    }

    private func advance(to destination: CreationStep) {
        editing = nil
        error = nil
        movingBack = destination.rawValue < step.rawValue
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) { step = destination }
        if movingBack {
            if destination == .source { coach.revisit(hasSource ? "creator.materialNext" : "creator.sample") }
            else if destination == .coverage { coach.revisit("creator.difficulty") }
        }
    }

    private func difficultyButton(_ level: MCQDifficulty) -> some View {
        Button {
            difficulty = level
            coach.used("creator.difficulty")
        } label: {
            Label(level.title, systemImage: level.symbol)
                .font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                .lineLimit(1).minimumScaleFactor(0.86)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(StudyButtonStyle(selected: difficulty == level, compact: true))
        .accessibilityAddTraits(difficulty == level ? .isSelected : [])
    }

    private func materialField(prompt: String) -> some View {
        TextField(prompt, text: $input, axis: .vertical)
            .lineLimit(useAI ? 5...12 : 4...9).recessedStudyField().focused($editing, equals: .material)
            .accessibilityIdentifier("creator.material")
    }

    private var generationButton: some View {
        Button(isMCQGeneration ? "Generate questions" : "Generate \(mode.title.lowercased())",
               systemImage: "sparkles") {
            if walkthroughExit != nil {
                editing = nil
                coach.used("creator.generate", replacingControls: true)
                return
            }
            guard !submitting else { return }
            submitting = true
            editing = nil
            error = nil
            movingBack = false
            reports = []
            held = []
            generatedFrom = nil
            coverage = nil
            let prompt = instructions.isEmpty ? nil : instructions
            let options = isMCQGeneration ? MCQGenerationOptions(count: questionCount, difficulty: difficulty, customPrompt: prompt) : nil
            let payload = StudyAssistant.payload(task: .generate, input: input.trimmed, mode: mode, mcq: options,
                    customInstructions: options == nil ? prompt : nil, cardFormat: mode == .cards ? cardFormat : nil,
                    images: supportsImages ? sourceImages : [])
            let setup = GenerationSetup(payload: payload, name: title, subject: subject, filename: source,
                document: sourceDocument?.0, documentBytes: sourceDocument?.1, folder: conversion?.folder,
                sourceOwner: conversion?.sourceOwner, presets: presets, customText: customPrompt)
            Task {
                defer { submitting = false }
                do { request = try await jobs.enqueue(setup) }
                catch { self.error = error.localizedDescription }
            }
        }
        .buttonStyle(StudyButtonStyle(prominent: true)).disabled(!canGenerate || submitting)
        .accessibilityIdentifier("creator.generate")
        .coachTarget("creator.generate")
    }

    @ViewBuilder private var standardComposer: some View {
        if mode == .questions {
            Button("Open question editor", systemImage: "square.and.pencil", action: manualQuestions)
                .buttonStyle(StudyButtonStyle(prominent: true))
        } else if mode == .cards {
            nameFields
            CardComposer(cards: $authoredCards, focus: $editing)
            DisclosureGroup("Paste Q&A cards", isExpanded: $showBulkCards) {
                materialField(prompt: "Question | Answer, one card per line")
                Button("Add pasted cards", systemImage: "plus") {
                    addPastedCards()
                }.buttonStyle(StudyButtonStyle(compact: true))
                    .disabled(input.trimmed.isEmpty)
            }
            .font(.subheadline.weight(.semibold))
            .studyPanel(depth: .recessed)
        } else {
            nameFields
            Label(mode.entryHint, systemImage: mode.symbol).foregroundStyle(StudyPalette.secondaryInk)
                .font(.subheadline)
            materialField(prompt: "Paste or type material")
        }
        if let source { Label(source, systemImage: "doc.text").font(.subheadline) }
        Button("Open file", systemImage: "folder") {
            editing = nil
            opening = true
        }
        .buttonStyle(StudyButtonStyle(compact: true))
    }

    private var generationProgress: some View {
        let job = jobs.ticket(request)
        return VStack(alignment: .leading, spacing: 12) {
            StudyMotionClip(.generation, playing: job?.phase != .failed && job?.phase != .ready)
                .frame(maxWidth: .infinity).frame(height: 142)
            Text(job?.phase.label ?? "Preparing draft").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text(job?.message ?? (job?.accepted == true ? "You can close the app. Find your draft on Home." : "You can keep studying while your material uploads."))
                .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
        }.studyPanel()
    }

    private var nameFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(mode == .cards ? "Deck name" : "Set name", text: $title).recessedStudyField()
                .focused($editing, equals: .name)
                .accessibilityIdentifier("creator.name")
            TextField("Subject (optional)", text: $subject).recessedStudyField()
                .focused($editing, equals: .subject)
        }
    }

    @ViewBuilder private func preview(_ shared: SharedSet) -> some View {
        StudyArtworkHeader(artwork: .draftReview) {
            Text(mode == .questions ? "Review your questions" : "Review your \(mode.title.lowercased())")
                .font(.title2.bold()).accessibilityAddTraits(.isHeader)
        }
        if let coverage {
            let drafted = coverage.draftedCount
            Label("Drafted \(drafted) \(drafted == 1 ? "concept" : "distinct concepts")", systemImage: "square.stack")
                .font(.subheadline.weight(.semibold))
            if let requested = coverage.requestedCount, requested > drafted {
                Text("You requested \(requested). The matching notes supported \(drafted) distinct concepts.")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }
        }
        nameFields
        if !held.isEmpty { heldItems }
        verificationStatus
        if shared.omitted > 0 {
            Label("\(shared.omitted) unsupported items skipped", systemImage: "exclamationmark.circle")
        }
        if let questions = shared.questions {
            ForEach(questions) { question in
                let options = question.options.enumerated().map { $0.offset == question.key ? "Correct · " + $0.element : $0.element }
                previewRow(question.stem, options + [question.explanation])
            }
        }
        if let material = shared.material { previewMaterial(material) }
        if mode == .cards {
            Button(authoredCards.isEmpty ? "Add cards" : "Added cards (\(authoredCards.count))",
                   systemImage: "plus.rectangle.on.rectangle") { addingCards = true }
                .buttonStyle(StudyButtonStyle())
        }
    }

    @ViewBuilder private var verificationStatus: some View {
        if reports.isEmpty {
            Label("Accuracy not checked", systemImage: "shield")
                .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk).studyPanel(depth: .recessed)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if reports.contains(where: { $0.complete == false }) {
                    Label("Some checks are incomplete", systemImage: "exclamationmark.circle")
                        .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                }
                DisclosureGroup {
                    ForEach(Array(reports.enumerated()), id: \.offset) { index, report in
                        DisclosureGroup("Item \(index + 1) · \(report.grade.title)") {
                            AccuracyReportView(report: report)
                        }.padding(.vertical, 6)
                    }
                } label: {
                    Label("Opus reviewed \(reports.filter { $0.risk != nil }.count) of \(reports.count) items",
                          systemImage: "checkmark.shield")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityHint("Show accuracy details")
                }
            }
            .studyPanel(depth: .recessed)
        }
    }

    private var heldItems: some View {
        DisclosureGroup {
            ForEach(held, id: \.position) { row in
                Text("Original draft item \(row.position)").font(.headline)
                AccuracyReportView(report: row.report)
            }
        } label: {
            Label("\(held.count) \(held.count == 1 ? "item held back" : "items held back")",
                  systemImage: "exclamationmark.shield")
        }
        .foregroundStyle(mode.theme.ink)
    }

    @ViewBuilder private func previewMaterial(_ material: Material) -> some View {
        switch material {
        case .cards(let cards):
            ForEach(cards) { card in
                DisclosureGroup {
                    if let picture = card.picture {
                        StudyPicture(data: picture.data, covers: picture.otherCovers, activeCover: picture.cover)
                    }
                    Text(card.back).font(.subheadline.bold())
                    Text(card.why).foregroundStyle(StudyPalette.secondaryInk)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(card.kind.rawValue).font(.caption.bold()).foregroundStyle(mode.theme.ink)
                        Text(card.front).font(.headline)
                    }
                }.studyPanel(depth: .recessed)
            }
        case .osce(let stations):
            ForEach(stations) { station in previewRow(station.title, station.steps) }
        case .audio(let lines):
            ForEach(lines.indices, id: \.self) { index in
                Label(lines[index], systemImage: StudyMode.audio.symbol).studyPanel(depth: .recessed)
            }
        case .cases(let patients):
            ForEach(patients) { patient in
                previewRow(patient.title, [patient.presentation, patient.observations]
                           + patient.actions.map { "\($0.title) · \($0.result)" }
                           + [patient.differential[patient.correctDiagnosis], patient.nextSteps[patient.correctStep], patient.teaching])
            }
        }
    }

    private func previewRow(_ title: String, _ lines: [String]) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(lines.indices, id: \.self) { index in
                    if !lines[index].trimmed.isEmpty { Text(lines[index]).foregroundStyle(StudyPalette.secondaryInk) }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
        } label: {
            Label(title, systemImage: mode.symbol).font(.headline)
        }
        .padding(14)
        .background { StudySurface(depth: .recessed, outline: mode.theme.rim) }
    }

    private static let sample = """
        The right ventricle ejects blood into the pulmonary trunk through the pulmonary valve. It opens during ventricular ejection and closes during relaxation.
        Tendons attach muscles to bones and transmit muscular force. Ligaments connect bones across joints and contribute to stability.
        Retinal ganglion cell axons form the optic nerve, cranial nerve II, which carries visual signals from the retina.
        The pulmonary veins return blood from the lungs to the left atrium.
        The left ventricle ejects blood into the aorta through the aortic valve.
        """

    private func addPastedCards() {
        guard case .cards(let cards) = Material.typed(input, mode: .cards, title: "") else {
            error = "Use one question and answer per line, separated by |."
            return
        }
        authoredCards.append(contentsOf: cards)
        input = ""
        sourceDocument = nil
        source = nil
        error = nil
        editing = nil
    }

    private func save(andStudy: Bool = false) {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        let owner = request ?? UUID()
        var wroteSources = false
        do {
            let created: CreatedStudySet
            if let request, let existing = try CreatedStudySet.saved(job: request, mode: mode, in: store) {
                created = existing
            } else {
                created = try insertDraft(owner: owner)
                wroteSources = sourceDocument != nil || conversion?.sourceOwner != nil
                if let sourceOwner = conversion?.sourceOwner { try StudySourceFiles.copy(from: sourceOwner, to: owner) }
                if let sourceDocument { try StudySourceFiles.put([sourceDocument], owner: owner) }
                try store.save()
            }
            let items: [AccuracyItem]
            switch created.content {
            case .questions(_, _, let questions, let source): items = questions.map { AccuracyItem($0, source: source) }
            case .material(let set): items = AccuracyItem.material(set.material, source: set.lectureNotes)
            }
            history.record(Array(zip(items, reports)))
            if let request { try? jobs.discard(request) }
            saved(mode, andStudy ? created : nil)
            leaveEditor()
        } catch {
            store.rollback()
            if wroteSources { StudySourceFiles.remove(owner) }
            self.error = error.localizedDescription
        }
    }

    private func insertDraft(owner: UUID) throws -> CreatedStudySet {
        if let questions = shared?.questions {
            let set = QuestionSet(title: title.trimmed, questions: questions)
            set.subject = subject.trimmed.isEmpty ? nil : subject.trimmed
            set.lectureNotes = generatedFrom
            set.folderID = conversion?.folder
            if request != nil || sourceDocument != nil || conversion?.sourceOwner != nil { set.libraryID = owner }
            store.insert(set)
            return CreatedStudySet(content: .questions(set.title, set.subject ?? set.title, questions, generatedFrom))
        } else {
            let material: Material?
            if mode == .cards {
                let drafted: [RecallCard]
                if case .cards(let cards) = shared?.material { drafted = cards }
                else { drafted = [] }
                material = .cards(drafted + authoredCards)
            } else {
                material = shared?.material ?? Material.typed(input, mode: mode, title: title.trimmed)
            }
            guard let material, material.count > 0 else {
                throw StudyServiceError(message: "Add material in the format shown above.")
            }
            let set = MaterialSet(id: owner, title: title.trimmed,
                subject: subject.trimmed.isEmpty ? "General" : subject.trimmed, material: material, source: source, lectureNotes: generatedFrom)
            let record = try SavedMaterial(set)
            record.generationJobID = request
            record.folderID = conversion?.folder
            store.insert(record)
            return CreatedStudySet(content: .material(set))
        }
    }

    private func load(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let name = url.deletingPathExtension().lastPathComponent
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= 20_000_000 else { error = "Choose a file under 20 MB."; return }
            let data = try Data(contentsOf: url)
            if supportsImages, let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image) {
                addSourceImage(data)
                return
            } else if url.pathExtension.lowercased() == "pdf", let document = PDFDocument(data: data),
               let text = document.string, !text.trimmed.isEmpty {
                input = text
                shared = nil
            } else if let text = OfficeStudyText.read(data, ext: url.pathExtension.lowercased()) {
                input = text
                shared = nil
            } else if let set = SharedSet.decode(data) {
                guard set.count > 0 else { error = "This file has no supported study items."; return }
                guard !onlyMCQ || set.mode == .questions else { error = "Choose notes or a question set."; return }
                shared = set
                mode = set.mode
                title = set.title
                subject = set.subject
            } else if ["txt", "md", "csv", "tsv"].contains(url.pathExtension.lowercased()),
                      let text = String(data: data, encoding: .utf8), !text.trimmed.isEmpty {
                input = text
                shared = nil
            } else {
                error = "Choose a PDF, Word, PowerPoint, or text file with readable text, or a compatible study set."
                return
            }
            reports = []; held = []; generatedFrom = nil; coverage = nil
            if title.trimmed.isEmpty { title = name }
            source = url.lastPathComponent
            let document = StudySourceDocument.make(named: url.lastPathComponent,
                extension: url.pathExtension.lowercased(), bytes: data)
            sourceDocument = document.map { ($0, data) }
            error = nil
            if !useAI && mode == .cards && shared == nil { showBulkCards = true }
        } catch {
            self.error = "Couldn’t open this file."
        }
    }
}

private enum CreatorPage: Hashable {
    case setup(CreationStep), write, generating, review
}

private enum CreationStep: Int, Hashable {
    case source, coverage, instructions

    var title: String {
        switch self {
        case .source: "Material"
        case .coverage: "Coverage"
        case .instructions: "Instructions"
        }
    }
}

private struct CreationPreset: Identifiable {
    let id: String
    let title: String
    let icon: String
    let instruction: String

    init(_ id: String, _ title: String, icon: String, _ instruction: String) {
        self.id = id
        self.title = title
        self.icon = icon
        self.instruction = instruction
    }
}

private extension MCQDifficulty {
    var symbol: String {
        switch self {
        case .easy: "leaf"
        case .medium: "gauge"
        case .hard: "flame"
        }
    }
}

private extension StudyMode {
    var promptPresets: [CreationPreset] {
        switch self {
        case .questions: [
            .init("vignettes", "Clinical vignettes", icon: StudyMode.cases.symbol,
                  "Frame items as realistic NBME/UKMLA clinical vignettes (demographics, setting, complaint with time course, focused vitals/exam, and raw lab clues) ending with a closed-stem lead-in question rather than pathognomonic buzzwords."),
            .init("mechanisms", "Focus on mechanisms", icon: "arrow.triangle.branch",
                  "Test two-step cause-and-effect reasoning linking clinical findings to underlying anatomy, physiology, pathology, or pharmacological mechanism while preserving source coverage."),
            .init("distractors", "Explain each option", icon: "checklist",
                  "Keep all options in the same semantic category and explain in the rationale both the decisive stem clue for the keyed answer and what clinical change would make each major distractor right.")
        ]
        case .cards: [
            .init("recall", "Active recall", icon: "brain.head.profile",
                  "Write minimum-information atomic retrieval prompts with clear clinical/system context on the front, a crisp unambiguous answer on the back, and the underlying mechanism in why."),
            .init("pitfalls", "Common mix-ups", icon: "arrow.left.arrow.right",
                  "Target high-yield differential lookalikes, look-alike/sound-alike mechanisms, and classic exam confusers supported by the material.")
        ]
        case .cases: [
            .init("reasoning", "Diagnostic reasoning", icon: "magnifyingglass",
                  "Structure bedside history, physical signs, and targeted investigations with realistic vitals so pertinent positives and negatives cleanly discriminate between close differentials."),
            .init("actions", "Next steps", icon: "arrow.right.circle",
                  "Anchor the debrief on clinical prioritization, why the chosen initial step precedes secondary workup, and must-not-miss red-flag safety nets.")
        ]
        case .osce: [
            .init("communication", "What to say", icon: "text.bubble",
                  "Follow Calgary-Cambridge structure: open-to-closed questioning, patient ideas/concerns/expectations (ICE), empathetic jargon-free phrasing, and clear summary."),
            .init("safety", "Safety checks", icon: "checkmark.shield",
                  "Make introduction, patient identity verification, infection control, informed consent, chaperone offer, red-flag screening, and safety-netting explicit where clinically warranted.")
        ]
        case .audio: [
            .init("conversational", "Conversational tone", icon: "waveform",
                  "Use clear, spoken signposting and short natural sentences ideal for eyes-free commute recall, explicitly contrasting confusable concepts."),
            .init("recap", "End recap", icon: "text.badge.checkmark",
                  "Close the final lines with a rapid-fire high-yield synthesis of the most testable mechanisms and clinical discriminators from the source.")
        ]
        }
    }
}

extension StudyMode {
    var detail: String {
        switch self {
        case .questions: "Single-best-answer practice"
        case .cards: "Spaced-repetition flashcards"
        case .cases: "Work through a patient chart"
        case .osce: "Rehearse a station step by step"
        case .audio: "Read a lecture transcript aloud"
        }
    }

    var entryHint: String {
        switch self {
        case .questions: "Paste a lecture excerpt, open a PDF, or import a question set."
        case .cards: "Enter one card per line as Front | Back, or import a shared card set."
        case .cases: "Paste source notes for a fictional educational case, or open a saved set."
        case .osce: "Enter each step on its own line."
        case .audio: "Paste a transcript. Each paragraph or line is read aloud in order."
        }
    }
}
