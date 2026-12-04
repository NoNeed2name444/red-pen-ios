import SwiftUI

enum StudyPalette {
    static let canvas = adaptive(light: 0xEEF1EF, dark: 0x232B2A)
    static let secondaryInk = adaptive(light: 0x485753, dark: 0xBCC9C6)

    static func blend(_ source: UInt32, _ target: UInt32, amount: Double) -> UInt32 {
        var value: UInt32 = 0
        for shift in [16, 8, 0] {
            let a = Double((source >> shift) & 255)
            let b = Double((target >> shift) & 255)
            value |= UInt32((a + (b - a) * amount).rounded()) << shift
        }
        return value
    }

    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }
}

struct StudyTheme {
    let ink: Color
    let rim: Color
    let wash: Color
    let canvas: Color
    let surface: Color

    init(ink: (UInt32, UInt32), rim: (UInt32, UInt32), wash: (UInt32, UInt32),
         canvas: (UInt32, UInt32)) {
        self.ink = StudyPalette.adaptive(light: ink.0, dark: ink.1)
        self.rim = StudyPalette.adaptive(light: rim.0, dark: rim.1)
        self.wash = StudyPalette.adaptive(light: wash.0, dark: wash.1)
        let lightGround = StudyPalette.blend(canvas.0, 0xEEF1EF, amount: 0.40)
        let darkGround = StudyPalette.blend(canvas.1, 0x232B2A, amount: 0.30)
        self.canvas = StudyPalette.adaptive(light: lightGround, dark: darkGround)
        self.surface = StudyPalette.adaptive(
            light: StudyPalette.blend(lightGround, 0xFFFFFF, amount: 0.43),
            dark: StudyPalette.blend(darkGround, wash.1, amount: 0.36)
        )
    }

    static let brand = StudyTheme(ink: (0x514568, 0xD0C3E0), rim: (0x827393, 0xAE9EC1),
                                  wash: (0xE1DBE9, 0x41394B), canvas: (0xE8ECEB, 0x252B2F))
    static let menu = StudyTheme(ink: (0x244C46, 0xB6DDD3), rim: (0x60847B, 0x87B0A6),
                                 wash: (0xD2E2DC, 0x304740), canvas: (0xE4ECE9, 0x222D2C))
}

extension StudyMode {
    var theme: StudyTheme {
        switch self {
        case .questions:
            StudyTheme(ink: (0x72475A, 0xE0BBCB), rim: (0x95697B, 0xC196A8),
                       wash: (0xE8D8DF, 0x4B3843), canvas: (0xEFE9EC, 0x302831))
        case .cards:
            StudyTheme(ink: (0x385970, 0xBED4E5), rim: (0x69889F, 0x8FAEC5),
                       wash: (0xD7E3ED, 0x374B60), canvas: (0xE8EDF2, 0x262F3A))
        case .cases:
            StudyTheme(ink: (0x754F37, 0xE4C5AA), rim: (0x9B7459, 0xC6A185),
                       wash: (0xEADDD0, 0x503B31), canvas: (0xEFE9E3, 0x312B28))
        case .osce:
            StudyTheme(ink: (0x485B3F, 0xCFDEC3), rim: (0x738865, 0xA0B593),
                       wash: (0xDDE5D7, 0x3D4B37), canvas: (0xE9EEE7, 0x29312A))
        case .audio:
            StudyTheme(ink: (0x5D4B71, 0xD7C8E4), rim: (0x857497, 0xAE9BC2),
                       wash: (0xE4DDEB, 0x473953), canvas: (0xEEEAF1, 0x2C2835))
        }
    }
}

private struct StudyThemeKey: EnvironmentKey {
    static let defaultValue = StudyTheme.brand
}

private struct StudyModeSwitchKey: EnvironmentKey {
    static let defaultValue: (@MainActor (StudyMode?) -> Void)? = nil
}

extension EnvironmentValues {
    var studyTheme: StudyTheme {
        get { self[StudyThemeKey.self] }
        set { self[StudyThemeKey.self] = newValue }
    }

    var switchStudyMode: (@MainActor (StudyMode?) -> Void)? {
        get { self[StudyModeSwitchKey.self] }
        set { self[StudyModeSwitchKey.self] = newValue }
    }
}

extension View {
    func studyTheme(_ theme: StudyTheme) -> some View {
        environment(\.studyTheme, theme).tint(theme.ink)
    }

    func studyMode(_ mode: StudyMode) -> some View {
        studyTheme(mode.theme)
    }

    func studyModeJump() -> some View { modifier(StudyModeJump()) }
}

private struct StudyModeJump: ViewModifier {
    @Environment(\.switchStudyMode) private var switchMode

    func body(content: Content) -> some View {
        content.toolbar {
            if let switchMode {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Modes", systemImage: "square.grid.2x2") {
                        Button("Home", systemImage: "house") { switchMode(nil) }
                            .accessibilityIdentifier("study.switchMode.home")
                        ForEach(StudyMode.allCases) { mode in
                            Button(mode.title, systemImage: mode.symbol) { switchMode(mode) }
                                .accessibilityIdentifier("study.switchMode.\(mode.rawValue)")
                        }
                    }
                    .accessibilityLabel("Switch mode")
                    .accessibilityIdentifier("study.switchMode")
                }
            }
        }
    }
}

enum StudyDepth { case raised, recessed }

enum StudyMotion {
    static let press = Animation.spring(response: 0.20, dampingFraction: 0.88)
    static let selection = Animation.spring(response: 0.31, dampingFraction: 0.87)
    static let navigation = Animation.timingCurve(0.24, 0, 0.20, 1, duration: 0.30)
    static let guideNavigation = Animation.timingCurve(0.22, 0.78, 0.27, 1.0, duration: 0.38)
    static let reveal = Animation.timingCurve(0.18, 0.68, 0.24, 1, duration: 0.44)

    static func page(backwards: Bool, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .identity }
        let offset: CGFloat = backwards ? -14 : 14
        return .asymmetric(insertion: .offset(x: offset).combined(with: .opacity),
                           removal: .offset(x: -0.5 * offset).combined(with: .opacity))
    }

    static func guidePage(backwards: Bool, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .identity }
        let direction: Double = backwards ? -1 : 1
        return .asymmetric(insertion: .modifier(
            active: GuidePageDepth(progress: 0, direction: direction),
            identity: GuidePageDepth(progress: 1, direction: direction)
        ), removal: .identity)
    }
}

private struct GuidePageDepth: AnimatableModifier {
    var progress: Double
    let direction: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let remaining = 1 - progress
        content
            .scaleEffect(1 - remaining * 0.035)
            .rotation3DEffect(.degrees(remaining * direction * 9), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
            .offset(x: remaining * direction * 20, y: remaining * 7)
            .opacity(1 - remaining * 0.36)
    }
}

struct StudyStepBar: View {
    let titles: [String]
    let current: Int
    var selectPrevious: ((Int) -> Void)? = nil
    @Environment(\.studyTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(titles.indices, id: \.self) { index in
                if index > 0 {
                    Capsule().fill(theme.rim.opacity(index <= current ? 1 : 0.30))
                        .frame(maxWidth: 40).frame(height: 2)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                Button {
                    if index < current { selectPrevious?(index) }
                } label: {
                    Text("\(index + 1)").font(.footnote.bold()).minimumScaleFactor(0.6)
                        .foregroundStyle(index <= current ? theme.ink : StudyPalette.secondaryInk)
                        .frame(width: 30, height: 30)
                        .background {
                            Circle().fill(index == current ? theme.wash : theme.surface)
                            Circle().strokeBorder(theme.rim.opacity(index <= current ? 1 : 0.45),
                                                  lineWidth: index == current ? 2 : 1)
                        }
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .allowsHitTesting(index < current && selectPrevious != nil)
                .accessibilityLabel("Step \(index + 1) of \(titles.count). \(titles[index])")
                .accessibilityValue(index == current ? "Current step" : index < current ? "Completed" : "Upcoming")
                .accessibilityAddTraits(index == current ? .isSelected : [])
                .accessibilityRemoveTraits(index < current && selectPrevious != nil ? [] : .isButton)
                .accessibilityIdentifier("creator.step.\(index + 1)")
            }
        }
        .animation(reduceMotion ? nil : StudyMotion.selection, value: current)
    }
}

struct StudyActionArea<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.studyTheme) private var theme

    var body: some View {
        content.padding(8)
            .frame(maxWidth: 636)
            .background { StudySurface(radius: StudyCornerRadius.island, fill: theme.surface, outline: theme.rim.opacity(0.43)) }
            .padding(.horizontal, 14).padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .background(theme.canvas.ignoresSafeArea(edges: .bottom))
    }
}

struct StudyChoiceLabel: View {
    let title: String
    let icon: String
    var detail: String? = nil

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.footnote.weight(.semibold)).accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
            if let detail {
                Text(detail).font(.caption2).lineLimit(1).minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

enum StudyIllustration: String, CaseIterable {
    case home
    case questions = "mcq", cards = "anki", cases, osce, audio = "narrate"
    case library, sources, progress, accuracy, lens, ward, reasoning, exam, focus
    case tutor, settings, account, reminders
    case importTray, generationSettings, draftReview, editSet, mockPaper, examResults, examBreak
    case ruleBook, questionTwins, syllabus, examTarget, pacing, customSession, symptomBlocks
    case calculator, clinicalScore, labValues, duel, diseaseScript
    case audioRecord, commute, explainBack, spokenPatient, support, privacy, devicePair
    case folder, backup, convertSet, imageOcclusion, cloze, cardQA, scanPreview, report
    // New studio 3D medical miniatures
    case anatomy3d, brain3d, capsule3d, clipboard3d, dna3d
    case heart3d, microscope3d, streakFlame3d, syringe3d, trophy3d

    init(mode: StudyMode) {
        switch mode {
        case .questions: self = .questions
        case .cards: self = .cards
        case .cases: self = .cases
        case .osce: self = .osce
        case .audio: self = .audio
        }
    }

    var assetName: String { "StudyArt-\(rawValue)" }

    static func feature(for symbol: String) -> Self? {
        switch symbol {
        case "checklist", "list.bullet.rectangle": .questions
        case "rectangle.on.rectangle", "rectangle.stack", "calendar.badge.clock": .cards
        case "person.text.rectangle": .cases
        case "list.clipboard": .osce
        case "person.wave.2": .spokenPatient
        case "waveform": .audio
        case "mic": .audioRecord
        case "headphones": .commute
        case "square.stack": .library
        case "folder", "folder.badge.plus": .folder
        case "archivebox", "externaldrive", "externaldrive.badge.plus": .backup
        case "doc", "doc.text", "doc.richtext", "books.vertical", "text.book.closed": .sources
        case "chart.bar", "chart.bar.xaxis", "gauge", "checkmark.seal": .progress
        case "checkmark.shield", "checkmark.shield.fill", "shield": .accuracy
        case "viewfinder", "text.viewfinder", "camera", "magnifyingglass": .lens
        case "cross.case", "stethoscope": .ward
        case "testtube.2": .labValues
        case "calculator", "function": .calculator
        case "arrow.left.arrow.right", "arrow.left.and.right": .reasoning
        case "graduationcap", "flag.checkered": .exam
        case "timer", "calendar", "clock": .focus
        case "bubble.left", "text.bubble", "checkmark.message": .tutor
        case "gearshape", "slider.horizontal.3": .settings
        case "person.crop.circle", "creditcard": .account
        case "lock.shield", "hand.raised": .privacy
        case "iphone.and.arrow.right.inward": .devicePair
        case "exclamationmark.bubble": .report
        case "bell", "bell.badge": .reminders
        case "heart", "heart.fill", "waveform.path.ecg": .heart3d
        case "brain", "brain.head.profile": .brain3d
        case "flame", "flame.fill": .streakFlame3d
        case "trophy", "trophy.fill": .trophy3d
        case "pills", "pills.fill", "capsule": .capsule3d
        case "syringe", "syringe.fill": .syringe3d
        case "lungs", "lungs.fill": .anatomy3d
        default: nil
        }
    }
}

struct StudyArtwork: View {
    enum Placement {
        case shortcut, compact, active, hero

        var side: CGFloat {
            switch self {
            case .shortcut: 30
            case .compact: 56
            case .active: 92
            case .hero: 128
            }
        }
    }

    let artwork: StudyIllustration
    var placement: Placement = .shortcut
    var size: CGFloat? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    private var animates: Bool {
        guard !reduceMotion, !CommandLine.arguments.contains("-AppleLanguages") else { return false }
        return placement == .hero || placement == .active
    }

    private var entryTilt: Double {
        switch artwork {
        case .heart3d, .brain3d, .anatomy3d, .dna3d, .microscope3d: -8
        case .folder, .sources, .library, .cards, .ruleBook, .editSet: 6
        default: -4
        }
    }

    var body: some View {
        let settled = !animates || arrived
        Image(artwork.assetName)
            .resizable().scaledToFit()
            .frame(width: size ?? placement.side, height: size ?? placement.side)
            .scaleEffect(settled ? 1 : 0.94, anchor: .bottom)
            .rotation3DEffect(.degrees(settled ? 0 : entryTilt), axis: (x: 0, y: 1, z: 0), anchor: .bottom)
            .offset(y: settled ? 0 : 6)
            .onAppear {
                guard animates && !arrived else { return }
                withAnimation(StudyMotion.reveal) { arrived = true }
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

struct StudyArtworkHeader<Content: View>: View {
    let artwork: StudyIllustration
    var placement: StudyArtwork.Placement = .active
    var motion: MiniatureSequence? = nil
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        layout {
            content.frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if motion == .launch {
                    // Unified 3D Stethoscope matching the opening animation and Sign-In screen
                    StudyStethoscope3DView(interactive: true)
                        .frame(width: placement.side + 8, height: placement.side + 8)
                        .launchArtDestination(.desk)
                } else if let motion {
                    StudyMotionClip(motion, playing: true)
                        .frame(width: placement.side, height: placement.side)
                } else {
                    StudyArtwork(artwork: artwork, placement: placement)
                }
            }
            .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StudyArtworkPanel: View {
    let artwork: StudyIllustration
    var placement: StudyArtwork.Placement = .hero
    @Environment(\.studyTheme) private var theme

    var body: some View {
        StudyArtwork(artwork: artwork, placement: placement)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background {
                StudySurface(depth: .recessed, radius: 22, fill: theme.wash, outline: theme.rim.opacity(0.42))
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// Relief follows the current screen's palette, lit from the upper left.
enum StudyCornerRadius {
    static let button: CGFloat = 18
    static let compactButton: CGFloat = 14
    static let panel: CGFloat = 21
    static let island: CGFloat = 24
    static let dock: CGFloat = 15
    static let search: CGFloat = 22
    static let field: CGFloat = 15
}

struct StudySurface: View {
    var depth: StudyDepth = .raised
    var radius: CGFloat = StudyCornerRadius.panel
    var fill: Color? = nil
    var outline: Color?
    var strongOutline = false
    @Environment(\.studyTheme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let fill = self.fill ?? theme.surface
        let light = Color.white.opacity(scheme == .dark ? 0.11 : 0.75)
        let shade = scheme == .dark ? Color.black.opacity(0.49) : theme.ink.opacity(0.19)
        let raised = depth == .raised
        let rim = LinearGradient(colors: raised ? [light, .clear, shade] : [shade, .clear, light],
                                 startPoint: .topLeading, endPoint: .bottomTrailing)
        ZStack {
            if raised {
                shape.fill(fill)
                    .overlay {
                        shape.fill(LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.035 : 0.13), .clear, .black.opacity(0.035)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    .shadow(color: light, radius: 3, x: -2, y: -2)
                    .shadow(color: shade, radius: 5, x: 3, y: 4)
            } else {
                shape.fill(fill
                    .shadow(.inner(color: shade, radius: 4, x: 2, y: 3))
                    .shadow(.inner(color: light, radius: 3, x: -2, y: -2)))
            }
            shape.strokeBorder(rim, lineWidth: 0.85)
            if let outline {
                shape.strokeBorder(outline, lineWidth: strongOutline ? 1.6 : 1)
            }
            if contrast == .increased {
                shape.strokeBorder(Color.primary.opacity(0.55), lineWidth: 1.5)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct StudyButtonStyle: ButtonStyle {
    var prominent = false
    var selected = false
    var compact = false
    @Environment(\.studyTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    @Environment(\.studyCoachOutlineID) private var coachOutlineID

    func makeBody(configuration: Configuration) -> some View {
        let radius = compact ? StudyCornerRadius.compactButton : StudyCornerRadius.button
        let down = configuration.isPressed || selected
        let accented = enabled && (prominent || selected)
        return configuration.label
            .font(compact ? .subheadline.weight(.semibold) : .body.weight(.semibold))
            .multilineTextAlignment(.leading)
            .foregroundStyle(accented ? theme.ink : Color.primary)
            .opacity(enabled ? 1 : 0.66)
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 8 : 11)
            .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 44 : 52)
            .background {
                StudySurface(depth: down ? .recessed : .raised, radius: radius,
                             fill: accented ? theme.wash : theme.surface,
                             outline: theme.rim.opacity(accented ? 0.94 : enabled ? 0.52 : 0.35),
                             strongOutline: accented)
            }
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.982 : 1)
            .animation(reduceMotion ? nil : StudyMotion.press, value: configuration.isPressed)
            .animation(reduceMotion ? nil : StudyMotion.selection, value: selected)
            .coachButtonOutline(coachOutlineID, radius: radius)
    }
}

struct StudySymbol: View {
    let name: String
    var size: CGFloat = 44
    var artwork: StudyIllustration? = nil
    @Environment(\.studyTheme) private var theme
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let side = size * min(scale, 1.5)
        Group {
            if let art = artwork ?? StudyIllustration.feature(for: name) {
                StudyArtwork(artwork: art, size: side * 0.88)
            } else {
                Image(systemName: name)
                    .font(.system(size: side * 0.43, weight: .semibold))
                    .foregroundStyle(theme.ink)
            }
        }
            .frame(width: side, height: side)
            .background {
                StudySurface(depth: .recessed, radius: side * 0.31, fill: theme.wash,
                             outline: theme.rim.opacity(0.55))
            }
            .accessibilityHidden(true)
    }
}

struct StudyHeading: View {
    let title: String
    let icon: String
    var font: Font = .title2.bold()

    var body: some View {
        HStack(spacing: 10) {
            StudySymbol(name: icon, size: 32)
            Text(title).font(font).accessibilityAddTraits(.isHeader)
        }
    }
}

struct StudyEmptyState: View {
    let title: String
    let icon: String
    var detail: String? = nil
    var artwork: StudyIllustration? = nil

    var body: some View {
        VStack(spacing: 12) {
            StudyArtwork(artwork: artwork ?? StudyIllustration.feature(for: icon) ?? .library,
                         placement: .active)
            Text(title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).foregroundStyle(StudyPalette.secondaryInk) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 27)
    }
}

struct AnswerMarker: View {
    let index: Int
    @Environment(\.studyTheme) private var theme
    @ScaledMetric(relativeTo: .caption) private var size: CGFloat = 27
    private static let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")

    var body: some View {
        Text(Self.letters.indices.contains(index) ? String(Self.letters[index]) : String(index + 1))
            .font(.caption.bold().monospaced())
            .foregroundStyle(theme.ink)
            .frame(minWidth: size, minHeight: size)
            .background {
                RoundedRectangle(cornerRadius: 8).fill(theme.wash)
                RoundedRectangle(cornerRadius: 8).strokeBorder(theme.rim.opacity(0.55))
            }
            .accessibilityHidden(true)
    }
}

extension Confidence {
    var symbol: String {
        switch self {
        case .sure: "checkmark.circle"
        case .maybe: "circle.lefthalf.filled"
        case .guess: "questionmark.circle"
        }
    }
}

extension View {
    func recessedStudyField() -> some View {
        self
            .textFieldStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 48)
            .background { StudySurface(depth: .recessed, radius: StudyCornerRadius.field) }
    }
}

struct StudyProgressStyle: ProgressViewStyle {
    @Environment(\.studyTheme) private var theme
    func makeBody(configuration: Configuration) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                StudySurface(depth: .recessed, radius: 5)
                Capsule()
                    .fill(theme.rim.gradient)
                    .frame(width: geometry.size.width * (configuration.fractionCompleted ?? 0))
            }
        }
        .frame(height: 8)
    }
}

struct StudyMark: View {
    var size: CGFloat = 34
    @Environment(\.studyTheme) private var theme

    var body: some View {
        EcgSquiggle()
            .stroke(theme.rim, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size * 18 / 34)
            .accessibilityHidden(true)
    }
}

private struct EcgSquiggle: Shape {
    func path(in rect: CGRect) -> Path {
        let points: [(CGFloat, CGFloat)] = [
            (0, 0), (0.30, 0), (0.36, -0.12), (0.42, 0), (0.48, 0.10), (0.54, -0.50),
            (0.60, 0.30), (0.66, 0), (0.78, -0.14), (0.88, 0), (1, 0)
        ]
        var path = Path()
        for (index, point) in points.enumerated() {
            let position = CGPoint(x: rect.minX + point.0 * rect.width, y: rect.midY + point.1 * rect.height)
            if index == 0 { path.move(to: position) } else { path.addLine(to: position) }
        }
        return path
    }
}

struct StudyAcousticWaveform: View {
    var active: Bool
    @Environment(\.studyTheme) private var theme
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var epoch = Date.now

    private static let uiTestQuiescent = CommandLine.arguments.contains("-AppleLanguages")

    var body: some View {
        let live = active && phase == .active && !reduceMotion && !Self.uiTestQuiescent
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !live)) { timeline in
            let t = live ? max(0, timeline.date.timeIntervalSince(epoch)) : 0
            Canvas { context, size in
                let barCount = 24
                let pitch = size.width / CGFloat(barCount)
                let width = max(1, pitch * 0.52)
                for index in 0..<barCount {
                    let norm = Double(index) / Double(barCount - 1)
                    let envelope = sin(norm * .pi)
                    let pulse = 0.46 + 0.23 * sin(t * 4.4 - norm * 9) + 0.10 * sin(t * 7.1 + norm * 14)
                    let height = live ? pulse : 0.27
                    let barHeight = max(4, size.height * CGFloat(0.14 + 0.72 * envelope * height))
                    let x = CGFloat(index) * pitch + (pitch - width) / 2
                    let rect = CGRect(x: x, y: (size.height - barHeight) / 2, width: width, height: barHeight)
                    let capsule = Path(roundedRect: rect, cornerRadius: width / 2)
                    context.fill(capsule, with: .color(theme.ink.opacity(active ? 0.32 + 0.62 * envelope : 0.26)))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background { StudySurface(depth: .recessed, radius: 18, fill: theme.surface) }
        .accessibilityHidden(true)
    }
}
