import CryptoKit
import SwiftUI

extension AccuracyItem {
    var fingerprint: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self) else { return "" }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

extension StudyHistory {
    func verification(for item: AccuracyItem) -> VerificationReport? {
        verificationEntry(for: item.fingerprint)?.report
    }

    func verificationEntry(for fingerprint: String) -> SavedVerification? {
        guard let entry = snapshot.verification?[fingerprint], entry.report.version == VerificationReport.serverVersion,
              Date.now.timeIntervalSince(entry.date) < LibraryAccuracyPolicy.reportLifetime else { return nil }
        return entry
    }

    func record(_ pairs: [(AccuracyItem, VerificationReport)]) {
        guard !pairs.isEmpty else { return }
        update { state in
            let now = Date.now
            var records = (state.verification ?? [:]).filter { key, item in
                item.report.version == VerificationReport.serverVersion &&
                    now.timeIntervalSince(item.date) < LibraryAccuracyPolicy.reportLifetime
            }
            for (item, report) in pairs {
                let key = item.fingerprint
                if let prior = records[key], prior.report.version == report.version, prior.report.complete == true,
                   report.complete != true { continue }
                records[key] = SavedVerification(report: report)
            }
            state.verification = records
        }
    }
}

struct AccuracyControl: View {
    let item: AccuracyItem
    var label: String? = nil
    var iconOnly = false
    @Environment(StudyHistory.self) private var history
    @Environment(\.studyTheme) private var theme
    @State private var open = false
    @State private var request: UUID?
    @State private var error: String?

    private var current: VerificationReport? { history.verification(for: item) }

    var body: some View {
        let title = label ?? current?.displayTitle ?? "Check accuracy"
        Button {
            request = nil
            error = nil
            open = true
        } label: {
            let icon = current?.displayGrade.symbol ?? "checkmark.shield"
            if iconOnly { Label(title, systemImage: icon).labelStyle(.iconOnly) }
            else { Label(title, systemImage: icon) }
        }
        .buttonStyle(StudyButtonStyle(compact: true))
        .accessibilityLabel(title)
        .accessibilityIdentifier("accuracy.control")
        .sheet(isPresented: $open) {
            NavigationStack {
                VStack(spacing: 0) {
                    StudyPage(title: "Accuracy", artwork: .accuracy, artPlacement: .active) {
                        AccuracyReportView(report: current ?? .offline(item))
                        DisclosureGroup("What’s sent") {
                            Text("Opus receives this item and any attached lecture excerpt. Reference searches use standard medical terms.")
                                .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                        }
                        .font(.subheadline.weight(.semibold))
                        .studyPanel(depth: .recessed)
                    }
                    StudyActionArea {
                        VStack(alignment: .leading, spacing: 7) {
                            if let error {
                                Label(error, systemImage: "exclamationmark.circle")
                                    .font(.footnote).foregroundStyle(theme.ink)
                            }
                            if request != nil {
                                HStack {
                                    ProgressView("Checking…").font(.subheadline)
                                    Spacer()
                                    Button("Stop", systemImage: "stop.circle") { request = nil }
                                        .buttonStyle(StudyButtonStyle(compact: true))
                                }
                            } else {
                                Button("Check with Opus", systemImage: "sparkles") {
                                    error = nil
                                    request = UUID()
                                }
                                .buttonStyle(StudyButtonStyle(prominent: true))
                            }
                        }
                    }
                }
                .background(theme.canvas.ignoresSafeArea())
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { open = false } } }
            }
            .studyTheme(theme)
            .task(id: request) {
                guard let id = request else { return }
                do {
                    let report = try await StudyAssistant.check(item)
                    try Task.checkCancellation()
                    guard id == request else { return }
                    history.record([(item, report)])
                } catch {
                    guard !Task.isCancelled, id == request else { return }
                    self.error = error.localizedDescription
                }
                if id == request { request = nil }
            }
            .onDisappear { request = nil }
        }
    }
}

struct AccuracyReportView: View {
    let report: VerificationReport
    @Environment(\.studyTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            StudyHeading(title: report.displayTitle, icon: report.displayGrade.symbol, font: .title3.bold())
                .foregroundStyle(report.displayGrade == .flagged ? theme.ink : Color.primary)
            if report.risk != nil {
                Text(report.fromLecture ? "Opus reviewed this item with its source material." : "Opus reviewed this item.")
                    .font(.subheadline)
                    .foregroundStyle(StudyPalette.secondaryInk)
                    .accessibilityIdentifier("accuracy.result")
            } else {
                Text(report.displayGrade == .flagged
                    ? "A rule check found a concern. Opus review is pending."
                    : "Rule checks are available below. Opus review is pending.")
                    .font(.subheadline)
                    .foregroundStyle(StudyPalette.secondaryInk)
            }
            if report.risk != nil && report.complete == false {
                Label("Some checks are incomplete.", systemImage: "clock")
                    .font(.subheadline)
                    .foregroundStyle(StudyPalette.secondaryInk)
            }
            if let review = report.modelReview {
                Label("\(min(1, max(0, review.independentFamilies))) of \(max(3, review.requiredFamilies)) independent model families passed",
                      systemImage: "person.2.circle")
                    .font(.footnote)
                    .foregroundStyle(StudyPalette.secondaryInk)
            }
            ForEach(Array(report.issues.enumerated()), id: \.offset) { _, finding in
                VStack(alignment: .leading, spacing: 4) {
                    Label(finding.layer, systemImage: "exclamationmark.circle").font(.headline)
                    Text(finding.detail).font(.subheadline)
                }.studyPanel(depth: .recessed)
            }
            DisclosureGroup {
                ForEach(report.layers, id: \.name) { layer in
                    VStack(alignment: .leading, spacing: 4) {
                        Label(layer.name, systemImage: "circle.dotted").font(.subheadline.weight(.semibold))
                        Text(layer.detail).font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5)
                }
                if report.cacheHit == true {
                    Text("Used a recent check for this item.")
                        .font(.subheadline).foregroundStyle(StudyPalette.secondaryInk)
                }
                Text("Opus review and blind answering use one model family. The original Checked and Verified grades require three passing families.")
                    .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
            } label: { Label("Verification layers", systemImage: "square.stack") }
            if let reasons = report.reasons, !reasons.isEmpty {
                DisclosureGroup {
                    ForEach(Array(reasons.enumerated()), id: \.offset) { _, reason in
                        Text(reason).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
                    }
                } label: { Label("Why this grade", systemImage: "info.circle") }
            }
            if let quotes = report.quotes, !quotes.isEmpty {
                DisclosureGroup {
                    ForEach(Array(quotes.enumerated()), id: \.offset) { _, quote in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(quote.passage).font(.subheadline)
                            if let url = URL(string: quote.url), url.scheme == "https" {
                                Link(quote.title, destination: url).font(.footnote)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
                    }
                    if quotes.contains(where: { URL(string: $0.url)?.host == "www.cdc.gov" }) {
                        Text("CDC material is available free on the CDC website. Use of the material does not imply U.S. government endorsement.")
                            .font(.footnote).foregroundStyle(StudyPalette.secondaryInk)
                    }
                } label: { Label("Proof excerpts", systemImage: "quote.bubble") }
            }
            if !report.references.isEmpty {
                DisclosureGroup {
                    ForEach(report.references, id: \.self) { ref in
                        if let url = URL(string: ref.url), url.scheme == "https" {
                            Link(destination: url) {
                                Label(ref.title, systemImage: "link").frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                } label: { Label("References", systemImage: "books.vertical") }
            }
        }.studyPanel(depth: .recessed)
    }
}

extension VerificationReport.Grade {
    var symbol: String {
        switch self {
        case .unchecked: "shield"
        case .check: "questionmark.circle"
        case .flagged: "exclamationmark.shield"
        case .checked: "checkmark.shield"
        case .verified: "checkmark.seal.fill"
        }
    }
}
