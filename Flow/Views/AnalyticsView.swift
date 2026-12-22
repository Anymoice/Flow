import SwiftUI
import UIKit
import Charts

struct AnalyticsView: View {
    @EnvironmentObject private var store: FlowStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedRange: AnalyticsRange = .month
    @State private var inspectedHour: Int?
    @State private var posterImage: Image?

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

                    hourlyInteractiveChartSection

                    calibrationCardSection
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("专注统计")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if let poster = posterImage {
                            ShareLink(
                                item: poster,
                                preview: SharePreview("Flow 专注战报", image: poster)
                            ) {
                                Label("分享黑白极简专注海报", systemImage: "photo")
                            }
                        }

                        if let icsURL = writeTemporaryExportFile(
                            fileName: "Flow-Schedule.ics",
                            contents: FlowExportFormatter.generateICS(blocks: store.timeBlocks, sessions: validAllSessions)
                        ) {
                            ShareLink(item: icsURL) {
                                Label("导出标准日历文件 (.ics)", systemImage: "calendar")
                            }
                        }

                        if let csvURL = writeTemporaryExportFile(
                            fileName: "Flow-Sessions.csv",
                            contents: FlowExportFormatter.generateCSV(sessions: validAllSessions)
                        ) {
                            ShareLink(item: csvURL) {
                                Label("导出统计明细表 (.csv)", systemImage: "tablecells")
                            }
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            .onAppear { refreshSharePoster() }
            .onChange(of: selectedRange) { _, _ in refreshSharePoster() }
            .onChange(of: store.sessions.count) { _, _ in refreshSharePoster() }
        }
    }

    @MainActor private func refreshSharePoster() {
        let peak = AnalyticsEngine.peakFocusWindowLabel(from: hourlyBuckets)
        let card = FocusReportPosterCard(
            userName: store.profile.displayName,
            rangeTitle: selectedRange.rawValue,
            totalDurationText: FlowTheme.formatDurationMinutes(totalMinutesInRange),
            sessionCount: rangedSessions.count,
            peakWindow: peak,
            topCategory: categoryStats.first?.category ?? "核心专注"
        )
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3.0
        if let uiImage = renderer.uiImage {
            posterImage = Image(uiImage: uiImage)
        }
    }

    private func writeTemporaryExportFile(fileName: String, contents: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try contents.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    private var kpiGridSection: some View {
        let peakLabel = AnalyticsEngine.peakFocusWindowLabel(from: hourlyBuckets)
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            KPICard(title: "累计专注时长", value: FlowTheme.formatDurationMinutes(totalMinutesInRange))
            KPICard(title: "有效专注会话", value: "\(rangedSessions.count) 次")
            KPICard(title: "专注完成率", value: completionRateText)
            KPICard(title: "黄金心流时段", value: peakLabel)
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
                    .font(.caption.monospacedDigit())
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
                Text("跨午夜自动按自然日切分")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var categoryBreakdownCardSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("分类投入占比")
                .font(.subheadline.weight(.semibold))

            if categoryStats.isEmpty {
                Text("当前周期暂无专注记录")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 16)
            } else {
                HStack(spacing: 16) {
                    Chart(categoryStats) { item in
                        SectorMark(
                            angle: .value("分钟", item.minutes),
                            innerRadius: .ratio(0.64),
                            angularInset: 1.5
                        )
                        .foregroundStyle(FlowTheme.categoryColor(item.category))
                        .cornerRadius(3)
                    }
                    .frame(width: 128, height: 128)

                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(categoryStats) { stat in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(FlowTheme.categoryColor(stat.category))
                                    .frame(width: 7, height: 7)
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
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var hourlyInteractiveChartSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("24 小时专注分布")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let hr = inspectedHour, hr >= 0 && hr < hourlyBuckets.count {
                    Text(String(format: "%02d:00 · 累计 %d 分钟", hr, hourlyBuckets[hr].minutes))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.primary)
                } else {
                    Text("按住图表滑动可检视单小时数据")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Chart(hourlyBuckets) { bucket in
                BarMark(
                    x: .value("小时", bucket.hour),
                    y: .value("分钟", bucket.minutes)
                )
                .foregroundStyle(
                    inspectedHour == bucket.hour
                        ? FlowTheme.coral
                        : Color.primary.opacity(0.82)
                )
                .cornerRadius(2.5)

                if inspectedHour == bucket.hour {
                    RuleMark(x: .value("选中", bucket.hour))
                        .foregroundStyle(Color.secondary.opacity(0.4))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .chartXSelection(value: $inspectedHour)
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
            .frame(height: 156)
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var calibrationCardSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("预估 vs 实际耗时校准")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("优化任务拆解颗粒度")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if calibrationRows.isEmpty {
                Text("完成绑定待办的专注后，这里会自动计算预估偏差。")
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
                                .foregroundStyle(diff > 15 ? FlowTheme.coral : .secondary)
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
                    .padding(.vertical, 5)
                }
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct KPICard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Monochrome high-design poster card rendered via native SwiftUI ImageRenderer
private struct FocusReportPosterCard: View {
    let userName: String
    let rangeTitle: String
    let totalDurationText: String
    let sessionCount: Int
    let peakWindow: String
    let topCategory: String

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                FlowMonochromeIconPreview(forceDark: true, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("FLOW FOCUS REPORT")
                        .font(.caption2.weight(.bold))
                        .tracking(1.4)
                        .foregroundStyle(.secondary)
                    Text("\(userName) · \(rangeTitle)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }
                Spacer()
            }

            Divider()
                .overlay(Color.white.opacity(0.15))

            VStack(alignment: .leading, spacing: 4) {
                Text("累计心流时长")
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.65))
                Text(totalDurationText)
                    .font(.system(size: 34, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
            }

            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("专注轮次")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.6))
                    Text("\(sessionCount) 次")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("黄金窗口")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.6))
                    Text(peakWindow)
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("核心投入")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.6))
                    Text(topCategory)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }
            }

            Text("Built with Apple Native SwiftUI · Flow v0.2")
                .font(.caption2)
                .foregroundStyle(Color.white.opacity(0.45))
                .padding(.top, 4)
        }
        .padding(24)
        .frame(width: 340)
        .background(Color(white: 0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
