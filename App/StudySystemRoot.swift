import ActivityKit
import CryptoKit
import SwiftData
import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

/// Keep the document permission alive from URL delivery until coordinated reading completes.
final class IncomingStudyFile: Sendable {
    let url: URL
    private let scoped: Bool

    init?(_ url: URL) {
        guard ReceivedStudySet.canOpen(url) else { return nil }
        self.url = url
        scoped = url.startAccessingSecurityScopedResource()
    }

    deinit { if scoped { url.stopAccessingSecurityScopedResource() } }

    fileprivate func read() throws -> ReceivedStudySet { try ReceivedStudySet.open(url) }
}

@MainActor
struct StudySystemRoot<Content: View>: View {
    @Binding var incomingFiles: [IncomingStudyFile]
    let openingFinished: Bool
    @ViewBuilder let content: Content
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Environment(StudyHistory.self) private var history
    @Query private var records: [SavedMaterial]
    @Query private var questions: [QuestionSet]
    @State private var queueScene = UUID()
    @State private var lock = StudyAppLock()
    @State private var reminders = StudyReminderCenter()
    @State private var receivedSets: [ReceivedStudySet] = []
    @State private var preview: ReceivedStudySet?
    @State private var importError: String?
    @AppStorage("onboardingComplete") private var onboardingComplete = false
    @AppStorage(StudyNotificationDelegate.routeKey) private var pendingRoute = ""
    @AppStorage("dailyGoal") private var goal = 30
    @AppStorage("examDate") private var examStamp = 0.0
    @AppStorage("showExamples") private var showExamples = true
    @AppStorage("focusDeadline") private var focusDeadline = 0.0
    @AppStorage("focusRemaining") private var paused = 0.0
    @AppStorage("focusBlock") private var block = 1
    @AppStorage("focusBreak") private var resting = false
    @AppStorage("focusMinutes") private var workMinutes = 25
    @AppStorage("breakMinutes") private var breakMinutes = 5

    private var needsOnboarding: Bool {
        !onboardingComplete && records.isEmpty && questions.isEmpty &&
            history.snapshot.events.isEmpty && history.snapshot.studyDays.isEmpty
    }

    private var needsShield: Bool { lock.enabled && (lock.locked || scenePhase != .active) }
    private var canRoute: Bool { !needsShield && !needsOnboarding && scenePhase == .active }
    private var exam: Date? { examStamp > 0 ? Date(timeIntervalSince1970: examStamp) : nil }
    private var deadline: Date? { focusDeadline > 0 ? Date(timeIntervalSince1970: focusDeadline) : nil }

    var body: some View {
        let widget = snapshot(at: .now)
        let phase = scenePhase
        let live = FocusPublication(isActive: phase == .active,
            state: StudyFocusAttributes.ContentState(block: block, isBreak: resting, deadline: deadline,
                                                    pausedSeconds: Int(max(0, paused).rounded(.up))))
        let nextReview = widget.due > 0 ? Date.distantPast : widget.upcoming.first?.date
        let reminder = StudyReminderPlan(preferences: reminders.preferences, nextReview: nextReview,
                                         exam: exam, focusDeadline: deadline, isBreak: resting)
        ZStack {
            if needsOnboarding {
                StudyOnboarding(openingFinished: openingFinished) {
                    withAnimation(.easeInOut(duration: reduceMotion ? 0.16 : 0.32)) {
                        onboardingComplete = true
                    }
                }
                .transition(.opacity)
                .zIndex(1)
            } else {
                content.transition(.opacity)
            }
        }
            .environment(lock)
            .environment(reminders)
            .accessibilityHidden(needsShield)
            .safeAreaInset(edge: .top, spacing: 0) {
                if canRoute, let received = receivedSets.first {
                    Button {
                        preview = received
                    } label: {
                        Label("Review received set", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(StudyButtonStyle(compact: true))
                    .accessibilityIdentifier("inbox.open")
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(StudyTheme.menu.canvas)
                    .studyTheme(.menu)
                }
            }
            .onOpenURL { url in
                if needsOnboarding, let route = StudySystemRoute(url: url) {
                    pendingRoute = route.rawValue
                } else if let file = IncomingStudyFile(url) {
                    receiveSet(file)
                }
            }
            .sheet(item: $preview) { item in
                ReceivedStudySetScreen(item: item, finish: { discard(item) })
            }
            .alert("Couldn’t open this set", isPresented: Binding(
                get: { canRoute && importError != nil },
                set: { if !$0 { importError = nil } }
            )) {
                Button("OK", role: .cancel) { importError = nil }
            } message: { Text(importError ?? "") }
            .task {
                for file in incomingFiles { receiveSet(file) }
                incomingFiles.removeAll()
                #if DEBUG && targetEnvironment(simulator)
                if let fixture = ProcessInfo.processInfo.environment["STUDY_TEST_SHARED_SET"] {
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("Received fixture.stethoscore")
                    do {
                        try Data(fixture.utf8).write(to: url, options: .atomic)
                        if let file = IncomingStudyFile(url) { receiveSet(file) }
                    } catch { importError = error.localizedDescription }
                }
                #endif
            }
            .background(alignment: .topLeading) {
                StudyPrivacyShield(visible: needsShield, interactive: phase == .active && lock.locked, lock: lock)
                    .frame(width: 1, height: 1).allowsHitTesting(false)
            }
            .onChange(of: phase, initial: true) { _, phase in
                GenerationQueue.shared.foreground(queueScene, active: phase == .active)
                if phase == .background { lock.protect() }
                if phase == .active { Task { await reminders.refresh(reminder) } }
            }
            .onDisappear { GenerationQueue.shared.foreground(queueScene, active: false) }
            .task(id: widget) {
                if StudyWidgetStore.publish(widget) { WidgetCenter.shared.reloadTimelines(ofKind: StudyWidgetStore.kind) }
            }
            .task(id: reminder) { await reminders.refresh(reminder) }
            .task(id: live) { await runFocusTimer(live) }
            .task(id: canRoute ? pendingRoute : "") {
                guard canRoute, let route = StudySystemRoute(rawValue: pendingRoute) else { return }
                pendingRoute = ""
                openURL(route.url)
            }
    }

    private func receiveSet(_ file: IncomingStudyFile) {
        Task {
            do {
                let item = try await Task.detached(priority: .userInitiated) { try file.read() }.value
                if !receivedSets.contains(where: { $0.fingerprint == item.fingerprint }) { receivedSets.append(item) }
            } catch { importError = error.localizedDescription }
        }
    }

    private func discard(_ item: ReceivedStudySet) {
        preview = nil
        receivedSets.removeAll { $0.id == item.id }
    }

    private func snapshot(at now: Date) -> StudyWidgetSnapshot {
        let calendar = Calendar.current
        let materials = records.compactMap(\.material) + (showExamples ? StudyExamples.materials : [])
        let end = calendar.date(byAdding: .day, value: 7, to: now) ?? now
        let due = history.due(in: materials, at: now).count
        var upcoming: [Date: Int] = [:]
        for item in history.cards(in: materials) {
            let review = history.snapshot.reviews[item.id]
            guard review?.suspended != true else { continue }
            let available = max(review?.due ?? .distantPast, review?.buriedUntil ?? .distantPast)
            if available > now && available <= end,
               history.verification(for: .card(item.card, source: item.lecture))?.grade != .flagged {
                let slot = calendar.dateInterval(of: .minute, for: available)?.end ?? available
                upcoming[slot, default: 0] += 1
            }
        }
        let dates = Set(history.snapshot.events.map { calendar.startOfDay(for: $0.date) } +
                        history.snapshot.studyDays.map { calendar.startOfDay(for: $0) })
        let last = dates.max()
        var streak = 0
        var day = last
        while let current = day, dates.contains(current) {
            streak += 1
            day = calendar.date(byAdding: .day, value: -1, to: current)
        }
        let upcomingReviews = upcoming.keys.sorted().map { StudyWidgetSnapshot.ReviewTime(date: $0, count: upcoming[$0] ?? 0) }
        return StudyWidgetSnapshot(studyDate: calendar.startOfDay(for: now), completed: history.studiedToday(now: now),
                                   goal: max(1, goal), due: due, upcoming: upcomingReviews, exam: exam,
                                   streak: streak, mostRecentStudy: last)
    }

    private func runFocusTimer(_ publication: FocusPublication) async {
        if advanceExpiredFocus(at: .now) { return }
        await FocusActivityPublisher.update(publication)
        guard let end = publication.state.deadline else { return }
        do { try await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow))) }
        catch { return }
        if deadline == end { _ = advanceExpiredFocus(at: .now) }
    }

    @discardableResult
    private func advanceExpiredFocus(at now: Date) -> Bool {
        guard focusDeadline > 0 && focusDeadline <= now.timeIntervalSince1970 else { return false }
        var next = focusDeadline
        var nextBlock = block
        var nextResting = resting
        while next > 0 && next <= now.timeIntervalSince1970 {
            if nextResting {
                nextResting = false
                nextBlock += 1
                next += Double(max(1, workMinutes) * 60)
            } else if nextBlock < 4 {
                nextResting = true
                next += Double(max(1, breakMinutes) * 60)
            } else {
                next = 0
                nextBlock = 1
            }
        }
        block = nextBlock
        resting = nextResting
        focusDeadline = next
        return true
    }
}

private struct FocusPublication: Equatable {
    let isActive: Bool
    let state: StudyFocusAttributes.ContentState
}

@MainActor
private enum FocusActivityPublisher {
    static func update(_ publication: FocusPublication) async {
        guard !Task.isCancelled else { return }
        let state = publication.state
        let current = Activity<StudyFocusAttributes>.activities
        guard state.deadline != nil || state.pausedSeconds > 0 else {
            for activity in current { await activity.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let content = ActivityContent(state: state, staleDate: state.deadline)
        if let activity = current.first {
            await activity.update(content)
            for extra in current.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
        } else if publication.isActive && ActivityAuthorizationInfo().areActivitiesEnabled {
            _ = try? Activity.request(attributes: StudyFocusAttributes(), content: content, pushType: nil)
        }
    }
}

@MainActor
final class StudyNotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let routeKey = "stethoscore.reminder.pendingRoute"

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        SupportDiagnostics.shared.activate()
        return true
    }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        guard identifier == GenerationQueue.sessionID else { completionHandler(); return }
        GenerationQueue.shared.backgroundCompletion = completionHandler
        GenerationQueue.shared.reconnectTransfers()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier,
           let raw = response.notification.request.content.userInfo["studyRoute"] as? String,
           StudySystemRoute(rawValue: raw) != nil {
            await MainActor.run { UserDefaults.standard.set(raw, forKey: Self.routeKey) }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

struct StudyReminderSettings: View {
    @Environment(StudyReminderCenter.self) private var reminders
    @Environment(\.openURL) private var openURL
    @State private var editingReminders = false

    var body: some View {
        StudyPage(title: "Reminders", artwork: .reminders, artPlacement: .active) {
            VStack(alignment: .leading, spacing: 14) {
                StudyHeading(title: "Reminders", icon: "bell", font: .headline)
                ForEach(StudyReminderKind.allCases) { category in
                    Toggle(category.label, isOn: Binding(get: { reminders.preferences.enabled.contains(category) }, set: { enabled in
                        editingReminders = true
                        Task {
                            await reminders.set(category, enabled: enabled)
                            editingReminders = false
                        }
                    })).disabled(editingReminders)
                }
                DatePicker("Reminder time", selection: Binding(get: { reminders.preferences.time }, set: { reminders.setTime($0) }),
                           displayedComponents: .hourAndMinute)
                if reminders.needsSettings {
                    Button("Allow in iOS Settings", systemImage: "arrow.up.right") {
                        if let settings = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(settings) }
                    }.buttonStyle(StudyButtonStyle(compact: true))
                }
                if let message = reminders.message { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }.studyPanel()

        }.task { await reminders.updateAuthorization() }
    }
}

struct StudyAppLockSettings: View {
    @Environment(StudyAppLock.self) private var lock

    var body: some View {
        StudyPage(title: "App Lock", artwork: .account, artPlacement: .active) {
            VStack(alignment: .leading, spacing: 12) {
                StudyHeading(title: "Unlock the app", icon: "lock.shield", font: .headline)
                Toggle("App Lock", isOn: Binding(get: { lock.enabled }, set: { enabled in
                    Task { await lock.setEnabled(enabled) }
                })).disabled(lock.authenticating).accessibilityIdentifier("appLock.enabled")
                Text(lock.message ?? "Use Face ID or your passcode to open your library.")
                    .font(.footnote).foregroundStyle(.secondary)
            }.studyPanel(depth: .recessed)
        }
    }
}

private struct StudyOnboarding: View {
    let openingFinished: Bool
    let finish: () -> Void
    @Environment(StudyReminderCenter.self) private var reminders
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("dailyGoal") private var goal = 30
    @AppStorage("examDate") private var examStamp = 0.0
    @AppStorage("showExamples") private var showExamples = true
    @AppStorage(StudyWalkthrough.pendingKey) private var walkthroughPending = false
    @State private var step = 0
    @State private var goingBack = false
    @AppStorage(StudyExamSettings.primaryKey) private var examID = ""
    @State private var selectedReminders: Set<StudyReminderKind> = []
    @State private var waiting = false

    private let steps = ["Sign in", "Study goal", "Reminders"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                StudyStepBar(titles: steps, current: step) { advance(to: $0) }
                StudyPage(title: "Get started") {
                    if step > 0 {
                        StudyMotionClip(.setup, step: step)
                            .frame(height: 138)
                            .frame(maxWidth: .infinity)
                    }

                    ZStack(alignment: .topLeading) {
                        Group {
                            switch step {
                            case 0: welcome
                            case 1: planning
                            default: options
                            }
                        }
                        .id(step)
                        .transition(StudyMotion.page(backwards: goingBack, reduceMotion: reduceMotion))
                    }
                    .clipped()
                }
                .scrollDismissesKeyboard(.interactively)
                StudyActionArea {
                    if step == 2 {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) { finishChoices }
                            VStack(spacing: 8) { finishChoices }
                        }
                    } else {
                        Button(step == 0 ? "Continue setup" : "Continue", systemImage: "chevron.right") { advance(to: step + 1) }
                            .buttonStyle(StudyButtonStyle(prominent: step > 0, compact: step == 0))
                            .accessibilityIdentifier("onboarding.continue")
                    }
                }
            }
            .background(StudyTheme.menu.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip setup", action: finish).disabled(waiting).accessibilityIdentifier("onboarding.skip")
                }
            }
        }
        .studyTheme(.menu)
    }

    @ViewBuilder private var finishChoices: some View {
        Button("Skip walkthrough") { complete(tour: false) }
            .buttonStyle(StudyButtonStyle(compact: true))
            .accessibilityIdentifier("onboarding.finish")
            .disabled(waiting)
        Button("Start walkthrough", systemImage: "play.rectangle") { complete(tour: true) }
            .buttonStyle(StudyButtonStyle(prominent: true))
            .accessibilityIdentifier("onboarding.walkthrough")
            .disabled(waiting)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    StudyWordmark()
                        .frame(width: 154, height: 36)
                    Text("Your study account")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier(openingFinished ? "onboarding.welcomeTitle" : "")
                    Text("Sign in to sync, or continue on this device.")
                        .font(.footnote)
                        .foregroundStyle(StudyPalette.secondaryInk)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                StudyStethoscope3DView(interactive: openingFinished)
                    .frame(width: 80, height: 80)
                    .launchArtDestination(.planner(0))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 2)

            StudyAuthStudio(embeddedInOnboarding: true) { _ in advance(to: 1) }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { StudySurface() }
        }
    }

    private var planning: some View {
        VStack(alignment: .leading, spacing: 18) {
            StudyHeading(title: "Set your pace", icon: "calendar")
            Picker("Exam", selection: $examID) {
                Text("General revision").tag("")
                ForEach(ExamCatalog.all) { exam in Text(exam.name).tag(exam.id) }
            }
            Stepper("Daily goal: \(goal) studied", value: $goal, in: 5...200, step: 5)
            Divider()
            DatePicker("Exam date", selection: Binding(get: { examStamp > 0 ? Date(timeIntervalSince1970: examStamp) : .now },
                set: { examStamp = $0.timeIntervalSince1970 }), displayedComponents: .date)
            if examStamp == 0 { Text("Optional. Leave this to plan without a date.").font(.footnote).foregroundStyle(.secondary) }
            else { Button("Clear exam date") { examStamp = 0 }.buttonStyle(StudyButtonStyle(compact: true)) }
        }.studyPanel()
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 14) {
            StudyHeading(title: "Make it yours", icon: "bell")
            ForEach([StudyReminderKind.question, .morning, .bedtime]) { kind in
                Toggle(kind.label, isOn: Binding(get: { selectedReminders.contains(kind) }, set: { enabled in
                    if enabled { selectedReminders.insert(kind) }
                    else { selectedReminders.remove(kind) }
                }))
            }
            if selectedReminders.contains(.question) {
                DatePicker("Reminder time", selection: Binding(get: { reminders.preferences.time }, set: { reminders.setTime($0) }),
                           displayedComponents: .hourAndMinute)
            }
            Toggle("Show example sets", isOn: $showExamples)
        }.studyPanel()
    }

    private func advance(to index: Int) {
        goingBack = index < step
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) { step = index }
    }

    private func complete(tour: Bool) {
        waiting = true
        Task {
            for kind in selectedReminders { await reminders.set(kind, enabled: true) }
            walkthroughPending = tour
            withAnimation(reduceMotion ? nil : StudyMotion.navigation) { finish() }
        }
    }
}

private struct ReceivedStudySet: Identifiable {
    let id = UUID()
    let filename: String
    let fingerprint: Data
    let set: SharedSet

    static func canOpen(_ url: URL) -> Bool {
        url.isFileURL && url.pathExtension.lowercased() == "stethoscore"
    }

    static func open(_ url: URL) throws -> Self {
        guard canOpen(url) else { throw LibraryFileError.invalidFile }
        let limit = 256 << 20
        var result: Result<Data, Error>?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { file in
            result = Result {
                let values = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                guard values.isRegularFile == true, let bytes = values.fileSize, (1...limit).contains(bytes) else {
                    throw LibraryFileError.invalidSet
                }
                return try Data(contentsOf: file, options: .mappedIfSafe)
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw LibraryFileError.invalidSet }
        let data = try result.get()
        guard data.count <= limit, let set = SharedSet.decode(data), set.count > 0, !set.title.trimmed.isEmpty else {
            throw LibraryFileError.invalidSet
        }
        return Self(filename: url.lastPathComponent, fingerprint: Data(SHA256.hash(data: data)), set: set)
    }
}

private struct ReceivedStudySetScreen: View {
    let item: ReceivedStudySet
    let finish: () -> Void
    @Environment(\.modelContext) private var context
    @State private var error: String?

    var body: some View {
        NavigationStack {
            StudyPage(title: "Received set", artwork: .library, artPlacement: .active) {
                StudyHeading(title: item.set.title, icon: item.set.mode.symbol)
                LabeledContent("Mode", value: item.set.mode.title).studyPanel(depth: .recessed)
                LabeledContent("Items", value: String(item.set.count)).studyPanel(depth: .recessed)
                if !item.set.subject.trimmed.isEmpty {
                    LabeledContent("Subject", value: item.set.subject).studyPanel(depth: .recessed)
                }
                if item.set.omitted > 0 {
                    Text("Skipped \(item.set.omitted) unreadable items.").font(.subheadline)
                }
                if let error { Text(error).studyPanel(depth: .recessed) }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Discard", action: finish) } }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                StudyActionArea {
                    Button("Add to library", systemImage: "plus") {
                        do {
                            try item.set.install(in: context, filename: item.filename)
                            finish()
                        } catch { self.error = error.localizedDescription }
                    }
                    .buttonStyle(StudyButtonStyle(prominent: true))
                    .accessibilityIdentifier("inbox.add")
                }
            }
        }
        .studyTheme(.menu)
    }
}
