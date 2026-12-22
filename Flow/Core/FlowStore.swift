import Foundation
import SwiftUI
import Combine
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

public enum AppTab: Int, Hashable {
    case todo = 0
    case calendar = 1
    case timer = 2
    case analytics = 3
}

@MainActor
public final class FlowStore: ObservableObject {
    @Published public var selectedTab: AppTab = .todo
    @Published public var tasks: [TaskItem] = []
    @Published public var timeBlocks: [TimeBlock] = []
    @Published public var sessions: [FocusSession] = []
    @Published public var preferences: TimerPreferences = TimerPreferences()
    @Published public var activeTimer: ActiveTimerSnapshot = ActiveTimerSnapshot()
    @Published public var categories: [String] = ["核心专注", "专业精读", "方案设计", "日常事务"]
    @Published public var now: Date = Date()
    @Published public var pendingAttributionSessionId: UUID?

    private var tickerCancellable: AnyCancellable?
    private let storageFileName = "flow_state_v1.json"
    private let notificationIdentifier = "com.anymoice.flow.timer.phaseEnd"

    public init() {
        loadFromDiskOrSeed()
        reconcileTimerWithWallClock(at: Date())
        startWallClockTicker()
    }

    private var storageURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return dir.appendingPathComponent(storageFileName)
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
    }

    // MARK: - Persistence

    private func loadFromDiskOrSeed() {
        let url = storageURL
        if FileManager.default.fileExists(atPath: url.path),
           let data = try? Data(contentsOf: url) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let snapshot = try? decoder.decode(FlowDatabaseSnapshot.self, from: data) {
                self.tasks = snapshot.tasks
                self.timeBlocks = snapshot.timeBlocks
                self.sessions = snapshot.sessions
                self.preferences = snapshot.preferences
                self.activeTimer = snapshot.activeTimer
                self.categories = snapshot.categories.isEmpty
                    ? ["核心专注", "专业精读", "方案设计", "日常事务"]
                    : snapshot.categories
                return
            }
        }
        seedInitialDemoData()
        saveToDisk()
    }

    public func saveToDisk() {
        let snapshot = FlowDatabaseSnapshot(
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
        if let data = try? encoder.encode(snapshot) {
            try? data.write(to: storageURL, options: [.atomic])
        }
    }

    public func clearAllData() {
        cancelScheduledTimerNotification()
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
            notes: "对照考纲提炼三层结构与典型案例",
            category: "专业精读",
            priority: .high,
            isCompleted: false,
            estimatedPomodoros: 4,
            dueDate: todayStart,
            subtasks: [
                SubtaskItem(title: "整理核心概念演进脉络", isCompleted: true),
                SubtaskItem(title: "归纳 3 个典型实践案例", isCompleted: false),
                SubtaskItem(title: "默写框架结构图", isCompleted: false)
            ]
        )

        let t2 = TaskItem(
            title: "完成快题方案草图与空间推敲",
            notes: "严格控制总平面与轴测表达时间配比",
            category: "方案设计",
            priority: .high,
            isCompleted: false,
            estimatedPomodoros: 3,
            dueDate: todayStart,
            subtasks: [
                SubtaskItem(title: "基地场地分析与功能分区", isCompleted: true),
                SubtaskItem(title: "路网结构与核心节点深化", isCompleted: false)
            ]
        )

        let t3 = TaskItem(
            title: "复盘本周错题与重点文献摘录",
            notes: "补充近两年前沿专题论述要点",
            category: "核心专注",
            priority: .medium,
            isCompleted: false,
            estimatedPomodoros: 2,
            dueDate: cal.date(byAdding: .day, value: 1, to: todayStart)
        )

        let t4 = TaskItem(
            title: "整理书桌与导出下周日历计划",
            category: "日常事务",
            priority: .low,
            isCompleted: true,
            completedAt: timeToday(8, 50),
            estimatedPomodoros: 1,
            dueDate: todayStart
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
        self.preferences = TimerPreferences()
        self.activeTimer = ActiveTimerSnapshot(
            phase: .idle,
            mode: .pomodoro,
            selectedTaskId: t1.id,
            plannedDurationSeconds: preferences.focusMinutes * 60
        )
    }

    // MARK: - Task CRUD

    public func addTask(_ task: TaskItem, scheduleToday: Bool = false) {
        tasks.insert(task, at: 0)
        if !categories.contains(task.category) && !task.category.isEmpty {
            categories.append(task.category)
        }
        if scheduleToday {
            scheduleTaskIntoNextAvailableSlot(task, on: Date())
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

    public func toggleTaskCompletion(_ taskId: UUID) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }) else { return }
        tasks[idx].isCompleted.toggle()
        tasks[idx].completedAt = tasks[idx].isCompleted ? Date() : nil
        triggerLightHaptic()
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

    // MARK: - Calendar & TimeBlock Operations

    public func addTimeBlock(_ block: TimeBlock) {
        timeBlocks.append(block)
        timeBlocks.sort { $0.startAt < $1.startAt }
        saveToDisk()
    }

    public func updateTimeBlock(_ block: TimeBlock) {
        guard let idx = timeBlocks.firstIndex(where: { $0.id == block.id }) else { return }
        timeBlocks[idx] = block
        timeBlocks.sort { $0.startAt < $1.startAt }
        saveToDisk()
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
            ? max(9, min(21, cal.component(.hour, from: Date()) + 1))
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

    // MARK: - Anti-Drift Pomodoro State Machine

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
        }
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
            scheduleTimerNotification(at: target, title: "专注完成", body: "干得漂亮！站起来活动一下，开始休息吧。")
        } else {
            activeTimer.phaseTargetEndAt = nil
            cancelScheduledTimerNotification()
        }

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
            let notifTitle = restoredPhase.isBreak ? "休息结束" : "专注完成"
            let notifBody = restoredPhase.isBreak ? "休息时间到，准备好开启下一轮心流了吗？" : "本轮番茄专注已完成！"
            scheduleTimerNotification(at: target, title: notifTitle, body: notifBody)
        }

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

        if markCompleted && activeTimer.mode == .pomodoro {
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
                transitionToBreak(at: current)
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

        triggerLightHaptic()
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
            body: "休息完成，随时开启下一轮专注。"
        )
        saveToDisk()
    }

    private func resetToIdle() {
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

    // MARK: - Local Notifications & Haptics

    private func requestNotificationPermissionIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    private func scheduleTimerNotification(at date: Date, title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationIdentifier])

        let interval = date.timeIntervalSinceNow
        guard interval > 1 else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: notificationIdentifier, content: content, trigger: trigger)
        center.add(request)
    }

    private func cancelScheduledTimerNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationIdentifier])
    }

    private func triggerLightHaptic() {
        #if canImport(UIKit)
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        #endif
    }
}
