import Foundation
import SwiftUI
import Combine
import UserNotifications
import CoreSpotlight
#if canImport(UIKit)
import UIKit
#endif

public enum AppTab: Int, Hashable, CaseIterable, Identifiable {
    case todo = 0
    case calendar = 1
    case timer = 2
    case analytics = 3
    case profile = 4

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .todo: return "待办"
        case .calendar: return "日历"
        case .timer: return "专注"
        case .analytics: return "统计"
        case .profile: return "我的"
        }
    }

    public var symbolName: String {
        switch self {
        case .todo: return "checklist"
        case .calendar: return "calendar.day.timeline.left"
        case .timer: return "timer"
        case .analytics: return "chart.bar.xaxis"
        case .profile: return "person.crop.circle"
        }
    }
}

@MainActor
public final class FlowStore: ObservableObject {
    @Published public var selectedTab: AppTab = .todo
    @Published public var appearanceMode: AppearanceMode = .system {
        didSet {
            UserDefaults.standard.set(appearanceMode.rawValue, forKey: appearanceStorageKey)
        }
    }
    @Published public var profile: UserProfile = UserProfile()
    @Published public var tasks: [TaskItem] = []
    @Published public var timeBlocks: [TimeBlock] = []
    @Published public var sessions: [FocusSession] = []
    @Published public var systemCalendarEvents: [SystemCalendarEventSummary] = []
    @Published public var preferences: TimerPreferences = TimerPreferences()
    @Published public var activeTimer: ActiveTimerSnapshot = ActiveTimerSnapshot()
    @Published public var categories: [String] = ["核心专注", "专业精读", "方案设计", "日常事务"]
    @Published public var now: Date = Date()
    @Published public var pendingAttributionSessionId: UUID?
    @Published public var spotlightHighlightedTaskId: UUID?

    public let swiftDataRepo: SwiftDataRepository?

    private var tickerCancellable: AnyCancellable?
    private var intentObserver: NSObjectProtocol?
    private let legacyStorageFileName = "flow_state_v1.json"
    private let metaStorageFileName = "flow_state_v2_meta.json"
    private let appearanceStorageKey = "com.anymoice.flow.appearanceMode"
    private let notificationIdentifier = "com.anymoice.flow.timer.phaseEnd"

    public init() {
        self.swiftDataRepo = SwiftDataRepository()
        if let rawMode = UserDefaults.standard.string(forKey: appearanceStorageKey),
           let mode = AppearanceMode(rawValue: rawMode) {
            self.appearanceMode = mode
        }

        loadFromSwiftDataOrMigrate()
        configureSystemIntegrations()
        reconcileTimerWithWallClock(at: Date())
        startWallClockTicker()
        consumePendingShortcutIntents()
    }

    public var preferredColorScheme: ColorScheme? {
        switch appearanceMode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    public var isUsingSwiftData: Bool {
        swiftDataRepo != nil
    }

    private var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    private var legacyStorageURL: URL {
        documentsDirectory.appendingPathComponent(legacyStorageFileName)
    }

    private var metaStorageURL: URL {
        documentsDirectory.appendingPathComponent(metaStorageFileName)
    }

    private func configureSystemIntegrations() {
        SystemIntegrationService.shared.registerInteractiveNotificationCategories()
        SystemIntegrationService.shared.onNotificationAction = { [weak self] actionId in
            Task { @MainActor in
                guard let self else { return }
                if actionId == SystemIntegrationService.actionOneMoreRound {
                    self.selectedTab = .timer
                    self.startTimerPhase()
                } else if actionId == SystemIntegrationService.actionStartBreak {
                    self.transitionToBreak(at: Date())
                }
            }
        }

        AmbientAudioService.shared.onRemoteTogglePauseResume = { [weak self] in
            guard let self else { return }
            if self.activeTimer.phase == .focusing || self.activeTimer.phase.isBreak {
                self.pauseTimer()
            } else if self.activeTimer.phase == .paused {
                self.resumeTimer()
            }
        }

        intentObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("FlowDidReceiveShortcutIntent"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.consumePendingShortcutIntents()
            }
        }
    }

    public func consumePendingShortcutIntents() {
        let defaults = UserDefaults.standard
        if let quickTitle = defaults.string(forKey: FlowPendingIntentBridge.pendingQuickTaskKey),
           !quickTitle.isEmpty {
            defaults.removeObject(forKey: FlowPendingIntentBridge.pendingQuickTaskKey)
            let created = TaskItem(
                title: quickTitle,
                category: categories.first ?? "核心专注",
                priority: .medium,
                estimatedPomodoros: 2,
                dueDate: Date()
            )
            addTask(created)
            selectedTab = .todo
        }

        let focusMins = defaults.integer(forKey: FlowPendingIntentBridge.pendingFocusMinutesKey)
        if focusMins > 0 {
            defaults.removeObject(forKey: FlowPendingIntentBridge.pendingFocusMinutesKey)
            preferences.focusMinutes = focusMins
            selectedTab = .timer
            if activeTimer.phase == .idle {
                startTimerPhase()
            }
        }
    }

    public func handleSpotlightContinuation(_ userActivity: NSUserActivity) {
        if let idStr = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
           let taskId = SystemIntegrationService.parseTaskUUID(fromSpotlightIdentifier: idStr) {
            selectedTab = .todo
            spotlightHighlightedTaskId = taskId
        }
    }

    private func startWallClockTicker() {
        tickerCancellable = Timer.publish(every: 1.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] tickDate in
                self?.reconcileTimerWithWallClock(at: tickDate)
            }
    }

    public func handleSceneBecameActive() {
        reconcileTimerWithWallClock(at: Date())
        consumePendingShortcutIntents()
        if preferences.overlaySystemCalendar {
            refreshSystemCalendarEvents(for: Date())
        }
    }

    // MARK: - SwiftData + Metadata Persistence & Migration

    private func loadFromSwiftDataOrMigrate() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        // 1. Read v2 metadata or v1 legacy snapshot
        var loadedSnapshot: FlowDatabaseSnapshot?
        if FileManager.default.fileExists(atPath: metaStorageURL.path),
           let data = try? Data(contentsOf: metaStorageURL),
           let snap = try? decoder.decode(FlowDatabaseSnapshot.self, from: data) {
            loadedSnapshot = snap
        } else if FileManager.default.fileExists(atPath: legacyStorageURL.path),
                  let data = try? Data(contentsOf: legacyStorageURL),
                  let snap = try? decoder.decode(FlowDatabaseSnapshot.self, from: data) {
            loadedSnapshot = snap
        }

        if let snap = loadedSnapshot {
            self.profile = snap.profile
            self.preferences = snap.preferences
            self.activeTimer = snap.activeTimer
            self.categories = snap.categories.isEmpty
                ? ["核心专注", "专业精读", "方案设计", "日常事务"]
                : snap.categories
        }

        // 2. Load core records from native SwiftData, or migrate v1 JSON records into SwiftData
        if let repo = swiftDataRepo, repo.hasAnyRecords {
            let records = repo.loadAll()
            self.tasks = records.tasks
            self.timeBlocks = records.blocks
            self.sessions = records.sessions
            refreshDerivedIntegrations()
            return
        }

        if let snap = loadedSnapshot, (!snap.tasks.isEmpty || !snap.sessions.isEmpty || !snap.timeBlocks.isEmpty) {
            self.tasks = snap.tasks
            self.timeBlocks = snap.timeBlocks
            self.sessions = snap.sessions
            saveToDisk()
            return
        }

        seedInitialDemoData()
        saveToDisk()
    }

    public func saveToDisk() {
        swiftDataRepo?.syncAll(tasks: tasks, blocks: timeBlocks, sessions: sessions)

        let metaSnapshot = FlowDatabaseSnapshot(
            schemaVersion: 2,
            profile: profile,
            tasks: swiftDataRepo == nil ? tasks : [],
            timeBlocks: swiftDataRepo == nil ? timeBlocks : [],
            sessions: swiftDataRepo == nil ? sessions : [],
            preferences: preferences,
            activeTimer: activeTimer,
            categories: categories
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(metaSnapshot) {
            try? data.write(to: metaStorageURL, options: [.atomic])
        }

        refreshDerivedIntegrations()
    }

    private func refreshDerivedIntegrations() {
        SystemIntegrationService.shared.reindexSpotlightTasks(tasks)

        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        let valid = AnalyticsEngine.validSessions(from: sessions, minimumValidMinutes: preferences.minimumValidMinutes)
        let dayMap = AnalyticsEngine.dailySecondsMap(sessions: valid, calendar: cal)
        let todayMinutes = Int(round(Double(dayMap[todayStart, default: 0]) / 60.0))
        let pending = tasks.filter { !$0.isCompleted }
        let completedToday = tasks.filter {
            guard $0.isCompleted, let cAt = $0.completedAt else { return false }
            return cal.isDateInToday(cAt)
        }.count

        LiveActivityManager.shared.publishWidgetSummary(
            todayFocusMinutes: todayMinutes,
            dailyGoalMinutes: preferences.dailyGoalMinutes,
            pendingTasksCount: pending.count,
            completedTasksToday: completedToday,
            topTaskTitle: pending.first?.title ?? "今日待办已全部完成"
        )
    }

    // MARK: - Full JSON Backup Export / Import (Files & iCloud Drive)

    public func exportFullBackupData() -> Data {
        let full = FlowDatabaseSnapshot(
            schemaVersion: 2,
            profile: profile,
            tasks: tasks,
            timeBlocks: timeBlocks,
            sessions: sessions,
            preferences: preferences,
            activeTimer: activeTimer,
            categories: categories
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return (try? encoder.encode(full)) ?? Data()
    }

    public func importFullBackupData(_ data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(FlowDatabaseSnapshot.self, from: data)
        self.profile = decoded.profile
        self.tasks = decoded.tasks
        self.timeBlocks = decoded.timeBlocks
        self.sessions = decoded.sessions
        self.preferences = decoded.preferences
        self.categories = decoded.categories.isEmpty ? categories : decoded.categories
        saveToDisk()
        triggerSuccessHaptic()
    }

    public func clearAllData() {
        cancelScheduledTimerNotification()
        AmbientAudioService.shared.stop()
        LiveActivityManager.shared.endAllActivities()
        tasks = []
        timeBlocks = []
        sessions = []
        activeTimer = ActiveTimerSnapshot(
            phase: .idle,
            mode: .pomodoro,
            plannedDurationSeconds: preferences.focusMinutes * 60
        )
        pendingAttributionSessionId = nil
        saveToDisk()
    }

    public func resetDemoData() {
        cancelScheduledTimerNotification()
        AmbientAudioService.shared.stop()
        LiveActivityManager.shared.endAllActivities()
        seedInitialDemoData()
        saveToDisk()
    }

    private func seedInitialDemoData() {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())

        func timeToday(_ hour: Int, _ minute: Int) -> Date {
            cal.date(bySettingHour: hour, minute: minute, second: 0, of: todayStart) ?? todayStart
        }

        let t1 = TaskItem(
            title: "梳理核心章节知识框架与笔记",
            notes: "对照提纲提炼三层结构与典型案例",
            category: "专业精读",
            priority: .high,
            isCompleted: false,
            estimatedPomodoros: 4,
            dueDate: todayStart,
            subtasks: [
                SubtaskItem(title: "整理核心概念演进脉络", isCompleted: true),
                SubtaskItem(title: "归纳 3 个典型实践案例", isCompleted: false),
                SubtaskItem(title: "默写总体结构图", isCompleted: false)
            ],
            sortOrder: 0
        )

        let t2 = TaskItem(
            title: "完成方案草图与空间节点推敲",
            notes: "严格控制总平面与轴测表达时间配比",
            category: "方案设计",
            priority: .high,
            isCompleted: false,
            estimatedPomodoros: 3,
            dueDate: todayStart,
            subtasks: [
                SubtaskItem(title: "场地分析与功能分区", isCompleted: true),
                SubtaskItem(title: "轴线结构与核心节点深化", isCompleted: false)
            ],
            sortOrder: 1
        )

        let t3 = TaskItem(
            title: "复盘本周重点文献与专题摘录",
            notes: "补充近两年前沿专题论述要点",
            category: "核心专注",
            priority: .medium,
            isCompleted: false,
            estimatedPomodoros: 2,
            dueDate: cal.date(byAdding: .day, value: 1, to: todayStart),
            sortOrder: 2
        )

        let t4 = TaskItem(
            title: "整理桌面与规划明日时间块",
            category: "日常事务",
            priority: .low,
            isCompleted: true,
            completedAt: timeToday(8, 40),
            estimatedPomodoros: 1,
            dueDate: todayStart,
            sortOrder: 3
        )

        self.tasks = [t1, t2, t3, t4]

        let b1 = TimeBlock(
            title: t1.title,
            taskId: t1.id,
            category: t1.category,
            startAt: timeToday(9, 0),
            endAt: timeToday(10, 45),
            notes: "上午高精力时段集中攻坚"
        )
        let b2 = TimeBlock(
            title: t2.title,
            taskId: t2.id,
            category: t2.category,
            startAt: timeToday(14, 0),
            endAt: timeToday(15, 30),
            notes: "计时模拟训练"
        )
        let b3 = TimeBlock(
            title: t3.title,
            taskId: t3.id,
            category: t3.category,
            startAt: timeToday(19, 30),
            endAt: timeToday(20, 30)
        )

        self.timeBlocks = [b1, b2, b3]

        var seededSessions: [FocusSession] = []
        let sampleSpecs: [(Int, Int, Int, TaskItem, Int)] = [
            (0, 9, 5, t1, 25),
            (0, 9, 35, t1, 25),
            (-1, 9, 15, t1, 50),
            (-1, 14, 30, t2, 45),
            (-1, 20, 0, t3, 25),
            (-2, 10, 0, t1, 50),
            (-2, 15, 0, t2, 50),
            (-3, 9, 0, t3, 25),
            (-4, 10, 0, t1, 75),
            (-4, 16, 0, t2, 35),
            (-5, 9, 30, t1, 50),
            (-6, 14, 0, t2, 50),
            (-8, 9, 0, t1, 60),
            (-10, 19, 30, t3, 45),
            (-12, 10, 0, t2, 50)
        ]

        for (dayOffset, hr, min, task, durMin) in sampleSpecs {
            guard let baseDay = cal.date(byAdding: .day, value: dayOffset, to: todayStart),
                  let start = cal.date(bySettingHour: hr, minute: min, second: 0, of: baseDay) else {
                continue
            }
            let durSec = durMin * 60
            let end = start.addingTimeInterval(TimeInterval(durSec))
            if end <= Date() {
                seededSessions.append(
                    FocusSession(
                        taskId: task.id,
                        timeBlockId: dayOffset == 0 ? b1.id : nil,
                        taskTitleSnapshot: task.title,
                        categorySnapshot: task.category,
                        mode: .pomodoro,
                        startedAt: start,
                        endedAt: end,
                        durationSeconds: durSec,
                        status: .completed
                    )
                )
            }
        }

        self.sessions = seededSessions.sorted { $0.startedAt > $1.startedAt }
        self.activeTimer = ActiveTimerSnapshot(
            phase: .idle,
            mode: .pomodoro,
            selectedTaskId: t1.id,
            plannedDurationSeconds: preferences.focusMinutes * 60
        )
    }

    // MARK: - Task & Profile Operations

    public func updateProfile(_ updated: UserProfile) {
        self.profile = updated
        saveToDisk()
    }

    public func addTask(_ task: TaskItem, scheduleToday: Bool = false) {
        var item = task
        item.sortOrder = 0
        for idx in tasks.indices {
            tasks[idx].sortOrder += 1
        }
        tasks.insert(item, at: 0)
        if !categories.contains(item.category) && !item.category.isEmpty {
            categories.append(item.category)
        }
        if scheduleToday {
            scheduleTaskIntoNextAvailableSlot(item, on: Date())
        }
        saveToDisk()
    }

    public func updateTask(_ updated: TaskItem) {
        guard let idx = tasks.firstIndex(where: { $0.id == updated.id }) else { return }
        tasks[idx] = updated
        if !categories.contains(updated.category) && !updated.category.isEmpty {
            categories.append(updated.category)
        }
        for i in timeBlocks.indices where timeBlocks[i].taskId == updated.id {
            timeBlocks[i].title = updated.title
            timeBlocks[i].category = updated.category
        }
        saveToDisk()
    }

    public func moveTasks(in subset: [TaskItem], from source: IndexSet, to destination: Int) {
        var reordered = subset
        reordered.move(fromOffsets: source, toOffset: destination)
        let orderMap = Dictionary(uniqueKeysWithValues: reordered.enumerated().map { ($0.element.id, $0.offset) })
        for idx in tasks.indices {
            if let newOrder = orderMap[tasks[idx].id] {
                tasks[idx].sortOrder = newOrder
            }
        }
        tasks.sort { $0.sortOrder < $1.sortOrder }
        saveToDisk()
    }

    public func toggleTaskCompletion(_ taskId: UUID) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }) else { return }
        tasks[idx].isCompleted.toggle()
        let nowCompleted = tasks[idx].isCompleted
        tasks[idx].completedAt = nowCompleted ? Date() : nil

        if let remId = tasks[idx].externalReminderIdentifier {
            EventKitService.shared.markSystemReminderCompleted(identifier: remId, completed: nowCompleted)
        }

        if nowCompleted {
            triggerSuccessHaptic()
        } else {
            triggerLightHaptic()
        }
        saveToDisk()
    }

    public func toggleSubtask(taskId: UUID, subtaskId: UUID) {
        guard let tIdx = tasks.firstIndex(where: { $0.id == taskId }),
              let sIdx = tasks[tIdx].subtasks.firstIndex(where: { $0.id == subtaskId }) else {
            return
        }
        tasks[tIdx].subtasks[sIdx].isCompleted.toggle()
        triggerLightHaptic()
        saveToDisk()
    }

    public func deleteTask(_ taskId: UUID) {
        tasks.removeAll { $0.id == taskId }
        timeBlocks.removeAll { $0.taskId == taskId }
        if activeTimer.selectedTaskId == taskId {
            activeTimer.selectedTaskId = nil
        }
        saveToDisk()
    }

    public func completedPomodorosCount(for taskId: UUID) -> Int {
        let totalSec = sessions
            .filter { $0.taskId == taskId }
            .reduce(0) { $0 + $1.durationSeconds }
        let unitSec = max(15 * 60, preferences.focusMinutes * 60)
        return Int(round(Double(totalSec) / Double(unitSec)))
    }

    // MARK: - Native EventKit Bridges

    public func refreshSystemCalendarEvents(for date: Date) {
        guard preferences.overlaySystemCalendar else {
            systemCalendarEvents = []
            return
        }
        systemCalendarEvents = EventKitService.shared.fetchEvents(for: date)
    }

    public func requestAndLoadSystemCalendar(for date: Date) async -> Bool {
        let granted = await EventKitService.shared.requestCalendarFullAccess()
        if granted {
            preferences.overlaySystemCalendar = true
            systemCalendarEvents = EventKitService.shared.fetchEvents(for: date)
            saveToDisk()
        }
        return granted
    }

    public func syncBlockToAppleCalendar(_ block: TimeBlock) async throws {
        let eventId = try await EventKitService.shared.syncTimeBlockToSystemCalendar(block)
        if let idx = timeBlocks.firstIndex(where: { $0.id == block.id }), !eventId.isEmpty {
            timeBlocks[idx].syncedCalendarEventIdentifier = eventId
            saveToDisk()
        }
        triggerSuccessHaptic()
    }

    public func importIncompleteAppleReminders() async -> Int {
        let items = await EventKitService.shared.fetchIncompleteSystemReminders()
        guard !items.isEmpty else { return 0 }

        let existingExtIds = Set(tasks.compactMap { $0.externalReminderIdentifier })
        var importedCount = 0

        for item in items where !existingExtIds.contains(item.id) {
            let newTask = TaskItem(
                title: item.title,
                notes: item.notes,
                category: "日常事务",
                priority: item.priority,
                estimatedPomodoros: 1,
                dueDate: item.dueDate,
                externalReminderIdentifier: item.id
            )
            tasks.insert(newTask, at: 0)
            importedCount += 1
        }

        if importedCount > 0 {
            saveToDisk()
            triggerSuccessHaptic()
        }
        return importedCount
    }

    // MARK: - Calendar & TimeBlock Operations

    public func addTimeBlock(_ block: TimeBlock) {
        timeBlocks.append(block)
        timeBlocks.sort { $0.startAt < $1.startAt }
        saveToDisk()

        if preferences.autoWriteBlocksToSystemCalendar {
            Task {
                try? await syncBlockToAppleCalendar(block)
            }
        }
    }

    public func updateTimeBlock(_ block: TimeBlock) {
        guard let idx = timeBlocks.firstIndex(where: { $0.id == block.id }) else { return }
        timeBlocks[idx] = block
        timeBlocks.sort { $0.startAt < $1.startAt }
        saveToDisk()

        if block.syncedCalendarEventIdentifier != nil || preferences.autoWriteBlocksToSystemCalendar {
            Task {
                try? await syncBlockToAppleCalendar(block)
            }
        }
    }

    public func deleteTimeBlock(_ blockId: UUID) {
        timeBlocks.removeAll { $0.id == blockId }
        if activeTimer.selectedTimeBlockId == blockId {
            activeTimer.selectedTimeBlockId = nil
        }
        saveToDisk()
    }

    public func scheduleTaskIntoNextAvailableSlot(_ task: TaskItem, on day: Date) {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: day)
        let blocksOnDay = timeBlocks
            .filter { cal.isDate($0.startAt, inSameDayAs: dayStart) }
            .sorted { $0.startAt < $1.startAt }

        let baseHour = cal.isDateInToday(dayStart)
            ? max(8, min(21, cal.component(.hour, from: Date()) + 1))
            : 9
        var candidateStart = cal.date(bySettingHour: baseHour, minute: 0, second: 0, of: dayStart) ?? dayStart
        let durationSec = TimeInterval(max(25, task.estimatedPomodoros * preferences.focusMinutes) * 60)

        for existing in blocksOnDay {
            let candidateEnd = candidateStart.addingTimeInterval(durationSec)
            if candidateEnd <= existing.startAt {
                break
            }
            if candidateStart < existing.endAt {
                candidateStart = existing.endAt.addingTimeInterval(10 * 60)
            }
        }

        let block = TimeBlock(
            title: task.title,
            taskId: task.id,
            category: task.category,
            startAt: candidateStart,
            endAt: candidateStart.addingTimeInterval(durationSec)
        )
        addTimeBlock(block)
        triggerLightHaptic()
    }

    // MARK: - Anti-Drift Pomodoro + Live Activity + Ambient Audio Engine

    private var currentBoundTaskTitle: String {
        if let tid = activeTimer.selectedTaskId,
           let task = tasks.first(where: { $0.id == tid }) {
            return task.title
        }
        return "即兴专注"
    }

    private var currentBoundCategory: String {
        if let tid = activeTimer.selectedTaskId,
           let task = tasks.first(where: { $0.id == tid }) {
            return task.category
        }
        return "核心专注"
    }

    public func launchFocus(for task: TaskItem?, timeBlock: TimeBlock? = nil) {
        if activeTimer.phase == .idle {
            activeTimer.selectedTaskId = task?.id ?? timeBlock?.taskId
            activeTimer.selectedTimeBlockId = timeBlock?.id
            selectedTab = .timer
            startTimerPhase()
        } else {
            activeTimer.selectedTaskId = task?.id ?? timeBlock?.taskId
            activeTimer.selectedTimeBlockId = timeBlock?.id
            selectedTab = .timer
            syncLiveActivityState()
            saveToDisk()
        }
    }

    public func setTimerMode(_ mode: FocusMode) {
        guard activeTimer.phase == .idle else { return }
        activeTimer.mode = mode
        activeTimer.plannedDurationSeconds = preferences.focusMinutes * 60
        saveToDisk()
    }

    public func updatePreferences(_ updated: TimerPreferences) {
        preferences = updated
        if activeTimer.phase == .idle {
            activeTimer.plannedDurationSeconds = updated.focusMinutes * 60
        } else if activeTimer.phase == .focusing {
            syncAmbientAudio()
            syncLiveActivityState()
        }
        saveToDisk()
    }

    public func setAmbientPreset(_ preset: AmbientSoundPreset) {
        preferences.ambientPreset = preset
        if activeTimer.phase == .focusing {
            syncAmbientAudio()
        } else {
            AmbientAudioService.shared.stop()
        }
        saveToDisk()
    }

    public func setAmbientVolume(_ volume: Double) {
        preferences.ambientVolume = volume
        AmbientAudioService.shared.updateVolume(volume)
        saveToDisk()
    }

    public func startTimerPhase() {
        let current = Date()
        now = current
        requestNotificationPermissionIfNeeded()

        let durationSec = preferences.focusMinutes * 60
        activeTimer.phase = .focusing
        activeTimer.phaseBeforePause = nil
        activeTimer.sessionStartedAt = current
        activeTimer.currentRunStartedAt = current
        activeTimer.accumulatedElapsedSeconds = 0
        activeTimer.plannedDurationSeconds = durationSec

        if activeTimer.mode == .pomodoro {
            let target = current.addingTimeInterval(TimeInterval(durationSec))
            activeTimer.phaseTargetEndAt = target
            scheduleTimerNotification(
                at: target,
                title: "专注完成 · \(currentBoundTaskTitle)",
                body: "长按通知可直接开启休息或再来一轮专注。",
                includeActions: true
            )
        } else {
            activeTimer.phaseTargetEndAt = nil
            cancelScheduledTimerNotification()
        }

        syncAmbientAudio()
        syncLiveActivityState(at: current)
        triggerLightHaptic()
        saveToDisk()
    }

    public func pauseTimer() {
        let current = Date()
        now = current
        guard activeTimer.phase == .focusing || activeTimer.phase.isBreak else { return }
        let elapsed = activeTimer.currentElapsedSeconds(at: current)
        activeTimer.phaseBeforePause = activeTimer.phase
        activeTimer.phase = .paused
        activeTimer.accumulatedElapsedSeconds = elapsed
        activeTimer.currentRunStartedAt = nil
        activeTimer.phaseTargetEndAt = nil
        cancelScheduledTimerNotification()

        AmbientAudioService.shared.pauseAudio(
            taskTitle: currentBoundTaskTitle,
            durationSeconds: activeTimer.plannedDurationSeconds,
            elapsedSeconds: elapsed
        )
        syncLiveActivityState(at: current)
        triggerLightHaptic()
        saveToDisk()
    }

    public func resumeTimer() {
        let current = Date()
        now = current
        guard activeTimer.phase == .paused else { return }
        let restoredPhase = activeTimer.phaseBeforePause ?? .focusing
        activeTimer.phase = restoredPhase
        activeTimer.phaseBeforePause = nil
        activeTimer.currentRunStartedAt = current

        if activeTimer.mode == .pomodoro || restoredPhase.isBreak {
            let remaining = max(1, activeTimer.plannedDurationSeconds - activeTimer.accumulatedElapsedSeconds)
            let target = current.addingTimeInterval(TimeInterval(remaining))
            activeTimer.phaseTargetEndAt = target
            let notifTitle = restoredPhase.isBreak ? "休息结束" : "专注完成 · \(currentBoundTaskTitle)"
            let notifBody = restoredPhase.isBreak ? "休息时间到，准备好开启下一轮心流了吗？" : "本轮番茄专注已完成！"
            scheduleTimerNotification(at: target, title: notifTitle, body: notifBody, includeActions: !restoredPhase.isBreak)
        }

        if restoredPhase == .focusing {
            syncAmbientAudio()
        }
        syncLiveActivityState(at: current)
        triggerLightHaptic()
        saveToDisk()
    }

    public func finishOrStopActiveTimer(markCompleted: Bool) {
        let current = Date()
        now = current
        cancelScheduledTimerNotification()

        if activeTimer.phase.isBreak || (activeTimer.phase == .paused && (activeTimer.phaseBeforePause?.isBreak == true)) {
            resetToIdle()
            return
        }

        let elapsed = activeTimer.currentElapsedSeconds(at: current)
        let minValidSeconds = max(60, preferences.minimumValidMinutes * 60)

        if markCompleted || elapsed >= minValidSeconds {
            recordFocusSession(
                endedAt: current,
                durationSeconds: max(1, elapsed),
                status: markCompleted ? .completed : .aborted
            )
        }

        if markCompleted && activeTimer.mode == .pomodoro && preferences.autoStartBreak {
            transitionToBreak(at: current)
        } else {
            resetToIdle()
        }
    }

    public func skipBreak() {
        cancelScheduledTimerNotification()
        resetToIdle()
    }

    private func reconcileTimerWithWallClock(at current: Date) {
        now = current
        guard activeTimer.phase == .focusing || activeTimer.phase.isBreak else { return }
        guard let target = activeTimer.phaseTargetEndAt else { return }

        if current >= target {
            if activeTimer.phase == .focusing {
                recordFocusSession(
                    endedAt: target,
                    durationSeconds: activeTimer.plannedDurationSeconds,
                    status: .completed
                )
                if preferences.autoStartBreak {
                    transitionToBreak(at: current)
                } else {
                    resetToIdle()
                }
            } else {
                resetToIdle()
            }
        }
    }

    private func recordFocusSession(endedAt: Date, durationSeconds: Int, status: SessionStatus) {
        let boundTask = tasks.first { $0.id == activeTimer.selectedTaskId }
        let start = activeTimer.sessionStartedAt ?? endedAt.addingTimeInterval(-TimeInterval(durationSeconds))

        let session = FocusSession(
            taskId: boundTask?.id,
            timeBlockId: activeTimer.selectedTimeBlockId,
            taskTitleSnapshot: boundTask?.title ?? "即兴专注",
            categorySnapshot: boundTask?.category ?? "核心专注",
            mode: activeTimer.mode,
            startedAt: start,
            endedAt: endedAt,
            durationSeconds: durationSeconds,
            status: status
        )
        sessions.insert(session, at: 0)

        if boundTask == nil && status == .completed {
            pendingAttributionSessionId = session.id
        }

        triggerSuccessHaptic()
        saveToDisk()
    }

    public func attributeSession(_ sessionId: UUID, toTask task: TaskItem) {
        guard let idx = sessions.firstIndex(where: { $0.id == sessionId }) else { return }
        sessions[idx].taskId = task.id
        sessions[idx].taskTitleSnapshot = task.title
        sessions[idx].categorySnapshot = task.category
        if pendingAttributionSessionId == sessionId {
            pendingAttributionSessionId = nil
        }
        saveToDisk()
    }

    private func transitionToBreak(at current: Date) {
        AmbientAudioService.shared.stop()

        let nextCycle = activeTimer.completedFocusCycles + 1
        let isLong = (nextCycle % max(2, preferences.cyclesBeforeLongBreak)) == 0
        let breakPhase: TimerPhase = isLong ? .longBreak : .shortBreak
        let breakSeconds = (isLong ? preferences.longBreakMinutes : preferences.shortBreakMinutes) * 60
        let target = current.addingTimeInterval(TimeInterval(breakSeconds))

        activeTimer.completedFocusCycles = nextCycle
        activeTimer.phase = breakPhase
        activeTimer.phaseBeforePause = nil
        activeTimer.sessionStartedAt = current
        activeTimer.currentRunStartedAt = current
        activeTimer.accumulatedElapsedSeconds = 0
        activeTimer.plannedDurationSeconds = breakSeconds
        activeTimer.phaseTargetEndAt = target

        scheduleTimerNotification(
            at: target,
            title: isLong ? "长休息结束" : "短休息结束",
            body: "休息完成，随时开启下一轮专注。",
            includeActions: false
        )
        syncLiveActivityState(at: current)
        saveToDisk()
    }

    private func resetToIdle() {
        AmbientAudioService.shared.stop()
        LiveActivityManager.shared.endAllActivities()

        let preservedTask = activeTimer.selectedTaskId
        let preservedMode = activeTimer.mode
        let preservedCycles = activeTimer.completedFocusCycles
        activeTimer = ActiveTimerSnapshot(
            phase: .idle,
            mode: preservedMode,
            selectedTaskId: preservedTask,
            plannedDurationSeconds: preferences.focusMinutes * 60,
            completedFocusCycles: preservedCycles
        )
        saveToDisk()
    }

    private func syncAmbientAudio() {
        guard activeTimer.phase == .focusing else {
            AmbientAudioService.shared.stop()
            return
        }
        AmbientAudioService.shared.startOrUpdate(
            preset: preferences.ambientPreset,
            volume: preferences.ambientVolume,
            taskTitle: currentBoundTaskTitle,
            durationSeconds: activeTimer.mode == .pomodoro ? activeTimer.plannedDurationSeconds : 0,
            elapsedSeconds: activeTimer.currentElapsedSeconds(at: now)
        )
    }

    private func syncLiveActivityState(at reference: Date = Date()) {
        LiveActivityManager.shared.syncLiveActivity(
            timer: activeTimer,
            taskTitle: activeTimer.phase.isBreak ? activeTimer.phase.title : currentBoundTaskTitle,
            category: currentBoundCategory,
            totalCycles: preferences.cyclesBeforeLongBreak,
            enabled: preferences.liveActivityEnabled,
            now: reference
        )
    }

    // MARK: - Notifications & Native Haptics

    private func requestNotificationPermissionIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    private func scheduleTimerNotification(at date: Date, title: String, body: String, includeActions: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationIdentifier])

        let interval = date.timeIntervalSinceNow
        guard interval > 1 else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if includeActions {
            content.categoryIdentifier = SystemIntegrationService.timerCategoryIdentifier
        }

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: notificationIdentifier, content: content, trigger: trigger)
        center.add(request)
    }

    private func cancelScheduledTimerNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationIdentifier])
    }

    private func triggerLightHaptic() {
        guard preferences.hapticsEnabled else { return }
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    private func triggerSuccessHaptic() {
        guard preferences.hapticsEnabled else { return }
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}
