import ActivityKit
import SwiftUI
import WidgetKit

@main
struct StudyWidgets: WidgetBundle {
    var body: some Widget {
        StudyDashboardWidget()
        FocusLiveActivity()
    }
}

private struct DashboardEntry: TimelineEntry {
    let date: Date
    let snapshot: StudyWidgetSnapshot
}

private struct StudyTimeline: TimelineProvider {
    func placeholder(in context: Context) -> DashboardEntry {
        DashboardEntry(date: .now, snapshot: StudyWidgetSnapshot(studyDate: .now, completed: 12, due: 6,
                                                                 streak: 3, mostRecentStudy: .now))
    }

    func getSnapshot(in context: Context, completion: @escaping (DashboardEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DashboardEntry>) -> Void) {
        let now = Date.now
        let snapshot = StudyWidgetStore.read() ?? StudyWidgetSnapshot()
        let tomorrow = Calendar.current.startOfDay(for: now.addingTimeInterval(30 * 3600))
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? tomorrow
        let reviewTimes = snapshot.upcoming.map(\.date).filter { $0 > now && $0 < midnight }.prefix(12)
        let entries = [now] + Array(reviewTimes) + [midnight]
        completion(Timeline(entries: entries.map { DashboardEntry(date: $0, snapshot: snapshot) },
                            policy: .after(midnight.addingTimeInterval(60))))
    }

    private func entry() -> DashboardEntry {
        DashboardEntry(date: .now, snapshot: StudyWidgetStore.read() ?? StudyWidgetSnapshot())
    }
}

private struct StudyDashboardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: StudyWidgetStore.kind, provider: StudyTimeline()) { entry in
            DashboardView(entry: entry)
                .containerBackground(for: .widget) { WidgetTone.background }
        }
        .configurationDisplayName("Study at a glance")
        .description("See cards due, your study goal, and your exam countdown.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct DashboardView: View {
    let entry: DashboardEntry
    @Environment(\.widgetFamily) private var family

    private var snapshot: StudyWidgetSnapshot { entry.snapshot }
    private var due: Int { snapshot.due(at: entry.date) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Stethoscore", systemImage: "waveform.path.ecg.rectangle")
                .font(.caption.weight(.semibold)).foregroundStyle(WidgetTone.accent)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if family == .systemMedium {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    dueMetric
                    Divider().frame(height: 35)
                    goalMetric
                    if let days = snapshot.examDays(from: entry.date) {
                        Divider().frame(height: 35)
                        metric(days == 0 ? "Today" : "\(days)d", label: "To exam")
                    } else if snapshot.activeStreak(on: entry.date) > 0 {
                        Divider().frame(height: 35)
                        metric("\(snapshot.activeStreak(on: entry.date))d", label: "Streak")
                    }
                }
                Spacer(minLength: 2)
                HStack(spacing: 8) {
                    widgetLink("Review", icon: "rectangle.on.rectangle", route: .cards)
                    widgetLink("Focus", icon: "timer", route: .focus)
                }
            } else {
                dueMetric
                ProgressView(value: Double(min(snapshot.completed(on: entry.date), snapshot.goal)),
                             total: Double(max(1, snapshot.goal)))
                    .tint(WidgetTone.accent)
                    .accessibilityLabel("Daily study goal")
                Text("\(snapshot.completed(on: entry.date))/\(snapshot.goal) studied")
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .widgetURL(StudySystemRoute.cards.url)
        .privacySensitive()
    }

    private var dueMetric: some View { metric("\(due)", label: "Cards due") }

    private var goalMetric: some View {
        metric("\(snapshot.completed(on: entry.date))/\(snapshot.goal)", label: "Studied today")
    }

    private func metric(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func widgetLink(_ title: String, icon: String, route: StudySystemRoute) -> some View {
        Link(destination: route.url) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .padding(.vertical, 5).padding(.horizontal, 10)
                .background(WidgetTone.accent.opacity(0.14), in: Capsule())
        }.foregroundStyle(WidgetTone.accent)
    }
}

private struct FocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StudyFocusAttributes.self) { context in
            HStack(spacing: 14) {
                Image(systemName: context.state.isBreak ? "moon" : "timer")
                    .font(.title2).foregroundStyle(WidgetTone.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(phaseTitle(context.state)).font(.headline)
                    Text("Block \(context.state.block) of 4").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                countdown(context.state).font(.title2.monospacedDigit().bold())
            }
            .padding(16)
            .activityBackgroundTint(WidgetTone.background)
            .widgetURL(StudySystemRoute.focus.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.state.isBreak ? "moon" : "timer")
                        .foregroundStyle(WidgetTone.accent)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    countdown(context.state).font(.headline.monospacedDigit())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("\(phaseTitle(context.state)) · Block \(context.state.block) of 4")
                        .font(.caption.weight(.semibold))
                }
            } compactLeading: {
                Image(systemName: context.state.isBreak ? "moon" : "timer").foregroundStyle(WidgetTone.accent)
            } compactTrailing: {
                countdown(context.state).font(.caption.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
            } minimal: {
                Image(systemName: context.state.isBreak ? "moon" : "timer").foregroundStyle(WidgetTone.accent)
            }
            .widgetURL(StudySystemRoute.focus.url)
        }
    }

    private func phaseTitle(_ state: StudyFocusAttributes.ContentState) -> String {
        if state.pausedSeconds > 0 { return "Focus paused" }
        return state.isBreak ? "Study break" : "Focus session"
    }

    @ViewBuilder private func countdown(_ state: StudyFocusAttributes.ContentState) -> some View {
        if let deadline = state.deadline {
            Text(timerInterval: min(Date.now, deadline)...deadline, countsDown: true).multilineTextAlignment(.trailing)
                .fixedSize(horizontal: true, vertical: false)
        } else {
            Text(String(format: "%d:%02d", state.pausedSeconds / 60, state.pausedSeconds % 60))
        }
    }
}

private enum WidgetTone {
    static let background = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 0.10, green: 0.17, blue: 0.19, alpha: 1)
            : UIColor(red: 0.91, green: 0.95, blue: 0.95, alpha: 1)
    })
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 0.63, green: 0.84, blue: 0.81, alpha: 1)
            : UIColor(red: 0.18, green: 0.39, blue: 0.41, alpha: 1)
    })
}
