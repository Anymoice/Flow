import Foundation

public enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色模式"
        case .dark: return "深色模式"
        }
    }
}

public enum AmbientSoundPreset: String, Codable, CaseIterable, Identifiable {
    case off
    case brownNoise
    case pinkRain
    case alphaWave

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .off: return "静音专注"
        case .brownNoise: return "深沉褐噪音"
        case .pinkRain: return "细雨粉红噪"
        case .alphaWave: return "400Hz 阿尔法波"
        }
    }

    public var symbolName: String {
        switch self {
        case .off: return "speaker.slash"
        case .brownNoise: return "waveform"
        case .pinkRain: return "cloud.rain"
        case .alphaWave: return "sparkles"
        }
    }
}

public enum AccountTierStatus: String, Codable, Equatable {
    case localPass
    case appleIDReserved

    public var badgeTitle: String {
        switch self {
        case .localPass: return "本地通行证"
        case .appleIDReserved: return "Apple ID 预绑定"
        }
    }
}

public struct UserProfile: Codable, Equatable {
    public var flowID: String
    public var displayName: String
    public var motto: String
    public var avatarSymbol: String
    public var accountStatus: AccountTierStatus
    public var reservedEmail: String
    public var joinedAt: Date

    public init(
        flowID: String = "FLOW-" + String(UUID().uuidString.prefix(6)).uppercased(),
        displayName: String = "Flow 专注者",
        motto: String = "保持节律，日拱一卒",
        avatarSymbol: String = "person.crop.circle.fill",
        accountStatus: AccountTierStatus = .localPass,
        reservedEmail: String = "",
        joinedAt: Date = Date()
    ) {
        self.flowID = flowID
        self.displayName = displayName
        self.motto = motto
        self.avatarSymbol = avatarSymbol
        self.accountStatus = accountStatus
        self.reservedEmail = reservedEmail
        self.joinedAt = joinedAt
    }
}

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

    public var symbolName: String {
        switch self {
        case .high: return "exclamationmark.3"
        case .medium: return "minus"
        case .low: return "arrow.down"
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

public struct SubtaskItem: Identifiable, Codable, Equatable, Hashable {
    public var id: UUID
    public var title: String
    public var isCompleted: Bool

    public init(id: UUID = UUID(), title: String, isCompleted: Bool = false) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
    }
}

public struct TaskItem: Identifiable, Codable, Equatable, Hashable {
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
    public var externalReminderIdentifier: String?
    public var sortOrder: Int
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
        externalReminderIdentifier: String? = nil,
        sortOrder: Int = 0,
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
        self.externalReminderIdentifier = externalReminderIdentifier
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }
}

public struct TimeBlock: Identifiable, Codable, Equatable, Hashable {
    public var id: UUID
    public var title: String
    public var taskId: UUID?
    public var category: String
    public var startAt: Date
    public var endAt: Date
    public var notes: String
    public var syncedCalendarEventIdentifier: String?

    public init(
        id: UUID = UUID(),
        title: String,
        taskId: UUID? = nil,
        category: String = "核心专注",
        startAt: Date,
        endAt: Date,
        notes: String = "",
        syncedCalendarEventIdentifier: String? = nil
    ) {
        self.id = id
        self.title = title
        self.taskId = taskId
        self.category = category
        self.startAt = startAt
        self.endAt = max(endAt, startAt.addingTimeInterval(15 * 60))
        self.notes = notes
        self.syncedCalendarEventIdentifier = syncedCalendarEventIdentifier
    }

    public var durationMinutes: Int {
        max(15, Int(round(endAt.timeIntervalSince(startAt) / 60.0)))
    }
}

public struct SystemCalendarEventSummary: Identifiable, Equatable {
    public let id: String
    public let title: String
    public let calendarTitle: String
    public let startAt: Date
    public let endAt: Date
    public let isAllDay: Bool
    public let location: String

    public init(
        id: String,
        title: String,
        calendarTitle: String,
        startAt: Date,
        endAt: Date,
        isAllDay: Bool,
        location: String = ""
    ) {
        self.id = id
        self.title = title
        self.calendarTitle = calendarTitle
        self.startAt = startAt
        self.endAt = endAt
        self.isAllDay = isAllDay
        self.location = location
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

public struct FocusSession: Identifiable, Codable, Equatable, Hashable {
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
    public var dailyGoalMinutes: Int
    public var autoStartBreak: Bool
    public var hapticsEnabled: Bool
    public var liveActivityEnabled: Bool
    public var overlaySystemCalendar: Bool
    public var autoWriteBlocksToSystemCalendar: Bool
    public var ambientPreset: AmbientSoundPreset
    public var ambientVolume: Double

    public init(
        focusMinutes: Int = 25,
        shortBreakMinutes: Int = 5,
        longBreakMinutes: Int = 15,
        cyclesBeforeLongBreak: Int = 4,
        minimumValidMinutes: Int = 2,
        dailyGoalMinutes: Int = 150,
        autoStartBreak: Bool = true,
        hapticsEnabled: Bool = true,
        liveActivityEnabled: Bool = true,
        overlaySystemCalendar: Bool = true,
        autoWriteBlocksToSystemCalendar: Bool = false,
        ambientPreset: AmbientSoundPreset = .off,
        ambientVolume: Double = 0.45
    ) {
        self.focusMinutes = focusMinutes
        self.shortBreakMinutes = shortBreakMinutes
        self.longBreakMinutes = longBreakMinutes
        self.cyclesBeforeLongBreak = max(2, cyclesBeforeLongBreak)
        self.minimumValidMinutes = max(1, minimumValidMinutes)
        self.dailyGoalMinutes = max(15, dailyGoalMinutes)
        self.autoStartBreak = autoStartBreak
        self.hapticsEnabled = hapticsEnabled
        self.liveActivityEnabled = liveActivityEnabled
        self.overlaySystemCalendar = overlaySystemCalendar
        self.autoWriteBlocksToSystemCalendar = autoWriteBlocksToSystemCalendar
        self.ambientPreset = ambientPreset
        self.ambientVolume = max(0.05, min(1.0, ambientVolume))
    }

    enum CodingKeys: String, CodingKey {
        case focusMinutes, shortBreakMinutes, longBreakMinutes, cyclesBeforeLongBreak, minimumValidMinutes
        case dailyGoalMinutes, autoStartBreak, hapticsEnabled, liveActivityEnabled
        case overlaySystemCalendar, autoWriteBlocksToSystemCalendar, ambientPreset, ambientVolume
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        focusMinutes = try c.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? 25
        shortBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .shortBreakMinutes) ?? 5
        longBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .longBreakMinutes) ?? 15
        cyclesBeforeLongBreak = max(2, try c.decodeIfPresent(Int.self, forKey: .cyclesBeforeLongBreak) ?? 4)
        minimumValidMinutes = max(1, try c.decodeIfPresent(Int.self, forKey: .minimumValidMinutes) ?? 2)
        dailyGoalMinutes = max(15, try c.decodeIfPresent(Int.self, forKey: .dailyGoalMinutes) ?? 150)
        autoStartBreak = try c.decodeIfPresent(Bool.self, forKey: .autoStartBreak) ?? true
        hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        liveActivityEnabled = try c.decodeIfPresent(Bool.self, forKey: .liveActivityEnabled) ?? true
        overlaySystemCalendar = try c.decodeIfPresent(Bool.self, forKey: .overlaySystemCalendar) ?? true
        autoWriteBlocksToSystemCalendar = try c.decodeIfPresent(Bool.self, forKey: .autoWriteBlocksToSystemCalendar) ?? false
        ambientPreset = try c.decodeIfPresent(AmbientSoundPreset.self, forKey: .ambientPreset) ?? .off
        ambientVolume = try c.decodeIfPresent(Double.self, forKey: .ambientVolume) ?? 0.45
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
    public var schemaVersion: Int
    public var profile: UserProfile
    public var tasks: [TaskItem]
    public var timeBlocks: [TimeBlock]
    public var sessions: [FocusSession]
    public var preferences: TimerPreferences
    public var activeTimer: ActiveTimerSnapshot
    public var categories: [String]

    public init(
        schemaVersion: Int = 2,
        profile: UserProfile = UserProfile(),
        tasks: [TaskItem],
        timeBlocks: [TimeBlock],
        sessions: [FocusSession],
        preferences: TimerPreferences = TimerPreferences(),
        activeTimer: ActiveTimerSnapshot = ActiveTimerSnapshot(),
        categories: [String] = ["核心专注", "专业精读", "方案设计", "日常事务"]
    ) {
        self.schemaVersion = schemaVersion
        self.profile = profile
        self.tasks = tasks
        self.timeBlocks = timeBlocks
        self.sessions = sessions
        self.preferences = preferences
        self.activeTimer = activeTimer
        self.categories = categories
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion, profile, tasks, timeBlocks, sessions, preferences, activeTimer, categories
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        profile = try c.decodeIfPresent(UserProfile.self, forKey: .profile) ?? UserProfile()
        tasks = try c.decodeIfPresent([TaskItem].self, forKey: .tasks) ?? []
        timeBlocks = try c.decodeIfPresent([TimeBlock].self, forKey: .timeBlocks) ?? []
        sessions = try c.decodeIfPresent([FocusSession].self, forKey: .sessions) ?? []
        preferences = try c.decodeIfPresent(TimerPreferences.self, forKey: .preferences) ?? TimerPreferences()
        activeTimer = try c.decodeIfPresent(ActiveTimerSnapshot.self, forKey: .activeTimer) ?? ActiveTimerSnapshot()
        categories = try c.decodeIfPresent([String].self, forKey: .categories) ?? ["核心专注", "专业精读", "方案设计", "日常事务"]
    }
}

/// Pure Foundation exporters for Apple Calendar (.ics RFC 5545) and Numbers/Excel (.csv)
public enum FlowExportFormatter {
    public static func generateICS(blocks: [TimeBlock], sessions: [FocusSession]) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"

        var lines: [String] = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Anymoice//Flow iOS v0.2//CN",
            "CALSCALE:GREGORIAN",
            "METHOD:PUBLISH"
        ]

        let stamp = formatter.string(from: Date())

        for block in blocks {
            lines.append("BEGIN:VEVENT")
            lines.append("UID:block-\(block.id.uuidString)@flow.anymoice.com")
            lines.append("DTSTAMP:\(stamp)")
            lines.append("DTSTART:\(formatter.string(from: block.startAt))")
            lines.append("DTEND:\(formatter.string(from: block.endAt))")
            lines.append("SUMMARY:\(escapeICS(block.title))")
            lines.append("CATEGORIES:\(escapeICS(block.category))")
            if !block.notes.isEmpty {
                lines.append("DESCRIPTION:\(escapeICS(block.notes))")
            }
            lines.append("END:VEVENT")
        }

        for session in sessions where session.durationSeconds >= 60 {
            lines.append("BEGIN:VEVENT")
            lines.append("UID:session-\(session.id.uuidString)@flow.anymoice.com")
            lines.append("DTSTAMP:\(stamp)")
            lines.append("DTSTART:\(formatter.string(from: session.startedAt))")
            lines.append("DTEND:\(formatter.string(from: session.endedAt))")
            lines.append("SUMMARY:[专注记录] \(escapeICS(session.taskTitleSnapshot))")
            lines.append("CATEGORIES:\(escapeICS(session.categorySnapshot))")
            lines.append("END:VEVENT")
        }

        lines.append("END:VCALENDAR")
        return lines.joined(separator: "\r\n")
    }

    public static func generateCSV(sessions: [FocusSession]) -> String {
        let iso = ISO8601DateFormatter()
        var rows = ["id,task_title,category,mode,status,started_at,ended_at,duration_seconds,duration_minutes"]
        for s in sessions {
            let mins = String(format: "%.1f", s.durationMinutes)
            let row = [
                s.id.uuidString,
                escapeCSV(s.taskTitleSnapshot),
                escapeCSV(s.categorySnapshot),
                s.mode.rawValue,
                s.status.rawValue,
                iso.string(from: s.startedAt),
                iso.string(from: s.endedAt),
                "\(s.durationSeconds)",
                mins
            ].joined(separator: ",")
            rows.append(row)
        }
        return rows.joined(separator: "\n")
    }

    private static func escapeICS(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    private static func escapeCSV(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return value
    }
}
