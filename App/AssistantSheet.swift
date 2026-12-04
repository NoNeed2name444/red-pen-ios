import SwiftUI

private struct TutorTurn: Identifiable {
    let id = UUID()
    let prompt: String
    let answer: TutorAnswer
}

private struct TutorSubmission: Identifiable {
    let id = UUID()
    let prompt: String
    let material: String
}

struct AssistantSheet: View {
    let launch: AssistantLaunch
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studyTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var input: String
    @State private var pending: TutorSubmission?
    @State private var turns: [TutorTurn] = []
    @State private var error: String?
    @FocusState private var editing: Bool

    init(launch: AssistantLaunch) {
        self.launch = launch
        _input = State(initialValue: launch.prompt)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        if turns.isEmpty && pending == nil { introduction }
                        ForEach(turns) { turn in answerCard(turn).id(turn.id) }
                        if let pending {
                            Text(pending.prompt).font(.title3.bold())
                                .studyPanel(depth: .recessed).id(pending.id)
                        }
                        if let error {
                            Label(error, systemImage: "exclamationmark.circle")
                                .font(.callout).foregroundStyle(theme.ink)
                                .studyPanel(depth: .recessed).id("assistant.error")
                        }
                    }
                    .frame(maxWidth: 640, alignment: .leading).padding(22)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: turns.last?.id) { _, id in
                    if let id { scroll(reader, to: id) }
                }
                .onChange(of: pending?.id) { _, id in if let id { scroll(reader, to: id) } }
                .onChange(of: error) { _, error in if error != nil { scroll(reader, to: "assistant.error") } }
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                StudyActionArea {
                    if pending == nil { composer }
                    else { sending }
                }
            }
            .background(theme.canvas.ignoresSafeArea())
            .toolbarBackground(theme.canvas, for: .navigationBar)
            .navigationTitle(launch.task.title)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task(id: pending?.id) {
            guard let submission = pending else { return }
            do {
                let result = try await StudyAssistant.send(task: launch.task, input: submission.material)
                try Task.checkCancellation()
                guard pending?.id == submission.id else { return }
                if let answer = result.answer {
                    turns.append(TutorTurn(prompt: submission.prompt, answer: answer))
                    input = ""
                }
            } catch {
                guard !Task.isCancelled, pending?.id == submission.id else { return }
                self.error = error.localizedDescription
            }
            if pending?.id == submission.id { pending = nil }
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 11) {
            StudyArtworkHeader(artwork: .tutor, placement: .hero) {
                Text(launch.task == .explain ? "Ask about this question" : "What are you studying?")
                    .font(.title2.bold()).accessibilityAddTraits(.isHeader)
            }
            Label(StudyAssistant.displayName, systemImage: "sparkles")
                .font(.subheadline.weight(.semibold)).foregroundStyle(theme.ink)
            Label("Your text is sent to Claude. Leave out patient identifiers.", systemImage: "lock")
                .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
        }.studyPanel()
    }

    private var composer: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 8))
        return layout {
            TextField(turns.isEmpty ? "Ask a study question" : "Ask a follow-up", text: $input, axis: .vertical)
                .lineLimit(1...4).recessedStudyField().focused($editing)
                .accessibilityIdentifier("assistant.input")
            Button(turns.isEmpty ? "Ask" : "Send", systemImage: "arrow.up", action: submit)
                .font(.subheadline.bold()).buttonStyle(StudyButtonStyle(prominent: true, compact: true))
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel(turns.isEmpty ? "Ask assistant" : "Send follow-up")
                .accessibilityIdentifier("Ask assistant")
        }
    }

    private var sending: some View {
        HStack(spacing: 10) {
            ProgressView().accessibilityHidden(true)
            Text("Thinking…").font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
            Spacer(minLength: 8)
            Button("Stop", systemImage: "stop.circle") { pending = nil }
                .buttonStyle(StudyButtonStyle(compact: true))
        }
    }

    private func scroll<ID: Hashable>(_ reader: ScrollViewProxy, to id: ID) {
        withAnimation(reduceMotion ? nil : StudyMotion.navigation) { reader.scrollTo(id, anchor: .top) }
    }

    private func submit() {
        let prompt = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, pending == nil else { return }
        var context = [launch.context]
        // Keep the recent exchange in follow-ups. A long conversation still fits the request bound.
        if let last = turns.last {
            context.append("Previous question: " + String(last.prompt.prefix(1600)))
            context.append("Previous explanation: " + String(last.answer.explanation.prefix(3500)))
        }
        context.append(prompt)
        error = nil
        editing = false
        pending = TutorSubmission(prompt: prompt, material: context.filter { !$0.isEmpty }.joined(separator: "\n\n"))
    }

    private func answerCard(_ turn: TutorTurn) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 11) {
                StudyHeading(title: turn.prompt, icon: "text.bubble", font: .title3.bold())
                Text(turn.answer.explanation).textSelection(.enabled)
            }.studyPanel()
            VStack(alignment: .leading, spacing: 10) {
                Label("Recall check", systemImage: "brain.head.profile").font(.subheadline.bold()).foregroundStyle(theme.ink)
                Text(turn.answer.recallQuestion)
                DisclosureGroup {
                    Text(turn.answer.recallAnswer).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                } label: {
                    Label("Reveal answer", systemImage: "eye")
                }
            }
            .studyPanel(depth: .recessed)
            AccuracyControl(item: AccuracyItem(kind: .fact,
                parts: [turn.answer.explanation, turn.answer.recallAnswer], source: nil))
        }
    }

}
