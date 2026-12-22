import Foundation

public enum TaskPriority: String, Codable, CaseIterable, Identifiable {
    case high
    case medium
    case low

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .high: return "高优"
        case .medium: return "常规"
        case .low: return "低优"
        }
    }

    public var sortRank: Int {
        switch self {
        case .high: return 0
        case .medium: return 1
        case .low: return 2
        }
    }
}

public struct SubtaskItem: Identifiable, Codable, Equatable {
    public var id: UUID
    public var title: String
    public var isCompleted: Bool

    public init(id: UUID = UUID(), title: String, isCompleted: Bool = false) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
    }
}

public struct TaskItem: Identifiable, Codable, Equatable {
    public var id: UUID
    public var title: String
    public var notes: String
    public var category: String
    public var priority: TaskPriority
    public var isCompleted: Bool
    public var completedAt: Date?
    public var estimatedPomodoros: Int
    public var dueDate: Date?
    public var subtasks: [SubtaskItem]
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        notes: String = "",
        category: String = "核心专注",
        priority: TaskPriority = .medium,
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        estimatedPomodoros: Int = 2,
        dueDate: Date? = nil,
        subtasks: [SubtaskItem] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.category = category
        self.priority = priority
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.estimatedPomodoros = max(1, estimatedPomodoros)
        self.dueDate = dueDate
        self.subtasks = subtasks
        self.createdAt = createdAt
    }
}

public struct TimeBlock: Identifiable, Codable, Equatable {
    public var id: UUID
    public var title: String
    public var taskId: UUID?
    public var category: String
    public var startAt: Date
    public var endAt: Date
    public var notes: String

    public init(
        id: UUID = UUID(),
        title: String,
        taskId: UUID? = nil,
        category: String = "核心专注",
        startAt: Date,
        endAt: Date,
        notes: String = ""
    ) {
        self.id = id
        self.title = title
        self.taskId = taskId
        self.category = category
        self.startAt = startAt
        self.endAt = max(endAt, startAt.addingTimeInterval(15 * 60))
        self.notes = notes
    }

    public var durationMinutes: Int {
        max(15, Int(round(endAt.timeIntervalSince(startAt) / 60.0)))
    }
}

public enum FocusMode: String, Codable, CaseIterable, Identifiable {
    case pomodoro
    case stopwatch

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .pomodoro: return "番茄倒计时"
        case .stopwatch: return "心流正计时"
        }
    }
}

public enum SessionStatus: String, Codable, Equatable {
    case completed
    case aborted

    public var label: String {
        switch self {
        case .completed: return "已完成"
        case .aborted: return "中途结束"
        }
    }
}

public struct FocusSession: Identifiable, Codable, Equatable {
    public var id: UUID
    public var taskId: UUID?
    public var timeBlockId: UUID?
    public var taskTitleSnapshot: String
    public var categorySnapshot: String
    public var mode: FocusMode
    public var startedAt: Date
    public var endedAt: Date
    public var durationSeconds: Int
    public var status: SessionStatus

    public init(
        id: UUID = UUID(),
        taskId: UUID? = nil,
        timeBlockId: UUID? = nil,
        taskTitleSnapshot: String,
        categorySnapshot: String,
        mode: FocusMode = .pomodoro,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int? = nil,
        status: SessionStatus = .completed
    ) {
        self.id = id
        self.taskId = taskId
        self.timeBlockId = timeBlockId
        self.taskTitleSnapshot = taskTitleSnapshot
        self.categorySnapshot = categorySnapshot
        self.mode = mode
        self.startedAt = startedAt
        self.endedAt = max(endedAt, startedAt)
        let computed = Int(round(max(0, endedAt.timeIntervalSince(startedAt))))
        self.durationSeconds = max(0, durationSeconds ?? computed)
        self.status = status
    }

    public var durationMinutes: Double {
        Double(durationSeconds) / 60.0
    }
}

public enum TimerPhase: String, Codable, Equatable {
    case idle
    case focusing
    case paused
    case shortBreak
    case longBreak

    public var isBreak: Bool {
        self == .shortBreak || self == .longBreak
    }

    public var title: String {
        switch self {
        case .idle: return "准备专注"
        case .focusing: return "专注进行中"
        case .paused: return "已暂停"
        case .shortBreak: return "短休息"
        case .longBreak: return "长休息"
        }
    }
}

public struct TimerPreferences: Codable, Equatable {
    public var focusMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int
    public var cyclesBeforeLongBreak: Int
    public var minimumValidMinutes: Int

    public init(
        focusMinutes: Int = 25,
        shortBreakMinutes: Int = 5,
        longBreakMinutes: Int = 15,
        cyclesBeforeLongBreak: Int = 4,
        minimumValidMinutes: Int = 2
    ) {
        self.focusMinutes = focusMinutes
        self.shortBreakMinutes = shortBreakMinutes
        self.longBreakMinutes = longBreakMinutes
        self.cyclesBeforeLongBreak = max(2, cyclesBeforeLongBreak)
        self.minimumValidMinutes = max(1, minimumValidMinutes)
    }
}

public struct ActiveTimerSnapshot: Codable, Equatable {
    public var phase: TimerPhase
    public var phaseBeforePause: TimerPhase?
    public var mode: FocusMode
    public var selectedTaskId: UUID?
    public var selectedTimeBlockId: UUID?
    public var sessionStartedAt: Date?
    public var phaseTargetEndAt: Date?
    public var currentRunStartedAt: Date?
    public var accumulatedElapsedSeconds: Int
    public var plannedDurationSeconds: Int
    public var completedFocusCycles: Int

    public init(
        phase: TimerPhase = .idle,
        phaseBeforePause: TimerPhase? = nil,
        mode: FocusMode = .pomodoro,
        selectedTaskId: UUID? = nil,
        selectedTimeBlockId: UUID? = nil,
        sessionStartedAt: Date? = nil,
        phaseTargetEndAt: Date? = nil,
        currentRunStartedAt: Date? = nil,
        accumulatedElapsedSeconds: Int = 0,
        plannedDurationSeconds: Int = 25 * 60,
        completedFocusCycles: Int = 0
    ) {
        self.phase = phase
        self.phaseBeforePause = phaseBeforePause
        self.mode = mode
        self.selectedTaskId = selectedTaskId
        self.selectedTimeBlockId = selectedTimeBlockId
        self.sessionStartedAt = sessionStartedAt
        self.phaseTargetEndAt = phaseTargetEndAt
        self.currentRunStartedAt = currentRunStartedAt
        self.accumulatedElapsedSeconds = accumulatedElapsedSeconds
        self.plannedDurationSeconds = plannedDurationSeconds
        self.completedFocusCycles = completedFocusCycles
    }

    public func currentElapsedSeconds(at now: Date) -> Int {
        guard phase != .idle else { return 0 }
        if phase == .paused {
            return max(0, accumulatedElapsedSeconds)
        }
        if let runStart = currentRunStartedAt {
            let delta = max(0, Int(now.timeIntervalSince(runStart)))
            return max(0, accumulatedElapsedSeconds + delta)
        }
        return max(0, accumulatedElapsedSeconds)
    }

    public func remainingSeconds(at now: Date) -> Int {
        guard mode == .pomodoro || phase.isBreak else {
            return currentElapsedSeconds(at: now)
        }
        if phase == .idle {
            return max(0, plannedDurationSeconds)
        }
        if phase == .paused {
            return max(0, plannedDurationSeconds - accumulatedElapsedSeconds)
        }
        if let target = phaseTargetEndAt {
            return max(0, Int(ceil(target.timeIntervalSince(now))))
        }
        return max(0, plannedDurationSeconds - currentElapsedSeconds(at: now))
    }
}

public struct FlowDatabaseSnapshot: Codable {
    public var tasks: [TaskItem]
    public var timeBlocks: [TimeBlock]
    public var sessions: [FocusSession]
    public var preferences: TimerPreferences
    public var activeTimer: ActiveTimerSnapshot
    public var categories: [String]

    public init(
        tasks: [TaskItem],
        timeBlocks: [TimeBlock],
        sessions: [FocusSession],
        preferences: TimerPreferences = TimerPreferences(),
        activeTimer: ActiveTimerSnapshot = ActiveTimerSnapshot(),
        categories: [String] = ["核心专注", "专业精读", "方案设计", "日常事务"]
    ) {
        self.tasks = tasks
        self.timeBlocks = timeBlocks
        self.sessions = sessions
        self.preferences = preferences
        self.activeTimer = activeTimer
        self.categories = categories
    }
}
