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

private enum TodoSortMode: String, CaseIterable, Identifiable {
    case manual = "手动排序"
    case priority = "按优先级"
    case workload = "按预估番茄"

    var id: String { rawValue }
}

struct TodoListView: View {
    @EnvironmentObject private var store: FlowStore
    @State private var selectedFilter: TodoFilter = .active
    @State private var sortMode: TodoSortMode = .manual
    @State private var selectedCategoryFilter: String?
    @State private var searchText: String = ""
    @State private var quickTitle: String = ""
    @State private var editingTask: TaskItem?
    @State private var showingNewTaskSheet = false
    @State private var bannerNotice: String?

    private var filteredTasks: [TaskItem] {
        let cal = Calendar.current
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let base = store.tasks.filter { task in
            if let cat = selectedCategoryFilter, task.category != cat {
                return false
            }
            if !query.isEmpty {
                let hitTitle = task.title.lowercased().contains(query)
                let hitCat = task.category.lowercased().contains(query)
                let hitNotes = task.notes.lowercased().contains(query)
                if !(hitTitle || hitCat || hitNotes) { return false }
            }

            switch selectedFilter {
            case .active:
                return !task.isCompleted
            case .today:
                guard !task.isCompleted else { return false }
                if let due = task.dueDate, cal.isDateInToday(due) { return true }
                return store.timeBlocks.contains {
                    $0.taskId == task.id && cal.isDateInToday($0.startAt)
                }
            case .high:
                return !task.isCompleted && task.priority == .high
            case .completed:
                return task.isCompleted
            case .all:
                return true
            }
        }

        return base.sorted { lhs, rhs in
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

    private var todayFocusMinutes: Int {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: store.now)
        let dayMap = AnalyticsEngine.dailySecondsMap(
            sessions: AnalyticsEngine.validSessions(
                from: store.sessions,
                minimumValidMinutes: store.preferences.minimumValidMinutes
            ),
            calendar: cal
        )
        return Int(round(Double(dayMap[todayStart, default: 0]) / 60.0))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 16) {
                        Gauge(
                            value: min(Double(todayFocusMinutes), Double(store.preferences.dailyGoalMinutes)),
                            in: 0...Double(max(15, store.preferences.dailyGoalMinutes))
                        ) {
                            Image(systemName: "flame.fill")
                        } currentValueLabel: {
                            Text("\(Int(min(100, round(Double(todayFocusMinutes) / Double(max(1, store.preferences.dailyGoalMinutes)) * 100))))%")
                                .font(.caption2.monospacedDigit())
                        }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(.primary)

                        VStack(alignment: .leading, spacing: 3) {
                            Text("今日已专注 \(FlowTheme.formatDurationMinutes(todayFocusMinutes))")
                                .font(.subheadline.weight(.semibold))
                            let pending = store.tasks.filter { !$0.isCompleted }
                            let estTotal = pending.reduce(0) { $0 + $1.estimatedPomodoros }
                            Text("剩余 \(pending.count) 项待办 · 预估 \(estTotal) 番茄 · 目标 \(store.preferences.dailyGoalMinutes) 分钟")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)

                    HStack(spacing: 10) {
                        Image(systemName: "plus.circle")
                            .foregroundStyle(.secondary)
                        TextField("快速新建待办（回车直接创建）…", text: $quickTitle)
                            .submitLabel(.done)
                            .onSubmit(submitQuickTask)
                        if !quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button("添加", action: submitQuickTask)
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                }

                Section {
                    if filteredTasks.isEmpty {
                        ContentUnavailableView(
                            searchText.isEmpty ? "没有匹配的待办事项" : "未找到“\(searchText)”",
                            systemImage: "checklist.checked",
                            description: Text("可在上方输入框直接回车添加，或从右上角菜单一键导入 iOS 系统提醒事项。")
                        )
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(filteredTasks) { task in
                            NativeTaskRow(
                                task: task,
                                completedPomodoros: store.completedPomodorosCount(for: task.id),
                                isScheduledToday: store.timeBlocks.contains {
                                    $0.taskId == task.id && Calendar.current.isDateInToday($0.startAt)
                                },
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
                        .onMove { source, destination in
                            sortMode = .manual
                            store.moveTasks(in: filteredTasks, from: source, to: destination)
                        }
                    }
                } header: {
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
            }
            .listStyle(.insetGrouped)
            .searchable(text: $searchText, prompt: "搜索待办、分类或备注")
            .navigationTitle("待办")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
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
                                notifyBanner(count > 0 ? "已从系统提醒事项导入 \(count) 项" : "暂无可新导入的未完成提醒事项")
                            }
                        } label: {
                            Label("从系统“提醒事项”导入", systemImage: "tray.and.arrow.down")
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }

                    Button {
                        showingNewTaskSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .overlay(alignment: .top) {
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
            .onChange(of: store.spotlightHighlightedTaskId) { _, newId in
                if let id = newId, let found = store.tasks.first(where: { $0.id == id }) {
                    editingTask = found
                    store.spotlightHighlightedTaskId = nil
                }
            }
            .sheet(isPresented: $showingNewTaskSheet) {
                TaskEditorSheet(existingTask: nil)
                    .environmentObject(store)
            }
            .sheet(item: $editingTask) { task in
                TaskEditorSheet(existingTask: task)
                    .environmentObject(store)
            }
        }
    }

    private func submitQuickTask() {
        let trimmed = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let task = TaskItem(
            title: trimmed,
            category: selectedCategoryFilter ?? store.categories.first ?? "核心专注",
            priority: selectedFilter == .high ? .high : .medium,
            estimatedPomodoros: 2,
            dueDate: Date()
        )
        store.addTask(task)
        quickTitle = ""
    }

    private func notifyBanner(_ text: String) {
        withAnimation { bannerNotice = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation {
                if bannerNotice == text { bannerNotice = nil }
            }
        }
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

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        if task.priority == .high && !task.isCompleted {
                            Text("!")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(FlowTheme.coral)
                        }
                        Text(task.title)
                            .font(.body)
                            .strikethrough(task.isCompleted)
                            .foregroundStyle(task.isCompleted ? .secondary : .primary)
                    }

                    HStack(spacing: 8) {
                        Text(task.category)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)

                        Text("·")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)

                        Text("\(completedPomodoros)/\(task.estimatedPomodoros) 番茄")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)

                        if isScheduledToday {
                            Label("已排期", systemImage: "calendar")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        if task.externalReminderIdentifier != nil {
                            Image(systemName: "apple.logo")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: onEdit)

                Spacer(minLength: 4)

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
                            .foregroundStyle(FlowTheme.invertedForeground)
                            .frame(width: 28, height: 28)
                            .background(Color.primary, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }

            if showSubtasks && !task.subtasks.isEmpty {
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
        .padding(.vertical, 2)
        .contextMenu {
            if !task.isCompleted {
                Button(action: onStartFocus) {
                    Label("立即开始番茄专注", systemImage: "timer")
                }
                Button(action: onScheduleToday) {
                    Label("排入今日日历空闲段", systemImage: "calendar.badge.plus")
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
}

struct TaskEditorSheet: View {
    @EnvironmentObject private var store: FlowStore
    @Environment(\.dismiss) private var dismiss

    let existingTask: TaskItem?

    @State private var title: String = ""
    @State private var notes: String = ""
    @State private var category: String = "核心专注"
    @State private var customCategory: String = ""
    @State private var priority: TaskPriority = .medium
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

                Section("属性与分类") {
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

                    Picker("优先级", selection: $priority) {
                        ForEach(TaskPriority.allCases) { p in
                            Text(p.label).tag(p)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("时间与番茄预估") {
                    Stepper("预估 \(estimatedPomodoros) 番茄（\(estimatedPomodoros * store.preferences.focusMinutes) 分钟）",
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

    private func saveTask() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if var existing = existingTask {
            existing.title = trimmed
            existing.notes = notes
            existing.category = category
            existing.priority = priority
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
                estimatedPomodoros: estimatedPomodoros,
                dueDate: hasDueDate ? dueDate : nil,
                subtasks: subtasks
            )
            store.addTask(created, scheduleToday: scheduleIntoTodayCalendar)
        }
    }
}
