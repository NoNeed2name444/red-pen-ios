import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct LibraryManagementScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(StudyHistory.self) private var history
    @Query(sort: \QuestionSet.created, order: .reverse) private var questions: [QuestionSet]
    @Query(sort: \SavedMaterial.created, order: .reverse) private var materials: [SavedMaterial]
    @Query(sort: \StudyFolder.name) private var folders: [StudyFolder]
    @State private var mode: StudyMode?
    @State private var folder: UUID?
    @State private var search = ""
    @State private var selecting = false
    @State private var selected: Set<LibraryEntry.ID> = []
    @State private var editing: LibraryEntry?
    @State private var studying: LibraryEntry?
    @State private var source: LibraryEntry?
    @State private var conversion: ConversionRoute?
    private struct ConversionRoute: Identifiable {
        let id = UUID()
        let source: LibraryEntry?
    }
    @State private var folderForm: FolderForm?
    @State private var folderName = ""
    @State private var moving: EntryBatch?
    @State private var removing: EntryBatch?
    @State private var removingFolder: StudyFolder?
    @State private var importing = false
    @State private var preview: LibraryImport?
    @State private var exported: LibraryExport?
    @State private var busy = false
    @State private var message: String?
    @State private var failure: String?

    init(mode: StudyMode? = nil) { _mode = State(initialValue: mode) }

    private var currentFolder: StudyFolder? { folders.first { $0.id == folder } }
    private var allEntries: [LibraryEntry] {
        (questions.map(LibraryEntry.question) + materials.filter { $0.material != nil }.map(LibraryEntry.material))
            .sorted { $0.created > $1.created }
    }
    private var visibleEntries: [LibraryEntry] {
        allEntries.filter { item in
            (mode == nil || mode == item.mode) && (folder == nil || folder == item.folder)
                && (search.trimmed.isEmpty || "\(item.title) \(item.subject)".localizedCaseInsensitiveContains(search.trimmed))
        }
    }
    private var chosenEntries: [LibraryEntry] { allEntries.filter { selected.contains($0.id) } }
    private var showsOrganizationShortcuts: Bool { !selecting && folder == nil && search.trimmed.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            StudyPage(title: "Library", artwork: .library) {
                filters
                if showsOrganizationShortcuts {
                    libraryShortcuts
                }
                if let message {
                    Label(message, systemImage: "checkmark.circle")
                        .font(.subheadline).studyPanel(depth: .recessed)
                }
                if busy { ProgressView("Working with files…").studyPanel(depth: .recessed) }
                if folder == nil && search.trimmed.isEmpty && !folders.isEmpty && !selecting { folderShelf }
                entryShelf
            }
            .disabled(busy)
            .scrollDismissesKeyboard(.interactively)
            if selecting { selectionActions.disabled(busy) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 14) {
                    Button(selecting ? "Done" : "Select") { toggleSelection() }
                        .disabled(!selecting && visibleEntries.isEmpty)
                    libraryMenu
                }
            }
        }
        .sheet(item: $editing) { item in SavedSetEditor(entry: item).studyMode(item.mode) }
        .sheet(item: $studying) { item in NavigationStack { item.studyScreen } }
        .sheet(item: $source) { item in
            NavigationStack { SetSourceScreen(entry: item).studyMode(item.mode) }
        }
        .sheet(item: $conversion) { route in
            SetConversionScreen(entries: allEntries, initial: route.source) { result, _ in
                message = result
                mode = nil
                search = ""
            }
        }
        .sheet(item: $folderForm) { form in folderEditor(form) }
        .sheet(item: $moving) { batch in movePicker(batch) }
        .sheet(item: $preview) { item in importPreview(item) }
        .sheet(item: $exported, onDismiss: { _ = () }) { item in exportSheet(item) }
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: [.json, .zip, .data, .item]) { openFile($0) }
        .confirmationDialog(removing?.deleteTitle ?? "Delete sets", isPresented: removalPresented, titleVisibility: .visible) {
            Button("Delete sets", role: .destructive) { deleteSelected() }
            Button("Cancel", role: .cancel) { removing = nil }
        }
        .confirmationDialog("Remove this folder?", isPresented: folderRemovalPresented, titleVisibility: .visible) {
            Button("Remove folder", role: .destructive) { deleteFolder() }
            Button("Cancel", role: .cancel) { removingFolder = nil }
        } message: { Text("Its sets move back to All folders.") }
        .alert("Library", isPresented: failurePresented) {
            Button("OK") { failure = nil }
        } message: { Text(failure ?? "") }
        .studyTheme(.menu)
    }

    private var failurePresented: Binding<Bool> {
        Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
    }
    private var removalPresented: Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }
    private var folderRemovalPresented: Binding<Bool> {
        Binding(get: { removingFolder != nil }, set: { if !$0 { removingFolder = nil } })
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(StudyTheme.menu.ink).accessibilityHidden(true)
                TextField("Find a set", text: $search).textFieldStyle(.plain).submitLabel(.search)
                if !search.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { search = "" }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44)
                }
            }
            .recessedStudyField()
            HStack(spacing: 10) {
                Menu {
                    Button("All folders", systemImage: "square.stack") { folder = nil }
                    ForEach(folders) { item in
                        Button(item.name, systemImage: "folder") { folder = item.id }
                    }
                        } label: {
                    filterLabel(currentFolder?.name ?? "All folders", symbol: "folder")
                }
                Menu {
                    Button("All modes", systemImage: "square.grid.2x2") { mode = nil }
                    ForEach(StudyMode.allCases) { option in Button(option.title, systemImage: option.symbol) { mode = option } }
                } label: {
                    filterLabel(mode?.title ?? "All modes", symbol: "line.3.horizontal.decrease")
                }
            }
        }
    }

    private func filterLabel(_ title: String, symbol: String) -> some View {
        Label {
            Text(title).lineLimit(1).minimumScaleFactor(0.7)
        } icon: {
            Image(systemName: symbol).accessibilityHidden(true)
        }
        .font(.subheadline.weight(.semibold))
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.horizontal, 5)
        .background { StudySurface(radius: 14) }
    }

    private var libraryShortcuts: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Organize").font(.headline).accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { libraryFileActions }
                VStack(spacing: 8) { libraryFileActions }
            }
            NavigationLink { LibrarySourcesScreen(entries: allEntries) } label: {
                StudyRow(title: "Sources", detail: "Material and credits", icon: "doc.text")
            }
            .buttonStyle(StudyButtonStyle())
        }
    }

    @ViewBuilder private var libraryFileActions: some View {
        Button("Import file", systemImage: "square.and.arrow.down") { importing = true }
            .buttonStyle(StudyButtonStyle(compact: true))
            .accessibilityIdentifier("library.import")
        Button("New folder", systemImage: "folder.badge.plus") { openFolderEditor(nil) }
            .buttonStyle(StudyButtonStyle(compact: true))
            .accessibilityIdentifier("library.newFolder")
    }

    private var libraryMenu: some View {
        Menu("Library actions", systemImage: "ellipsis.circle") {
            Button("Turn a set into…", systemImage: "square.on.square") { conversion = ConversionRoute(source: nil) }
                .disabled(allEntries.isEmpty)
                .accessibilityIdentifier("library.conversion")
            if !showsOrganizationShortcuts {
                Button("Import file", systemImage: "square.and.arrow.down") { importing = true }
                Button("New folder", systemImage: "folder.badge.plus") { openFolderEditor(nil) }
            }
            if let currentFolder {
                Button("Rename folder", systemImage: "pencil") { openFolderEditor(currentFolder) }
                Button("Remove folder", systemImage: "folder.badge.minus", role: .destructive) {
                    removingFolder = currentFolder
                }
            }
            Section("Files") {
                Button("Export backup", systemImage: "externaldrive.badge.plus", action: exportBackup)
                Button("Export decks to Anki", systemImage: "square.and.arrow.up") { exportAnki(allEntries) }
                    .disabled(!allEntries.contains { $0.mode == .cards })
            }
        }
        .disabled(busy)
        .accessibilityIdentifier("library.management.actions")
    }

    private var folderShelf: some View {
        VStack(alignment: .leading, spacing: 10) {
            StudyHeading(title: "Folders", icon: "folder", font: .headline)
            ForEach(folders) { item in
                Button {
                    folder = item.id
                } label: {
                    let count = allEntries.filter { $0.folder == item.id }.count
                    StudyRow(title: item.name, detail: "\(count) \(count == 1 ? "set" : "sets")", icon: "folder")
                }
                .buttonStyle(StudyButtonStyle())
                .contextMenu {
                    Button("Rename", systemImage: "pencil") { openFolderEditor(item) }
                    Button("Remove folder", systemImage: "folder.badge.minus", role: .destructive) { removingFolder = item }
                }
            }
        }
    }

    private var entryShelf: some View {
        VStack(alignment: .leading, spacing: 10) {
            StudyHeading(title: currentFolder?.name ?? "Saved sets", icon: "square.stack", font: .headline)
            if visibleEntries.isEmpty {
                StudyEmptyState(title: "No sets here", icon: "square.stack",
                                detail: search.isEmpty ? "Import a file or move sets into this folder." : "Try a different search.")
                if search.trimmed.isEmpty && !showsOrganizationShortcuts {
                    Button("Import file", systemImage: "square.and.arrow.down") { importing = true }
                        .buttonStyle(StudyButtonStyle())
                }
            } else {
                if selecting {
                    let allSelected = visibleEntries.allSatisfy { selected.contains($0.id) }
                    Button(allSelected ? "Clear shown selection" : "Select all shown") {
                        if allSelected { selected.subtract(visibleEntries.map(\.id)) }
                        else { selected.formUnion(visibleEntries.map(\.id)) }
                    }
                    .font(.subheadline.weight(.semibold))
                }
                ForEach(visibleEntries) { item in entryRow(item) }
            }
        }
    }

    private func entryRow(_ item: LibraryEntry) -> some View {
        let checked = selected.contains(item.id)
        return Button {
            if selecting {
                if checked { selected.remove(item.id) }
                else { selected.insert(item.id) }
            } else { studying = item }
        } label: {
            HStack(spacing: 12) {
                if selecting {
                    Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(StudyTheme.menu.ink).accessibilityHidden(true)
                }
                StudyRow(title: item.title, detail: item.subtitle, icon: item.mode.symbol)
            }
        }
        .buttonStyle(StudyButtonStyle(selected: checked))
        .accessibilityAddTraits(checked ? .isSelected : [])
        .contextMenu {
            Button("Edit set", systemImage: "pencil") { editing = item }
            Button("Move to folder", systemImage: "folder") { moving = EntryBatch(items: [item]) }
            Button("Source", systemImage: "doc.text") { source = item }
            Button("Turn into…", systemImage: "square.on.square") { conversion = ConversionRoute(source: item) }
            Button("Share set", systemImage: "square.and.arrow.up") { exportSet(item) }
            if item.mode == .cards {
                Button("Export to Anki", systemImage: "rectangle.on.rectangle") { exportAnki([item]) }
            }
            Button("Delete set", systemImage: "trash", role: .destructive) { removing = EntryBatch(items: [item]) }
        }
    }

    private var selectionActions: some View {
        StudyActionArea {
            HStack(spacing: 8) {
                Button("Move", systemImage: "folder") { moving = EntryBatch(items: chosenEntries) }
                    .buttonStyle(StudyButtonStyle(prominent: true))
                Menu {
                    Button("Export selected decks to Anki", systemImage: "square.and.arrow.up") { exportAnki(chosenEntries) }
                        .disabled(!chosenEntries.contains { $0.mode == .cards })
                    Button("Delete selected sets", systemImage: "trash", role: .destructive) { removing = EntryBatch(items: chosenEntries) }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "ellipsis.circle").accessibilityHidden(true)
                        Text("\(selected.count) selected").font(.caption.bold())
                    }
                    .padding(.horizontal, 10).frame(minHeight: 44)
                }
                .background { StudySurface(radius: 13) }
            }
            .disabled(selected.isEmpty)
        }
    }

    private func toggleSelection() {
        selected.removeAll()
        selecting.toggle()
    }

    private func openFolderEditor(_ item: StudyFolder?) {
        folderName = item?.name ?? ""
        folderForm = FolderForm(folder: item)
    }

    private func folderEditor(_ form: FolderForm) -> some View {
        NavigationStack {
            VStack(spacing: 0) {
                StudyPage(title: form.folder == nil ? "New folder" : "Rename folder", artwork: .folder, artPlacement: .active) {
                    TextField("Folder name", text: $folderName).recessedStudyField()
                }
                StudyActionArea {
                    Button("Save folder", systemImage: "checkmark") {
                        if let item = form.folder { item.name = folderName.trimmed }
                        else { context.insert(StudyFolder(name: folderName.trimmed)) }
                        if saveChanges() { folderForm = nil }
                    }
                    .buttonStyle(StudyButtonStyle(prominent: true))
                    .disabled(folderName.trimmed.isEmpty || duplicateFolder(form.folder))
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { folderForm = nil } } }
        }
        .studyTheme(.menu)
    }

    private func duplicateFolder(_ existing: StudyFolder?) -> Bool {
        folders.contains { $0.id != existing?.id && $0.name.caseInsensitiveCompare(folderName.trimmed) == .orderedSame }
    }

    private func movePicker(_ batch: EntryBatch) -> some View {
        NavigationStack {
            StudyPage(title: "Move sets", artwork: .folder, artPlacement: .active) {
                Button("All folders", systemImage: "square.stack") { move(batch, to: nil) }
                    .buttonStyle(StudyButtonStyle())
                ForEach(folders) { item in
                    Button(item.name, systemImage: "folder") { move(batch, to: item.id) }
                        .buttonStyle(StudyButtonStyle())
                }
                if folders.isEmpty { Text("Create a folder from Library actions first.").foregroundStyle(StudyPalette.secondaryInk) }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { moving = nil } } }
        }
        .studyTheme(.menu)
    }

    private func move(_ batch: EntryBatch, to folder: UUID?) {
        batch.items.forEach { $0.move(to: folder) }
        if saveChanges() {
            moving = nil
            selecting = false
            selected.removeAll()
            message = "Moved \(batch.items.count) \(batch.items.count == 1 ? "set" : "sets")."
        }
    }

    private func deleteSelected() {
        guard let removing else { return }
        let audioIDs = removing.items.compactMap { item -> UUID? in
            if case .material(let record) = item, let material = record.material, material.material.mode == .audio {
                return material.id
            }
            return nil
        }
        let sourceIDs = removing.items.compactMap(\.ownerID)
        removing.items.forEach { $0.delete(in: context) }
        if saveChanges() {
            audioIDs.forEach(RecordedLecture.remove)
            sourceIDs.forEach(StudySourceFiles.remove)
            message = "Deleted \(removing.items.count) \(removing.items.count == 1 ? "set" : "sets")."
            selected.subtract(removing.items.map(\.id))
            self.removing = nil
        }
    }

    private func deleteFolder() {
        guard let item = removingFolder else { return }
        allEntries.filter { $0.folder == item.id }.forEach { $0.move(to: nil) }
        context.delete(item)
        if saveChanges() {
            if folder == item.id { folder = nil }
            self.removingFolder = nil
            message = "Folder removed."
        }
    }

    private func saveChanges() -> Bool {
        do {
            try context.save()
            return true
        } catch {
            context.rollback()
            failure = "Couldn’t save the library change."
            return false
        }
    }

    private func openFile(_ response: Result<URL, Error>) {
        guard let url = try? response.get() else { return }
        busy = true
        Task {
            defer { busy = false }
            do { preview = try await Task.detached(priority: .userInitiated) { try LibraryImport.read(url) }.value }
            catch { failure = error.localizedDescription }
        }
    }

    private func importPreview(_ item: LibraryImport) -> some View {
        NavigationStack {
            VStack(spacing: 0) {
                StudyPage(title: item.title, artwork: .library, artPlacement: .active) {
                    StudyHeading(title: item.name, icon: item.icon)
                    Text(item.summary).font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                    if case .anki(let package) = item.content {
                        ForEach(package.decks, id: \.set.id) { deck in
                            StudyRow(title: deck.set.title, detail: "\(deck.set.material.count) cards", icon: "rectangle.on.rectangle")
                                .studyPanel(depth: .recessed)
                        }
                    }
                }
                StudyActionArea {
                    Button(item.action, systemImage: "square.and.arrow.down") { install(item) }
                        .disabled(busy)
                        .buttonStyle(StudyButtonStyle(prominent: true))
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { preview = nil } } }
        }
        .studyTheme(.menu)
    }

    private func install(_ item: LibraryImport) {
        if case .backup(let library, let attachments) = item.content {
            restoreBackup(library, attachments: attachments)
            return
        }
        do {
            let count: Int
            switch item.content {
            case .backup: return
            case .shared(let set):
                try set.install(in: context, filename: item.name, folder: folder)
                count = 1
            case .anki(let package):
                var known = Dictionary(folders.map { ($0.name.lowercased(), $0.id) }, uniquingKeysWith: { first, _ in first })
                for deck in package.decks {
                    let record = try SavedMaterial(deck.set)
                    if let name = deck.folder {
                        if known[name.lowercased()] == nil {
                            let new = StudyFolder(name: name)
                            context.insert(new)
                            known[name.lowercased()] = new.id
                        }
                        record.folderID = known[name.lowercased()]
                    } else { record.folderID = folder }
                    context.insert(record)
                }
                try context.save()
                history.update { $0.reviews.merge(package.reviews) { existing, _ in existing } }
                count = package.decks.count
            }
            preview = nil
            mode = nil
            search = ""
            message = count == 0 ? "Backup progress merged. No new sets." : "Imported \(count) \(count == 1 ? "set" : "sets")."
        } catch {
            context.rollback()
            preview = nil
            failure = error.localizedDescription
        }
    }

    private func restoreBackup(_ backup: LibraryBackup, attachments: [String: Data]) {
        guard !busy else { return }
        do {
            let count = try backup.merge(into: context, history: history)
            let merged = count == 0 ? "Backup progress merged." : "Restored \(count) \(count == 1 ? "set" : "sets")."
            preview = nil
            mode = nil
            search = ""
            message = merged
            busy = true
            Task {
                defer { busy = false }
                do {
                    try await Task.detached(priority: .userInitiated) {
                        try LibraryExport.restoreAttachments(attachments, from: backup)
                    }.value
                    if let data = attachments[BackupStudyPreferences.path], data.count <= 128 << 10,
                       let preferences = try? JSONDecoder().decode(BackupStudyPreferences.self, from: data) {
                        preferences.restoreMissing(in: .standard, knownExams: Set(ExamCatalog.all.map(\.id)))
                    }
                } catch {
                    failure = "Sets and progress were restored. Some attachments couldn’t be saved. Try the same backup again to recover the remaining files."
                }
            }
        } catch {
            context.rollback()
            failure = error.localizedDescription
        }
    }

    private func exportBackup() {
        do {
            let backup = try LibraryBackup.capture(in: context, activity: history.snapshot)
            let preferences = BackupStudyPreferences(defaults: .standard)
            createExport("Stethoscore backup") { try LibraryExport.backup(backup, preferences: preferences) }
        } catch { failure = error.localizedDescription }
    }

    private func exportSet(_ item: LibraryEntry) {
        let shared = item.shared
        createExport(item.title) { try LibraryExport.json(shared, name: item.title, extension: "stethoscore") }
    }

    private func exportAnki(_ entries: [LibraryEntry]) {
        let names = Dictionary(folders.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let decks = entries.compactMap { item -> AnkiPackage.Deck? in
            guard case .material(let record) = item, let set = record.material, set.material.mode == .cards else { return nil }
            return .init(set: set, folder: item.folder.flatMap { names[$0] })
        }
        let reviews = history.snapshot.reviews
        createExport("Anki decks") { try AnkiPackage.export(decks, reviews: reviews) }
    }

    private func createExport(_ name: String, build: @escaping () throws -> URL) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let url = try await Task.detached(priority: .userInitiated, operation: build).value
                exported = LibraryExport(name: name, url: url)
            } catch { failure = error.localizedDescription }
        }
    }

    private func exportSheet(_ item: LibraryExport) -> some View {
        NavigationStack {
            StudyPage(title: "Export", artwork: .backup, artPlacement: .active) {
                StudyHeading(title: item.name, icon: "square.and.arrow.up")
                ShareLink(item: item.url, preview: SharePreview(item.name)) {
                    Label("Share or save file", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(StudyButtonStyle(prominent: true))
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { exported = nil } } }
        }
        .studyTheme(.menu)
    }
}

private struct FolderForm: Identifiable { let id = UUID(); let folder: StudyFolder? }
private struct EntryBatch: Identifiable {
    let id = UUID()
    let items: [LibraryEntry]
    var deleteTitle: String { items.count == 1 ? "Delete \(items[0].title)?" : "Delete \(items.count) sets?" }
}

enum LibraryEntry: Identifiable {
    enum ID: Hashable { case question(PersistentIdentifier), material(PersistentIdentifier) }
    case question(QuestionSet), material(SavedMaterial)

    var id: ID {
        switch self {
        case .question(let record): .question(record.persistentModelID)
        case .material(let record): .material(record.persistentModelID)
        }
    }
    var mode: StudyMode {
        switch self {
        case .question: .questions
        case .material(let record): record.material?.material.mode ?? .cards
        }
    }
    var title: String {
        switch self {
        case .question(let record): record.title
        case .material(let record): record.material?.title ?? "Study set"
        }
    }
    var subject: String {
        switch self {
        case .question(let record): record.subject ?? ""
        case .material(let record): record.material?.subject ?? ""
        }
    }
    var notes: String? {
        switch self {
        case .question(let record): record.lectureNotes
        case .material(let record): record.material?.lectureNotes
        }
    }
    var sourceText: String? {
        if let notes, !notes.trimmed.isEmpty { return notes }
        if case .material(let record) = self, case .audio(let lines) = record.material?.material {
            return lines.joined(separator: "\n\n")
        }
        return nil
    }
    var ownerID: UUID? {
        switch self {
        case .question(let set): set.libraryID
        case .material(let set): set.material?.id
        }
    }
    var documents: [StudySourceDocument] {
        ownerID.map { StudySourceFiles.available($0) } ?? []
    }
    var source: String? {
        if case .material(let record) = self { return record.material?.source }
        return nil
    }
    var created: Date {
        switch self {
        case .question(let record): record.created
        case .material(let record): record.created
        }
    }
    var folder: UUID? {
        switch self {
        case .question(let record): record.folderID
        case .material(let record): record.folderID
        }
    }
    var subtitle: String {
        let count: Int
        switch self {
        case .question(let record): count = record.questions.count
        case .material(let record): count = record.material?.material.count ?? 0
        }
        return "\(mode.title) · \(count) \(mode.item)\(count == 1 ? "" : "s")"
    }
    var shared: SharedSet {
        switch self {
        case .question(let record):
            SharedSet(mode: .questions, title: record.title, subject: subject, questions: record.questions)
        case .material(let record):
            SharedSet(mode: mode, title: title, subject: subject, material: record.material?.material)
        }
    }

    func move(to folder: UUID?) {
        switch self {
        case .question(let record): record.folderID = folder
        case .material(let record): record.folderID = folder
        }
    }
    func delete(in context: ModelContext) {
        switch self {
        case .question(let record): context.delete(record)
        case .material(let record): context.delete(record)
        }
    }

    @ViewBuilder var studyScreen: some View {
        switch self {
        case .question(let record):
            Quiz(title: record.title, questions: record.questions, subject: record.subject ?? record.title,
                 resumable: true, lecture: record.lectureNotes)
                .studyMode(.questions)
        case .material(let record):
            if let set = record.material { MaterialScreen(set: set).studyMode(set.material.mode) }
        }
    }
}

private struct LibraryImport: Identifiable {
    enum Content { case backup(LibraryBackup, [String: Data]), shared(SharedSet), anki(AnkiPackage.Incoming) }
    let id = UUID()
    let name: String
    let content: Content

    var title: String { if case .backup = content { "Restore backup" } else { "Import" } }
    var action: String { if case .backup = content { "Restore backup" } else { "Import sets" } }
    var icon: String { if case .backup = content { "externaldrive" } else { "square.and.arrow.down" } }
    var summary: String {
        switch content {
        case .backup(let backup, let files):
            let documents = files.keys.filter { path in
                StudySourceFiles.archiveOwner(path).map { $0.1 != StudySourceFiles.manifest } ?? false
            }.count
            let recordings = files.keys.filter { $0.hasPrefix("audio/") && $0.hasSuffix("-audio.json") }.count
            var included = ["\(backup.setCount) sets", "study progress"]
            if documents > 0 { included.append("\(documents) source " + (documents == 1 ? "file" : "files")) }
            if recordings > 0 { included.append("\(recordings) " + (recordings == 1 ? "recording" : "recordings")) }
            return ListFormatter.localizedString(byJoining: included) + ". Existing sets and progress stay in your library."
        case .shared(let set):
            return "\(set.title) · \(set.count) \(set.mode.item)\(set.count == 1 ? "" : "s")."
        case .anki(let incoming):
            return "\(incoming.cardCount) cards in \(incoming.decks.count) decks."
                + (incoming.skipped > 0 ? " \(incoming.skipped) items couldn’t be imported." : "")
                + (incoming.picturesOmitted > 0 ? " \(incoming.picturesOmitted) images were omitted." : "")
        }
    }

    static func read(_ url: URL) throws -> Self {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let filename = url.lastPathComponent
        let ext = url.pathExtension.lowercased()
        if ["apkg", "colpkg", "anki2", "anki21"].contains(ext) {
            return .init(name: filename, content: .anki(try AnkiPackage.read(url)))
        }
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true, (values.fileSize ?? 0) <= 256 << 20 else { throw LibraryFileError.invalidFile }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        if data.starts(with: [0x50, 0x4b, 0x03, 0x04]) {
            let entries = Zip.entries(in: data) { name in
                name == "stethoscore-library.json" || LibraryExport.isAttachment(name)
            }
            if let library = entries["stethoscore-library.json"] {
                let backup = try JSONDecoder().decode(LibraryBackup.self, from: library).validated()
                return .init(name: filename, content: .backup(backup, entries.filter { LibraryExport.isAttachment($0.key) }))
            }
            let (library, attachments) = try OriginalBackup.read(data)
            return .init(name: filename, content: .backup(library, attachments))
        }
        if let backup = try? JSONDecoder().decode(LibraryBackup.self, from: data) {
            return .init(name: filename, content: .backup(try backup.validated(), [:]))
        }
        guard let set = SharedSet.decode(data), set.count > 0, !set.title.trimmed.isEmpty else { throw LibraryFileError.invalidFile }
        return .init(name: filename, content: .shared(set))
    }
}

private struct LibraryExport: Identifiable {
    let id = UUID()
    let name: String
    let url: URL

    static func isAttachment(_ name: String) -> Bool {
        if name == "practice/voice-history.json" || name == BackupStudyPreferences.path || StudySourceFiles.archiveOwner(name) != nil { return true }
        let parts = name.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[1].hasPrefix(".") else { return false }
        let filename = String(parts[1])
        switch parts[0] {
        case "audio":
            return filename.count <= 78 && UUID(uuidString: String(filename.prefix(36))) != nil
                && filename.dropFirst(36).range(of: #"^(?:-[a-z]+\.json|\.[a-zA-Z0-9]{1,12})$"#,
                                               options: .regularExpression) != nil
        case "exam":
            return filename == "checkpoint.json" ||
                (filename.hasSuffix(".json") && UUID(uuidString: String(filename.dropLast(5))) != nil)
        default: return false
        }
    }

    static func backup(_ archive: LibraryBackup, preferences: BackupStudyPreferences) throws -> URL {
        let library = try json(archive, name: "Stethoscore backup")
        let folder = library.deletingLastPathComponent()
        let destination = folder.appendingPathComponent("Stethoscore backup.stethobackup")
        let identifiers = Set(archive.materials.map { $0.set.id })
        var files: [(name: String, file: URL)] = [("stethoscore-library.json", library)]
        for (prefix, directory) in [("audio", RecordedLecture.directory), ("exam", ExamSittingStore().directory)] {
            let candidates = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey])) ?? []
            for file in candidates {
                let name = prefix + "/" + file.lastPathComponent
                guard isAttachment(name), let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                      values.isRegularFile == true, (values.fileSize ?? 0) <= 64 << 20 else { continue }
                if prefix == "audio" {
                    guard let id = UUID(uuidString: String(file.lastPathComponent.prefix(36))), identifiers.contains(id) else { continue }
                }
                files.append((name, file))
            }
        }
        let owners = identifiers.union(archive.questions.map(\.id))
        for owner in owners.sorted(by: { $0.uuidString < $1.uuidString }) {
            let documents = StudySourceFiles.available(owner)
            guard !documents.isEmpty else { continue }
            let base = "sources/\(owner.uuidString)/"
            let folder = StudySourceFiles.ownerDirectory(owner)
            files.append((base + StudySourceFiles.manifest, folder.appendingPathComponent(StudySourceFiles.manifest)))
            for document in documents {
                files.append((base + document.id, StudySourceFiles.url(document, owner: owner)))
            }
        }
        if FileManager.default.fileExists(atPath: VoiceLocalFiles.history.path) {
            files.append(("practice/voice-history.json", VoiceLocalFiles.history))
        }
        do {
            let settings = folder.appendingPathComponent("preferences.json")
            try JSONEncoder().encode(preferences).write(to: settings, options: .atomic)
            files.append((BackupStudyPreferences.path, settings))
            var total = 0
            for file in files {
                guard let size = try file.file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                      size <= Zip.Limits.standard.entryBytes, size <= (240 << 20) - total else {
                    throw LibraryFileError.exportFailed
                }
                total += size
            }
            try MiniZip.write(files: files, to: destination)
            try FileManager.default.removeItem(at: library)
            try FileManager.default.removeItem(at: settings)
            return destination
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    static func restoreAttachments(_ attachments: [String: Data], from backup: LibraryBackup) throws {
        guard !attachments.isEmpty else { return }
        let identifiers = Set(backup.materials.map { $0.set.id })
        let owners = identifiers.union(backup.questions.map(\.id))
        for owner in owners {
            let base = "sources/\(owner.uuidString)/"
            guard let manifest = attachments[base + StudySourceFiles.manifest] else { continue }
            let documents: [(StudySourceDocument, Data)] = StudySourceFiles.documents(in: manifest).compactMap { document in
                attachments[base + document.id].map { (document, $0) }
            }
            try StudySourceFiles.put(documents, owner: owner)
        }
        let manager = FileManager.default
        let exams = ExamSittingStore()
        let checkpoint = attachments["exam/checkpoint.json"].flatMap {
            try? JSONDecoder().decode(ExamSitting.Checkpoint.self, from: $0)
        }
        if let checkpoint, try exams.load() == nil,
           let paper = attachments["exam/\(checkpoint.paperID.uuidString).json"].flatMap({
               try? JSONDecoder().decode(ExamPaper.self, from: $0)
           }), let sitting = ExamSitting.restore(paper: paper, checkpoint: checkpoint) {
            try exams.start(sitting)
        }
        if let voice = attachments["practice/voice-history.json"], voice.count <= 8 << 20,
           !manager.fileExists(atPath: VoiceLocalFiles.history.path) {
            try manager.createDirectory(at: VoiceLocalFiles.history.deletingLastPathComponent(), withIntermediateDirectories: true)
            try voice.write(to: VoiceLocalFiles.history, options: .withoutOverwriting)
        }
        for owner in identifiers {
            let prefix = "audio/\(owner.uuidString)"
            if RecordedLecture.load(owner) == nil,
               let index = attachments[prefix + "-audio.json"],
               let lecture = try? JSONDecoder().decode(RecordedLecture.self, from: index), lecture.valid,
               let audio = attachments[prefix + "." + lecture.extensionName], !audio.isEmpty {
                try manager.createDirectory(at: RecordedLecture.directory, withIntermediateDirectories: true)
                let target = lecture.audioURL(owner)
                if !manager.fileExists(atPath: target.path) {
                    try audio.write(to: target, options: .withoutOverwriting)
                }
                try index.write(to: RecordedLecture.metadataURL(owner), options: .atomic)
            }
            if RecordedLecture.corrections(for: owner) == nil,
               let index = attachments[prefix + "-text.json"], let lines = try? JSONDecoder().decode([String].self, from: index) {
                try RecordedLecture.correct(lines, for: owner)
            }
        }
    }

    static func json<T: Encodable>(_ value: T, name: String, extension fileExtension: String = "json") throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("stethoscore-export-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let filename = name.replacingOccurrences(of: "[^\\p{L}\\p{N} ._-]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".")))
        let url = folder.appendingPathComponent(filename.isEmpty ? "Stethoscore" : String(filename.prefix(80))).appendingPathExtension(fileExtension)
        do { try JSONEncoder().encode(value).write(to: url, options: .atomic) }
        catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        return url
    }
}

struct LibrarySourcesScreen: View {
    let entries: [LibraryEntry]
    @State private var search = ""
    @FocusState private var searching: Bool
    @State private var sources: [Source] = []

    private struct Source: Identifiable {
        let entry: LibraryEntry
        let names: [String]
        let notes: String
        var id: LibraryEntry.ID { entry.id }
        var title: String { names.first ?? entry.title }
        var detail: String {
            var parts = [entry.title == title ? entry.mode.title : entry.title]
            if names.count > 1 { parts.append("\(names.count) files") }
            if !notes.isEmpty { parts.append("Source notes") }
            return parts.joined(separator: " · ")
        }
    }

    private var matches: [Source] {
        let query = search.trimmed
        guard !query.isEmpty else { return sources }
        return sources.filter { source in
            ([source.entry.title, source.entry.subject, source.notes] + source.names)
                .contains { $0.localizedStandardContains(query) }
        }
    }

    var body: some View {
        StudyPage(title: "Sources", artwork: .sources) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                TextField("Search sources", text: $search).textFieldStyle(.plain).submitLabel(.search)
                    .focused($searching)
                    .onSubmit { searching = false }
                if !search.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { search = "" }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44)
                }
            }
            .recessedStudyField()
            if sources.isEmpty {
                StudyEmptyState(title: "No source material yet", icon: "doc.text",
                                detail: "Add material when you make a set or save notes from Edit set.")
            } else if matches.isEmpty {
                StudyEmptyState(title: "No matching sources", icon: "magnifyingglass",
                                detail: "Search by file name, subject, set title or source notes.")
            }
            ForEach(matches) { source in
                NavigationLink { SetSourceScreen(entry: source.entry).studyMode(source.entry.mode) } label: {
                    StudyRow(title: source.title, detail: source.detail, icon: "doc.text")
                }.buttonStyle(StudyButtonStyle())
                    .accessibilityIdentifier("sources.result")
            }
            NavigationLink { SourcesCreditsScreen() } label: {
                StudyRow(title: "Sources and licences", icon: "books.vertical")
            }.buttonStyle(StudyButtonStyle())
        }
        .scrollDismissesKeyboard(.interactively)
        .studyTheme(.menu)
        .task {
            sources = entries.compactMap { entry in
                let files = entry.documents.map(\.title)
                let names = files.isEmpty ? entry.source.map { [$0] } ?? [] : files
                let notes = entry.sourceText?.trimmed ?? ""
                guard !names.isEmpty || !notes.isEmpty else { return nil }
                return Source(entry: entry, names: names, notes: notes)
            }
        }
    }
}

extension SharedSet {
    @MainActor
    func install(in context: ModelContext, filename: String, folder: UUID? = nil,
                 notes: String? = nil, sourceOwner: UUID? = nil) throws {
        guard count > 0, !title.trimmed.isEmpty else { throw LibraryFileError.invalidSet }
        let owner = UUID()
        do {
            if let questions {
                let record = QuestionSet(title: title, questions: questions)
                record.subject = subject
                record.folderID = folder
                record.lectureNotes = notes
                if sourceOwner != nil { record.libraryID = owner }
                context.insert(record)
            } else if let material {
                let record = try SavedMaterial(.init(id: owner, title: title, subject: subject, material: material,
                                                     source: filename, lectureNotes: notes))
                record.folderID = folder
                context.insert(record)
            }
            if let sourceOwner { try StudySourceFiles.copy(from: sourceOwner, to: owner) }
            try context.save()
        } catch {
            context.rollback()
            if sourceOwner != nil { StudySourceFiles.remove(owner) }
            throw error
        }
    }
}

struct SetConversionScreen: View {
    let entries: [LibraryEntry]
    let initial: LibraryEntry?
    let saved: (String, StudyMode) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(StudyHistory.self) private var history
    @State private var source: LibraryEntry?
    @State private var draft: SharedSet?
    @State private var writing: StudyMode?
    @State private var error: String?
    @State private var completedConversion = false

    private var chosen: LibraryEntry? { source ?? initial }

    var body: some View {
        NavigationStack {
            StudyPage(title: "Turn into", artwork: .convertSet, artPlacement: .active) {
                if let chosen {
                    StudyHeading(title: chosen.title, icon: chosen.mode.symbol)
                    if let draft {
                        Text("\(draft.count) \(draft.mode.item)\(draft.count == 1 ? "" : "s") ready")
                            .studyPanel(depth: .recessed)
                            .accessibilityIdentifier("conversion.count")
                        if draft.omitted > 0 {
                            Text("Skipped \(draft.omitted) items that didn’t fit this format.")
                                .font(.subheadline)
                        }
                    } else {
                        Text("The new set goes in the same folder.")
                            .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                        ForEach(StudyMode.allCases.filter { $0 != chosen.mode }) { mode in
                            let canConvert = StudySetConversion.canRearrange(chosen.shared, target: mode)
                            Button { choose(mode, for: chosen) } label: {
                                StudyRow(title: mode.title, detail: canConvert ? "Use existing items when possible" : "Generate from study material",
                                         icon: mode.symbol)
                            }
                            .buttonStyle(StudyButtonStyle())
                            .accessibilityIdentifier("conversion.target.\(mode.rawValue)")
                        }
                        if initial == nil {
                            Button("Choose another set", systemImage: "arrow.uturn.backward") { source = nil }
                                .buttonStyle(StudyButtonStyle())
                        }
                    }
                } else {
                    StudyHeading(title: "Choose a set", icon: "square.on.square")
                    ForEach(entries) { item in
                        Button { source = item } label: {
                            StudyRow(title: item.title, detail: item.subtitle, icon: item.mode.symbol)
                        }
                        .buttonStyle(StudyButtonStyle())
                        .accessibilityIdentifier("conversion.source")
                    }
                }
                if let error { Text(error).studyPanel(depth: .recessed) }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let draft, let chosen {
                    StudyActionArea {
                        VStack(spacing: 8) {
                            Button("Save \(draft.mode.title) set", systemImage: "checkmark") { save(draft, from: chosen) }
                                .buttonStyle(StudyButtonStyle(prominent: true))
                                .accessibilityIdentifier("conversion.save")
                            Button("Change mode", systemImage: "arrow.uturn.backward") { self.draft = nil }
                                .buttonStyle(StudyButtonStyle())
                        }
                    }
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $writing, onDismiss: { if completedConversion { dismiss() } }) { target in
                if let chosen {
                    let set = chosen.shared
                    NewStudySet(initial: target, prefill: (StudySetConversion.title(for: set, target: target),
                        chosen.subject, StudySetConversion.material(from: set, notes: chosen.notes)),
                        conversion: SetConversionParent(folder: chosen.folder, sourceOwner: chosen.ownerID),
                        manualQuestions: {}, saved: { mode, _ in
                            completedConversion = true
                            saved("Created a \(mode.title.lowercased()) set.", mode)
                        })
                }
            }
        }
        .studyTheme(.menu)
    }

    private func choose(_ target: StudyMode, for entry: LibraryEntry) {
        error = nil
        var set = entry.shared
        if case .cards(let cards) = set.material, target == .questions {
            set.material = .cards(cards.filter {
                history.verification(for: .card($0, source: entry.notes))?.grade != .flagged
            })
        }
        let choices = StudyExamSettings.selected()?.options ?? 4
        draft = StudySetConversion.rearrange(set, target: target, choiceCount: choices)
        if draft == nil { writing = target }
    }

    private func save(_ draft: SharedSet, from entry: LibraryEntry) {
        do {
            try draft.install(in: context, filename: entry.source ?? entry.title, folder: entry.folder,
                              notes: entry.notes, sourceOwner: entry.ownerID)
            saved("Created a \(draft.mode.title.lowercased()) set.", draft.mode)
            dismiss()
        } catch { self.error = "Couldn’t save the new set." }
    }
}
