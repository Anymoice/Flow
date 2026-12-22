import SwiftUI
import UIKit

private enum CalendarViewMode: String, CaseIterable, Identifiable {
    case compare = "计划 vs 实际"
    case schedule = "时间块列表"

    var id: String { rawValue }
}

struct CalendarTimelineView: View {
    @EnvironmentObject private var store: FlowStore
    @State private var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var viewMode: CalendarViewMode = .compare
    @State private var showingNewBlockSheet = false
    @State private var showingPickTaskSheet = false
    @State private var editingBlock: TimeBlock?

    private var weekDays: [Date] {
        let cal = Calendar.current
        let center = cal.startOfDay(for: selectedDate)
        return (-3...3).compactMap { cal.date(byAdding: .day, value: $0, to: center) }
    }

    private var blocksForSelectedDay: [TimeBlock] {
        let cal = Calendar.current
        return store.timeBlocks
            .filter { cal.isDate($0.startAt, inSameDayAs: selectedDate) }
            .sorted { $0.startAt < $1.startAt }
    }

    private var sessionsForSelectedDay: [FocusSession] {
        let cal = Calendar.current
        return AnalyticsEngine.validSessions(
            from: store.sessions,
            minimumValidMinutes: store.preferences.minimumValidMinutes
        )
        .filter { cal.isDate($0.startedAt, inSameDayAs: selectedDate) }
        .sorted { $0.startedAt < $1.startedAt }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                weekStripHeader

                Picker("日历视图", selection: $viewMode) {
                    ForEach(CalendarViewMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                if viewMode == .compare {
                    planVsActualComparisonView
                } else {
                    scheduledBlocksListView
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(monthTitle(for: selectedDate))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("今天") {
                        selectedDate = Calendar.current.startOfDay(for: Date())
                    }
                    .font(.subheadline)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showingPickTaskSheet = true
                    } label: {
                        Image(systemName: "checklist")
                    }
                    Button {
                        showingNewBlockSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                }
            }
            .sheet(isPresented: $showingNewBlockSheet) {
                TimeBlockEditorSheet(defaultDate: selectedDate, existingBlock: nil)
                    .environmentObject(store)
            }
            .sheet(item: $editingBlock) { block in
                TimeBlockEditorSheet(defaultDate: selectedDate, existingBlock: block)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingPickTaskSheet) {
                ScheduleFromTodoSheet(targetDate: selectedDate)
                    .environmentObject(store)
            }
        }
    }

    private var weekStripHeader: some View {
        let cal = Calendar.current
        return HStack(spacing: 6) {
            ForEach(weekDays, id: \.self) { day in
                let isSelected = cal.isDate(day, inSameDayAs: selectedDate)
                let isToday = cal.isDateInToday(day)
                let hasBlock = store.timeBlocks.contains { cal.isDate($0.startAt, inSameDayAs: day) }

                Button {
                    selectedDate = day
                } label: {
                    VStack(spacing: 5) {
                        Text(shortWeekday(for: day))
                            .font(.caption2)
                            .foregroundStyle(isSelected ? .white.opacity(0.9) : .secondary)

                        Text("\(cal.component(.day, from: day))")
                            .font(.subheadline.monospacedDigit().weight(isSelected || isToday ? .bold : .regular))
                            .foregroundStyle(isSelected ? .white : (isToday ? FlowTheme.accent : .primary))

                        Circle()
                            .fill(isSelected ? .white : (hasBlock ? FlowTheme.accent : .clear))
                            .frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        isSelected
                            ? FlowTheme.accent
                            : Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 11)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var planVsActualComparisonView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                let plannedMinutes = blocksForSelectedDay.reduce(0) { $0 + $1.durationMinutes }
                let actualMinutes = Int(round(Double(sessionsForSelectedDay.reduce(0) { $0 + $1.durationSeconds }) / 60.0))

                HStack(spacing: 12) {
                    ComparisonStatBox(
                        label: "计划排期时长",
                        value: FlowTheme.formatDurationMinutes(plannedMinutes),
                        sublabel: "\(blocksForSelectedDay.count) 个时间块",
                        tint: FlowTheme.accent
                    )
                    ComparisonStatBox(
                        label: "实际专注记录",
                        value: FlowTheme.formatDurationMinutes(actualMinutes),
                        sublabel: "\(sessionsForSelectedDay.count) 次专注流水",
                        tint: FlowTheme.emerald
                    )
                }

                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("计划时间块", systemImage: "calendar")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        if blocksForSelectedDay.isEmpty {
                            EmptyColumnPlaceholder(text: "暂无排期\n点右上角从待办排入")
                        } else {
                            ForEach(blocksForSelectedDay) { block in
                                PlannedBlockCompactCard(
                                    block: block,
                                    onTapEdit: { editingBlock = block },
                                    onStartFocus: {
                                        let linkedTask = store.tasks.first { $0.id == block.taskId }
                                        store.launchFocus(for: linkedTask, timeBlock: block)
                                    }
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    VStack(alignment: .leading, spacing: 8) {
                        Label("实际专注轨迹", systemImage: "flame.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        if sessionsForSelectedDay.isEmpty {
                            EmptyColumnPlaceholder(text: "暂无专注记录\n启动番茄钟后自动生成")
                        } else {
                            ForEach(sessionsForSelectedDay) { session in
                                ActualSessionCompactCard(session: session)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .padding(16)
        }
    }

    private var scheduledBlocksListView: some View {
        Group {
            if blocksForSelectedDay.isEmpty {
                ContentUnavailableView(
                    "当日还没有时间块排期",
                    systemImage: "calendar.badge.plus",
                    description: Text("点击右上角清单图标可将未完成待办一键排入空闲时段。")
                )
            } else {
                List {
                    ForEach(blocksForSelectedDay) { block in
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(FlowTheme.categoryColor(block.category))
                                .frame(width: 4, height: 44)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(block.title)
                                    .font(.body.weight(.medium))
                                Text("\(timeRangeString(start: block.startAt, end: block.endAt)) · \(block.durationMinutes) 分钟")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .onTapGesture { editingBlock = block }

                            Spacer()

                            Button {
                                let linkedTask = store.tasks.first { $0.id == block.taskId }
                                store.launchFocus(for: linkedTask, timeBlock: block)
                            } label: {
                                Label("专注", systemImage: "play.fill")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(FlowTheme.accent.opacity(0.14), in: Capsule())
                                    .foregroundStyle(FlowTheme.accent)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 4)
                        .swipeActions {
                            Button(role: .destructive) {
                                store.deleteTimeBlock(block.id)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    private func monthTitle(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月"
        return formatter.string(from: date)
    }

    private func shortWeekday(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }
}

private func timeRangeString(start: Date, end: Date) -> String {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return "\(f.string(from: start))–\(f.string(from: end))"
}

private struct ComparisonStatBox: View {
    let label: String
    let value: String
    let sublabel: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(tint)
            Text(sublabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct EmptyColumnPlaceholder: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .foregroundStyle(Color.secondary.opacity(0.3))
            )
    }
}

private struct PlannedBlockCompactCard: View {
    let block: TimeBlock
    let onTapEdit: () -> Void
    let onStartFocus: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(timeRangeString(start: block.startAt, end: block.endAt))
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(FlowTheme.categoryColor(block.category))
                Spacer()
                Button(action: onStartFocus) {
                    Image(systemName: "play.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(FlowTheme.accent)
                }
                .buttonStyle(.plain)
            }

            Text(block.title)
                .font(.footnote.weight(.medium))
                .lineLimit(2)

            Text("\(block.category) · \(block.durationMinutes)分")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 11))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2)
                .fill(FlowTheme.categoryColor(block.category))
                .frame(width: 3)
                .padding(.vertical, 6)
        }
        .onTapGesture(perform: onTapEdit)
    }
}

private struct ActualSessionCompactCard: View {
    let session: FocusSession

    var body: some View {
        let mins = max(1, Int(round(Double(session.durationSeconds) / 60.0)))
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(timeRangeString(start: session.startedAt, end: session.endedAt))
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(FlowTheme.emerald)
                Spacer()
                Text(session.status == .completed ? "完成" : "中断")
                    .font(.caption2)
                    .foregroundStyle(session.status == .completed ? FlowTheme.emerald : FlowTheme.amber)
            }

            Text(session.taskTitleSnapshot)
                .font(.footnote.weight(.medium))
                .lineLimit(2)

            Text("\(session.categorySnapshot) · 实专注于 \(mins)分")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FlowTheme.emerald.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .strokeBorder(FlowTheme.emerald.opacity(0.25), lineWidth: 1)
        )
    }
}

struct ScheduleFromTodoSheet: View {
    @EnvironmentObject private var store: FlowStore
    @Environment(\.dismiss) private var dismiss
    let targetDate: Date

    private var availableTasks: [TaskItem] {
        store.tasks.filter { !$0.isCompleted }
    }

    var body: some View {
        NavigationStack {
            List {
                if availableTasks.isEmpty {
                    Text("当前没有待排期的未完成任务")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(availableTasks) { task in
                        Button {
                            store.scheduleTaskIntoNextAvailableSlot(task, on: targetDate)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(task.title)
                                        .foregroundStyle(.primary)
                                    Text("\(task.category) · 预估 \(task.estimatedPomodoros * store.preferences.focusMinutes) 分钟")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "plus.circle")
                                    .foregroundStyle(FlowTheme.accent)
                            }
                        }
                    }
                }
            }
            .navigationTitle("从待办一键排入日程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct TimeBlockEditorSheet: View {
    @EnvironmentObject private var store: FlowStore
    @Environment(\.dismiss) private var dismiss

    let defaultDate: Date
    let existingBlock: TimeBlock?

    @State private var title: String = ""
    @State private var selectedTaskId: UUID?
    @State private var category: String = "核心专注"
    @State private var startAt: Date = Date()
    @State private var endAt: Date = Date().addingTimeInterval(50 * 60)
    @State private var notes: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("绑定待办（可选）") {
                    Picker("关联任务", selection: $selectedTaskId) {
                        Text("独立日程（不绑定待办）").tag(UUID?.none)
                        ForEach(store.tasks.filter { !$0.isCompleted || $0.id == selectedTaskId }) { task in
                            Text(task.title).tag(UUID?.some(task.id))
                        }
                    }
                    .onChange(of: selectedTaskId) { _, newId in
                        if let id = newId, let matched = store.tasks.first(where: { $0.id == id }) {
                            title = matched.title
                            category = matched.category
                        }
                    }
                }

                Section("时间块内容") {
                    TextField("日程/时间块标题", text: $title)
                    Picker("分类", selection: $category) {
                        ForEach(store.categories, id: \.self) { cat in
                            Text(cat).tag(cat)
                        }
                    }
                    DatePicker("开始时间", selection: $startAt, displayedComponents: [.date, .hourAndMinute])
                    DatePicker("结束时间", selection: $endAt, in: startAt.addingTimeInterval(15 * 60)..., displayedComponents: [.date, .hourAndMinute])
                    TextField("备注（可选）", text: $notes)
                }

                if let block = existingBlock {
                    Section {
                        Button(role: .destructive) {
                            store.deleteTimeBlock(block.id)
                            dismiss()
                        } label: {
                            Text("删除此时间块")
                        }
                    }
                }
            }
            .navigationTitle(existingBlock == nil ? "新建时间块" : "编辑时间块")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saveBlock()
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let b = existingBlock {
                    title = b.title
                    selectedTaskId = b.taskId
                    category = b.category
                    startAt = b.startAt
                    endAt = b.endAt
                    notes = b.notes
                } else {
                    let cal = Calendar.current
                    let start = cal.date(bySettingHour: 9, minute: 0, second: 0, of: defaultDate) ?? defaultDate
                    startAt = start
                    endAt = start.addingTimeInterval(50 * 60)
                }
            }
        }
    }

    private func saveBlock() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if var existing = existingBlock {
            existing.title = trimmed
            existing.taskId = selectedTaskId
            existing.category = category
            existing.startAt = startAt
            existing.endAt = max(endAt, startAt.addingTimeInterval(15 * 60))
            existing.notes = notes
            store.updateTimeBlock(existing)
        } else {
            let block = TimeBlock(
                title: trimmed,
                taskId: selectedTaskId,
                category: category,
                startAt: startAt,
                endAt: max(endAt, startAt.addingTimeInterval(15 * 60)),
                notes: notes
            )
            store.addTimeBlock(block)
        }
    }
}
