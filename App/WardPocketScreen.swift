import SwiftUI

enum WardPocketTab: String, CaseIterable, Identifiable {
    case labs, calculators, scores
    var id: Self { self }
    var title: String {
        switch self {
        case .labs: "Lab values"
        case .calculators: "Calculators"
        case .scores: "Scores"
        }
    }
    var symbol: String {
        switch self {
        case .labs: "testtube.2"
        case .calculators: "calculator"
        case .scores: "list.number"
        }
    }
}

private extension StudyTheme {
    static let ward = StudyTheme(ink: (0x344F71, 0xC4D8F1), rim: (0x718AAE, 0xA0B7D7),
                                 wash: (0xD9E4F2, 0x3B4C65), canvas: (0xE9EDF3, 0x282F3A))
}

struct WardPocketScreen: View {
    @AppStorage(StudyExamSettings.primaryKey) private var examID = ""
    @AppStorage("ward-pocket.prefer-us-units") private var unitPreference = ""
    @State private var section: WardPocketTab
    @State private var search = ""
    @FocusState private var searching: Bool
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(initial: WardPocketTab = .calculators) { _section = State(initialValue: initial) }

    private var conventional: Binding<Bool> {
        Binding(get: {
            if unitPreference == "us" { return true }
            if unitPreference == "si" { return false }
            return ExamCatalog.exam(examID)?.family == .usmle
        }, set: { unitPreference = $0 ? "us" : "si" })
    }

    var body: some View {
        StudyPage(title: "Ward Pocket", artwork: .ward) {
            let layout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
            layout {
                ForEach(WardPocketTab.allCases) { tab in
                    Button {
                        searching = false
                        withAnimation(reduceMotion ? nil : StudyMotion.selection) {
                            section = tab
                            search = ""
                        }
                    } label: {
                        VStack(spacing: 4) {
                            StudyArtwork(artwork: tab == .labs ? .labValues : tab == .calculators ? .calculator : .clinicalScore, size: 34)
                            Text(tab.title).font(.subheadline.weight(.semibold))
                        }
                    }
                    .buttonStyle(StudyButtonStyle(selected: section == tab))
                    .accessibilityAddTraits(section == tab ? .isSelected : [])
                    .accessibilityIdentifier("ward.tab.\(tab.rawValue)")
                }
            }
            if section != .scores { WardUnitsControl(conventional: conventional) }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                TextField("Search \(section.title.lowercased())", text: $search)
                    .focused($searching).submitLabel(.search)
                    .onSubmit { searching = false }
                    .accessibilityIdentifier("ward.search")
                if !search.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { search = "" }
                        .labelStyle(.iconOnly).frame(width: 44, height: 44)
                }
            }
            .recessedStudyField()
            switch section {
            case .labs: labs
            case .calculators: calculators
            case .scores: scores
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { if !searching { WardFooter() } }
        .studyTheme(.ward)
    }

    private var labs: some View {
        let matches = LabRanges.search(search.trimmed)
        return VStack(alignment: .leading, spacing: 14) {
            Text(LabRanges.caveat)
                .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                .studyPanel(depth: .recessed)
            if matches.isEmpty { noResults }
            ForEach(LabRanges.groups, id: \.self) { group in
                let rows = matches.filter { $0.group == group }
                if !rows.isEmpty {
                    StudyHeading(title: group, icon: "testtube.2", font: .headline)
                    VStack(spacing: 12) {
                        ForEach(rows) { row in
                            LabeledContent(row.name) {
                                Text(row.value(conventional: conventional.wrappedValue))
                                    .monospacedDigit().multilineTextAlignment(.trailing)
                            }
                            .accessibilityElement(children: .combine)
                            if row.id != rows.last?.id { Divider().accessibilityHidden(true) }
                        }
                    }
                    .studyPanel()
                }
            }
        }
    }

    private var calculators: some View {
        let matches = WardCalc.calculators.filter { matchesSearch($0.title) }
        return VStack(spacing: 10) {
            if matches.isEmpty { noResults }
            ForEach(matches) { calculator in calculatorLink(calculator) }
        }
    }

    private var scores: some View {
        let matches = WardScores.entries.filter { matchesSearch($0.name) }
        return VStack(spacing: 10) {
            if matches.isEmpty { noResults }
            ForEach(matches) { entry in
                switch entry {
                case .formula(let calculator):
                    calculatorLink(calculator)
                case .table(let score):
                    NavigationLink { WardScoreScreen(score: score) } label: {
                        StudyRow(title: score.name, detail: score.purpose, icon: "list.clipboard")
                    }
                    .buttonStyle(StudyButtonStyle())
                    .accessibilityIdentifier("ward.score.\(score.id)")
                }
            }
        }
    }

    private func calculatorLink(_ calculator: WardCalc) -> some View {
        NavigationLink { WardCalculatorScreen(calculator: calculator, conventional: conventional) } label: {
            StudyRow(title: calculator.title, icon: calculator.symbol)
        }
        .buttonStyle(StudyButtonStyle())
        .accessibilityIdentifier("ward.calculator.\(calculator.id)")
    }

    private func matchesSearch(_ name: String) -> Bool {
        search.trimmed.isEmpty || name.localizedStandardContains(search.trimmed)
    }

    private var noResults: some View {
        StudyEmptyState(title: "No results", icon: "magnifyingglass", detail: "Try another search.")
    }
}

private struct WardUnitsControl: View {
    @Binding var conventional: Bool

    var body: some View {
        Picker("Units", selection: $conventional) {
            Text("SI").tag(false)
            Text("US conventional").tag(true)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("ward.units")
    }
}

private struct WardFooter<Result: View>: View {
    @ViewBuilder let result: Result

    var body: some View {
        StudyActionArea {
            VStack(alignment: .leading, spacing: 8) {
                result
                Label("For exam practice only. Do not use for patient care.", systemImage: "graduationcap")
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("ward.learningOnly")
            }
        }
    }
}

private extension WardFooter where Result == EmptyView {
    init() { self.init { EmptyView() } }
}

private struct WardCalculatorScreen: View {
    let calculator: WardCalc
    @Binding var conventional: Bool
    @State private var text: [String: String] = [:]
    @State private var values: [String: Double] = [:]
    @FocusState private var fieldFocus: String?

    private var outcome: WardOutcome? { calculator.compute(values, us: conventional) }
    private var hasUnits: Bool {
        calculator.fields.contains {
            if case .number(let unit) = $0.kind { return unit.si != unit.us }
            return false
        }
    }

    var body: some View {
        StudyPage(title: calculator.title, artwork: .calculator, artPlacement: .active) {
            if hasUnits { WardUnitsControl(conventional: $conventional) }
            StudyHeading(title: "Values", icon: calculator.symbol)
            ForEach(calculator.fields) { field in input(field) }
            StudyHeading(title: "Result", icon: "equal.circle")
            if let outcome {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(outcome.lines, id: \.self) { line in
                        LabeledContent(line.label) { Text(line.value).fontWeight(.semibold).monospacedDigit() }
                    }
                    if let verdict = outcome.verdict { Text(verdict).font(.subheadline) }
                }.studyPanel().accessibilityIdentifier("ward.calculation")
            } else {
                Text("Enter valid values to see the result.").studyPanel(depth: .recessed)
            }
            WardReference(title: "How it works", text: calculator.formula)
            WardReference(title: "Keep in mind", text: calculator.note)
            WardReference(title: "Source", text: calculator.source)
            WardPracticeButton(title: calculator.title, notes: WardPocket.practiceNotes(for: calculator))
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: conventional) { _, useUS in
            for field in calculator.fields {
                guard case .number(let unit) = field.kind, unit.usPerSI != 1,
                      let value = values[field.id] else { continue }
                text[field.id] = unit.fromSI(value, us: useUS).formatted(
                    .number.grouping(.never).precision(.significantDigits(1...8)))
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Reset") { text = [:]; values = [:] }.disabled(text.isEmpty && values.isEmpty)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { fieldFocus = nil }.accessibilityIdentifier("ward.keyboardDone")
            }
        }
        .safeAreaInset(edge: .bottom) { if fieldFocus == nil { WardFooter() } }
        .studyTheme(.ward)
    }

    @ViewBuilder
    private func input(_ field: WardField) -> some View {
        switch field.kind {
        case .number(let unit):
            let label = unit.name(us: conventional)
            VStack(alignment: .leading, spacing: 7) {
                Text(field.label).font(.subheadline.weight(.semibold))
                TextField(field.optional ? "Optional" : "Enter a value", text: number(field.id, unit: unit))
                    .keyboardType(.decimalPad)
                    .focused($fieldFocus, equals: field.id)
                    .accessibilityLabel(label.isEmpty ? field.label : "\(field.label), \(label)")
                    .accessibilityIdentifier("ward.field.\(field.id)")
                    .recessedStudyField()
                if !label.isEmpty {
                    Text(label).font(.footnote).foregroundStyle(StudyPalette.secondaryInk).accessibilityHidden(true)
                }
            }
        case .toggle:
            Toggle(field.label, isOn: Binding(get: { values[field.id] == 1 },
                                              set: { values[field.id] = $0 ? 1 : 0 }))
                .studyPanel()
        case .choice(let names):
            Picker(field.label, selection: Binding(get: { values[field.id] ?? 0 }, set: { values[field.id] = $0 })) {
                ForEach(names.indices, id: \.self) { index in Text(names[index]).tag(Double(index)) }
            }.studyPanel()
        }
    }

    private func number(_ id: String, unit: WardUnit) -> Binding<String> {
        Binding(get: { text[id] ?? "" }, set: { entry in
            text[id] = entry
            let normalized = entry.trimmed.replacingOccurrences(of: ",", with: ".")
            values[id] = Double(normalized).flatMap { value in
                let si = unit.toSI(value, us: conventional)
                return si.isFinite ? si : nil
            }
        })
    }
}

private struct WardScoreScreen: View {
    let score: WardScore
    @State private var picks: [String: Int] = [:]
    private var theme: StudyTheme { .ward }

    var body: some View {
        let verdict = score.verdict(picks)
        StudyPage(title: score.name, artwork: .clinicalScore, artPlacement: .active) {
            Text(score.purpose).studyPanel(depth: .recessed)
            StudyHeading(title: "Criteria", icon: "checklist")
            ForEach(score.items) { item in
                if item.isYesNo {
                    Toggle(isOn: Binding(get: { picks[item.id] == 1 }, set: { picks[item.id] = $0 ? 1 : nil })) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.label)
                            Text("\(WardScores.points(item.choices[1].points)) points")
                                .font(.caption).foregroundStyle(StudyPalette.secondaryInk)
                        }
                    }
                    .studyPanel()
                    .accessibilityIdentifier("ward.criterion.\(item.id)")
                } else {
                    Picker(item.label, selection: Binding(get: { picks[item.id] ?? 0 }, set: { picks[item.id] = $0 })) {
                        ForEach(item.choices.indices, id: \.self) { index in
                            let choice = item.choices[index]
                            Text("\(choice.label) · \(WardScores.points(choice.points))").tag(index)
                        }
                    }
                    .studyPanel()
                    .accessibilityIdentifier("ward.criterion.\(item.id)")
                }
            }
            StudyHeading(title: "Score ranges", icon: "chart.bar")
            if let red = score.redFlag, verdict == red.band {
                WardReference(title: red.band.title, text: red.band.detail)
            }
            ForEach(score.bands, id: \.self) { band in
                let low = WardScores.points(band.low)
                let high = WardScores.points(band.high)
                VStack(alignment: .leading, spacing: 5) {
                    Label("\(low == high ? low : low + "–" + high) · \(band.title)",
                          systemImage: band == verdict ? "checkmark.circle.fill" : "circle")
                        .font(.headline).foregroundStyle(theme.ink)
                    Text(band.detail).font(.subheadline)
                }
                .studyPanel(depth: band == verdict ? .recessed : .raised)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(band == verdict ? .isSelected : [])
            }
            WardReference(title: "Keep in mind", text: score.note)
            WardReference(title: "Source", text: score.source)
            WardPracticeButton(title: score.name, notes: score.practiceNotes)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Reset") { picks = [:] }.disabled(picks.isEmpty)
            }
        }
        .safeAreaInset(edge: .bottom) {
            WardFooter {
                HStack(spacing: 10) {
                    Text(WardScores.points(score.total(picks)))
                        .font(.title.bold()).monospacedDigit()
                        .accessibilityLabel("Score \(WardScores.points(score.total(picks)))")
                    Text(verdict?.title ?? "Total score").font(.headline)
                        .accessibilityIdentifier("ward.interpretation")
                    Spacer(minLength: 0)
                }
                .foregroundStyle(theme.ink)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("ward.scoreTotal")
            }
        }
        .studyTheme(.ward)
    }
}

private struct WardReference: View {
    let title: String
    let text: String

    var body: some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                Text(text).font(.subheadline).textSelection(.enabled)
            }.studyPanel(depth: .recessed)
        }
    }
}

private struct WardPracticeButton: View {
    let title: String
    let notes: String
    @State private var showing = false

    var body: some View {
        Button("Practise this", systemImage: "sparkles") { showing = true }
            .buttonStyle(StudyButtonStyle(prominent: true))
            .sheet(isPresented: $showing) {
                NewStudySet(initial: .questions, onlyMCQ: true,
                            prefill: (title + " practice", title, notes),
                            manualQuestions: {}, saved: { _, _ in })
            }
    }
}

struct WardPocketSheet: View {
    let initial: WardPocketTab
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            WardPocketScreen(initial: initial)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
    }
}
