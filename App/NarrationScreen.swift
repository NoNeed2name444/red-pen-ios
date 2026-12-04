import AVFoundation
import SwiftUI

private struct AudioTranscript {
    let text: NSString
    let starts: [Int]

    init(_ lines: [String]) {
        var offset = 0
        starts = lines.map { line in
            defer { offset += line.utf16.count + 2 }
            return offset
        }
        text = lines.joined(separator: "\n\n") as NSString
    }

    func line(at offset: Int) -> Int {
        starts.lastIndex { $0 <= offset } ?? 0
    }
}

@Observable @MainActor
final class LectureSpeaker: NSObject, AVSpeechSynthesizerDelegate {
    private let speech = AVSpeechSynthesizer()
    private var utterance: AVSpeechUtterance?
    private var offset = 0
    private(set) var playing = false
    private(set) var range: NSRange?
    private(set) var finished = false
    var onWord: ((Int) -> Void)?
    var onFinish: (() -> Void)?

    override init() {
        super.init()
        speech.delegate = self
    }

    var canResume: Bool { utterance != nil && !playing }

    func play(_ transcript: NSString, from start: Int, speed: Float) {
        guard start >= 0, start < transcript.length else { return }
        stop()
        finished = false
        offset = transcript.rangeOfComposedCharacterSequence(at: start).location
        let next = AVSpeechUtterance(string: transcript.substring(from: offset))
        next.rate = min(AVSpeechUtteranceMaximumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * speed)
        next.preUtteranceDelay = 0
        next.postUtteranceDelay = 0
        utterance = next
        range = NSRange(location: offset, length: 0)
        playing = true
        onWord?(offset)
        speech.speak(next)
    }

    func togglePause() {
        if playing {
            if speech.pauseSpeaking(at: .word) { playing = false }
        } else if speech.continueSpeaking() {
            playing = true
        }
    }

    func stop() {
        utterance = nil
        playing = false
        range = nil
        speech.stopSpeaking(at: .immediate)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange,
                                       utterance: AVSpeechUtterance) {
        let speaking = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard let current = self.utterance, ObjectIdentifier(current) == speaking else { return }
            let position = offset + characterRange.location
            range = NSRange(location: position, length: characterRange.length)
            onWord?(position)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let completed = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard let current = self.utterance, ObjectIdentifier(current) == completed else { return }
            self.utterance = nil
            playing = false
            range = nil
            finished = true
            onFinish?()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let cancelled = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard let current = self.utterance, ObjectIdentifier(current) == cancelled else { return }
            self.utterance = nil
            playing = false
        }
    }
}

struct NarrationScreen: View {
    let set: MaterialSet
    @State private var lines: [String]
    @State private var transcript: AudioTranscript
    @Environment(StudyHistory.self) private var history
    @Environment(StudyCoach.self) private var coach
    private var theme: StudyTheme { StudyMode.audio.theme }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var speaker = LectureSpeaker()
    @State private var recordedPlayer = RecordedVoicePlayer()
    @State private var recording: RecordedLecture?
    @State private var recordedRange: NSRange?
    @State private var scrubTime: TimeInterval?
    @State private var transcriptSheet: TranscriptSheet?
    @State private var readingTranscript = false
    @State private var speed: Float = 1
    @State private var sleep: Date?
    @State private var resumeOffset: Int?
    @State private var warmUp: WarmUp?
    @State private var warmUpQuestions: [Question] = []
    private struct WarmUp: Identifiable {
        let id = UUID()
        let questions: [Question]
    }
    private enum TranscriptSheet: String, Identifiable {
        case sections, edit
        var id: Self { self }
    }

    init(set: MaterialSet, lines: [String]) {
        self.set = set
        let working = RecordedLecture.corrections(for: set.id) ?? lines
        _lines = State(initialValue: working)
        _transcript = State(initialValue: AudioTranscript(working))
    }

    private var index: Int { min(max(0, lines.count - 1), history.snapshot.positions[set.id] ?? 0) }
    private var savedOffset: Int { transcript.starts.indices.contains(index) ? transcript.starts[index] : 0 }
    private var playing: Bool { recording == nil ? speaker.playing : recordedPlayer.playing }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if lines.isEmpty {
                StudyEmptyState(title: "No transcript", icon: StudyMode.audio.symbol)
                    .studyPanel()
            } else {
                HStack(spacing: 8) {
                    audioTab("Listen", transcript: false)
                    audioTab("Transcript", transcript: true)
                }
                if readingTranscript {
                    TranscriptReader(text: transcript.text as String, highlight: recording == nil ? speaker.range : recordedRange, initialOffset: savedOffset,
                                     ink: UIColor(theme.ink), wash: UIColor(theme.wash), reduceMotion: reduceMotion,
                                     seek: { play(at: $0) })
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, 9)
                        .background { StudySurface(depth: .recessed, radius: 22) }
                    Text("Tap a word to play from there.")
                        .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                } else {
                    listeningView
                }
            }
        }
        .frame(maxWidth: 620)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(theme.canvas.ignoresSafeArea())
        .toolbarBackground(theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .navigationTitle(set.title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !lines.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if !warmUpQuestions.isEmpty {
                            Button("Guess first", systemImage: "lightbulb") { openWarmUp() }
                        }
                        Button("Sections", systemImage: "list.bullet") { transcriptSheet = .sections }
                        Button("Edit transcript", systemImage: "pencil") { transcriptSheet = .edit }
                    } label: {
                        Label("Transcript options", systemImage: "ellipsis.circle")
                    }
                    .accessibilityIdentifier("audio.options")
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !lines.isEmpty { playbackShelf }
        }
        .studyCoach(.audio)
        .studyModeJump()
        .onAppear {
            if recording == nil, let archived = RecordedLecture.load(set.id), recordedPlayer.open(archived.audioURL(set.id)) {
                recording = archived
            }
        }
        .task(id: lines) {
            let currentLines = lines
            let id = set.id
            let questions = await Task.detached(priority: .utility) {
                TranscriptWarmUp.questions(from: currentLines, seed: id)
            }.value
            guard !Task.isCancelled else { return }
            warmUpQuestions = questions
            if coach.lesson != .audio, history.snapshot.seenTranscriptWarmUps?.contains(id) != true,
               history.snapshot.positions[id] == nil, transcriptSheet == nil, !playing, !speaker.canResume {
                openWarmUp()
            }
        }
        .onDisappear { speaker.stop(); speaker.onWord = nil; speaker.onFinish = nil; recordedPlayer.pause() }
        .sheet(item: $warmUp) { item in
            TranscriptWarmUpScreen(title: set.title, session: StudySession(item.questions))
                .studyMode(.audio)
        }
        .sheet(item: $transcriptSheet) { sheet in
            switch sheet {
            case .sections: sections
            case .edit:
                TranscriptCorrectionScreen(setID: set.id, lines: lines, selection: index) { values in
                    if speaker.playing { speaker.togglePause() }
                    speaker.stop()
                    recordedPlayer.pause()
                    recordedRange = nil
                    resumeOffset = nil
                    lines = values
                    transcript = AudioTranscript(values)
                }
            }
        }
        .task(id: recordedPlayer.playing) {
            guard recordedPlayer.playing else { return }
            while !Task.isCancelled && recordedPlayer.tick() {
                updateRecordingHighlight()
                do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
            }
            if !Task.isCancelled, recordedPlayer.time >= recordedPlayer.duration {
                recordedRange = nil
                history.update { $0.studyDays.append(.now) }
            }
        }
        .task(id: sleep) {
            guard let sleep else { return }
            do { try await Task.sleep(for: .seconds(max(0, sleep.timeIntervalSinceNow))) }
            catch { return }
            resumeOffset = speaker.range?.location
            speaker.stop()
            recordedPlayer.pause()
            self.sleep = nil
        }
    }

    private func audioTab(_ title: String, transcript: Bool) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : StudyMotion.navigation) {
                readingTranscript = transcript
            }
            coach.used(transcript ? "audio.transcriptTab" : "audio.listenTab")
        } label: {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(StudyButtonStyle(selected: transcript == readingTranscript, compact: true))
        .accessibilityAddTraits(transcript == readingTranscript ? .isSelected : [])
        .coachTarget(transcript ? "audio.transcriptTab" : "audio.listenTab")
    }

    private var listeningView: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 18) {
                    StudyAcousticHalo(active: playing && !reduceMotion, size: 170)
                        .background { StudySurface(depth: .recessed, radius: 36, fill: theme.wash) }
                    Text(set.title).font(.title2.bold())
                        .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    StudyAcousticWaveform(active: playing && !reduceMotion)
                        .frame(height: 36)
                        .padding(.horizontal, 18)
                    StudyRunProgress(title: "Line \(index + 1) of \(lines.count)", icon: StudyMode.audio.symbol,
                                     value: Double(speaker.finished ? lines.count : index), total: Double(lines.count))
                }
                .padding(.vertical, 15)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
    }

    private func sectionButton(_ direction: Int) -> some View {
        let next = index + direction
        return Button {
            if let offset = transcript.starts[safe: next] { play(at: offset) }
        } label: {
            Image(systemName: direction < 0 ? "backward.end.fill" : "forward.end.fill")
                .frame(minWidth: 24)
        }
        .buttonStyle(StudyButtonStyle(compact: true))
        .accessibilityLabel(direction < 0 ? "Play previous section" : "Play next section")
        .disabled(!lines.indices.contains(next))
    }

    private func openWarmUp() {
        guard !warmUpQuestions.isEmpty else { return }
        if speaker.playing { speaker.togglePause() }
        recordedPlayer.pause()
        history.update { $0.seenTranscriptWarmUps = ($0.seenTranscriptWarmUps ?? []).union([set.id]) }
        warmUp = WarmUp(questions: warmUpQuestions)
    }

    private var playbackShelf: some View {
        StudyActionArea {
            let layout = dynamicType.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 7)) : AnyLayout(HStackLayout(spacing: 7))
            VStack(spacing: 4) {
                if recording != nil && recordedPlayer.duration > 0 {
                    Slider(value: Binding(get: { scrubTime ?? recordedPlayer.time }, set: { scrubTime = $0 }),
                           in: 0...recordedPlayer.duration) { editing in
                        if !editing, let scrubTime {
                            recordedPlayer.seek(to: scrubTime)
                            self.scrubTime = nil
                            updateRecordingHighlight()
                        }
                    }
                    .accessibilityLabel("Recording position")
                }
                layout {
                    playbackButton
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 7) {
                            sectionButton(-1)
                            sectionButton(1)
                        }
                        playbackTools
                    }
                }
            }
        }
    }

    private var playbackTools: some View {
        HStack(spacing: 7) {
            speedMenu
            sleepMenu
            if lines.indices.contains(index) {
                AccuracyControl(item: AccuracyItem(kind: .fact, parts: [lines[index]], source: set.lectureNotes),
                                iconOnly: true)
            }
        }
    }

    private var playbackButton: some View {
        let target = playing ? "audio.pause" : "audio.play"
        return Button {
            if recording != nil {
                if recordedPlayer.playing { recordedPlayer.pause() }
                else { recordedPlayer.play(at: recordedPlayer.time == 0 ? recording?.blocks[safe: index]?.time : nil, rate: speed) }
            } else if speaker.playing || speaker.canResume { speaker.togglePause() }
            else { play(at: speaker.finished ? 0 : resumeOffset ?? savedOffset) }
            coach.used(target)
        } label: {
            Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill")
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
        }
        .buttonStyle(StudyButtonStyle(prominent: true))
        .animation(reduceMotion ? nil : StudyMotion.selection, value: playing)
        .accessibilityIdentifier("audio.playback")
        .coachTarget("audio.playback")
    }

    private var speedMenu: some View {
        Menu {
            ForEach([Float(0.75), 1, 1.25, 1.5], id: \.self) { item in
                Button {
                    speed = item
                    if recording != nil { recordedPlayer.setRate(item) }
                    else if speaker.playing { play(at: speaker.range?.location ?? savedOffset) }
                    else if speaker.canResume {
                        resumeOffset = speaker.range?.location
                        speaker.stop()
                    }
                    coach.used("audio.speed")
                } label: {
                    if item == speed { Label("\(item.formatted())×", systemImage: "checkmark") }
                    else { Text("\(item.formatted())×") }
                }
            }
        } label: {
            Text("\(speed.formatted())×").font(.subheadline.weight(.semibold)).monospacedDigit()
        }
        .buttonStyle(StudyButtonStyle(compact: true))
        .accessibilityLabel("Playback speed")
        .accessibilityValue("\(speed.formatted())×")
        .accessibilityIdentifier("audio.speed")
        .coachTarget("audio.speed", radius: StudyCornerRadius.compactButton)
    }

    private var sleepMenu: some View {
        Menu {
            Button("10 minutes") { sleep = .now.addingTimeInterval(600) }
            Button("20 minutes") { sleep = .now.addingTimeInterval(1200) }
            if sleep != nil { Button("Turn off") { sleep = nil } }
        } label: {
            Label("Sleep timer", systemImage: sleep == nil ? "moon" : "moon.fill").labelStyle(.iconOnly)
        }
        .buttonStyle(StudyButtonStyle(selected: sleep != nil, compact: true))
        .accessibilityValue(sleep == nil ? "Off" : "On")
    }

    private func play(at offset: Int) {
        if let recording {
            let selected = transcript.line(at: offset)
            guard let block = recording.blocks[safe: selected], let start = transcript.starts[safe: selected] else { return }
            let relative = offset - start
            let word = lines[selected] == block.text ? block.words.last(where: { $0.offset <= relative }) : nil
            recordedPlayer.play(at: word?.time ?? block.time, rate: speed)
            updateRecordingHighlight()
            return
        }
        resumeOffset = nil
        speaker.onWord = { offset in
            let line = transcript.line(at: offset)
            if history.snapshot.positions[set.id] != line {
                history.update { $0.positions[set.id] = line }
            }
        }
        speaker.onFinish = { history.update { $0.studyDays.append(.now) } }
        speaker.play(transcript.text, from: offset, speed: speed)
    }

    private func updateRecordingHighlight() {
        guard let recording, let selected = recording.blocks.lastIndex(where: { $0.time <= recordedPlayer.time }),
              let line = lines[safe: selected], let offset = transcript.starts[safe: selected] else {
            recordedRange = nil
            return
        }
        let block = recording.blocks[selected]
        if line == block.text, let word = block.words.last(where: { $0.time <= recordedPlayer.time }) {
            recordedRange = NSRange(location: offset + word.offset, length: word.length)
        } else {
            recordedRange = NSRange(location: offset, length: line.utf16.count)
        }
        if index != selected { history.update { $0.positions[set.id] = selected } }
    }

    private var sections: some View {
        NavigationStack {
            StudyPage(title: "Sections", artwork: .audio, artPlacement: .active) {
                ForEach(lines.indices, id: \.self) { position in
                    Button {
                        if let offset = transcript.starts[safe: position] { play(at: offset) }
                        transcriptSheet = nil
                    } label: {
                        StudyRow(title: String(lines[position].prefix(82)), detail: "Section \(position + 1)", icon: "text.alignleft")
                    }.buttonStyle(StudyButtonStyle(selected: position == index))
                }
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { transcriptSheet = nil } } }
        }
        .studyMode(.audio)
    }
}

private extension Array {
    subscript(safe offset: Int) -> Element? { indices.contains(offset) ? self[offset] : nil }
}

private struct TranscriptCorrectionScreen: View {
    let setID: UUID
    let save: ([String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var lines: [String]
    @State private var selected: Int
    @State private var error: String?

    init(setID: UUID, lines: [String], selection: Int, save: @escaping ([String]) -> Void) {
        self.setID = setID
        self.save = save
        _lines = State(initialValue: lines)
        _selected = State(initialValue: selection)
    }

    var body: some View {
        NavigationStack {
            StudyPage(title: "Edit transcript", artwork: .audio, artPlacement: .active) {
                Picker("Section", selection: $selected) {
                    ForEach(lines.indices, id: \.self) { Text("Section \($0 + 1)").tag($0) }
                }.pickerStyle(.menu).studyPanel(depth: .recessed)
                TextEditor(text: $lines[selected]).scrollContentBackground(.hidden)
                    .frame(minHeight: 180).recessedStudyField().accessibilityLabel("Section text")
                if let error { Label(error, systemImage: "exclamationmark.circle") }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                StudyActionArea {
                    Button("Save changes", systemImage: "checkmark", action: commit)
                        .buttonStyle(StudyButtonStyle(prominent: true))
                        .disabled(lines.contains { $0.trimmed.isEmpty })
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .studyMode(.audio)
    }

    private func commit() {
        do {
            try RecordedLecture.correct(lines, for: setID)
            save(lines)
            dismiss()
        } catch { self.error = "The transcript could not be saved. Please try again." }
    }
}

private struct TranscriptReader: UIViewRepresentable {
    let text: String
    let highlight: NSRange?
    let initialOffset: Int
    let ink: UIColor
    let wash: UIColor
    let reduceMotion: Bool
    let seek: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = false
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: 9, left: 18, bottom: 14, right: 18)
        view.textContainer.lineFragmentPadding = 0
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Transcript"
        view.accessibilityHint = "Tap a word to start playback there."
        view.accessibilityIdentifier = "audio.transcript"
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:))))
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.seek = seek
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: view.traitCollection)
        let label = UIColor.label.resolvedColor(with: view.traitCollection)
        if coordinator.text != text || coordinator.font != font || coordinator.color != label {
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 5
            view.text = text
            view.accessibilityValue = text
            view.font = font
            view.textColor = label
            view.textStorage.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: view.textStorage.length))
            coordinator.text = text
            coordinator.font = font
            coordinator.color = label
            coordinator.range = nil
        }
        let range = highlight.flatMap { $0.location < view.textStorage.length && NSMaxRange($0) <= view.textStorage.length ? $0 : nil }
        if coordinator.range != range {
            view.textStorage.beginEditing()
            if let previous = coordinator.range, previous.length > 0, NSMaxRange(previous) <= view.textStorage.length {
                view.textStorage.removeAttribute(.backgroundColor, range: previous)
                view.textStorage.addAttribute(.foregroundColor, value: label, range: previous)
            }
            if let range, range.length > 0 {
                view.textStorage.addAttributes([.backgroundColor: wash, .foregroundColor: ink], range: range)
            }
            view.textStorage.endEditing()
            coordinator.range = range
            if let range, !view.isDragging && !view.isDecelerating {
                coordinator.follow(range.location, in: view, animated: !reduceMotion)
            }
        }
        if !coordinator.positioned, !text.isEmpty {
            coordinator.positioned = true
            DispatchQueue.main.async {
                guard coordinator.range == nil else { return }
                coordinator.follow(initialOffset, in: view, animated: false)
            }
        }
    }

    final class Coordinator: NSObject {
        var text: String?
        var font: UIFont?
        var color: UIColor?
        var range: NSRange?
        var positioned = false
        var seek: ((Int) -> Void)?

        func follow(_ offset: Int, in view: UITextView, animated: Bool) {
            guard offset >= 0, offset < view.textStorage.length, view.bounds.height > 0 else { return }
            let characters = NSRange(location: offset, length: 1)
            view.layoutManager.ensureLayout(forCharacterRange: characters)
            let glyph = view.layoutManager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
            let mark = view.layoutManager.boundingRect(forGlyphRange: glyph, in: view.textContainer)
                .offsetBy(dx: view.textContainerInset.left, dy: view.textContainerInset.top)
            let screenY = mark.midY - view.contentOffset.y
            guard screenY < view.bounds.height * 0.16 || screenY > view.bounds.height * 0.70 else { return }
            let maximum = max(0, view.contentSize.height - view.bounds.height)
            let target = min(maximum, max(0, mark.midY - view.bounds.height * 0.42))
            view.setContentOffset(CGPoint(x: 0, y: target), animated: animated)
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? UITextView else { return }
            let point = gesture.location(in: view)
            let mapped = CGPoint(x: point.x - view.textContainerInset.left, y: point.y - view.textContainerInset.top)
            let offset = view.layoutManager.characterIndex(for: mapped, in: view.textContainer, fractionOfDistanceBetweenInsertionPoints: nil)
            let content = view.text as NSString
            guard offset < content.length else { return }
            let prefix = content.range(of: #"\S+$"#, options: .regularExpression, range: NSRange(location: 0, length: offset))
            seek?(prefix.location == NSNotFound ? offset : prefix.location)
        }
    }
}

private struct TranscriptWarmUpScreen: View {
    let title: String
    @State var session: StudySession
    @State private var started = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studyTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var reading: ReadingPoint?
    private enum ReadingPoint: Hashable { case question, answer }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                StudyPage(title: "Guess first", artwork: .audio, artPlacement: .active) {
                    if !started {
                        StudyHeading(title: "Take a guess", icon: "lightbulb")
                        Text(title).font(.headline)
                        Text("Try \(session.questions.count) quick questions from this transcript before you listen. Your answers stay out of your study stats.")
                            .studyPanel(depth: .recessed)
                    } else if let question = session.current {
                        StudyRunProgress(title: "Question \(session.position + 1) of \(session.questions.count)",
                                         icon: "lightbulb", value: Double(session.checked.count),
                                         total: Double(session.questions.count))
                        Text(question.stem.replacingOccurrences(of: "_____", with: "…"))
                            .font(.title3.bold())
                            .accessibilityLabel(question.stem.replacingOccurrences(of: "_____", with: " blank "))
                            .accessibilityAddTraits(.isHeader)
                            .studyPanel(depth: .recessed)
                            .id(ReadingPoint.question)
                            .accessibilityFocused($reading, equals: .question)
                        ForEach(question.options.indices, id: \.self) { option in
                            let symbol = session.revealed && option == question.key ? "checkmark.circle.fill"
                                : session.selection == option ? "xmark.circle.fill" : "circle"
                            Button(question.options[option], systemImage: symbol) {
                                session.choose(option)
                                session.check()
                            }
                            .buttonStyle(StudyButtonStyle(prominent: session.revealed && option == question.key))
                            .disabled(session.revealed)
                            .accessibilityValue(session.revealed && option == question.key ? "Correct answer" : "")
                            .accessibilityIdentifier("warmUp.option.\(option)")
                        }
                        if session.revealed {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(session.selection == question.key ? "Correct" : "From the transcript").font(.headline)
                                Text(question.explanation)
                            }
                            .studyPanel(depth: .recessed)
                            .id(ReadingPoint.answer)
                            .accessibilityElement(children: .combine)
                            .accessibilityFocused($reading, equals: .answer)
                            .accessibilityIdentifier("warmUp.feedback")
                        }
                    } else {
                        StudyHeading(title: "Ready to listen", icon: "headphones")
                        Text("You got \(session.score) of \(session.questions.count). Listen for those terms in the transcript.")
                            .studyPanel()
                    }
                }
                .onChange(of: session.revealed) { _, revealed in
                    if revealed { move(to: .answer, using: scroll) }
                }
                .onChange(of: session.position) { _, _ in
                    if session.current != nil { move(to: .question, using: scroll) }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                StudyActionArea {
                    if !started {
                        Button("Start warm-up", systemImage: "lightbulb") { started = true }
                            .buttonStyle(StudyButtonStyle(prominent: true))
                    } else if session.current != nil {
                        Button(session.position + 1 == session.questions.count ? "Finish warm-up" : "Next question",
                               systemImage: "arrow.right") { session.advance() }
                            .buttonStyle(StudyButtonStyle(prominent: true))
                            .disabled(!session.revealed)
                    } else {
                        Button("Open transcript", systemImage: "waveform") { dismiss() }
                            .buttonStyle(StudyButtonStyle(prominent: true))
                    }
                }
            }
            .toolbar {
                if session.current != nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Skip") { dismiss() } }
                }
            }
        }
        .tint(theme.ink)
    }

    private func move(to point: ReadingPoint, using scroll: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) { scroll.scrollTo(point, anchor: .top) }
        reading = point
    }
}
