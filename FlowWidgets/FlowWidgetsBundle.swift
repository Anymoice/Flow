import WidgetKit
import SwiftUI
import AppIntents
import ActivityKit

@main
struct FlowWidgetsBundle: WidgetBundle {
    var body: some Widget {
        FlowTodayFocusWidget()
        FlowHeatmapGridWidget()
        FlowMilestoneCountdownWidget()
        FlowFocusLiveActivity()
        FlowFocusControlWidget()
    }
}

// MARK: - 0. Native Control Center / Lock Screen / Action Button ControlWidget (iOS 18 / 26 / 27+)

struct FlowFocusControlWidget: ControlWidget {
    let kind: String = "FlowFocusControlWidget"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: kind) {
            ControlWidgetButton(action: ToggleFocusWidgetIntent()) {
                Label("Flow 专注", systemImage: "timer")
            }
        }
        .displayName("Flow 番茄专注")
        .description("从控制中心、锁屏底部或操作按钮一键启动或暂停 Flow 专注。")
    }
}

// MARK: - 1. Interactive Home Screen & Lock Screen Today Focus Widget

struct FlowWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: FlowWidgetSummarySnapshot
}

struct FlowWidgetProvider: TimelineProvider {
    private static let sampleHeatmap: [Int] = (0..<105).map { idx in
        if idx % 7 == 5 { return 0 }
        return (idx * 3 + 1) % 5
    }

    func placeholder(in context: Context) -> FlowWidgetEntry {
        FlowWidgetEntry(
            date: Date(),
            snapshot: FlowWidgetSummarySnapshot(
                todayFocusMinutes: 75,
                dailyGoalMinutes: 150,
                pendingTasksCount: 3,
                completedTasksToday: 2,
                topTaskTitle: "梳理核心章节知识框架",
                milestoneTitle: "阶段性核心冲刺节点",
                milestoneDaysRemaining: 45,
                milestoneTargetDateText: "2027.02.06",
                todayCulturalSubtitle: "农历冬月十五",
                streakDays: 7,
                activeDaysInWindow: 42,
                recentHeatmapLevels: Self.sampleHeatmap
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (FlowWidgetEntry) -> Void) {
        let snap = FlowWidgetSummarySnapshot.load()
        completion(FlowWidgetEntry(date: Date(), snapshot: snap))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FlowWidgetEntry>) -> Void) {
        let snap = FlowWidgetSummarySnapshot.load()
        let entry = FlowWidgetEntry(date: Date(), snapshot: snap)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date().addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}

struct FlowTodayFocusWidget: Widget {
    let kind: String = "FlowTodayFocusWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FlowWidgetProvider()) { entry in
            FlowTodayWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Flow 交互式心流")
        .description("直接在桌面勾选完成首要待办、查看农历节日、一键启动番茄钟并追踪今日目标。")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular
        ])
    }
}

private struct FlowTodayWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FlowWidgetEntry

    private var progress: Double {
        let goal = Double(max(15, entry.snapshot.dailyGoalMinutes))
        return min(1.0, Double(entry.snapshot.todayFocusMinutes) / goal)
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: progress) {
                Image(systemName: "timer")
            } currentValueLabel: {
                Text("\(entry.snapshot.todayFocusMinutes)")
                    .font(.caption2.monospacedDigit())
            }
            .gaugeStyle(.accessoryCircular)

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                    Text("今日 \(entry.snapshot.todayFocusMinutes)/\(entry.snapshot.dailyGoalMinutes) 分钟")
                        .font(.caption.monospacedDigit().weight(.semibold))
                }
                Text(entry.snapshot.topTaskTitle)
                    .font(.caption2)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
            }

        case .systemMedium:
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Text("FLOW")
                            .font(.caption2.weight(.bold))
                            .tracking(1.2)
                            .foregroundStyle(.secondary)
                        if let badge = entry.snapshot.todayStatutoryBadge {
                            Text(badge)
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 3))
                        }
                        Spacer()
                        Button(intent: ToggleFocusWidgetIntent()) {
                            Label(entry.snapshot.isFocusing ? "暂停" : "专注", systemImage: entry.snapshot.isFocusing ? "pause.fill" : "play.fill")
                                .font(.caption2.weight(.bold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.primary)
                    }

                    Text("\(entry.snapshot.todayFocusMinutes) 分钟")
                        .font(.title2.monospacedDigit().weight(.bold))

                    ProgressView(value: progress)
                        .tint(.primary)

                    Text(entry.snapshot.todayCulturalSubtitle ?? "目标 \(entry.snapshot.dailyGoalMinutes)分 · 待办 \(entry.snapshot.pendingTasksCount)项")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("首要待办", systemImage: "checklist")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if entry.snapshot.pendingTasksCount > 0 {
                            Button(intent: CompleteTopTaskWidgetIntent()) {
                                Image(systemName: "checkmark.circle")
                                    .font(.subheadline)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text(entry.snapshot.topTaskTitle)
                        .font(.footnote.weight(.medium))
                        .lineLimit(2)

                    Spacer(minLength: 0)

                    if let msTitle = entry.snapshot.milestoneTitle,
                       let msDays = entry.snapshot.milestoneDaysRemaining {
                        Text("\(msTitle) · \(msDays >= 0 ? "D-\(msDays)" : "D+\(abs(msDays))")")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("今日已完成 \(entry.snapshot.completedTasksToday) 项")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Text("FLOW")
                        .font(.caption2.weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(.secondary)
                    if let badge = entry.snapshot.todayStatutoryBadge {
                        Text(badge)
                            .font(.system(size: 8.5, weight: .bold))
                            .padding(.horizontal, 3.5)
                            .padding(.vertical, 1)
                            .background(Color.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 3))
                    }
                    Spacer()
                    Button(intent: ToggleFocusWidgetIntent()) {
                        Image(systemName: entry.snapshot.isFocusing ? "pause.circle.fill" : "play.circle.fill")
                            .font(.title3)
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 2)

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(entry.snapshot.todayFocusMinutes)")
                        .font(.system(size: 28, weight: .bold).monospacedDigit())
                    Text("分钟")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ProgressView(value: progress)
                    .tint(.primary)

                HStack(spacing: 4) {
                    if entry.snapshot.pendingTasksCount > 0 {
                        Button(intent: CompleteTopTaskWidgetIntent()) {
                            Image(systemName: "circle")
                                .font(.caption2)
                        }
                        .buttonStyle(.plain)
                    }
                    Text(entry.snapshot.topTaskTitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

// MARK: - 2. v0.6.0 Monochrome Focus Heatmap Grid Widget (Small 7-Week / Medium 15-Week)

struct FlowHeatmapGridWidget: Widget {
    let kind: String = "FlowHeatmapGridWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FlowWidgetProvider()) { entry in
            FlowHeatmapWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Flow 专注热力点阵")
        .description("以极简 5 级黑白点阵在主屏幕展示近 7 周或近 15 周的心流连续性与 Streak 天数。")
        .supportedFamilies([
            .systemSmall,
            .systemMedium
        ])
    }
}

private struct FlowHeatmapWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    let entry: FlowWidgetEntry

    private func cellColor(for level: Int) -> Color {
        let base = colorScheme == .dark ? Color.white : Color.black
        switch level {
        case 0: return base.opacity(colorScheme == .dark ? 0.10 : 0.06)
        case 1: return base.opacity(0.24)
        case 2: return base.opacity(0.46)
        case 3: return base.opacity(0.72)
        default: return base.opacity(0.95)
        }
    }

    private func paddedLevels(count: Int) -> [Int] {
        let raw = entry.snapshot.recentHeatmapLevels
        if raw.count >= count {
            return Array(raw.suffix(count))
        }
        return Array(repeating: 0, count: count - raw.count) + raw
    }

    var body: some View {
        let isMedium = (family == .systemMedium)
        let columnsCount = isMedium ? 15 : 7
        let cellCount = columnsCount * 7
        let cells = paddedLevels(count: cellCount)
        let cellSize: CGFloat = isMedium ? 11.5 : 11.0
        let cellSpacing: CGFloat = isMedium ? 4.0 : 3.5
        let rows = Array(repeating: GridItem(.fixed(cellSize), spacing: cellSpacing), count: 7)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(isMedium ? "FLOW · 近 15 周心流点阵" : "FLOW 热力")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                HStack(spacing: 3) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 9.5, weight: .bold))
                    Text("\(entry.snapshot.streakDays)天")
                        .font(.caption2.monospacedDigit().weight(.bold))
                }
                .foregroundStyle(.primary)
            }

            LazyHGrid(rows: rows, spacing: cellSpacing) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, lv in
                    RoundedRectangle(cornerRadius: 2.6, style: .continuous)
                        .fill(cellColor(for: lv))
                        .frame(width: cellSize, height: cellSize)
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)

            if isMedium {
                HStack {
                    Text("今日已专注 \(entry.snapshot.todayFocusMinutes) 分钟")
                        .font(.caption2.monospacedDigit().weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    HStack(spacing: 3) {
                        ForEach(0..<5, id: \.self) { lv in
                            RoundedRectangle(cornerRadius: 1.8)
                                .fill(cellColor(for: lv))
                                .frame(width: 7.5, height: 7.5)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 3. Monochrome Milestone Countdown Widget

struct FlowMilestoneCountdownWidget: Widget {
    let kind: String = "FlowMilestoneCountdownWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FlowWidgetProvider()) { entry in
            FlowMilestoneWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Flow 目标倒数日")
        .description("以极简黑白排版在桌面或锁屏展示核心目标节点倒计时。")
        .supportedFamilies([
            .systemSmall,
            .accessoryRectangular
        ])
    }
}

private struct FlowMilestoneWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FlowWidgetEntry

    var body: some View {
        let title = entry.snapshot.milestoneTitle ?? "在 Flow 设置目标节点"
        let days = entry.snapshot.milestoneDaysRemaining ?? 0
        let dayText = days >= 0 ? "D-\(days)" : "D+\(abs(days))"

        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(title, systemImage: "flag.checkered")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Text("\(dayText) 天 · 今日专注 \(entry.snapshot.todayFocusMinutes)分")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "flag.checkered")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let dt = entry.snapshot.milestoneTargetDateText {
                        Text(dt)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 2)

                Text(dayText)
                    .font(.system(size: 32, weight: .bold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
            }
        }
    }
}

// MARK: - 4. Interactive Dynamic Island & Lock Screen Live Activity (Zero-Unlock Pause/Resume & Complete)

struct FlowFocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlowFocusAttributes.self) { context in
            LockScreenLiveActivityBanner(state: context.state, modeLabel: context.attributes.modeLabel)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(context.state.isPaused ? Color.orange : Color.primary)
                            .frame(width: 7, height: 7)
                        Text(context.state.phaseTitle)
                            .font(.caption.weight(.semibold))
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    LiveTimerText(state: context.state, font: .title3.monospacedDigit().weight(.semibold))
                }

                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(context.state.taskTitle)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                Text("\(context.state.category) · 第 \(context.state.cycleIndex)/\(context.state.totalCycles) 轮")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 6)

                            HStack(spacing: 8) {
                                Button(intent: PauseResumeLiveActivityIntent()) {
                                    Image(systemName: context.state.isPaused ? "play.fill" : "pause.fill")
                                        .font(.caption.weight(.bold))
                                        .frame(width: 28, height: 28)
                                }
                                .buttonStyle(.bordered)

                                Button(intent: CompleteLiveActivityPhaseIntent()) {
                                    Image(systemName: context.state.isBreakPhase ? "forward.end.fill" : "checkmark")
                                        .font(.caption.weight(.bold))
                                        .frame(width: 28, height: 28)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.primary)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: context.state.isPaused ? "pause.circle.fill" : "timer")
                    .font(.caption)
            } compactTrailing: {
                LiveTimerText(state: context.state, font: .caption2.monospacedDigit().weight(.semibold))
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "timer")
                    .font(.caption2)
            }
        }
    }
}

private struct LockScreenLiveActivityBanner: View {
    let state: FlowFocusAttributes.ContentState
    let modeLabel: String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(state.isPaused ? Color.orange : Color.primary)
                        .frame(width: 7, height: 7)
                    Text("FLOW · \(state.phaseTitle)")
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                }

                Text(state.taskTitle)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                Text("\(state.category) · 循环 \(state.cycleIndex)/\(state.totalCycles) · \(modeLabel)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 6)

            LiveTimerText(state: state, font: .system(size: 24, weight: .light).monospacedDigit())

            HStack(spacing: 6) {
                Button(intent: PauseResumeLiveActivityIntent()) {
                    Image(systemName: state.isPaused ? "play.fill" : "pause.fill")
                        .font(.caption.weight(.bold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.bordered)

                Button(intent: CompleteLiveActivityPhaseIntent()) {
                    Image(systemName: state.isBreakPhase ? "forward.end.fill" : "checkmark")
                        .font(.caption.weight(.bold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.borderedProminent)
                .tint(.primary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }
}

private struct LiveTimerText: View {
    let state: FlowFocusAttributes.ContentState
    let font: Font

    private var timerRange: ClosedRange<Date> {
        let safeEnd = max(state.startDate.addingTimeInterval(1), state.endDate)
        return state.startDate...safeEnd
    }

    private func formatStatic(_ secs: Int) -> String {
        let clamped = max(0, secs)
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    var body: some View {
        if state.isPaused {
            Text(formatStatic(state.pausedRemainingSeconds))
                .font(font)
                .multilineTextAlignment(.trailing)
        } else {
            Text(timerInterval: timerRange, countsDown: state.countsDown)
                .font(font)
                .multilineTextAlignment(.trailing)
        }
    }
}
