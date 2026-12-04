import SwiftData
import SwiftUI

struct SetEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.studyTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @FocusState private var focused: Field?
    @State private var title = ""
    @State private var stem = ""
    @State private var options = ["", ""]
    @State private var key = 0
    @State private var explanation = ""
    @State private var previous: [Question] = []
    @State private var saveError = false
    @State private var confirmDiscard = false

    private enum Field: Hashable { case title, stem, option(Int), explanation }

    private var hasDraft: Bool { !previous.isEmpty || !clean(title).isEmpty || !blankDraft }
    private var canSave: Bool { !clean(title).isEmpty && (question != nil || (!previous.isEmpty && blankDraft)) }

    private func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var question: Question? {
        let choices = options.map(clean)
        guard !clean(stem).isEmpty, choices.allSatisfy({ !$0.isEmpty }),
              Set(choices.map { $0.lowercased() }).count == choices.count else { return nil }
        return Question(stem: clean(stem), options: choices, key: key, explanation: clean(explanation))
    }

    private var blankDraft: Bool {
        clean(stem).isEmpty && options.allSatisfy { clean($0).isEmpty } && clean(explanation).isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                StudyPage(title: "New set", artwork: .questions, artPlacement: .active) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Set name").font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        TextField("Name your quiz", text: $title)
                            .recessedStudyField()
                            .focused($focused, equals: .title)
                            .submitLabel(.next)
                            .onSubmit { focused = .stem }
                            .accessibilityIdentifier("editor.title")
                    }
                    questionFields
                }
                .scrollDismissesKeyboard(.interactively)
                StudyActionArea { editorActions }
            }
            .background(theme.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") {
                    if hasDraft { confirmDiscard = true } else { dismiss() }
                } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = nil }
                }
            }
            .interactiveDismissDisabled(hasDraft)
            .confirmationDialog("Discard this question set?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard draft", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .alert("Couldn’t save this set", isPresented: $saveError) {
                Button("OK") {}
            } message: { Text("Your draft is still open. Try saving again.") }
        }
    }

    private var questionFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            StudyHeading(title: "Question \(previous.count + 1)", icon: "square.and.pencil", font: .headline)
            TextField("Write a question", text: $stem, axis: .vertical)
                .recessedStudyField()
                .focused($focused, equals: .stem)
                .accessibilityIdentifier("editor.stem")
            Text("Tap an option’s marker to set the correct answer.")
                .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            ForEach(options.indices, id: \.self) { index in
                HStack(spacing: 9) {
                    correctAnswerButton(index)
                    TextField("Option \(index + 1)", text: $options[index], axis: .vertical)
                        .recessedStudyField()
                        .focused($focused, equals: .option(index))
                        .accessibilityIdentifier("editor.option.\(index)")
                }
            }
            optionActions
            let filled = options.map { clean($0).lowercased() }.filter { !$0.isEmpty }
            if Set(filled).count != filled.count {
                Label("Each option needs different wording.", systemImage: "exclamationmark.circle")
                    .font(.footnote).foregroundStyle(theme.ink)
            }
            TextField("Explanation (optional)", text: $explanation, axis: .vertical)
                .recessedStudyField()
                .focused($focused, equals: .explanation)
        }
        .studyPanel()
    }

    private func correctAnswerButton(_ index: Int) -> some View {
        Button { key = index } label: {
            let selected = key == index
            Group {
                if selected { Image(systemName: "checkmark").font(.subheadline.bold()) }
                else { Text("\(index + 1)").font(.subheadline.bold()) }
            }
            .foregroundStyle(selected ? theme.ink : StudyPalette.secondaryInk)
            .frame(width: 44, height: 44)
            .background {
                StudySurface(depth: selected ? .recessed : .raised, radius: 12,
                             fill: selected ? theme.wash : nil, outline: theme.rim.opacity(selected ? 0.85 : 0.42))
            }
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mark option \(index + 1) correct")
        .accessibilityAddTraits(key == index ? .isSelected : [])
    }

    private var optionActions: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        return layout {
            if options.count < 6 {
                Button("Add option", systemImage: "plus") { options.append("") }
                    .buttonStyle(StudyButtonStyle(compact: true))
            }
            if options.count > 2 {
                Button("Remove last", systemImage: "minus") {
                    if focused == .option(options.count - 1) { focused = nil }
                    options.removeLast()
                    key = min(key, options.count - 1)
                }
                .buttonStyle(StudyButtonStyle(compact: true))
                .accessibilityLabel("Remove last option")
            }
        }
    }

    private var editorActions: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button("Add question", systemImage: "plus", action: addQuestion)
                .buttonStyle(StudyButtonStyle(compact: true))
                .disabled(question == nil)
            Button("Save", systemImage: "checkmark", action: save)
                .buttonStyle(StudyButtonStyle(prominent: true))
                .disabled(!canSave)
        }
    }

    private func addQuestion() {
        guard let question else { return }
        previous.append(question)
        stem = ""
        options = ["", ""]
        key = 0
        explanation = ""
        if focused != nil { focused = .stem }
    }

    private func save() {
        var questions = previous
        if let question { questions.append(question) }
        guard !questions.isEmpty else { return }
        context.insert(QuestionSet(title: clean(title), questions: questions))
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            saveError = true
        }
    }
}
