import SwiftUI
import UIKit
import Charts

struct AnalyticsView: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedRange: AnalyticsRange = .month
    @State private var inspectedHour: Int?
    @State private var selectedHeatmapDate: Date?
    @State private var snapshot: AnalyticsDashboardSnapshot = .empty
    @State private var showingExportSheet = false
    @State private var showingSessionHistorySheet = false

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
                    sessionHistoryEntryCard
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("专注统计")
            .modifier(
                AnalyticsModernToolbarModifier(
                    onOpenHistory: { showingSessionHistorySheet = true },
                    onOpenExport: { showingExportSheet = true }
                )
            )
            .task(id: memoKey) {
                recomputeSnapshot()
            }
            .sheet(isPresented: $showingExportSheet) {
                AnalyticsExportSheet(
                    selectedRange: selectedRange,
                    snapshot: snapshot
                )
            }
            .sheet(isPresented: $showingSessionHistorySheet) {
                SessionHistoryManagerSheet()
            }
        }
    }

    private func recomputeSnapshot() {
        snapshot = AnalyticsEngine.buildDashboardSnapshot(
            tasks: store.tasks,
            allSessions: store.sessions,
            range: selectedRange,
            minimumValidMinutes: store.preferences.minimumValidMinutes,
            focusMinutesPerPomodoro: store.preferences.focusMinutes,
            dailyGoalMinutes: store.preferences.dailyGoalMinutes,
            streakFreezeEnabled: store.preferences.streakFreezeEnabled
        )
    }

    private var kpiGridSection: some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        let streakValue: String = store.preferences.streakFreezeEnabled
            ? "\(snapshot.currentStreakDays) 天 · 护盾 \(snapshot.availableFreezeShields)"
            : "\(snapshot.currentStreakDays) 天 (最高 \(snapshot.bestStreakDays))"
        return LazyVGrid(columns: columns, spacing: 12) {
            KPICard(title: "累计专注时长", value: FlowTheme.formatDurationMinutes(snapshot.totalMinutesInRange))
            KPICard(title: "连续专注 Streak", value: streakValue)
            KPICard(title: "有效会话 / 完成率", value: "\(snapshot.sessionCountInRange) 次 · \(snapshot.completionRateText)")
            KPICard(title: "黄金心流 · 均分", value: "\(snapshot.peakWindowLabel) · \(snapshot.averageRatingText)")
        }
    }

    private struct FlatWeekTrendItem: Identifiable {
        let id: String
        let weekdayLabel: String
        let minutes: Int
        let series: String
    }

    private var flatTrendItems: [FlatWeekTrendItem] {
        var items: [FlatWeekTrendItem] = []
        items.reserveCapacity(snapshot.weeklyComparison.count * 2)
        for pt in snapshot.weeklyComparison {
            items.append(FlatWeekTrendItem(
                id: "prev-\(pt.dayIndex)",
                weekdayLabel: pt.weekdayLabel,
                minutes: pt.previousWeekMinutes,
                series: "前 7 天"
            ))
            items.append(FlatWeekTrendItem(
                id: "cur-\(pt.dayIndex)",
                weekdayLabel: pt.weekdayLabel,
                minutes: pt.currentWeekMinutes,
                series: "近 7 天"
            ))
        }
        return items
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

            Chart(flatTrendItems) { item in
                LineMark(
                    x: .value("日期", item.weekdayLabel),
                    y: .value("分钟", item.minutes)
                )
                .foregroundStyle(by: .value("周期", item.series))
                .interpolationMethod(.catmullRom)
            }
            .chartForegroundStyleScale([
                "近 7 天": Color.primary,
                "前 7 天": Color.secondary.opacity(0.45)
            ])
            .chartLegend(.hidden)
            .frame(height: 148)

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
        .flowFlatCard(cornerRadius: 14)
    }

    private var inspectedHeatmapCell: HeatmapDayCell? {
        guard let target = selectedHeatmapDate else { return nil }
        let cal = Calendar.current
        return snapshot.heatmapCells.first { cal.isDate($0.date, inSameDayAs: target) }
    }

    private func sessionsOnDate(_ date: Date) -> [FocusSession] {
        let cal = Calendar.current
        return AnalyticsEngine.validSessions(
            from: store.sessions,
            minimumValidMinutes: store.preferences.minimumValidMinutes
        ).filter { cal.isDate($0.startedAt, inSameDayAs: date) }
    }

    private func formatHeatmapInspectionDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEE"
        return f.string(from: date)
    }

    private var heatmapCardSection: some View {
        let rows = Array(repeating: GridItem(.fixed(16), spacing: 5), count: 7)
        let activeDays = snapshot.heatmapCells.filter { $0.minutes > 0 }.count
        let inspected = inspectedHeatmapCell
        let cal = Calendar.current

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("近 12 周专注热力图")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if let cell = inspected {
                    let count = sessionsOnDate(cell.date).count
                    Text("\(formatHeatmapInspectionDate(cell.date)) · \(FlowTheme.formatDurationMinutes(cell.minutes)) · \(count) 轮")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.primary)
                } else {
                    Text("活跃 \(activeDays) 天 · 轻点方格检视单日")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: rows, spacing: 5) {
                    ForEach(snapshot.heatmapCells) { cell in
                        let isSelected = selectedHeatmapDate.map { cal.isDate($0, inSameDayAs: cell.date) } ?? false
                        Button {
                            withAnimation(.snappy(duration: 0.18)) {
                                if isSelected {
                                    selectedHeatmapDate = nil
                                } else {
                                    selectedHeatmapDate = cell.date
                                }
                            }
                            store.triggerSelectionHaptic()
                        } label: {
                            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                .fill(FlowTheme.heatmapColor(level: cell.intensityLevel, colorScheme: colorScheme))
                                .frame(width: 16, height: 16)
                                .overlay {
                                    if isSelected {
                                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                            .strokeBorder(FlowTheme.coral, lineWidth: 1.6)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }

            if let cell = inspected {
                let dayList = sessionsOnDate(cell.date)
                if !dayList.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(dayList.prefix(3)) { s in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color.primary)
                                    .frame(width: 5, height: 5)
                                Text(s.taskTitleSnapshot)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                if s.isManualEntry {
                                    Text("补录")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(max(1, Int(round(Double(s.durationSeconds) / 60.0))))分")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if dayList.count > 3 {
                            Button {
                                showingSessionHistorySheet = true
                            } label: {
                                Text("查看当日全部 \(dayList.count) 条记录 →")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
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
                Text("支持添加主屏幕黑白点阵热力图小组件")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .flowFlatCard(cornerRadius: 14)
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
        .flowFlatCard(cornerRadius: 14)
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
        .flowFlatCard(cornerRadius: 14)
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
        .flowFlatCard(cornerRadius: 14)
    }

    private var sessionHistoryEntryCard: some View {
        Button {
            showingSessionHistorySheet = true
        } label: {
            HStack(spacing: 12) {
                FlowSettingsRowIcon("clock.arrow.circlepath")
                VStack(alignment: .leading, spacing: 2) {
                    Text("管理与修订历史专注流水")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("支持补录遗漏会话、修改复盘笔记与分类，或删除误触记录")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(store.sessions.count) 条")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .flowFlatCard(cornerRadius: 14)
        }
        .buttonStyle(.plain)
    }
}

private struct AnalyticsModernToolbarModifier: ViewModifier {
    let onOpenHistory: () -> Void
    let onOpenExport: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onOpenHistory) {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .accessibilityLabel("管理历史专注流水")
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onOpenExport) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("导出周报 PDF、海报与统计表")
                }
            }
        } else {
            content.toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: onOpenHistory) {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    Button(action: onOpenExport) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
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
        .flowFlatCard(cornerRadius: 14)
    }
}

// MARK: - v0.6.0 Historical Focus Session Manager & Editor

struct SessionHistoryManagerSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var searchQuery: String = ""
    @State private var editingSession: FocusSession?
    @State private var showingManualEntry = false

    private var filteredSessions: [FocusSession] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return store.sessions }
        return store.sessions.filter {
            $0.taskTitleSnapshot.lowercased().contains(q)
                || $0.categorySnapshot.lowercased().contains(q)
                || $0.reflectionNote.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        showingManualEntry = true
                    } label: {
                        HStack(spacing: 12) {
                            FlowSettingsRowIcon("clock.badge.checkmark")
                            Text("手动补录遗漏的专注会话")
                                .fontWeight(.semibold)
                                .foregroundStyle(.primary)
                        }
                    }
                }

                Section("全部历史专注记录（\(filteredSessions.count) 条）") {
                    if filteredSessions.isEmpty {
                        Text("暂无匹配的专注流水")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(filteredSessions) { session in
                            let mins = max(1, Int(round(Double(session.durationSeconds) / 60.0)))
                            Button {
                                editingSession = session
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(spacing: 6) {
                                        Text(session.taskTitleSnapshot)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        if session.isManualEntry {
                                            Text("补录")
                                                .font(.system(size: 9.5, weight: .semibold))
                                                .foregroundStyle(.secondary)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Color.primary.opacity(0.08), in: Capsule())
                                        }
                                        Spacer()
                                        Text("\(mins) 分钟")
                                            .font(.subheadline.monospacedDigit().weight(.bold))
                                            .foregroundStyle(.primary)
                                    }

                                    HStack(spacing: 8) {
                                        Text(session.categorySnapshot)
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.secondary)
                                        Text("·")
                                            .foregroundStyle(.tertiary)
                                        Text(session.startedAt.formatted(date: .numeric, time: .shortened))
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                        if let rating = session.focusRating {
                                            Text("· " + String(repeating: "★", count: rating))
                                                .font(.caption2)
                                                .foregroundStyle(.primary)
                                        }
                                    }

                                    if !session.reflectionNote.isEmpty {
                                        Text(session.reflectionNote)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    store.deleteFocusSession(session.id)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                                Button {
                                    editingSession = session
                                } label: {
                                    Label("修订", systemImage: "pencil")
                                }
                                .tint(.gray)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $searchQuery, prompt: "搜索标题、分类或复盘笔记")
            .navigationTitle("专注流水管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .sheet(item: $editingSession) { session in
                HistoricalSessionEditorSheet(session: session)
            }
            .sheet(isPresented: $showingManualEntry) {
                ManualFocusSessionEntrySheet()
            }
        }
    }
}

private struct HistoricalSessionEditorSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let session: FocusSession

    @State private var selectedTaskId: UUID? = nil
    @State private var title: String = ""
    @State private var category: String = "核心专注"
    @State private var rating: Int = 5
    @State private var hasRating: Bool = true
    @State private var note: String = ""

    init(session: FocusSession) {
        self.session = session
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("归属待办与分类") {
                    Picker("关联待办", selection: $selectedTaskId) {
                        Text("自定义标题（不关联具体待办）").tag(UUID?.none)
                        ForEach(store.tasks) { task in
                            Text(task.title).tag(UUID?.some(task.id))
                        }
                    }
                    .onChange(of: selectedTaskId) { _, newId in
                        if let tid = newId, let matched = store.tasks.first(where: { $0.id == tid }) {
                            title = matched.title
                            category = matched.category
                        }
                    }

                    if selectedTaskId == nil {
                        TextField("记录标题", text: $title)
                        Picker("分类", selection: $category) {
                            ForEach(store.categories, id: \.self) { cat in
                                Text(cat).tag(cat)
                            }
                        }
                    }
                }

                Section("星级评价与复盘笔记") {
                    Toggle("包含心流质量评分", isOn: $hasRating)
                    if hasRating {
                        HStack(spacing: 12) {
                            ForEach(1...5, id: \.self) { star in
                                Button {
                                    rating = star
                                    store.triggerSelectionHaptic()
                                } label: {
                                    Image(systemName: star <= rating ? "star.fill" : "star")
                                        .font(.title3)
                                        .foregroundStyle(star <= rating ? Color.primary : Color.secondary.opacity(0.4))
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                            Text("\(rating) / 5")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }

                    TextField("复盘笔记…", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                }

                Section {
                    Button(role: .destructive) {
                        store.deleteFocusSession(session.id)
                        dismiss()
                    } label: {
                        Text("删除此条专注流水")
                    }
                }
            }
            .navigationTitle("修订专注流水")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let task = selectedTaskId.flatMap { tid in store.tasks.first(where: { $0.id == tid }) }
                        store.updateHistoricalSession(
                            sessionId: session.id,
                            title: title,
                            category: category,
                            rating: hasRating ? rating : nil,
                            note: note,
                            attributedTask: task
                        )
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                selectedTaskId = session.taskId
                title = session.taskTitleSnapshot
                category = session.categorySnapshot
                if let r = session.focusRating {
                    hasRating = true
                    rating = r
                } else {
                    hasRating = false
                    rating = 5
                }
                note = session.reflectionNote
            }
        }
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

            Text("Flow v0.6 · Apple Native SwiftUI Monochrome Flat Edition")
                .font(.caption2)
                .foregroundStyle(Color.white.opacity(0.45))
                .padding(.top, 4)
        }
        .padding(24)
        .frame(width: 350)
        .background(Color(white: 0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
