import SwiftUI
import UIKit
import Charts

struct AnalyticsView: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedRange: AnalyticsRange = .month
    @State private var inspectedHour: Int?
    @State private var snapshot: AnalyticsDashboardSnapshot = .empty
    @State private var showingExportSheet = false

    private var memoKey: String {
        "\(store.dataRevision)-\(selectedRange.rawValue)"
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
                    weekOverWeekTrendCard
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
                    Button {
                        showingExportSheet = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("导出周报 PDF、海报与统计表")
                }
            }
            .task(id: memoKey) {
                recomputeSnapshot()
            }
            .sheet(isPresented: $showingExportSheet) {
                AnalyticsExportSheet(
                    selectedRange: selectedRange,
                    snapshot: snapshot
                )
            }
        }
    }

    private func recomputeSnapshot() {
        snapshot = AnalyticsEngine.buildDashboardSnapshot(
            tasks: store.tasks,
            allSessions: store.sessions,
            range: selectedRange,
            minimumValidMinutes: store.preferences.minimumValidMinutes,
            focusMinutesPerPomodoro: store.preferences.focusMinutes
        )
    }

    private var kpiGridSection: some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            KPICard(title: "累计专注时长", value: FlowTheme.formatDurationMinutes(snapshot.totalMinutesInRange))
            KPICard(title: "连续专注 Streak", value: "\(snapshot.currentStreakDays) 天 (最高 \(snapshot.bestStreakDays))")
            KPICard(title: "有效会话 / 完成率", value: "\(snapshot.sessionCountInRange) 次 · \(snapshot.completionRateText)")
            KPICard(title: "黄金心流 · 均分", value: "\(snapshot.peakWindowLabel) · \(snapshot.averageRatingText)")
        }
    }

    private var weekOverWeekTrendCard: some View {
        let diff = snapshot.currentWeekTotalMinutes - snapshot.previousWeekTotalMinutes
        let diffLabel: String
        if diff > 0 {
            diffLabel = "较前7天 +\(diff) 分钟"
        } else if diff < 0 {
            diffLabel = "较前7天 \(diff) 分钟"
        } else {
            diffLabel = "与前7天持平"
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("近 7 天 vs 前 7 天趋势")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(diffLabel)
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(diff >= 0 ? .primary : .secondary)
            }

            Chart {
                ForEach(snapshot.weeklyComparison) { pt in
                    LineMark(
                        x: .value("日期", pt.weekdayLabel),
                        y: .value("分钟", pt.previousWeekMinutes),
                        series: .value("周期", "前 7 天")
                    )
                    .foregroundStyle(Color.secondary.opacity(0.45))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .interpolationMethod(.catmullRom)

                    AreaMark(
                        x: .value("日期", pt.weekdayLabel),
                        y: .value("分钟", pt.currentWeekMinutes),
                        series: .value("周期", "近 7 天")
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.primary.opacity(0.20), Color.primary.opacity(0.01)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("日期", pt.weekdayLabel),
                        y: .value("分钟", pt.currentWeekMinutes),
                        series: .value("周期", "近 7 天")
                    )
                    .foregroundStyle(Color.primary)
                    .lineStyle(StrokeStyle(lineWidth: 2.2))
                    .interpolationMethod(.catmullRom)

                    PointMark(
                        x: .value("日期", pt.weekdayLabel),
                        y: .value("分钟", pt.currentWeekMinutes)
                    )
                    .foregroundStyle(Color.primary)
                    .symbolSize(24)
                }
            }
            .frame(height: 152)

            HStack(spacing: 16) {
                HStack(spacing: 5) {
                    Capsule().fill(Color.primary).frame(width: 14, height: 3)
                    Text("近 7 天 (\(FlowTheme.formatDurationMinutes(snapshot.currentWeekTotalMinutes)))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 5) {
                    Capsule().fill(Color.secondary.opacity(0.5)).frame(width: 14, height: 2)
                    Text("前 7 天 (\(FlowTheme.formatDurationMinutes(snapshot.previousWeekTotalMinutes)))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .flowGlassCard(cornerRadius: 16)
    }

    private var heatmapCardSection: some View {
        let rows = Array(repeating: GridItem(.fixed(15), spacing: 5), count: 7)
        let activeDays = snapshot.heatmapCells.filter { $0.minutes > 0 }.count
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
                    ForEach(snapshot.heatmapCells) { cell in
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
        .flowGlassCard(cornerRadius: 16)
    }

    private var categoryBreakdownCardSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("分类投入占比")
                .font(.subheadline.weight(.semibold))

            if snapshot.categoryStats.isEmpty {
                Text("当前周期暂无专注记录")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 16)
            } else {
                HStack(spacing: 16) {
                    Chart(snapshot.categoryStats) { item in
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
                        ForEach(snapshot.categoryStats) { stat in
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
        .flowGlassCard(cornerRadius: 16)
    }

    private var hourlyInteractiveChartSection: some View {
        let buckets = snapshot.hourlyBuckets
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("24 小时专注分布")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let hr = inspectedHour, hr >= 0 && hr < buckets.count {
                    Text(String(format: "%02d:00 · 累计 %d 分钟", hr, buckets[hr].minutes))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.primary)
                } else {
                    Text("按住图表滑动检视单小时数据")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Chart(buckets) { bucket in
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
        .flowGlassCard(cornerRadius: 16)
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

            if snapshot.calibrationRows.isEmpty {
                Text("完成绑定待办的专注后，这里会自动计算预估偏差。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(snapshot.calibrationRows.prefix(6)) { row in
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
        .flowGlassCard(cornerRadius: 16)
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
                .font(.subheadline.monospacedDigit().weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .flowGlassCard(cornerRadius: 14)
    }
}

/// On-demand export center: renders 3x Poster & A4 PDF ONLY when opened so switching to the Analytics tab is 0ms instant!
private struct AnalyticsExportSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let selectedRange: AnalyticsRange
    let snapshot: AnalyticsDashboardSnapshot

    @State private var posterImage: Image?
    @State private var pdfReportURL: URL?
    @State private var icsFileURL: URL?
    @State private var csvFileURL: URL?

    var body: some View {
        NavigationStack {
            List {
                Section("A4 矢量黑白复盘报告与分享战报") {
                    if let pdfURL = pdfReportURL {
                        ShareLink(item: pdfURL) {
                            Label("导出 A4 专注复盘报告 (.pdf)", systemImage: "doc.richtext")
                        }
                    } else {
                        HStack {
                            Label("正在生成 A4 PDF 报告…", systemImage: "doc.richtext")
                            Spacer()
                            ProgressView()
                        }
                    }

                    if let poster = posterImage {
                        ShareLink(item: poster, preview: SharePreview("Flow 专注战报", image: poster)) {
                            Label("分享黑白极简专注海报 (.png)", systemImage: "photo")
                        }
                    }
                }

                Section("开放标准数据格式") {
                    if let url = icsFileURL {
                        ShareLink(item: url) {
                            Label("导出 Apple 日历标准文件 (.ics)", systemImage: "calendar")
                        }
                    }
                    if let url = csvFileURL {
                        ShareLink(item: url) {
                            Label("导出 Numbers / Excel 明细表 (.csv)", systemImage: "tablecells")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("导出与分享")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .task {
                prepareExportArtifactsOnDemand()
            }
        }
        .presentationDetents([.medium])
    }

    @MainActor
    private func prepareExportArtifactsOnDemand() {
        let validAll = AnalyticsEngine.validSessions(
            from: store.sessions,
            minimumValidMinutes: store.preferences.minimumValidMinutes
        )

        pdfReportURL = PDFReportService.generateA4Report(
            profile: store.profile,
            rangeTitle: selectedRange.rawValue,
            snapshot: snapshot,
            milestones: store.milestones,
            recentSessions: validAll
        )

        let card = FocusReportPosterCard(
            userName: store.profile.displayName,
            rangeTitle: selectedRange.rawValue,
            totalDurationText: FlowTheme.formatDurationMinutes(snapshot.totalMinutesInRange),
            sessionCount: snapshot.sessionCountInRange,
            streakDays: snapshot.currentStreakDays,
            peakWindow: snapshot.peakWindowLabel,
            topCategory: snapshot.categoryStats.first?.category ?? "核心专注"
        )
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3.0
        if let uiImage = renderer.uiImage {
            posterImage = Image(uiImage: uiImage)
        }

        let icsText = FlowExportFormatter.generateICS(blocks: store.timeBlocks, sessions: validAll)
        icsFileURL = writeTempFile(name: "Flow-Schedule.ics", text: icsText)

        let csvText = FlowExportFormatter.generateCSV(sessions: validAll)
        csvFileURL = writeTempFile(name: "Flow-Sessions.csv", text: csvText)
    }

    private func writeTempFile(name: String, text: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}

private struct FocusReportPosterCard: View {
    let userName: String
    let rangeTitle: String
    let totalDurationText: String
    let sessionCount: Int
    let streakDays: Int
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

            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("专注轮次")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.6))
                    Text("\(sessionCount) 次")
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("连续天数")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.6))
                    Text("\(streakDays) 天")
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

            Text("Built with Apple Native Liquid Glass SwiftUI · Flow v0.3")
                .font(.caption2)
                .foregroundStyle(Color.white.opacity(0.45))
                .padding(.top, 4)
        }
        .padding(24)
        .frame(width: 350)
        .background(Color(white: 0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
