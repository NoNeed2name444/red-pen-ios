import BackgroundTasks
import Observation
import SwiftData
import SwiftUI

struct AccuracySet: Identifiable {
    let id = UUID()
    let title: String
    let mode: StudyMode
    let items: [AccuracyItem]
}

@Observable @MainActor
final class LibraryAccuracyScanner {
    static let taskIdentifier = "app.stethoscore.rebuild.library-accuracy"

    private let defaults: UserDefaults
    private static let enabledKey = "accuracy.library.automatic"
    private static let nextKey = "accuracy.library.next-check"
    private static let cursorKey = "accuracy.library.cursor"

    var isEnabled: Bool {
        didSet {
            guard oldValue != isEnabled else { return }
            defaults.set(isEnabled, forKey: Self.enabledKey)
            if isEnabled { scheduleBackgroundRefresh() }
            else {
                BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
                backgroundScheduled = false
                lastStatus = nil
            }
        }
    }
    private(set) var isWorking = false
    private(set) var manualCheckRunning = false
    private(set) var backgroundScheduled = false
    private(set) var lastStatus: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.bool(forKey: Self.enabledKey)
    }

    private var nextCheck: Date {
        get { Date(timeIntervalSince1970: defaults.double(forKey: Self.nextKey)) }
        set { defaults.set(newValue.timeIntervalSince1970, forKey: Self.nextKey) }
    }

    func beginManualCheck() -> Bool {
        guard !isWorking, !manualCheckRunning else { return false }
        manualCheckRunning = true
        return true
    }

    func endManualCheck() { manualCheckRunning = false }

    func runWhileActive(context: ModelContext, history: StudyHistory) async {
        scheduleBackgroundRefresh()
        while isEnabled && !Task.isCancelled {
            await checkIfDue(in: context, history: history)
            let delay = max(15, nextCheck.timeIntervalSinceNow)
            do { try await Task.sleep(for: .seconds(delay)) }
            catch { return }
        }
    }

    func refreshInBackground(container: ModelContainer, history: StudyHistory) async {
        guard isEnabled, StudyAIPrivacy.allowed else { return }
        // Keep the queue recoverable if iOS expires this task mid-request.
        scheduleBackgroundRefresh()
        await checkIfDue(in: ModelContext(container), history: history)
    }

    private func checkIfDue(in context: ModelContext, history: StudyHistory) async {
        let now = Date.now
        guard isEnabled, StudyAIPrivacy.allowed, !Task.isCancelled, !isWorking, !manualCheckRunning, now >= nextCheck else { return }
        defer { scheduleBackgroundRefresh() }
        isWorking = true
        defer { isWorking = false }
        nextCheck = now.addingTimeInterval(LibraryAccuracyPolicy.checkInterval)

        do {
            let questions = try context.fetch(FetchDescriptor<QuestionSet>()).flatMap { set in
                set.questions.map { AccuracyItem($0, source: set.lectureNotes) }
            }
            let other = try context.fetch(FetchDescriptor<SavedMaterial>()).compactMap(\.material).flatMap { set in
                AccuracyItem.material(set.material, source: set.lectureNotes)
            }
            var pending: [String: AccuracyItem] = [:]
            for item in questions + other where item.canCheckInBatch {
                let key = item.fingerprint
                if !key.isEmpty && LibraryAccuracyPolicy.shouldCheck(history.snapshot.verification?[key], at: now) {
                    pending[key] = item
                }
            }
            let keys = LibraryAccuracyPolicy.nextKeys(Array(pending.keys), after: defaults.string(forKey: Self.cursorKey))
            let items = keys.compactMap { pending[$0] }
            guard !items.isEmpty else {
                nextCheck = now.addingTimeInterval(LibraryAccuracyPolicy.idleInterval)
                lastStatus = "No saved items are due for a check."
                return
            }

            let reports = try await StudyAssistant.checkBatch(items, askForPermission: false)
            try Task.checkCancellation()
            guard isEnabled, StudyAIPrivacy.allowed else { return }
            history.record(Array(zip(items, reports)))
            defaults.set(keys.last, forKey: Self.cursorKey)
            let finished = reports.filter { $0.complete == true }.count
            lastStatus = "Last scan finished \(finished) of \(reports.count) checks."
        } catch {
            guard isEnabled, !Task.isCancelled else { return }
            nextCheck = now.addingTimeInterval(LibraryAccuracyPolicy.idleInterval)
            lastStatus = error.localizedDescription
        }
    }

    private func scheduleBackgroundRefresh() {
        guard isEnabled, StudyAIPrivacy.allowed else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
        // The date is a lower bound. iOS selects the actual launch time.
        request.earliestBeginDate = max(nextCheck, Date.now.addingTimeInterval(15 * 60))
        do {
            try BGTaskScheduler.shared.submit(request)
            backgroundScheduled = true
        } catch {
            backgroundScheduled = false
        }
    }
}

extension View {
    func automaticLibraryAccuracy() -> some View { modifier(AutomaticLibraryAccuracy()) }
}

private struct AutomaticLibraryAccuracy: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var context
    @Environment(StudyHistory.self) private var history
    @Environment(LibraryAccuracyScanner.self) private var scanner

    func body(content: Content) -> some View {
        let active = phase == .active && scanner.isEnabled
        content.task(id: active) {
            if active { await scanner.runWhileActive(context: context, history: history) }
        }
    }
}

struct LibraryAccuracyScreen: View {
    let sets: [AccuracySet]
    @Environment(StudyHistory.self) private var history
    @Environment(LibraryAccuracyScanner.self) private var scanner

    @State private var sharingError: String?

    var body: some View {
        StudyPage(title: "Library accuracy", artwork: .accuracy) {
            backgroundChecks
            if sets.isEmpty {
                StudyEmptyState(title: "No saved sets yet", icon: "checkmark.shield",
                                detail: "Create or import a set to check it here.")
            } else {
                Text("Open a saved set to review its reports or check it now.")
                    .foregroundStyle(StudyPalette.secondaryInk)
                ForEach(sets) { set in
                    NavigationLink {
                        SetAccuracyScreen(set: set)
                    } label: {
                        StudyRow(title: set.title, detail: "\(set.items.count) · \(set.mode.title)", icon: set.mode.symbol)
                    }
                    .buttonStyle(StudyButtonStyle())
                }
            }
        }
    }

    private var backgroundChecks: some View {
        VStack(alignment: .leading, spacing: 11) {
            Toggle("Automatic library checks", isOn: Binding(get: { scanner.isEnabled && StudyAIPrivacy.allowed }, set: { enabled in
                sharingError = nil
                if enabled {
                    Task {
                        do {
                            _ = try await StudyAssistant.authorizedEndpoint("v1/accuracy/batch")
                            scanner.isEnabled = true
                        } catch { sharingError = error.localizedDescription }
                    }
                } else { scanner.isEnabled = false }
            }))
                .font(.headline)
                .accessibilityIdentifier("scan.automatic")
            Text("Sends up to four saved items at a time, with any attached source text, to Claude Opus 5.5. Use material without identifying patient details.")
                .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            if let sharingError {
                Label(sharingError, systemImage: "info.circle").font(.footnote)
            }
            if scanner.isEnabled && StudyAIPrivacy.allowed {
                Label(scanner.backgroundScheduled ? "iOS schedules checks while the app is closed."
                      : "Checks are available while the app is open.", systemImage: "clock")
                    .font(.subheadline)
                if scanner.isWorking {
                    ProgressView("Checking saved items…").font(.subheadline)
                } else if let status = scanner.lastStatus {
                    Text(status).font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                }
            }
            let count = history.snapshot.verification?.values.filter { !LibraryAccuracyPolicy.shouldCheck($0, at: .now) && $0.report.complete == true }.count ?? 0
            Label("\(count) recent checks finished", systemImage: "checkmark.shield")
                .font(.subheadline.monospacedDigit())
        }.studyPanel(depth: .recessed)
    }
}

private struct SetAccuracyScreen: View {
    private struct Row: Identifiable {
        let id: String
        let item: AccuracyItem
    }

    let set: AccuracySet
    @Environment(StudyHistory.self) private var history
    @Environment(LibraryAccuracyScanner.self) private var scanner
    @State private var rows: [Row] = []
    @State private var omitted = 0
    @State private var request: UUID?
    @State private var scanned = 0
    @State private var target = 0
    @State private var status: String?
    @State private var completedThisVisit: Set<String> = []

    private var pending: [Row] {
        rows.filter { row in
            if completedThisVisit.contains(row.id) { return false }
            return LibraryAccuracyPolicy.shouldCheck(history.snapshot.verification?[row.id], at: .now)
        }
    }

    var body: some View {
        StudyPage(title: "Set accuracy", artwork: .accuracy, artPlacement: .active) {
            StudyHeading(title: set.title, icon: set.mode.symbol)
            let reports = rows.compactMap { row in history.verificationEntry(for: row.id)?.report }
            let completed = rows.filter {
                completedThisVisit.contains($0.id) || history.verificationEntry(for: $0.id)?.report.complete == true
            }.count
            let concerns = reports.filter { $0.grade == .flagged || ($0.risk ?? 0) >= 3 || !$0.issues.isEmpty }.count
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle").accessibilityHidden(true)
                    Text("\(completed) of \(rows.count) complete").accessibilityIdentifier("scan.summary")
                }.font(.headline)
                Label("\(concerns) with findings", systemImage: "exclamationmark.circle")
                    .foregroundStyle(StudyPalette.secondaryInk)
                ProgressView(value: Double(completed), total: Double(max(1, rows.count)))
                    .progressViewStyle(StudyProgressStyle()).accessibilityLabel("Set accuracy checks")
                if omitted > 0 { Text("\(omitted) too long or incomplete to scan in a group.").font(.footnote) }
            }.studyPanel(depth: .recessed)
            if request != nil {
                ProgressView(value: Double(scanned), total: Double(max(1, target))) {
                    Text("Checking \(scanned) of \(target)")
                }
                Button("Stop check", systemImage: "stop.circle") { stop() }.buttonStyle(StudyButtonStyle())
            } else if !pending.isEmpty {
                Text("This sends text and attached lecture excerpts from up to 12 items to Claude Opus 5.5. Use study material without identifying patient details.")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                let nextCount = min(12, pending.count)
                Button(nextCount == 1 ? "Check 1 item" : "Check \(nextCount) items", systemImage: "checkmark.shield") {
                    status = nil
                    scanned = 0
                    target = nextCount
                    request = UUID()
                }.buttonStyle(StudyButtonStyle(prominent: true)).accessibilityIdentifier("scan.start")
                    .disabled(scanner.isWorking || scanner.manualCheckRunning)
                if scanner.isWorking {
                    Text("An automatic check is running.").font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                }
            }
            if let status { Text(status).font(.subheadline).foregroundStyle(StudyPalette.secondaryInk) }
            if completed < rows.count, pending.isEmpty, request == nil {
                Text("Incomplete items can be checked here again after four hours, or individually now.")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(rows) { row in
                    if let report = history.verificationEntry(for: row.id)?.report {
                        let title = row.item.kind == .mcq ? row.item.stem : String(row.item.text.prefix { $0 != "\n" })
                        DisclosureGroup {
                            AccuracyReportView(report: report).padding(.top, 12)
                            if report.complete != true && request == nil {
                                AccuracyControl(item: row.item, label: "Retry this item").padding(.top, 8)
                            }
                        } label: {
                            Label(title, systemImage: report.displayGrade.symbol)
                                .accessibilityValue(report.displayTitle)
                        }.studyPanel()
                    }
                }
            }
        }
        .studyMode(set.mode)
        .task {
            var ids = Set<String>()
            let candidates = set.items.filter(\.canCheckInBatch)
            omitted = set.items.count - candidates.count
            rows = candidates.compactMap { item in
                let key = item.fingerprint
                return ids.insert(key).inserted ? Row(id: key, item: item) : nil
            }
            completedThisVisit = Set(rows.compactMap { history.verificationEntry(for: $0.id)?.report.complete == true ? $0.id : nil })
        }
        .task(id: request) {
            if let token = request { await run(token) }
        }
        .onDisappear { stop() }
    }

    private func stop() {
        guard request != nil else { return }
        request = nil
        status = "Check stopped. Completed reports are saved."
    }

    private func run(_ token: UUID) async {
        guard scanner.beginManualCheck() else {
            status = "Another check is running. Try again when it finishes."
            request = nil
            return
        }
        defer { scanner.endManualCheck() }
        let queue = Array(pending.prefix(target))
        var completed = 0
        do {
            let batchSize = LibraryAccuracyPolicy.batchSize
            for index in stride(from: 0, to: queue.count, by: batchSize) {
                let items = queue[index..<min(index + batchSize, queue.count)].map(\.item)
                let reports = try await StudyAssistant.checkBatch(items)
                try Task.checkCancellation()
                guard request == token else { return }
                history.record(Array(zip(items, reports)))
                for (item, report) in zip(items, reports) where report.complete == true {
                    completedThisVisit.insert(item.fingerprint)
                }
                scanned += reports.count
                completed += reports.filter { $0.complete == true }.count
                if reports.allSatisfy({ $0.risk == nil }) { break }
            }
            status = completed == target
                ? "Check complete. Reports are saved."
                : "\(completed) complete. Some items still need a check."
        } catch {
            guard request == token, !Task.isCancelled else { return }
            status = error.localizedDescription
        }
        if request == token { request = nil }
    }
}
