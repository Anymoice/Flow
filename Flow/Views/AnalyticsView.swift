import SwiftUI
import UIKit
import Charts

struct AnalyticsView: View {
    @EnvironmentObject private var store: FlowStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedRange: AnalyticsRange = .month

    private var validAllSessions: [FocusSession] {
        AnalyticsEngine.validSessions(
            from: store.sessions,
            minimumValidMinutes: store.preferences.minimumValidMinutes
        )
    }

    private var rangedSessions: [FocusSession] {
        AnalyticsEngine.filterSessions(
            validAllSessions,
            in: selectedRange,
            referenceDate: store.now
        )
    }

    private var totalMinutesInRange: Int {
        Int(round(Double(rangedSessions.reduce(0) { $0 + $1.durationSeconds }) / 60.0))
    }

    private var completionRateText: String {
        let allInRange = AnalyticsEngine.filterSessions(store.sessions, in: selectedRange, referenceDate: store.now)
        guard !allInRange.isEmpty else { return "100%" }
        let completedCount = allInRange.filter { $0.status == .completed }.count
        let pct = Int(round(Double(completedCount) / Double(allInRange.count) * 100.0))
        return "\(pct)%"
    }

    private var hourlyBuckets: [HourlyFocusBucket] {
        AnalyticsEngine.hourlyDistribution(sessions: rangedSessions)
    }

    private var categoryStats: [CategoryFocusStat] {
        AnalyticsEngine.categoryBreakdown(sessions: rangedSessions)
    }

    private var heatmapCells: [HeatmapDayCell] {
        AnalyticsEngine.heatmapGrid(sessions: validAllSessions, referenceDate: store.now, daysCount: 84)
    }

    private var calibrationRows: [TaskCalibrationRow] {
        AnalyticsEngine.taskCalibration(
            tasks: store.tasks,
            sessions: validAllSessions,
            focusMinutesPerPomodoro: store.preferences.focusMinutes
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("统计周期", selection: $selectedRange) {
                        ForEach(AnalyticsRange.allCases) { range in
                            Text(range.rawValue).tag(range)
                        }
                    }
                    .pickerStyle(.segmented)

                    kpiGridSection

                    heatmapCardSection

                    categoryBreakdownCardSection

                    hourlyDistributionCardSection

                    calibrationCardSection
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("专注可视化")
        }
    }

    private var kpiGridSection: some View {
        let peakLabel = AnalyticsEngine.peakFocusWindowLabel(from: hourlyBuckets)
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            KPICard(title: "累计专注时长", value: FlowTheme.formatDurationMinutes(totalMinutesInRange), tint: FlowTheme.accent)
            KPICard(title: "有效专注次数", value: "\(rangedSessions.count) 次", tint: FlowTheme.violet)
            KPICard(title: "番茄完成率", value: completionRateText, tint: FlowTheme.emerald)
            KPICard(title: "黄金专注窗口", value: peakLabel, tint: FlowTheme.coral)
        }
    }

    private var heatmapCardSection: some View {
        let rows = Array(repeating: GridItem(.fixed(15), spacing: 5), count: 7)
        let activeDays = heatmapCells.filter { $0.minutes > 0 }.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("近 12 周专注热力图")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("活跃 \(activeDays) 天")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: rows, spacing: 5) {
                    ForEach(heatmapCells) { cell in
                        RoundedRectangle(cornerRadius: 3.5)
                            .fill(FlowTheme.heatmapColor(level: cell.intensityLevel, colorScheme: colorScheme))
                            .frame(width: 15, height: 15)
                    }
                }
                .padding(.vertical, 2)
            }

            HStack(spacing: 5) {
                Text("少")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                ForEach(0..<5, id: \.self) { lv in
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(FlowTheme.heatmapColor(level: lv, colorScheme: colorScheme))
                        .frame(width: 11, height: 11)
                }
                Text("多")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("跨午夜会话已按自然日自动切分")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var categoryBreakdownCardSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("科目 / 分类投入占比")
                .font(.subheadline.weight(.semibold))

            if categoryStats.isEmpty {
                Text("当前周期暂无专注记录")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 18)
            } else {
                HStack(spacing: 16) {
                    Chart(categoryStats) { item in
                        SectorMark(
                            angle: .value("分钟", item.minutes),
                            innerRadius: .ratio(0.62),
                            angularInset: 1.5
                        )
                        .foregroundStyle(FlowTheme.categoryColor(item.category))
                        .cornerRadius(4)
                    }
                    .frame(width: 130, height: 130)

                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(categoryStats) { stat in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(FlowTheme.categoryColor(stat.category))
                                    .frame(width: 8, height: 8)
                                Text(stat.category)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                Spacer()
                                Text("\(Int(round(stat.percentage)))%")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                Text("(\(stat.minutes)分)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var hourlyDistributionCardSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("24 小时专注时段分布")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("单位：分钟")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Chart(hourlyBuckets) { bucket in
                BarMark(
                    x: .value("小时", bucket.hour),
                    y: .value("分钟", bucket.minutes)
                )
                .foregroundStyle(FlowTheme.accent.gradient)
                .cornerRadius(3)
            }
            .chartXScale(domain: 0...23)
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let hr = value.as(Int.self) {
                            Text("\(hr)时")
                                .font(.caption2)
                        }
                    }
                }
            }
            .frame(height: 150)
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var calibrationCardSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("预估 vs 实际耗时校准")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("辅助优化拆解颗粒度")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if calibrationRows.isEmpty {
                Text("完成绑定待办的专注后，这里会显示预估偏差。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(calibrationRows.prefix(6)) { row in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(row.title)
                                .font(.footnote.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            let diff = row.deltaMinutes
                            Text(diff == 0 ? "精准吻合" : (diff > 0 ? "超出 \(diff)分" : "提前 \(abs(diff))分"))
                                .font(.caption2.monospacedDigit().weight(.medium))
                                .foregroundStyle(diff > 15 ? FlowTheme.coral : FlowTheme.emerald)
                        }

                        HStack(spacing: 10) {
                            Text("预估 \(row.estimatedMinutes)分")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text("实际 \(row.actualMinutes)分")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.primary)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct KPICard: View {
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}
