import SwiftUI

struct ReviewSettingsScreen: View {
    @AppStorage(CardSchedule.fsrsKey) private var fsrs = false
    @AppStorage(CardSchedule.newKey) private var newLimit = 0
    @AppStorage(CardSchedule.reviewKey) private var reviewLimit = 0

    var body: some View {
        StudyPage(title: "Card review", artwork: .cards, artPlacement: .active) {
            StudyFormGroup("Card scheduling") {
                HStack(spacing: 10) {
                    scheduler("Classic", usesFSRS: false)
                    scheduler("FSRS", usesFSRS: true)
                }
                Text(fsrs ? "Estimates how long you’ll remember each card using its rating history." :
                        "Schedules your next review from the previous interval and today’s rating.")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            }
            StudyFormGroup("Daily limits", detail: "Zero means unlimited. Learning cards return when due. Your study day starts at 4 AM.") {
                limitField("New cards per day", $newLimit)
                limitField("Reviews per day", $reviewLimit)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .studyMode(.cards)
    }

    private func scheduler(_ title: String, usesFSRS: Bool) -> some View {
        Button(title) { fsrs = usesFSRS }
            .buttonStyle(StudyButtonStyle(selected: fsrs == usesFSRS))
            .accessibilityAddTraits(fsrs == usesFSRS ? .isSelected : [])
    }

    private func limitField(_ title: String, _ amount: Binding<Int>) -> some View {
        LabeledContent(title) {
            TextField("0", text: Binding(get: { amount.wrappedValue == 0 ? "" : String(amount.wrappedValue) },
                                         set: { value in
                if value.isEmpty { amount.wrappedValue = 0 }
                else if let number = Int(value), number >= 0 { amount.wrappedValue = number }
            }))
            .keyboardType(.numberPad).multilineTextAlignment(.trailing)
            .recessedStudyField()
            .frame(width: 84).accessibilityLabel(title)
        }
    }
}

enum StudyAppearance: String, CaseIterable, Identifiable {
    static let key = "study.appearance"
    case system, light, dark

    var id: Self { self }
    var title: String { rawValue.capitalized }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

struct StudySettings: View {
    @State private var search = ""
    @State private var searching = false
    @AppStorage("showExamples") private var showExamples = true
    @AppStorage(StudyAppearance.key) private var appearance: StudyAppearance = .system
    let openGuide: (Bool) -> Void

    private enum Entry: String, Identifiable {
        case appearance, goals, cards, reminders, examples, account, privacy, lock, walkthrough, guide, support

        var id: Self { self }

        var info: (title: String, detail: String, icon: String, artwork: StudyIllustration?) {
            switch self {
            case .appearance: ("Appearance", "System, Light or Dark", "circle.lefthalf.filled", nil)
            case .goals: ("Focus & goals", "Daily target, exam date and focus timer", "timer", .focus)
            case .cards: ("Card review", "Scheduler and daily limits", "rectangle.stack", .cards)
            case .reminders: ("Reminders", "What to send and when", "bell.badge", .reminders)
            case .examples: ("Example sets", "Show practice material on the shelves", "books.vertical", .library)
            case .account: ("Account and sync", "Sign in, pair devices or delete your account", "person.crop.circle", .account)
            case .privacy: ("Privacy and AI", "AI sharing, privacy policy and terms", "hand.raised", .privacy)
            case .lock: ("App Lock", "Protect your study library", "lock.shield", nil)
            case .walkthrough: ("Live walkthrough", "Practise using the real controls", "hand.tap", .home)
            case .guide: ("Study guide", "Find instructions for a feature", "book.closed", .sources)
            case .support: ("Support", "Send feedback or report a problem", "bubble.left", .support)
            }
        }

        func matches(_ query: String) -> Bool {
            let text = "\(info.title) \(info.detail)"
            return query.split(whereSeparator: \.isWhitespace).allSatisfy {
                text.localizedStandardContains(String($0))
            }
        }
    }

    private static let groups: [(String, [Entry])] = [
        ("Study", [.goals, .cards, .reminders, .examples]),
        ("Personalize", [.appearance]),
        ("Account and privacy", [.account, .privacy, .lock]),
        ("Help", [.walkthrough, .guide, .support])
    ]

    var body: some View {
        StudyPage(title: "Settings", coachScreen: .settings) {
            let groups = Self.groups.map { title, entries in (title, entries.filter { $0.matches(search) }) }
            if groups.allSatisfy({ $0.1.isEmpty }) {
                StudyEmptyState(title: "No settings found", icon: "magnifyingglass", detail: "Try a different search.")
            } else {
                ForEach(groups, id: \.0) { title, entries in
                    if !entries.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                            ForEach(entries) { entry in row(entry) }
                        }
                        .padding(.bottom, 7)
                    }
                }
            }
        }
        .searchable(text: $search, isPresented: $searching, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search settings")
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .studyCoach(.settings)
        .studyTheme(.menu)
    }

    @ViewBuilder private func row(_ entry: Entry) -> some View {
        let info = entry.info
        let label = StudyRow(title: info.title,
                             detail: entry == .appearance ? appearance.title : info.detail,
                             icon: info.icon, artwork: info.artwork)
        if entry == .examples {
            Toggle(isOn: $showExamples) {
                HStack(spacing: 12) {
                    StudySymbol(name: info.icon, artwork: info.artwork)
                    Text(info.title).font(.headline)
                }
            }
            .studyPanel()
            .accessibilityIdentifier("settings.examples")
            .coachTarget("settings.examples", radius: StudyCornerRadius.button)
        } else {
            Group {
                if entry == .walkthrough || entry == .guide {
                    Button {
                        searching = false
                        search = ""
                        openGuide(entry == .walkthrough)
                    } label: { label }
                } else {
                    NavigationLink { destination(entry).studyTheme(.menu) } label: { label }
                }
            }
            .buttonStyle(StudyButtonStyle())
            .accessibilityIdentifier("settings.\(entry.rawValue)")
            .coachTarget("settings.\(entry.rawValue)")
        }
    }

    @ViewBuilder private func destination(_ entry: Entry) -> some View {
        switch entry {
        case .appearance: appearancePage
        case .goals: RevisionPlanScreen(presentsDone: false)
        case .cards: ReviewSettingsScreen()
        case .reminders: StudyReminderSettings()
        case .account: AccountScreen()
        case .privacy: StudyPrivacyScreen()
        case .lock: StudyAppLockSettings()
        case .support: SupportScreen()
        case .examples, .walkthrough, .guide: EmptyView()
        }
    }

    private var appearancePage: some View {
        StudyPage(title: "Appearance", artwork: .settings, artPlacement: .active) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(StudyAppearance.allCases) { option in
                    Button {
                        appearance = option
                    } label: {
                        HStack {
                            Text(option.title).font(.headline)
                            Spacer()
                            if appearance == option { Image(systemName: "checkmark").accessibilityHidden(true) }
                        }
                    }
                    .buttonStyle(StudyButtonStyle(selected: appearance == option))
                    .accessibilityAddTraits(appearance == option ? .isSelected : [])
                    .accessibilityIdentifier("appearance.\(option.rawValue)")
                }
            }.studyPanel(depth: .recessed)
        }
    }
}
