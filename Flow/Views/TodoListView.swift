import SwiftUI
import UIKit

private enum TodoFilter: String, CaseIterable, Identifiable {
    case active = "待完成"
    case today = "今日"
    case high = "高优"
    case completed = "已完成"

    var id: String { rawValue }
}

struct TodoListView: View {
    @EnvironmentObject private var store: FlowStore
    @State private var selectedFilter: TodoFilter = .active
    @State private var quickTitle: String = ""
    @State private var editingTask: TaskItem?
    @State private var showingNewTaskSheet = false
    @State private var toastMessage: String?

    private var filteredTasks: [TaskItem] {
        let cal = Calendar.current
        return store.tasks
            .filter { task in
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
                }
            }
            .sorted { lhs, rhs in
                if lhs.isCompleted != rhs.isCompleted {
                    return !lhs.isCompleted
                }
                if lhs.priority.sortRank != rhs.priority.sortRank {
                    return lhs.priority.sortRank < rhs.priority.sortRank
                }
                return lhs.createdAt > rhs.createdAt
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
            VStack(spacing: 0) {
                headerSummaryStrip

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(TodoFilter.allCases) { filter in
                            Button {
                                selectedFilter = filter
                            } label: {
                                Text(filter.rawValue)
                                    .font(.subheadline.weight(selectedFilter == filter ? .semibold : .regular))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(
                                        selectedFilter == filter
                                            ? FlowTheme.accent
                                            : Color(uiColor: .secondarySystemGroupedBackground),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(selectedFilter == filter ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                quickAddBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)

                if filteredTasks.isEmpty {
                    ContentUnavailableView(
                        selectedFilter == .completed ? "暂无已完成任务" : "当前列表已清空",
                        systemImage: "checkmark.circle",
                        description: Text("可以在上方快速添加任务，或点击右上角配置详细预估番茄数与日程。")
                    )
                } else {
                    List {
                        ForEach(filteredTasks) { task in
                            TaskRowCard(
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
                                    showToast("已排入今日日历空闲时段")
                                },
                                onEdit: { editingTask = task }
                            )
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    store.deleteTask(task.id)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }

                                Button {
                                    editingTask = task
                                } label: {
                                    Label("编辑", systemImage: "pencil")
                                }
                                .tint(.gray)
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button {
                                    store.scheduleTaskIntoNextAvailableSlot(task, on: Date())
                                    showToast("已排入今日日历")
                                } label: {
                                    Label("排入日历", systemImage: "calendar.badge.plus")
                                }
                                .tint(FlowTheme.accent)
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Flow")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewTaskSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                }
            }
            .overlay(alignment: .top) {
                if let msg = toastMessage {
                    Text(msg)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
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

    private var headerSummaryStrip: some View {
        let pendingCount = store.tasks.filter { !$0.isCompleted }.count
        let totalEst = store.tasks.filter { !$0.isCompleted }.reduce(0) { $0 + $1.estimatedPomodoros }
        return HStack(spacing: 12) {
            SummaryPill(title: "待办事项", value: "\(pendingCount) 项")
            SummaryPill(title: "预估负载", value: "\(totalEst) 番茄")
            SummaryPill(title: "今日已专注", value: FlowTheme.formatDurationMinutes(todayFocusMinutes))
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var quickAddBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus")
                .foregroundStyle(.secondary)
            TextField("快速添加待办（回车创建，默认 2 番茄）…", text: $quickTitle)
                .submitLabel(.done)
                .onSubmit(submitQuickTask)
            if !quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button("添加", action: submitQuickTask)
                    .font(.subheadline.weight(.semibold))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private func submitQuickTask() {
        let trimmed = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let task = TaskItem(
            title: trimmed,
            category: store.categories.first ?? "核心专注",
            priority: selectedFilter == .high ? .high : .medium,
            estimatedPomodoros: 2,
            dueDate: Date()
        )
        store.addTask(task)
        quickTitle = ""
    }

    private func showToast(_ text: String) {
        withAnimation { toastMessage = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            withAnimation {
                if toastMessage == text { toastMessage = nil }
            }
        }
    }
}

private struct SummaryPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct TaskRowCard: View {
    let task: TaskItem
    let completedPomodoros: Int
    let isScheduledToday: Bool
    let onToggle: () -> Void
    let onToggleSubtask: (UUID) -> Void
    let onStartFocus: () -> Void
    let onScheduleToday: () -> Void
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Button(action: onToggle) {
                    Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(task.isCompleted ? FlowTheme.emerald : FlowTheme.priorityColor(task.priority))
                }
                .buttonStyle(.plain)
                .padding(.top, 1)

                VStack(alignment: .leading, spacing: 6) {
                    Text(task.title)
                        .font(.body.weight(.medium))
                        .strikethrough(task.isCompleted)
                        .foregroundStyle(task.isCompleted ? .secondary : .primary)
                        .onTapGesture(perform: onEdit)

                    HStack(spacing: 8) {
                        Text(task.category)
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(FlowTheme.categoryColor(task.category).opacity(0.14), in: Capsule())
                            .foregroundStyle(FlowTheme.categoryColor(task.category))

                        Text("\(completedPomodoros)/\(task.estimatedPomodoros) 番茄")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)

                        if isScheduledToday {
                            Label("今日已排期", systemImage: "calendar")
                                .font(.caption2)
                                .foregroundStyle(FlowTheme.accent)
                        } else if !task.isCompleted {
                            Button(action: onScheduleToday) {
                                Label("排入日历", systemImage: "calendar.badge.plus")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer(minLength: 4)

                if !task.isCompleted {
                    Button(action: onStartFocus) {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(FlowTheme.accent)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !task.subtasks.isEmpty && !task.isCompleted {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(task.subtasks) { sub in
                        Button {
                            onToggleSubtask(sub.id)
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: sub.isCompleted ? "checkmark.square.fill" : "square")
                                    .font(.caption)
                                    .foregroundStyle(sub.isCompleted ? FlowTheme.emerald : .secondary)
                                Text(sub.title)
                                    .font(.caption)
                                    .strikethrough(sub.isCompleted)
                                    .foregroundStyle(sub.isCompleted ? .secondary : .primary)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.leading, 34)
            }
        }
        .padding(13)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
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
                Section("基本信息") {
                    TextField("任务标题", text: $title)
                    TextField("备注或要点（可选）", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("分类与优先级") {
                    Picker("科目/分类", selection: $category) {
                        ForEach(store.categories, id: \.self) { cat in
                            Text(cat).tag(cat)
                        }
                    }

                    HStack {
                        TextField("或新增自定义分类", text: $customCategory)
                        if !customCategory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button("使用") {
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

                Section("时间与番茄估时") {
                    Stepper("预估番茄数：\(estimatedPomodoros) 个（约 \(estimatedPomodoros * store.preferences.focusMinutes) 分钟）",
                            value: $estimatedPomodoros,
                            in: 1...16)

                    Toggle("设置截止日期", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker("日期", selection: $dueDate, displayedComponents: .date)
                    }

                    if existingTask == nil {
                        Toggle("创建后自动排入今日日历时间块", isOn: $scheduleIntoTodayCalendar)
                    }
                }

                Section("子任务拆解") {
                    ForEach(subtasks) { sub in
                        HStack {
                            Image(systemName: sub.isCompleted ? "checkmark.square.fill" : "square")
                                .foregroundStyle(.secondary)
                            Text(sub.title)
                        }
                    }
                    .onDelete { indices in
                        subtasks.remove(atOffsets: indices)
                    }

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
            .navigationTitle(existingTask == nil ? "新建待办" : "编辑待办")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saveTask()
                        dismiss()
                    }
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
