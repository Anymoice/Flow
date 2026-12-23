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
                    TaskEditorSheet(existingTask: nil)
                }
                .sheet(item: $editingTask) { task in
                    TaskEditorSheet(existingTask: task)
                }
                .sheet(isPresented: $showingMilestoneSheet) {
                    MilestoneManagerSheet()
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
                        description: Text("支持输入“明天下午3点 方案推敲 #方案设计 !高优 3番茄”自动解析并排入日历。")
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

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !store.milestones.isEmpty {
                    MilestoneCountdownStrip(
                        milestones: store.milestones,
                        onManageTap: { showingMilestoneSheet = true }
                    )
                }

                VStack(alignment: .leading, spacing: 8) {
                    SmartQuickCaptureRow(
                        quickInput: $quickInput,
                        parsedDraft: liveParsedDraft,
                        onSubmit: submitQuickTask
                    )
                }
                .padding(14)
                .flowGlassCard(cornerRadius: 16)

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
                .flowGlassCapsule()
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
        .listStyle(.insetGrouped)
        .searchable(text: $searchText, prompt: "搜索待办、分类或备注")
        .navigationTitle("待办")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                EditButton()
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                filterToolbarMenu
                Button {
                    showingNewTaskSheet = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .overlay(alignment: .top) {
            bannerOverlayView
        }
        .onChange(of: store.spotlightHighlightedTaskId) { _, newId in
            handleSpotlightSelection(newId)
        }
    }

    private var todayGoalSummaryRow: some View {
        let pending = store.tasks.filter { !$0.isCompleted }
        let estTotal = pending.reduce(0) { $0 + $1.estimatedPomodoros }

        return HStack(spacing: 16) {
            Gauge(value: goalClampedValue, in: 0...goalMaxMinutes) {
                Image(systemName: "flame.fill")
            } currentValueLabel: {
                Text("\(goalPercentInt)%")
                    .font(.caption2.monospacedDigit())
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(.primary)

            VStack(alignment: .leading, spacing: 3) {
                Text("今日已专注 \(FlowTheme.formatDurationMinutes(todayFocusMinutes))")
                    .font(.subheadline.weight(.semibold))
                Text("剩余 \(pending.count) 项待办 · 预估 \(estTotal) 番茄 · 目标 \(store.preferences.dailyGoalMinutes) 分钟")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private var quickAddTaskRow: some View {
        let isEmptyInput = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 10) {
            Image(systemName: "plus.circle")
                .foregroundStyle(.secondary)
            TextField("快速新建待办（回车直接创建）…", text: $quickTitle)
                .submitLabel(.done)
                .onSubmit(submitQuickTask)
            if !isEmptyInput {
                Button("添加", action: submitQuickTask)
                    .font(.subheadline.weight(.semibold))
            }
        }
    }

    @ViewBuilder
    private var tasksSectionRows: some View {
        if filteredTasks.isEmpty {
            let emptyTitle = searchText.isEmpty ? "没有匹配的待办事项" : "未找到“\(searchText)”"
            ContentUnavailableView(
                emptyTitle,
                systemImage: "checklist.checked",
                description: Text("可在上方输入框直接回车添加，或从右上角菜单一键导入 iOS 系统提醒事项。")
            )
            .listRowBackground(Color.clear)
        } else {
            ForEach(filteredTasks) { task in
                taskRowView(for: task)
            }
            .onMove { source, destination in
                sortMode = .manual
                store.moveTasks(in: filteredTasks, from: source, to: destination)
            }
        }
    }

    private func taskRowView(for task: TaskItem) -> some View {
        let scheduled = store.timeBlocks.contains {
            $0.taskId == task.id && Calendar.current.isDateInToday($0.startAt)
        }
        return NativeTaskRow(
            task: task,
            completedPomodoros: store.completedPomodorosCount(for: task.id),
            isScheduledToday: scheduled,
            onToggle: { store.toggleTaskCompletion(task.id) },
            onToggleSubtask: { subId in store.toggleSubtask(taskId: task.id, subtaskId: subId) },
            onStartFocus: { store.launchFocus(for: task) },
            onScheduleToday: {
                store.scheduleTaskIntoNextAvailableSlot(task, on: Date())
                notifyBanner("已排入今日日历空闲时段")
            },
            onEdit: { editingTask = task },
            onDelete: { store.deleteTask(task.id) }
        )
    }

    private var tasksSectionHeader: some View {
        HStack {
            Text(selectedFilter.rawValue)
            if let cat = selectedCategoryFilter {
                Text("· \(cat)")
            }
            Spacer()
            Text("\(filteredTasks.count) 项")
                .monospacedDigit()
        }
    }

    private var filterToolbarMenu: some View {
        Menu {
            Picker("视图过滤", selection: $selectedFilter) {
                ForEach(TodoFilter.allCases) { f in
                    Label(f.rawValue, systemImage: f.symbolName).tag(f)
                }
            }

            Picker("分类过滤", selection: $selectedCategoryFilter) {
                Text("全部分类").tag(String?.none)
                ForEach(store.categories, id: \.self) { cat in
                    Text(cat).tag(String?.some(cat))
                }
            }

            Picker("排序方式", selection: $sortMode) {
                ForEach(TodoSortMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }

            Divider()

            Button {
                Task {
                    let count = await store.importIncompleteAppleReminders()
                    let msg = count > 0 ? "已从系统提醒事项导入 \(count) 项" : "暂无可新导入的未完成提醒事项"
                    notifyBanner(msg)
                }
            } label: {
                Label("从系统“提醒事项”导入", systemImage: "tray.and.arrow.down")
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
        }
    }

    @ViewBuilder
    private var bannerOverlayView: some View {
        if let msg = bannerNotice {
            Text(msg)
                .font(.footnote.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func handleSpotlightSelection(_ newId: UUID?) {
        guard let id = newId, let found = store.tasks.first(where: { $0.id == id }) else {
            return
        }
        editingTask = found
        store.spotlightHighlightedTaskId = nil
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

// MARK: - iOS 26 / iOS 27 Native Toolbar with ToolbarSpacer

private struct TodoModernToolbarModifier: ViewModifier {
    @Binding var layoutMode: TodoLayoutMode
    @Binding var selectedFilter: TodoFilter
    @Binding var selectedCategoryFilter: String?
    @Binding var sortMode: TodoSortMode
    let categories: [String]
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

// MARK: - Subviews (Decomposed for Instant SwiftUI Type-Checking & 120fps Scrolling)

private struct MilestoneCountdownStrip: View {
    let milestones: [CountdownMilestone]
    let onManageTap: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            FlowGlassGroup(spacing: 10) {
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
                                    .background(Color.primary.opacity(0.10), in: Capsule())
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .flowGlassCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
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
                                    .padding(5)
                                    .background(Color.primary.opacity(0.10), in: Circle())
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
        .flowGlassCard(cornerRadius: 16)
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
        VStack(alignment: .leading, spacing: 4) {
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

                if task.recurrence != .none {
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
                    .font(.caption.weight(.bold))
                    .frame(width: 28, height: 28)
            }
            .flowProminentButtonStyle()
            .clipShape(Circle())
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

    var body: some View {
        NavigationStack {
            Form {
                Section("事项内容") {
                    TextField("标题", text: $title)
                    TextField("备注", text: $notes, axis: .vertical)
                        .lineLimit(2...5)
                }

                Section("属性、四象限与周期重复") {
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

                Section("子步骤") {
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

            Picker("优先级", selection: $priority) {
                ForEach(TaskPriority.allCases) { p in
                    Text(p.label).tag(p)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var timeAndPomodoroSection: some View {
        let totalEstMins = estimatedPomodoros * store.preferences.focusMinutes
        return Section("时间与番茄预估") {
            Stepper("预估 \(estimatedPomodoros) 番茄（\(totalEstMins) 分钟）",
                    value: $estimatedPomodoros,
                    in: 1...16)

            Toggle("截止日期", isOn: $hasDueDate)
            if hasDueDate {
                DatePicker("日期", selection: $dueDate, displayedComponents: .date)
            }

            if existingTask == nil {
                Toggle("保存后自动排入今日日历", isOn: $scheduleIntoTodayCalendar)
            }
        }
    }

    private var subtasksEditorSection: some View {
        Section("子步骤") {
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
        }
    }

    private func loadInitialValues() {
        if let t = existingTask {
            title = t.title
            notes = t.notes
            category = t.category
            priority = t.priority
            estimatedPomodoros = t.estimatedPomodoros
            hasDueDate = t.dueDate != nil
            dueDate = t.dueDate ?? Date()
            subtasks = t.subtasks
        } else {
            category = store.categories.first ?? "核心专注"
        }
    }

    private func saveTask() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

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
