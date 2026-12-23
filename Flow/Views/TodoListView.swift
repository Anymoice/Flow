import SwiftUI
import UIKit

private enum TodoFilter: String, CaseIterable, Identifiable {
    case active = "待完成"
    case today = "今日排期"
    case high = "高优先级"
    case completed = "已完成"
    case all = "全部事项"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .active: return "circle"
        case .today: return "sun.max"
        case .high: return "exclamationmark.circle"
        case .completed: return "checkmark.circle"
        case .all: return "tray.full"
        }
    }
}

private enum TodoLayoutMode: String, CaseIterable, Identifiable {
    case list = "清单列表"
    case matrix = "四象限矩阵"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .list: return "list.bullet"
        case .matrix: return "square.grid.2x2"
        }
    }
}

private enum TodoSortMode: String, CaseIterable, Identifiable {
    case manual = "手动排序"
    case priority = "按优先级"
    case workload = "按预估番茄"

    var id: String { rawValue }
}

struct TodoListView: View {
    @Environment(FlowStore.self) private var store

    @State private var layoutMode: TodoLayoutMode = .list
    @State private var selectedFilter: TodoFilter = .active
    @State private var sortMode: TodoSortMode = .manual
    @State private var selectedCategoryFilter: String?
    @State private var searchText: String = ""
    @State private var quickInput: String = ""
    @State private var editingTask: TaskItem?
    @State private var showingNewTaskSheet = false
    @State private var showingMilestoneSheet = false
    @State private var showingMicroHabitsSheet = false
    @State private var showingTemplatesSheet = false
    @State private var bannerNotice: String?

    private var scheduledTodayTaskIds: Set<UUID> {
        let cal = Calendar.current
        var ids = Set<UUID>()
        for block in store.timeBlocks where cal.isDateInToday(block.startAt) {
            if let tid = block.taskId {
                ids.insert(tid)
            }
        }
        return ids
    }

    private var filteredTasks: [TaskItem] {
        let cal = Calendar.current
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let todayIds = scheduledTodayTaskIds

        let matched = store.tasks.filter { task in
            if let cat = selectedCategoryFilter, task.category != cat {
                return false
            }
            if !query.isEmpty {
                let hit = task.title.lowercased().contains(query)
                    || task.category.lowercased().contains(query)
                    || task.notes.lowercased().contains(query)
                if !hit { return false }
            }

            switch selectedFilter {
            case .active:
                return !task.isCompleted
            case .today:
                guard !task.isCompleted else { return false }
                if let due = task.dueDate, cal.isDateInToday(due) { return true }
                return todayIds.contains(task.id)
            case .high:
                return !task.isCompleted && task.priority == .high
            case .completed:
                return task.isCompleted
            case .all:
                return true
            }
        }

        return matched.sorted { lhs, rhs in
            if lhs.isCompleted != rhs.isCompleted {
                return !lhs.isCompleted
            }
            switch sortMode {
            case .manual:
                if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
                return lhs.createdAt > rhs.createdAt
            case .priority:
                if lhs.priority.sortRank != rhs.priority.sortRank {
                    return lhs.priority.sortRank < rhs.priority.sortRank
                }
                return lhs.createdAt > rhs.createdAt
            case .workload:
                if lhs.estimatedPomodoros != rhs.estimatedPomodoros {
                    return lhs.estimatedPomodoros > rhs.estimatedPomodoros
                }
                return lhs.createdAt > rhs.createdAt
            }
        }
    }

    private var liveParsedDraft: ParsedQuickTaskDraft? {
        let trimmed = quickInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return NaturalLanguageTaskParser.parse(
            trimmed,
            focusMinutesPerPomodoro: store.preferences.focusMinutes
        )
    }

    var body: some View {
        NavigationStack {
            mainContentView
                .searchable(text: $searchText, prompt: "搜索待办、分类或备注")
                .navigationTitle("待办")
                .modifier(
                    TodoModernToolbarModifier(
                        layoutMode: $layoutMode,
                        selectedFilter: $selectedFilter,
                        selectedCategoryFilter: $selectedCategoryFilter,
                        sortMode: $sortMode,
                        categories: store.categories,
                        templates: store.taskTemplates,
                        showMicroHabitsStrip: Binding(
                            get: { store.preferences.showMicroHabitsStrip },
                            set: {
                                var p = store.preferences
                                p.showMicroHabitsStrip = $0
                                store.updatePreferences(p)
                            }
                        ),
                        onApplyTemplate: { tpl in
                            store.instantiateTaskFromTemplate(tpl, scheduleToday: false)
                            notifyBanner("已从模板创建「\(tpl.name)」")
                        },
                        onOpenTemplates: { showingTemplatesSheet = true },
                        onOpenMicroHabits: { showingMicroHabitsSheet = true },
                        onImportReminders: importRemindersAction,
                        onOpenMilestones: { showingMilestoneSheet = true },
                        onAddNewTask: { showingNewTaskSheet = true }
                    )
                )
                .overlay(alignment: .top) {
                    bannerOverlay
                }
                .onChange(of: store.spotlightHighlightedTaskId) { _, newId in
                    if let id = newId, let found = store.tasks.first(where: { $0.id == id }) {
                        editingTask = found
                        store.spotlightHighlightedTaskId = nil
                    }
                }
                .sheet(isPresented: $showingNewTaskSheet) {
                    TaskEditorSheet(existingTask: nil) { notice in
                        notifyBanner(notice)
                    }
                }
                .sheet(item: $editingTask) { task in
                    TaskEditorSheet(existingTask: task) { notice in
                        notifyBanner(notice)
                    }
                }
                .sheet(isPresented: $showingMilestoneSheet) {
                    MilestoneManagerSheet()
                }
                .sheet(isPresented: $showingMicroHabitsSheet) {
                    MicroHabitManagerSheet()
                }
                .sheet(isPresented: $showingTemplatesSheet) {
                    TaskTemplateManagerSheet { createdTitle in
                        notifyBanner("已应用模板创建「\(createdTitle)」")
                    }
                }
        }
    }

    @ViewBuilder
    private var mainContentView: some View {
        if layoutMode == .list {
            todoListBody
        } else {
            eisenhowerMatrixBody
        }
    }

    private var todoListBody: some View {
        let todayIds = scheduledTodayTaskIds
        let tasks = filteredTasks
        let overdueCount = store.overdueIncompleteTasks.count

        return List {
            if !store.milestones.isEmpty {
                Section {
                    MilestoneCountdownStrip(
                        milestones: store.milestones,
                        onManageTap: { showingMilestoneSheet = true }
                    )
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear)
                }
            }

            if overdueCount > 0 {
                Section {
                    OverdueRolloverFlatBanner(
                        overdueCount: overdueCount,
                        onRolloverOnly: {
                            let res = store.rolloverOverdueTasksToToday(autoScheduleIntoFreeSlots: false)
                            notifyBanner("已将 \(res.rolledCount) 项逾期事项顺延至今日")
                        },
                        onRolloverAndSchedule: {
                            let res = store.rolloverOverdueTasksToToday(autoScheduleIntoFreeSlots: true)
                            notifyBanner("已顺延 \(res.rolledCount) 项并排入 \(res.scheduledCount) 个今日空闲时段")
                        }
                    )
                }
            }

            if store.preferences.showMicroHabitsStrip {
                Section {
                    MicroHabitsDailyStripRow(
                        habits: store.microHabits,
                        todayCategoryMinutes: store.cachedTodayMinutesByCategory,
                        onToggleHabit: { store.toggleMicroHabitToday($0.id) },
                        onOpenManager: { showingMicroHabitsSheet = true }
                    )
                }
            }

            Section {
                TodoOverviewHeaderRow(
                    todayMinutes: store.cachedTodayFocusMinutes,
                    dailyGoalMinutes: store.preferences.dailyGoalMinutes,
                    pendingTasks: store.tasks.filter { !$0.isCompleted }
                )

                SmartQuickCaptureRow(
                    quickInput: $quickInput,
                    parsedDraft: liveParsedDraft,
                    onSubmit: submitQuickTask
                )
            }

            Section {
                if tasks.isEmpty {
                    ContentUnavailableView(
                        searchText.isEmpty ? "没有匹配的待办事项" : "未找到“\(searchText)”",
                        systemImage: "checklist.checked",
                        description: Text("支持自然语言输入或点击右上角菜单从子步骤模板一键生成。")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(tasks) { task in
                        NativeTaskRow(
                            task: task,
                            completedPomodoros: store.completedPomodorosCount(for: task.id),
                            isScheduledToday: todayIds.contains(task.id),
                            onToggle: { store.toggleTaskCompletion(task.id) },
                            onToggleSubtask: { subId in store.toggleSubtask(taskId: task.id, subtaskId: subId) },
                            onStartFocus: { store.launchFocus(for: task) },
                            onScheduleToday: {
                                store.scheduleTaskIntoNextAvailableSlot(task, on: Date())
                                notifyBanner("已智能排入今日日历空闲时段")
                            },
                            onSaveAsTemplate: {
                                store.saveTaskAsTemplate(from: task)
                                notifyBanner("已存为常用模板「\(task.title)」")
                            },
                            onMoveQuadrant: { q in store.moveTaskToQuadrant(task.id, quadrant: q) },
                            onEdit: { editingTask = task },
                            onDelete: { store.deleteTask(task.id) }
                        )
                    }
                    .onMove { source, destination in
                        sortMode = .manual
                        store.moveTasks(in: tasks, from: source, to: destination)
                    }
                }
            } header: {
                HStack {
                    Text(selectedFilter.rawValue)
                    if let cat = selectedCategoryFilter {
                        Text("· \(cat)")
                    }
                    Spacer()
                    if !store.taskTemplates.isEmpty {
                        Button {
                            showingTemplatesSheet = true
                        } label: {
                            Text("模板(\(store.taskTemplates.count))")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        Text("·")
                            .foregroundStyle(.tertiary)
                    }
                    Text("\(tasks.count) 项")
                        .monospacedDigit()
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var eisenhowerMatrixBody: some View {
        let activeTasks = store.tasks.filter { !$0.isCompleted }
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        let overdueCount = store.overdueIncompleteTasks.count

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !store.milestones.isEmpty {
                    MilestoneCountdownStrip(
                        milestones: store.milestones,
                        onManageTap: { showingMilestoneSheet = true }
                    )
                }

                if overdueCount > 0 {
                    OverdueRolloverFlatBanner(
                        overdueCount: overdueCount,
                        onRolloverOnly: {
                            let res = store.rolloverOverdueTasksToToday(autoScheduleIntoFreeSlots: false)
                            notifyBanner("已顺延 \(res.rolledCount) 项逾期事项至今日")
                        },
                        onRolloverAndSchedule: {
                            let res = store.rolloverOverdueTasksToToday(autoScheduleIntoFreeSlots: true)
                            notifyBanner("已顺延 \(res.rolledCount) 项并智能排入日历")
                        }
                    )
                    .padding(12)
                    .flowFlatCard(cornerRadius: 14)
                }

                if store.preferences.showMicroHabitsStrip {
                    MicroHabitsDailyStripRow(
                        habits: store.microHabits,
                        todayCategoryMinutes: store.cachedTodayMinutesByCategory,
                        onToggleHabit: { store.toggleMicroHabitToday($0.id) },
                        onOpenManager: { showingMicroHabitsSheet = true }
                    )
                    .padding(14)
                    .flowFlatCard(cornerRadius: 14)
                }

                VStack(alignment: .leading, spacing: 8) {
                    SmartQuickCaptureRow(
                        quickInput: $quickInput,
                        parsedDraft: liveParsedDraft,
                        onSubmit: submitQuickTask
                    )
                }
                .padding(14)
                .flowFlatCard(cornerRadius: 14)

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(EisenhowerQuadrant.allCases) { quadrant in
                        let qTasks = activeTasks.filter { $0.quadrant() == quadrant }
                        EisenhowerQuadrantCard(
                            quadrant: quadrant,
                            tasks: qTasks,
                            onToggleTask: { store.toggleTaskCompletion($0.id) },
                            onFocusTask: { store.launchFocus(for: $0) },
                            onEditTask: { editingTask = $0 },
                            onMoveQuadrant: { task, targetQ in
                                store.moveTaskToQuadrant(task.id, quadrant: targetQ)
                            }
                        )
                    }
                }
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    @ViewBuilder
    private var bannerOverlay: some View {
        if let msg = bannerNotice {
            Text(msg)
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .flowFlatCapsule()
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func submitQuickTask() {
        let trimmed = quickInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let result = store.addQuickParsedTask(
            trimmed,
            fallbackCategory: selectedCategoryFilter,
            fallbackHighPriority: selectedFilter == .high
        ) {
            if result.scheduledBlock != nil {
                notifyBanner("已创建待办并自动排入 24h 日历时间轴")
            }
        }
        quickInput = ""
    }

    private func importRemindersAction() {
        Task {
            let count = await store.importIncompleteAppleReminders()
            notifyBanner(count > 0 ? "已从系统提醒事项导入 \(count) 项" : "暂无可新导入的未完成提醒事项")
        }
    }

    private func notifyBanner(_ text: String) {
        withAnimation(.snappy) { bannerNotice = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation(.snappy) {
                if bannerNotice == text { bannerNotice = nil }
            }
        }
    }
}

// MARK: - Top NavigationStack Toolbar (Native iOS 26 / iOS 27 Liquid Glass Toolbar Controls)

private struct TodoModernToolbarModifier: ViewModifier {
    @Binding var layoutMode: TodoLayoutMode
    @Binding var selectedFilter: TodoFilter
    @Binding var selectedCategoryFilter: String?
    @Binding var sortMode: TodoSortMode
    let categories: [String]
    let templates: [TaskTemplateItem]
    @Binding var showMicroHabitsStrip: Bool
    let onApplyTemplate: (TaskTemplateItem) -> Void
    let onOpenTemplates: () -> Void
    let onOpenMicroHabits: () -> Void
    let onImportReminders: () -> Void
    let onOpenMilestones: () -> Void
    let onAddNewTask: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    layoutToggleButton
                }
                ToolbarItem(placement: .topBarTrailing) {
                    filterMenu
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    addButton
                }
            }
        } else {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    layoutToggleButton
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    filterMenu
                    addButton
                }
            }
        }
    }

    private var layoutToggleButton: some View {
        Button {
            withAnimation(.snappy(duration: 0.24)) {
                layoutMode = (layoutMode == .list) ? .matrix : .list
            }
        } label: {
            Image(systemName: layoutMode == .list ? "square.grid.2x2" : "list.bullet")
        }
        .accessibilityLabel("切换清单与四象限视图")
    }

    private var filterMenu: some View {
        Menu {
            Picker("布局模式", selection: $layoutMode) {
                ForEach(TodoLayoutMode.allCases) { mode in
                    Label(mode.rawValue, systemImage: mode.symbolName).tag(mode)
                }
            }

            Picker("视图过滤", selection: $selectedFilter) {
                ForEach(TodoFilter.allCases) { f in
                    Label(f.rawValue, systemImage: f.symbolName).tag(f)
                }
            }

            Picker("分类过滤", selection: $selectedCategoryFilter) {
                Text("全部分类").tag(String?.none)
                ForEach(categories, id: \.self) { cat in
                    Text(cat).tag(String?.some(cat))
                }
            }

            Picker("排序方式", selection: $sortMode) {
                ForEach(TodoSortMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }

            Divider()

            if !templates.isEmpty {
                Menu("从模板一键创建待办") {
                    ForEach(templates) { tpl in
                        Button {
                            onApplyTemplate(tpl)
                        } label: {
                            Text("\(tpl.name)（\(tpl.subtaskTitles.count) 步 · \(tpl.estimatedPomodoros) 番茄）")
                        }
                    }
                    Divider()
                    Button(action: onOpenTemplates) {
                        Label("管理全部子步骤模板", systemImage: "doc.on.doc")
                    }
                }
            } else {
                Button(action: onOpenTemplates) {
                    Label("管理子步骤任务模板", systemImage: "doc.on.doc")
                }
            }

            Button(action: onOpenMicroHabits) {
                Label("管理日常微习惯打卡", systemImage: "leaf")
            }

            Toggle("显示顶部微习惯打卡栏", isOn: $showMicroHabitsStrip)

            Divider()

            Button(action: onOpenMilestones) {
                Label("管理目标倒数日", systemImage: "flag.checkered")
            }

            Button(action: onImportReminders) {
                Label("从系统“提醒事项”导入", systemImage: "tray.and.arrow.down")
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
        }
    }

    private var addButton: some View {
        Button(action: onAddNewTask) {
            Image(systemName: "plus")
        }
    }
}

// MARK: - v0.6.0 Pure Flat Smart Rollover Banner & Daily Micro-Habits Strip

private struct OverdueRolloverFlatBanner: View {
    let overdueCount: Int
    let onRolloverOnly: () -> Void
    let onRolloverAndSchedule: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.uturn.forward.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                Text("有 \(overdueCount) 项往日逾期未完成事项")
                    .font(.footnote.weight(.semibold))
                Spacer()
            }

            HStack(spacing: 8) {
                Button(action: onRolloverOnly) {
                    Text("顺延至今日")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                }
                .flowFlatSecondaryButton(cornerRadius: 8)

                Button(action: onRolloverAndSchedule) {
                    Text("顺延并智能排入日历")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                }
                .flowFlatPrimaryButton(cornerRadius: 8)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct MicroHabitsDailyStripRow: View {
    let habits: [MicroHabitItem]
    let todayCategoryMinutes: [String: Int]
    let onToggleHabit: (MicroHabitItem) -> Void
    let onOpenManager: () -> Void

    var body: some View {
        let now = Date()
        let doneCount = habits.filter { $0.isCompleted(on: now) }.count

        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("日常微习惯", systemImage: "leaf")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                if !habits.isEmpty {
                    Text("今日 \(doneCount)/\(habits.count)")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("管理", action: onOpenManager)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
            }

            if habits.isEmpty {
                Button(action: onOpenManager) {
                    Text("+ 添加每日固定微习惯（支持专注满时长自动点亮）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(habits) { habit in
                            let isDone = habit.isCompleted(on: now)
                            let streak = habit.currentStreak(reference: now)
                            Button {
                                onToggleHabit(habit)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                                        .font(.caption.weight(.bold))
                                    Text(habit.title)
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                    if streak > 0 {
                                        Text("\(streak)d")
                                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                                            .opacity(0.75)
                                    } else if let linked = habit.linkedCategory {
                                        let cur = todayCategoryMinutes[linked, default: 0]
                                        Text("\(cur)/\(habit.targetFocusMinutes)m")
                                            .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                            .opacity(0.7)
                                    }
                                }
                                .foregroundStyle(isDone ? FlowTheme.invertedForeground : .primary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(
                                    isDone ? Color.primary : Color.primary.opacity(0.06),
                                    in: Capsule()
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Pure Flat Subviews (Decomposed for Instant SwiftUI Type-Checking & 120fps Scrolling)

private struct MilestoneCountdownStrip: View {
    let milestones: [CountdownMilestone]
    let onManageTap: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(milestones.prefix(4)) { ms in
                    let days = ms.daysRemaining()
                    Button(action: onManageTap) {
                        HStack(spacing: 8) {
                            Image(systemName: ms.symbolName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)

                            Text(ms.title)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Text(days >= 0 ? "D-\(days)" : "D+\(abs(days))")
                                .font(.caption.monospacedDigit().weight(.bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .flowFlatCapsule()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct TodoOverviewHeaderRow: View {
    let todayMinutes: Int
    let dailyGoalMinutes: Int
    let pendingTasks: [TaskItem]

    private var percentageValue: Int {
        let safeGoal = max(1, dailyGoalMinutes)
        return Int(min(100, round(Double(todayMinutes) / Double(safeGoal) * 100)))
    }

    var body: some View {
        let clampedGoal = Double(max(15, dailyGoalMinutes))
        let clampedCurrent = min(Double(todayMinutes), clampedGoal)
        let estTotal = pendingTasks.reduce(0) { $0 + $1.estimatedPomodoros }

        HStack(spacing: 16) {
            Gauge(value: clampedCurrent, in: 0...clampedGoal) {
                Image(systemName: "flame.fill")
            } currentValueLabel: {
                Text("\(percentageValue)%")
                    .font(.caption2.monospacedDigit())
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(.primary)

            VStack(alignment: .leading, spacing: 3) {
                Text("今日已专注 \(FlowTheme.formatDurationMinutes(todayMinutes))")
                    .font(.subheadline.weight(.semibold))
                Text("剩余 \(pendingTasks.count) 项待办 · 预估 \(estTotal) 番茄 · 目标 \(dailyGoalMinutes) 分钟")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct SmartQuickCaptureRow: View {
    @Binding var quickInput: String
    let parsedDraft: ParsedQuickTaskDraft?
    let onSubmit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                TextField("智能速记（如：明天14:00 方案推敲 #方案设计 ! 3番茄）", text: $quickInput)
                    .submitLabel(.done)
                    .onSubmit(onSubmit)

                if !quickInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("添加", action: onSubmit)
                        .font(.subheadline.weight(.semibold))
                }
            }

            if let draft = parsedDraft, draft.hasExtractedMetadata {
                let chips = draft.previewChips()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("识别：\(draft.cleanTitle)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.primary)
                        ForEach(chips, id: \.self) { chip in
                            Text(chip)
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                        }
                    }
                }
            }
        }
    }
}

private struct EisenhowerQuadrantCard: View {
    let quadrant: EisenhowerQuadrant
    let tasks: [TaskItem]
    let onToggleTask: (TaskItem) -> Void
    let onFocusTask: (TaskItem) -> Void
    let onEditTask: (TaskItem) -> Void
    let onMoveQuadrant: (TaskItem, EisenhowerQuadrant) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: quadrant.symbolName)
                    .font(.caption.weight(.bold))
                VStack(alignment: .leading, spacing: 1) {
                    Text(quadrant.title)
                        .font(.caption.weight(.bold))
                    Text(quadrant.subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(tasks.count)")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Divider()

            if tasks.isEmpty {
                Text("暂无事项")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 74, alignment: .center)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(tasks.prefix(5)) { task in
                        HStack(spacing: 6) {
                            Button {
                                onToggleTask(task)
                            } label: {
                                Image(systemName: "circle")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)

                            Text(task.title)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .onTapGesture { onEditTask(task) }

                            Button {
                                onFocusTask(task)
                            } label: {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(FlowTheme.invertedForeground)
                                    .frame(width: 20, height: 20)
                                    .background(Color.primary, in: Circle())
                            }
                            .buttonStyle(.plain)
                        }
                        .contextMenu {
                            Button { onFocusTask(task) } label: {
                                Label("开始番茄专注", systemImage: "timer")
                            }
                            Menu("移动至其他象限") {
                                ForEach(EisenhowerQuadrant.allCases) { targetQ in
                                    if targetQ != quadrant {
                                        Button(targetQ.title) {
                                            onMoveQuadrant(task, targetQ)
                                        }
                                    }
                                }
                            }
                            Button { onEditTask(task) } label: {
                                Label("编辑详情", systemImage: "pencil")
                            }
                        }
                    }
                    if tasks.count > 5 {
                        Text("还有 \(tasks.count - 5) 项…")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(minHeight: 168, alignment: .topLeading)
        .flowFlatCard(cornerRadius: 14)
    }
}

private struct NativeTaskRow: View {
    let task: TaskItem
    let completedPomodoros: Int
    let isScheduledToday: Bool
    let onToggle: () -> Void
    let onToggleSubtask: (UUID) -> Void
    let onStartFocus: () -> Void
    let onScheduleToday: () -> Void
    let onSaveAsTemplate: () -> Void
    let onMoveQuadrant: (EisenhowerQuadrant) -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var showSubtasks: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 12) {
                Button(action: onToggle) {
                    Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(task.isCompleted ? .secondary : FlowTheme.priorityColor(task.priority))
                }
                .buttonStyle(.plain)

                taskMainLabels
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onEdit)

                Spacer(minLength: 4)

                trailingAccessoryControls
            }

            if showSubtasks && !task.subtasks.isEmpty {
                subtasksChecklist
            }
        }
        .padding(.vertical, 2)
        .contextMenu {
            if !task.isCompleted {
                Button(action: onStartFocus) {
                    Label("立即开始番茄专注", systemImage: "timer")
                }
                Button(action: onScheduleToday) {
                    Label("智能排入今日日历", systemImage: "calendar.badge.plus")
                }
                Menu("设置四象限分类") {
                    ForEach(EisenhowerQuadrant.allCases) { q in
                        Button(q.title) { onMoveQuadrant(q) }
                    }
                }
            }
            Button(action: onSaveAsTemplate) {
                Label("存为常用子步骤模板", systemImage: "doc.badge.plus")
            }
            Button(action: onEdit) {
                Label("编辑任务详情", systemImage: "slider.horizontal.3")
            }
            Button(action: onToggle) {
                Label(task.isCompleted ? "设为未完成" : "标记已完成", systemImage: "checkmark.circle")
            }
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label("删除待办", systemImage: "trash")
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive, action: onDelete) {
                Label("删除", systemImage: "trash")
            }
            Button(action: onEdit) {
                Label("详情", systemImage: "info.circle")
            }
            .tint(.gray)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button(action: onScheduleToday) {
                Label("排期", systemImage: "calendar.badge.plus")
            }
            .tint(.primary)
        }
    }

    private var taskMainLabels: some View {
        let overdue = task.isOverdue()
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                if task.priority == .high && !task.isCompleted {
                    Text(task.isUrgent ? "!!" : "!")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FlowTheme.coral)
                }
                Text(task.title)
                    .font(.body)
                    .strikethrough(task.isCompleted)
                    .foregroundStyle(task.isCompleted ? .secondary : .primary)
            }

            HStack(spacing: 7) {
                Text(task.category)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)

                Text("·")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)

                Text("\(completedPomodoros)/\(task.estimatedPomodoros) 番茄")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)

                if overdue {
                    Text("已逾期")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(FlowTheme.coral)
                } else if task.recurrence != .none {
                    Label(task.recurrence.label, systemImage: "repeat")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if isScheduledToday {
                    Label("已排期", systemImage: "calendar")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var trailingAccessoryControls: some View {
        if !task.subtasks.isEmpty {
            let doneCount = task.subtasks.filter { $0.isCompleted }.count
            Button {
                withAnimation(.snappy) { showSubtasks.toggle() }
            } label: {
                Text("\(doneCount)/\(task.subtasks.count)")
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.07), in: Capsule())
            }
            .buttonStyle(.plain)
        }

        if !task.isCompleted {
            Button(action: onStartFocus) {
                Image(systemName: "play.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(FlowTheme.invertedForeground)
                    .frame(width: 28, height: 28)
                    .background(Color.primary, in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var subtasksChecklist: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(task.subtasks) { sub in
                Button {
                    onToggleSubtask(sub.id)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: sub.isCompleted ? "checkmark.circle.fill" : "circle")
                            .font(.caption)
                            .foregroundStyle(sub.isCompleted ? .secondary : .primary)
                        Text(sub.title)
                            .font(.footnote)
                            .strikethrough(sub.isCompleted)
                            .foregroundStyle(sub.isCompleted ? .secondary : .primary)
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 34)
        .padding(.top, 2)
    }
}

struct TaskEditorSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existingTask: TaskItem?
    let onNotice: ((String) -> Void)?

    @State private var title: String = ""
    @State private var notes: String = ""
    @State private var category: String = "核心专注"
    @State private var customCategory: String = ""
    @State private var priority: TaskPriority = .medium
    @State private var isUrgent: Bool = false
    @State private var recurrence: TaskRecurrenceRule = .none
    @State private var estimatedPomodoros: Int = 2
    @State private var hasDueDate: Bool = true
    @State private var dueDate: Date = Date()
    @State private var scheduleIntoTodayCalendar: Bool = false
    @State private var subtasks: [SubtaskItem] = []
    @State private var newSubtaskTitle: String = ""
    @State private var alsoSaveAsTemplate: Bool = false

    init(existingTask: TaskItem?, onNotice: ((String) -> Void)? = nil) {
        self.existingTask = existingTask
        self.onNotice = onNotice
    }

    var body: some View {
        NavigationStack {
            Form {
                if existingTask == nil && !store.taskTemplates.isEmpty {
                    Section("一键套用常用模板") {
                        Menu {
                            ForEach(store.taskTemplates) { tpl in
                                Button {
                                    applyTemplateFields(tpl)
                                } label: {
                                    Text("\(tpl.name) · \(tpl.subtaskTitles.count) 个子步骤")
                                }
                            }
                        } label: {
                            HStack {
                                Label("从已保存的子步骤模板填入…", systemImage: "doc.on.doc")
                                Spacer()
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("事项内容") {
                    TextField("标题", text: $title)
                    TextField("备注", text: $notes, axis: .vertical)
                        .lineLimit(2...5)
                }

                Section {
                    Picker("分类", selection: $category) {
                        ForEach(store.categories, id: \.self) { cat in
                            Text(cat).tag(cat)
                        }
                    }

                    HStack {
                        TextField("新建自定义分类…", text: $customCategory)
                        if !customCategory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button("添加") {
                                let trimmed = customCategory.trimmingCharacters(in: .whitespacesAndNewlines)
                                category = trimmed
                                if !store.categories.contains(trimmed) {
                                    store.categories.append(trimmed)
                                }
                                customCategory = ""
                            }
                        }
                    }

                    Picker("重要度", selection: $priority) {
                        ForEach(TaskPriority.allCases) { p in
                            Text(p.label).tag(p)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle("标记为紧急事项（进入紧急象限）", isOn: $isUrgent)

                    Picker("重复周期", selection: $recurrence) {
                        ForEach(TaskRecurrenceRule.allCases) { rule in
                            Label(rule.label, systemImage: rule.symbolName).tag(rule)
                        }
                    }
                } header: {
                    Text("属性、四象限与周期重复")
                } footer: {
                    if recurrence == .weekdays && store.preferences.showChineseStatutoryHolidays {
                        Text("已关联中国法定节假日调休表：完成事项后将自动跳过法定休假日并包含周末调休工作日。")
                    }
                }

                Section("时间与番茄预估") {
                    let estMinutes = estimatedPomodoros * store.preferences.focusMinutes
                    Stepper("预估 \(estimatedPomodoros) 番茄（\(estMinutes) 分钟）",
                            value: $estimatedPomodoros,
                            in: 1...16)

                    Toggle("截止日期", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker("日期", selection: $dueDate, displayedComponents: .date)
                    }

                    if existingTask == nil {
                        Toggle("保存后自动智能排入今日日历", isOn: $scheduleIntoTodayCalendar)
                    }
                }

                Section("子步骤与模板沉淀") {
                    ForEach(subtasks) { sub in
                        HStack {
                            Image(systemName: sub.isCompleted ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(.secondary)
                            Text(sub.title)
                        }
                    }
                    .onDelete { subtasks.remove(atOffsets: $0) }

                    HStack {
                        TextField("添加子步骤…", text: $newSubtaskTitle)
                        Button("添加") {
                            let trimmed = newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            subtasks.append(SubtaskItem(title: trimmed))
                            newSubtaskTitle = ""
                        }
                        .disabled(newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    Toggle("同时沉淀为常用任务模板", isOn: $alsoSaveAsTemplate)
                }
            }
            .navigationTitle(existingTask == nil ? "新建事项" : "事项详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        saveTask()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let t = existingTask {
                    title = t.title
                    notes = t.notes
                    category = t.category
                    priority = t.priority
                    isUrgent = t.isUrgent
                    recurrence = t.recurrence
                    estimatedPomodoros = t.estimatedPomodoros
                    hasDueDate = t.dueDate != nil
                    dueDate = t.dueDate ?? Date()
                    subtasks = t.subtasks
                } else {
                    category = store.categories.first ?? "核心专注"
                }
            }
        }
    }

    private func applyTemplateFields(_ tpl: TaskTemplateItem) {
        title = tpl.name
        notes = tpl.notes
        category = tpl.category
        priority = tpl.priority
        isUrgent = tpl.isUrgent
        estimatedPomodoros = tpl.estimatedPomodoros
        subtasks = tpl.subtaskTitles.map { SubtaskItem(title: $0) }
        store.triggerSelectionHaptic()
    }

    private func saveTask() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let finalTask: TaskItem
        if var existing = existingTask {
            existing.title = trimmed
            existing.notes = notes
            existing.category = category
            existing.priority = priority
            existing.isUrgent = isUrgent
            existing.recurrence = recurrence
            existing.estimatedPomodoros = estimatedPomodoros
            existing.dueDate = hasDueDate ? dueDate : nil
            existing.subtasks = subtasks
            store.updateTask(existing)
            finalTask = existing
        } else {
            let created = TaskItem(
                title: trimmed,
                notes: notes,
                category: category,
                priority: priority,
                recurrence: recurrence,
                isUrgent: isUrgent,
                estimatedPomodoros: estimatedPomodoros,
                dueDate: hasDueDate ? dueDate : nil,
                subtasks: subtasks
            )
            store.addTask(created, scheduleToday: scheduleIntoTodayCalendar)
            finalTask = created
        }

        if alsoSaveAsTemplate {
            store.saveTaskAsTemplate(from: finalTask)
            onNotice?("已保存事项并沉淀为模板")
        }
    }
}

struct MicroHabitManagerSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var newTitle: String = ""
    @State private var newSymbol: String = "book.closed"
    @State private var enableFocusAutoLink: Bool = true
    @State private var selectedCategory: String = "专业精读"
    @State private var targetFocusMinutes: Int = 25

    private let symbolOptions = ["book.closed", "flame", "moon.stars", "pencil.and.outline", "sparkles", "figure.walk"]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("习惯名称（如：晨读文献 25m / 晚间日清）", text: $newTitle)

                    Picker("图标", selection: $newSymbol) {
                        ForEach(symbolOptions, id: \.self) { sym in
                            Label(sym, systemImage: sym).tag(sym)
                        }
                    }

                    Toggle("关联专注分类自动打卡", isOn: $enableFocusAutoLink)

                    if enableFocusAutoLink {
                        Picker("关联分类", selection: $selectedCategory) {
                            ForEach(store.categories, id: \.self) { cat in
                                Text(cat).tag(cat)
                            }
                        }
                        Stepper("当日达标时长：\(targetFocusMinutes) 分钟", value: $targetFocusMinutes, in: 10...180, step: 5)
                    }

                    Button("添加日常微习惯") {
                        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        store.addMicroHabit(
                            MicroHabitItem(
                                title: trimmed,
                                symbolName: newSymbol,
                                linkedCategory: enableFocusAutoLink ? selectedCategory : nil,
                                targetFocusMinutes: targetFocusMinutes
                            )
                        )
                        newTitle = ""
                    }
                    .fontWeight(.semibold)
                    .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text("新增日常微习惯")
                } footer: {
                    Text("开启“关联专注分类自动打卡”后，只要当日在该分类有效专注满目标时长，无需手点也会自动完成今日打卡；任意微习惯累计打卡满 14 天可点亮「习惯长青」徽章。")
                }

                Section("当前日常微习惯") {
                    if store.microHabits.isEmpty {
                        Text("暂无微习惯")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.microHabits) { habit in
                            let doneToday = habit.isCompleted(on: Date())
                            HStack(spacing: 12) {
                                Button {
                                    store.toggleMicroHabitToday(habit.id)
                                } label: {
                                    Image(systemName: doneToday ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(.primary)
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(habit.title)
                                        .font(.subheadline.weight(.semibold))
                                    if let linked = habit.linkedCategory {
                                        Text("自动联动：\(linked) ≥ \(habit.targetFocusMinutes)分 · 累计 \(habit.totalCompletedDaysCount()) 天")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    } else {
                                        Text("手动轻点打卡 · 累计 \(habit.totalCompletedDaysCount()) 天")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                Spacer()

                                Text("连击 \(habit.currentStreak())d")
                                    .font(.caption.monospacedDigit().weight(.bold))
                                    .foregroundStyle(.secondary)
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    store.deleteMicroHabit(habit.id)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("日常微习惯")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                selectedCategory = store.categories.first ?? "专业精读"
            }
        }
    }
}

struct TaskTemplateManagerSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let onInstantiated: ((String) -> Void)?

    @State private var name: String = ""
    @State private var category: String = "核心专注"
    @State private var estimatedPomodoros: Int = 2
    @State private var rawStepsText: String = ""

    init(onInstantiated: ((String) -> Void)? = nil) {
        self.onInstantiated = onInstantiated
    }

    var body: some View {
        NavigationStack {
            List {
                Section("可用子步骤模板（点击一键生成待办）") {
                    if store.taskTemplates.isEmpty {
                        Text("暂无模板，可在下方新建或在任意待办长按“存为常用子步骤模板”。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.taskTemplates) { tpl in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(tpl.name)
                                        .font(.subheadline.weight(.semibold))
                                    Text("\(tpl.category) · \(tpl.estimatedPomodoros) 番茄 · \(tpl.subtaskTitles.count) 个子步骤")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    if !tpl.subtaskTitles.isEmpty {
                                        Text(tpl.subtaskTitles.joined(separator: " → "))
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Button("生成") {
                                    store.instantiateTaskFromTemplate(tpl, scheduleToday: false)
                                    onInstantiated?(tpl.name)
                                    dismiss()
                                }
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .flowFlatPrimaryButton(cornerRadius: 8)
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    store.deleteTaskTemplate(tpl.id)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }

                Section {
                    TextField("模板标题（如：章节文献精读与笔记闭环）", text: $name)
                    Picker("默认分类", selection: $category) {
                        ForEach(store.categories, id: \.self) { cat in
                            Text(cat).tag(cat)
                        }
                    }
                    Stepper("默认预估：\(estimatedPomodoros) 番茄", value: $estimatedPomodoros, in: 1...12)
                    TextField("输入子步骤（每行一个步骤）…", text: $rawStepsText, axis: .vertical)
                        .lineLimit(3...6)

                    Button("保存新模板") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        let steps = rawStepsText
                            .components(separatedBy: .newlines)
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        store.addTaskTemplate(
                            TaskTemplateItem(
                                name: trimmed,
                                category: category,
                                priority: .high,
                                estimatedPomodoros: estimatedPomodoros,
                                subtaskTitles: steps
                            )
                        )
                        name = ""
                        rawStepsText = ""
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text("新建常用子步骤模板")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("子步骤任务模板")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                category = store.categories.first ?? "核心专注"
            }
        }
    }
}

struct MilestoneManagerSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var newTitle: String = ""
    @State private var newTargetDate: Date = Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date()
    @State private var newSymbol: String = "flag.checkered"

    private let symbolOptions = ["flag.checkered", "graduationcap.fill", "star.fill", "flame.fill", "calendar.badge.exclamationmark"]

    var body: some View {
        NavigationStack {
            List {
                Section("新增倒数日目标（自动同步至桌面小组件）") {
                    TextField("目标名称（如：重要考试 / 方案终审）", text: $newTitle)
                    DatePicker("目标日期", selection: $newTargetDate, displayedComponents: .date)
                    Picker("图标", selection: $newSymbol) {
                        ForEach(symbolOptions, id: \.self) { sym in
                            Label(sym, systemImage: sym).tag(sym)
                        }
                    }

                    Button("添加倒数日节点") {
                        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        store.addMilestone(
                            CountdownMilestone(
                                title: trimmed,
                                targetDate: newTargetDate,
                                symbolName: newSymbol,
                                isPinned: true
                            )
                        )
                        newTitle = ""
                    }
                    .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Section("当前目标节点") {
                    if store.milestones.isEmpty {
                        Text("暂无倒数日目标")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.milestones) { ms in
                            let days = ms.daysRemaining()
                            HStack {
                                Image(systemName: ms.symbolName)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ms.title)
                                        .font(.subheadline.weight(.medium))
                                    Text(ms.targetDate.formatted(date: .numeric, time: .omitted))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(days >= 0 ? "剩余 \(days) 天" : "已过 \(abs(days)) 天")
                                    .font(.subheadline.monospacedDigit().weight(.bold))
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    store.deleteMilestone(ms.id)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("目标倒数日")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
