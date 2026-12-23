import Foundation

public enum AppearanceMode: String, Codable, CaseIterable, Identifiable, Sendable {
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

public enum FocusScenePreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case classic25
    case deepStudy50
    case examSprint90

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .classic25: return "经典番茄 25 / 5"
        case .deepStudy50: return "深度研学 50 / 10"
        case .examSprint90: return "长时冲刺 90 / 15"
        }
    }

    public var subtitle: String {
        switch self {
        case .classic25: return "25分专注 · 5分短休 · 4轮长休"
        case .deepStudy50: return "50分深潜 · 10分短休 · 3轮长休"
        case .examSprint90: return "90分模考/快题 · 15分休整 · 2轮长休"
        }
    }

    public var symbolName: String {
        switch self {
        case .classic25: return "timer"
        case .deepStudy50: return "book.closed.fill"
        case .examSprint90: return "flame.fill"
        }
    }

    public var focusMinutes: Int {
        switch self {
        case .classic25: return 25
        case .deepStudy50: return 50
        case .examSprint90: return 90
        }
    }

    public var shortBreakMinutes: Int {
        switch self {
        case .classic25: return 5
        case .deepStudy50: return 10
        case .examSprint90: return 15
        }
    }

    public var longBreakMinutes: Int {
        switch self {
        case .classic25: return 15
        case .deepStudy50: return 20
        case .examSprint90: return 25
        }
    }

    public var cyclesBeforeLongBreak: Int {
        switch self {
        case .classic25: return 4
        case .deepStudy50: return 3
        case .examSprint90: return 2
        }
    }
}

public enum AmbientSoundPreset: String, Codable, CaseIterable, Identifiable, Sendable {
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

public enum AccountTierStatus: String, Codable, Equatable, Sendable {
    case localPass
    case appleIDReserved

    public var badgeTitle: String {
        switch self {
        case .localPass: return "本地通行证"
        case .appleIDReserved: return "Apple ID 预绑定"
        }
    }
}

public struct UserProfile: Codable, Equatable, Sendable {
    public var flowID: String
    public var displayName: String
    public var motto: String
    public var avatarSymbol: String
    public var accountStatus: AccountTierStatus
    public var reservedEmail: String
    public var joinedAt: Date
    public var equippedBadgeId: String?
    public var unlockedBadgeTimestamps: [String: Date]

    public init(
        flowID: String = "FLOW-" + String(UUID().uuidString.prefix(6)).uppercased(),
        displayName: String = "Flow 专注者",
        motto: String = "保持节律，日拱一卒",
        avatarSymbol: String = "person.crop.circle.fill",
        accountStatus: AccountTierStatus = .localPass,
        reservedEmail: String = "",
        joinedAt: Date = Date(),
        equippedBadgeId: String? = nil,
        unlockedBadgeTimestamps: [String: Date] = [:]
    ) {
        self.flowID = flowID
        self.displayName = displayName
        self.motto = motto
        self.avatarSymbol = avatarSymbol
        self.accountStatus = accountStatus
        self.reservedEmail = reservedEmail
        self.joinedAt = joinedAt
        self.equippedBadgeId = equippedBadgeId
        self.unlockedBadgeTimestamps = unlockedBadgeTimestamps
    }

    enum CodingKeys: String, CodingKey {
        case flowID, displayName, motto, avatarSymbol, accountStatus, reservedEmail, joinedAt
        case equippedBadgeId, unlockedBadgeTimestamps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        flowID = try c.decodeIfPresent(String.self, forKey: .flowID) ?? ("FLOW-" + String(UUID().uuidString.prefix(6)).uppercased())
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? "Flow 专注者"
        motto = try c.decodeIfPresent(String.self, forKey: .motto) ?? "保持节律，日拱一卒"
        avatarSymbol = try c.decodeIfPresent(String.self, forKey: .avatarSymbol) ?? "person.crop.circle.fill"
        accountStatus = try c.decodeIfPresent(AccountTierStatus.self, forKey: .accountStatus) ?? .localPass
        reservedEmail = try c.decodeIfPresent(String.self, forKey: .reservedEmail) ?? ""
        joinedAt = try c.decodeIfPresent(Date.self, forKey: .joinedAt) ?? Date()
        equippedBadgeId = try c.decodeIfPresent(String.self, forKey: .equippedBadgeId)
        unlockedBadgeTimestamps = try c.decodeIfPresent([String: Date].self, forKey: .unlockedBadgeTimestamps) ?? [:]
    }

    public var equippedBadge: AchievementBadgeID? {
        guard let raw = equippedBadgeId else { return nil }
        return AchievementBadgeID(rawValue: raw)
    }
}

public enum TaskPriority: String, Codable, CaseIterable, Identifiable, Sendable {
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

public enum TaskRecurrenceRule: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case daily
    case weekdays
    case weekly

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .none: return "不重复"
        case .daily: return "每天"
        case .weekdays: return "工作日"
        case .weekly: return "每周"
        }
    }

    public var symbolName: String {
        switch self {
        case .none: return "arrow.forward"
        case .daily: return "repeat"
        case .weekdays: return "briefcase"
        case .weekly: return "calendar.badge.clock"
        }
    }

    /// Computes next occurrence date. When `respectChineseStatutory` is true, `.weekdays` automatically
    /// skips official Chinese statutory holidays ("休") and includes weekend makeup workdays ("班")!
    public func nextOccurrenceDate(
        after baseDate: Date,
        respectChineseStatutory: Bool = false,
        calendar: Calendar = .current
    ) -> Date? {
        let dayStart = calendar.startOfDay(for: baseDate)
        switch self {
        case .none:
            return nil
        case .daily:
            return calendar.date(byAdding: .day, value: 1, to: dayStart)
        case .weekdays:
            var cursor = dayStart
            for _ in 0..<21 {
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
                if CalendarAlmanacService.isEffectiveWorkday(
                    cursor,
                    respectChineseStatutory: respectChineseStatutory,
                    calendar: calendar
                ) {
                    return cursor
                }
            }
            return calendar.date(byAdding: .day, value: 1, to: dayStart)
        case .weekly:
            return calendar.date(byAdding: .day, value: 7, to: dayStart)
        }
    }
}

public enum EisenhowerQuadrant: String, CaseIterable, Identifiable, Sendable {
    case importantUrgent
    case importantNotUrgent
    case notImportantUrgent
    case routine

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .importantUrgent: return "重要且紧急"
        case .importantNotUrgent: return "重要不紧急"
        case .notImportantUrgent: return "紧急不重要"
        case .routine: return "常规与缓冲"
        }
    }

    public var subtitle: String {
        switch self {
        case .importantUrgent: return "立即攻坚"
        case .importantNotUrgent: return "排期深耕"
        case .notImportantUrgent: return "快速处理"
        case .routine: return "集中批处理"
        }
    }

    public var symbolName: String {
        switch self {
        case .importantUrgent: return "flame.fill"
        case .importantNotUrgent: return "target"
        case .notImportantUrgent: return "bolt.fill"
        case .routine: return "tray"
        }
    }
}

public struct CountdownMilestone: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var targetDate: Date
    public var symbolName: String
    public var isPinned: Bool
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        targetDate: Date,
        symbolName: String = "flag.checkered",
        isPinned: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.targetDate = targetDate
        self.symbolName = symbolName
        self.isPinned = isPinned
        self.createdAt = createdAt
    }

    public func daysRemaining(from reference: Date = Date(), calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: reference)
        let end = calendar.startOfDay(for: targetDate)
        return calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }
}

public struct ScratchpadEntry: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var content: String
    public var createdAt: Date
    public var convertedToTask: Bool

    public init(
        id: UUID = UUID(),
        content: String,
        createdAt: Date = Date(),
        convertedToTask: Bool = false
    ) {
        self.id = id
        self.content = content
        self.createdAt = createdAt
        self.convertedToTask = convertedToTask
    }
}

// MARK: - v0.6.0 Daily Micro-Habits & Subtask Templates

public struct MicroHabitItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var symbolName: String
    /// Optional focus category linkage: when non-nil, focusing `targetFocusMinutes` in this category auto-checks today!
    public var linkedCategory: String?
    public var targetFocusMinutes: Int
    /// Sorted YYYYMMDD integer keys (e.g., 20261223) for O(1) timezone-resilient daily check-ins
    public var completedDayKeys: [Int]
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        symbolName: String = "sparkles",
        linkedCategory: String? = nil,
        targetFocusMinutes: Int = 25,
        completedDayKeys: [Int] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.symbolName = symbolName
        self.linkedCategory = linkedCategory
        self.targetFocusMinutes = max(5, targetFocusMinutes)
        self.completedDayKeys = Array(Set(completedDayKeys)).sorted()
        self.createdAt = createdAt
    }

    public static func dayKey(for date: Date, calendar: Calendar = .current) -> Int {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return (comps.year ?? 2026) * 10_000 + (comps.month ?? 1) * 100 + (comps.day ?? 1)
    }

    public static func date(fromDayKey key: Int, calendar: Calendar = .current) -> Date? {
        let y = key / 10_000
        let m = (key % 10_000) / 100
        let d = key % 100
        return calendar.date(from: DateComponents(year: y, month: m, day: d))
    }

    public func isCompleted(on date: Date, calendar: Calendar = .current) -> Bool {
        let key = Self.dayKey(for: date, calendar: calendar)
        return completedDayKeys.contains(key)
    }

    public mutating func setCompleted(_ completed: Bool, on date: Date, calendar: Calendar = .current) {
        let key = Self.dayKey(for: date, calendar: calendar)
        if completed {
            if !completedDayKeys.contains(key) {
                completedDayKeys.append(key)
                completedDayKeys.sort()
            }
        } else {
            completedDayKeys.removeAll { $0 == key }
        }
    }

    public func currentStreak(reference: Date = Date(), calendar: Calendar = .current) -> Int {
        let keySet = Set(completedDayKeys)
        guard !keySet.isEmpty else { return 0 }
        let today = calendar.startOfDay(for: reference)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today

        var cursor: Date?
        if keySet.contains(Self.dayKey(for: today, calendar: calendar)) {
            cursor = today
        } else if keySet.contains(Self.dayKey(for: yesterday, calendar: calendar)) {
            cursor = yesterday
        }

        var streak = 0
        while let day = cursor, keySet.contains(Self.dayKey(for: day, calendar: calendar)) {
            streak += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: day)
        }
        return streak
    }

    public func totalCompletedDaysCount() -> Int {
        Set(completedDayKeys).count
    }
}

public struct TaskTemplateItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var category: String
    public var priority: TaskPriority
    public var isUrgent: Bool
    public var estimatedPomodoros: Int
    public var subtaskTitles: [String]
    public var notes: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        category: String = "核心专注",
        priority: TaskPriority = .high,
        isUrgent: Bool = false,
        estimatedPomodoros: Int = 2,
        subtaskTitles: [String] = [],
        notes: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.priority = priority
        self.isUrgent = isUrgent
        self.estimatedPomodoros = max(1, estimatedPomodoros)
        self.subtaskTitles = subtaskTitles
        self.notes = notes
        self.createdAt = createdAt
    }

    public func instantiateTask(dueDate: Date? = Date()) -> TaskItem {
        let subs = subtaskTitles
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { SubtaskItem(title: $0, isCompleted: false) }
        return TaskItem(
            title: name,
            notes: notes,
            category: category,
            priority: priority,
            recurrence: .none,
            isUrgent: isUrgent,
            isCompleted: false,
            estimatedPomodoros: estimatedPomodoros,
            dueDate: dueDate,
            subtasks: subs
        )
    }
}

public struct SubtaskItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var isCompleted: Bool

    public init(id: UUID = UUID(), title: String, isCompleted: Bool = false) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
    }
}

public struct TaskItem: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var notes: String
    public var category: String
    public var priority: TaskPriority
    public var recurrence: TaskRecurrenceRule
    public var isUrgent: Bool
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
        recurrence: TaskRecurrenceRule = .none,
        isUrgent: Bool = false,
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
        self.recurrence = recurrence
        self.isUrgent = isUrgent
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.estimatedPomodoros = max(1, estimatedPomodoros)
        self.dueDate = dueDate
        self.subtasks = subtasks
        self.externalReminderIdentifier = externalReminderIdentifier
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, notes, category, priority, recurrence, isUrgent
        case isCompleted, completedAt, estimatedPomodoros, dueDate
        case subtasks, externalReminderIdentifier, sortOrder, createdAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decode(String.self, forKey: .title)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "核心专注"
        priority = try c.decodeIfPresent(TaskPriority.self, forKey: .priority) ?? .medium
        recurrence = try c.decodeIfPresent(TaskRecurrenceRule.self, forKey: .recurrence) ?? .none
        isUrgent = try c.decodeIfPresent(Bool.self, forKey: .isUrgent) ?? false
        isCompleted = try c.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
        estimatedPomodoros = max(1, try c.decodeIfPresent(Int.self, forKey: .estimatedPomodoros) ?? 2)
        dueDate = try c.decodeIfPresent(Date.self, forKey: .dueDate)
        subtasks = try c.decodeIfPresent([SubtaskItem].self, forKey: .subtasks) ?? []
        externalReminderIdentifier = try c.decodeIfPresent(String.self, forKey: .externalReminderIdentifier)
        sortOrder = try c.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }

    public func isOverdue(reference: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard !isCompleted, let due = dueDate else { return false }
        return calendar.startOfDay(for: due) < calendar.startOfDay(for: reference)
    }

    public func effectiveUrgency(reference: Date = Date(), calendar: Calendar = .current) -> Bool {
        if isUrgent { return true }
        guard let due = dueDate else { return false }
        let today = calendar.startOfDay(for: reference)
        let dueStart = calendar.startOfDay(for: due)
        return dueStart <= today
    }

    public func quadrant(reference: Date = Date(), calendar: Calendar = .current) -> EisenhowerQuadrant {
        let important = (priority == .high)
        let urgent = effectiveUrgency(reference: reference, calendar: calendar)
        if important && urgent { return .importantUrgent }
        if important && !urgent { return .importantNotUrgent }
        if !important && urgent { return .notImportantUrgent }
        return .routine
    }
}

public struct TimeBlock: Identifiable, Codable, Equatable, Hashable, Sendable {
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

public struct SystemCalendarEventSummary: Identifiable, Equatable, Sendable {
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

public enum FocusMode: String, Codable, CaseIterable, Identifiable, Sendable {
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

public enum SessionStatus: String, Codable, Equatable, Sendable {
    case completed
    case aborted

    public var label: String {
        switch self {
        case .completed: return "已完成"
        case .aborted: return "中途结束"
        }
    }
}

public struct FocusSession: Identifiable, Codable, Equatable, Hashable, Sendable {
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
    public var focusRating: Int?
    public var reflectionNote: String
    public var isManualEntry: Bool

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
        status: SessionStatus = .completed,
        focusRating: Int? = nil,
        reflectionNote: String = "",
        isManualEntry: Bool = false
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
        if let rating = focusRating {
            self.focusRating = max(1, min(5, rating))
        } else {
            self.focusRating = nil
        }
        self.reflectionNote = reflectionNote
        self.isManualEntry = isManualEntry
    }

    enum CodingKeys: String, CodingKey {
        case id, taskId, timeBlockId, taskTitleSnapshot, categorySnapshot
        case mode, startedAt, endedAt, durationSeconds, status, focusRating, reflectionNote
        case isManualEntry
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        taskId = try c.decodeIfPresent(UUID.self, forKey: .taskId)
        timeBlockId = try c.decodeIfPresent(UUID.self, forKey: .timeBlockId)
        taskTitleSnapshot = try c.decodeIfPresent(String.self, forKey: .taskTitleSnapshot) ?? "即兴专注"
        categorySnapshot = try c.decodeIfPresent(String.self, forKey: .categorySnapshot) ?? "核心专注"
        mode = try c.decodeIfPresent(FocusMode.self, forKey: .mode) ?? .pomodoro
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        endedAt = try c.decode(Date.self, forKey: .endedAt)
        let computed = Int(round(max(0, endedAt.timeIntervalSince(startedAt))))
        durationSeconds = max(0, try c.decodeIfPresent(Int.self, forKey: .durationSeconds) ?? computed)
        status = try c.decodeIfPresent(SessionStatus.self, forKey: .status) ?? .completed
        focusRating = try c.decodeIfPresent(Int.self, forKey: .focusRating)
        reflectionNote = try c.decodeIfPresent(String.self, forKey: .reflectionNote) ?? ""
        isManualEntry = try c.decodeIfPresent(Bool.self, forKey: .isManualEntry) ?? false
    }

    public var durationMinutes: Double {
        Double(durationSeconds) / 60.0
    }
}

public enum TimerPhase: String, Codable, Equatable, Sendable {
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

public struct TimerPreferences: Codable, Equatable, Sendable {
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
    public var biometricLockEnabled: Bool
    public var deskClockKeepAwake: Bool
    public var promptReflectionAfterFocus: Bool
    // v0.4.0 Cultural Calendar, Holidays, Statutory Rest/Workdays & Almanac Controls
    public var holidayDisplayMode: HolidayDisplayMode
    public var showChineseStatutoryHolidays: Bool
    public var showChineseAlmanac: Bool
    // v0.5.0 Streak Freeze Protection Shield
    public var streakFreezeEnabled: Bool
    // v0.6.0 Strict Deep Immersion Guard & Daily Micro-Habits Strip Visibility
    public var strictImmersionEnabled: Bool
    public var showMicroHabitsStrip: Bool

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
        ambientVolume: Double = 0.45,
        biometricLockEnabled: Bool = false,
        deskClockKeepAwake: Bool = true,
        promptReflectionAfterFocus: Bool = true,
        holidayDisplayMode: HolidayDisplayMode = .both,
        showChineseStatutoryHolidays: Bool = true,
        showChineseAlmanac: Bool = true,
        streakFreezeEnabled: Bool = true,
        strictImmersionEnabled: Bool = false,
        showMicroHabitsStrip: Bool = true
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
        self.biometricLockEnabled = biometricLockEnabled
        self.deskClockKeepAwake = deskClockKeepAwake
        self.promptReflectionAfterFocus = promptReflectionAfterFocus
        self.holidayDisplayMode = holidayDisplayMode
        self.showChineseStatutoryHolidays = showChineseStatutoryHolidays
        self.showChineseAlmanac = showChineseAlmanac
        self.streakFreezeEnabled = streakFreezeEnabled
        self.strictImmersionEnabled = strictImmersionEnabled
        self.showMicroHabitsStrip = showMicroHabitsStrip
    }

    enum CodingKeys: String, CodingKey {
        case focusMinutes, shortBreakMinutes, longBreakMinutes, cyclesBeforeLongBreak, minimumValidMinutes
        case dailyGoalMinutes, autoStartBreak, hapticsEnabled, liveActivityEnabled
        case overlaySystemCalendar, autoWriteBlocksToSystemCalendar, ambientPreset, ambientVolume
        case biometricLockEnabled, deskClockKeepAwake, promptReflectionAfterFocus
        case holidayDisplayMode, showChineseStatutoryHolidays, showChineseAlmanac
        case streakFreezeEnabled, strictImmersionEnabled, showMicroHabitsStrip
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
        biometricLockEnabled = try c.decodeIfPresent(Bool.self, forKey: .biometricLockEnabled) ?? false
        deskClockKeepAwake = try c.decodeIfPresent(Bool.self, forKey: .deskClockKeepAwake) ?? true
        promptReflectionAfterFocus = try c.decodeIfPresent(Bool.self, forKey: .promptReflectionAfterFocus) ?? true
        holidayDisplayMode = try c.decodeIfPresent(HolidayDisplayMode.self, forKey: .holidayDisplayMode) ?? .both
        showChineseStatutoryHolidays = try c.decodeIfPresent(Bool.self, forKey: .showChineseStatutoryHolidays) ?? true
        showChineseAlmanac = try c.decodeIfPresent(Bool.self, forKey: .showChineseAlmanac) ?? true
        streakFreezeEnabled = try c.decodeIfPresent(Bool.self, forKey: .streakFreezeEnabled) ?? true
        strictImmersionEnabled = try c.decodeIfPresent(Bool.self, forKey: .strictImmersionEnabled) ?? false
        showMicroHabitsStrip = try c.decodeIfPresent(Bool.self, forKey: .showMicroHabitsStrip) ?? true
    }

    public var matchedScenePreset: FocusScenePreset? {
        FocusScenePreset.allCases.first {
            $0.focusMinutes == focusMinutes && $0.shortBreakMinutes == shortBreakMinutes
        }
    }
}

public struct ActiveTimerSnapshot: Codable, Equatable, Sendable {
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

    /// Extends an active or paused focus countdown by `minutes` without resetting elapsed progress.
    public mutating func extendFocusDuration(byMinutes minutes: Int) -> Bool {
        let deltaSec = minutes * 60
        guard deltaSec > 0, mode == .pomodoro else { return false }
        let isFocusingOrPausedFocus = (phase == .focusing) || (phase == .paused && phaseBeforePause == .focusing)
        guard isFocusingOrPausedFocus else { return false }

        plannedDurationSeconds += deltaSec
        if phase == .focusing, let target = phaseTargetEndAt {
            phaseTargetEndAt = target.addingTimeInterval(TimeInterval(deltaSec))
        }
        return true
    }
}

public struct FlowDatabaseSnapshot: Codable, Sendable {
    public var schemaVersion: Int
    public var profile: UserProfile
    public var tasks: [TaskItem]
    public var timeBlocks: [TimeBlock]
    public var sessions: [FocusSession]
    public var milestones: [CountdownMilestone]
    public var scratchpadEntries: [ScratchpadEntry]
    public var microHabits: [MicroHabitItem]
    public var taskTemplates: [TaskTemplateItem]
    public var preferences: TimerPreferences
    public var activeTimer: ActiveTimerSnapshot
    public var categories: [String]

    public init(
        schemaVersion: Int = 6,
        profile: UserProfile = UserProfile(),
        tasks: [TaskItem],
        timeBlocks: [TimeBlock],
        sessions: [FocusSession],
        milestones: [CountdownMilestone] = [],
        scratchpadEntries: [ScratchpadEntry] = [],
        microHabits: [MicroHabitItem] = [],
        taskTemplates: [TaskTemplateItem] = [],
        preferences: TimerPreferences = TimerPreferences(),
        activeTimer: ActiveTimerSnapshot = ActiveTimerSnapshot(),
        categories: [String] = ["核心专注", "专业精读", "方案设计", "日常事务"]
    ) {
        self.schemaVersion = schemaVersion
        self.profile = profile
        self.tasks = tasks
        self.timeBlocks = timeBlocks
        self.sessions = sessions
        self.milestones = milestones
        self.scratchpadEntries = scratchpadEntries
        self.microHabits = microHabits
        self.taskTemplates = taskTemplates
        self.preferences = preferences
        self.activeTimer = activeTimer
        self.categories = categories
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion, profile, tasks, timeBlocks, sessions
        case milestones, scratchpadEntries, microHabits, taskTemplates
        case preferences, activeTimer, categories
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        profile = try c.decodeIfPresent(UserProfile.self, forKey: .profile) ?? UserProfile()
        tasks = try c.decodeIfPresent([TaskItem].self, forKey: .tasks) ?? []
        timeBlocks = try c.decodeIfPresent([TimeBlock].self, forKey: .timeBlocks) ?? []
        sessions = try c.decodeIfPresent([FocusSession].self, forKey: .sessions) ?? []
        milestones = try c.decodeIfPresent([CountdownMilestone].self, forKey: .milestones) ?? []
        scratchpadEntries = try c.decodeIfPresent([ScratchpadEntry].self, forKey: .scratchpadEntries) ?? []
        microHabits = try c.decodeIfPresent([MicroHabitItem].self, forKey: .microHabits) ?? []
        taskTemplates = try c.decodeIfPresent([TaskTemplateItem].self, forKey: .taskTemplates) ?? []
        preferences = try c.decodeIfPresent(TimerPreferences.self, forKey: .preferences) ?? TimerPreferences()
        activeTimer = try c.decodeIfPresent(ActiveTimerSnapshot.self, forKey: .activeTimer) ?? ActiveTimerSnapshot()
        categories = try c.decodeIfPresent([String].self, forKey: .categories) ?? ["核心专注", "专业精读", "方案设计", "日常事务"]
    }
}

// MARK: - Smart Conflict-Free Timeblock Scheduler & Overlap / Overdue Rollover Engine

public enum SmartAutoScheduler {
    public struct BusyInterval: Equatable {
        public let start: Date
        public let end: Date

        public init(start: Date, end: Date) {
            self.start = start
            self.end = max(end, start)
        }

        public func overlaps(start s: Date, end e: Date) -> Bool {
            s < end && e > start
        }
    }

    /// Returns incomplete tasks whose due date is strictly earlier than the start of `reference` day.
    public static func overdueTasks(
        in tasks: [TaskItem],
        reference: Date = Date(),
        calendar: Calendar = .current
    ) -> [TaskItem] {
        tasks.filter { $0.isOverdue(reference: reference, calendar: calendar) }
    }

    /// Checks if a time range `[startAt, endAt]` conflicts with any existing TimeBlock (excluding `excludingBlockId`)
    /// or non-all-day SystemCalendarEventSummary, returning the title of the first conflicting item.
    public static func firstConflictTitle(
        startAt: Date,
        endAt: Date,
        excludingBlockId: UUID? = nil,
        existingBlocks: [TimeBlock],
        systemEvents: [SystemCalendarEventSummary]
    ) -> String? {
        guard endAt > startAt else { return nil }
        for other in existingBlocks where other.id != excludingBlockId {
            if startAt < other.endAt && endAt > other.startAt {
                return other.title
            }
        }
        for sysEv in systemEvents where !sysEv.isAllDay {
            if startAt < sysEv.endAt && endAt > sysEv.startAt {
                return sysEv.title
            }
        }
        return nil
    }

    public static func buildSmartSchedule(
        for tasks: [TaskItem],
        on targetDay: Date,
        existingBlocks: [TimeBlock],
        systemEvents: [SystemCalendarEventSummary],
        focusMinutesPerPomodoro: Int,
        preferredPeakHour: Int? = nil,
        referenceNow: Date = Date(),
        calendar: Calendar = .current
    ) -> [TimeBlock] {
        let dayStart = calendar.startOfDay(for: targetDay)
        let scheduledIdsToday = Set(
            existingBlocks
                .filter { calendar.isDate($0.startAt, inSameDayAs: dayStart) }
                .compactMap { $0.taskId }
        )

        let candidates = tasks
            .filter { !$0.isCompleted && !scheduledIdsToday.contains($0.id) }
            .sorted { lhs, rhs in
                let lUrg = lhs.effectiveUrgency(reference: dayStart, calendar: calendar)
                let rUrg = rhs.effectiveUrgency(reference: dayStart, calendar: calendar)
                if lUrg != rUrg { return lUrg && !rUrg }
                if lhs.priority.sortRank != rhs.priority.sortRank {
                    return lhs.priority.sortRank < rhs.priority.sortRank
                }
                return lhs.sortOrder < rhs.sortOrder
            }

        guard !candidates.isEmpty else { return [] }

        var busy: [BusyInterval] = existingBlocks
            .filter { calendar.isDate($0.startAt, inSameDayAs: dayStart) }
            .map { BusyInterval(start: $0.startAt, end: $0.endAt) }

        for ev in systemEvents where !ev.isAllDay {
            if calendar.isDate(ev.startAt, inSameDayAs: dayStart) || calendar.isDate(ev.endAt, inSameDayAs: dayStart) {
                busy.append(BusyInterval(start: ev.startAt, end: ev.endAt))
            }
        }

        let workFloor = calendar.date(bySettingHour: 8, minute: 30, second: 0, of: dayStart) ?? dayStart
        let workCeiling = calendar.date(bySettingHour: 22, minute: 30, second: 0, of: dayStart)
            ?? dayStart.addingTimeInterval(22.5 * 3600)

        var earliestStart = workFloor
        if calendar.isDate(dayStart, inSameDayAs: referenceNow) {
            let roundedNow = roundUpToQuarterHour(referenceNow.addingTimeInterval(10 * 60), calendar: calendar)
            earliestStart = max(workFloor, roundedNow)
        }

        var preferredFloor = earliestStart
        if let peak = preferredPeakHour, peak >= 8 && peak <= 20,
           let peakDate = calendar.date(bySettingHour: peak, minute: 0, second: 0, of: dayStart),
           peakDate >= earliestStart {
            preferredFloor = peakDate
        }

        var generated: [TimeBlock] = []
        let unitMinutes = max(15, focusMinutesPerPomodoro)

        for (idx, task) in candidates.prefix(6).enumerated() {
            let desiredMinutes = min(120, max(25, task.estimatedPomodoros * unitMinutes))
            let durationSec = TimeInterval(desiredMinutes * 60)
            let searchStart = (idx == 0) ? preferredFloor : earliestStart

            if let slotStart = findFirstFreeSlot(
                duration: durationSec,
                from: searchStart,
                until: workCeiling,
                busy: busy
            ) ?? (searchStart > earliestStart ? findFirstFreeSlot(duration: durationSec, from: earliestStart, until: workCeiling, busy: busy) : nil) {
                let slotEnd = slotStart.addingTimeInterval(durationSec)
                let newBlock = TimeBlock(
                    title: task.title,
                    taskId: task.id,
                    category: task.category,
                    startAt: slotStart,
                    endAt: slotEnd,
                    notes: "智能避冲突自动排期"
                )
                generated.append(newBlock)
                busy.append(BusyInterval(start: slotStart, end: slotEnd.addingTimeInterval(10 * 60)))
            }
        }

        return generated.sorted { $0.startAt < $1.startAt }
    }

    private static func findFirstFreeSlot(
        duration: TimeInterval,
        from floor: Date,
        until ceiling: Date,
        busy: [BusyInterval]
    ) -> Date? {
        var cursor = floor
        while cursor.addingTimeInterval(duration) <= ceiling {
            let candidateEnd = cursor.addingTimeInterval(duration)
            if let conflict = busy.first(where: { $0.overlaps(start: cursor, end: candidateEnd) }) {
                let snapped = ceilToFiveMinutes(conflict.end)
                if snapped <= cursor {
                    cursor = cursor.addingTimeInterval(5 * 60)
                } else {
                    cursor = snapped
                }
            } else {
                return cursor
            }
        }
        return nil
    }

    private static func roundUpToQuarterHour(_ date: Date, calendar: Calendar) -> Date {
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let min = comps.minute ?? 0
        let rem = min % 15
        let delta = rem == 0 ? 0 : (15 - rem)
        let base = calendar.date(from: comps) ?? date
        return base.addingTimeInterval(TimeInterval(delta * 60))
    }

    private static func ceilToFiveMinutes(_ date: Date) -> Date {
        let step: TimeInterval = 5 * 60
        let ticks = ceil(date.timeIntervalSinceReferenceDate / step)
        return Date(timeIntervalSinceReferenceDate: ticks * step)
    }
}

// MARK: - Open Standard Exporters (.ics & .csv)

public enum FlowExportFormatter {
    public static func generateICS(blocks: [TimeBlock], sessions: [FocusSession]) -> String {
        let utcFormatter = DateFormatter()
        utcFormatter.locale = Locale(identifier: "en_US_POSIX")
        utcFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        utcFormatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"

        let stamp = utcFormatter.string(from: Date())
        var lines: [String] = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Anymoice//Flow iOS v0.6//CN",
            "CALSCALE:GREGORIAN",
            "METHOD:PUBLISH"
        ]

        for block in blocks {
            lines.append("BEGIN:VEVENT")
            lines.append("UID:block-\(block.id.uuidString)@flow.anymoice.com")
            lines.append("DTSTAMP:\(stamp)")
            lines.append("DTSTART:\(utcFormatter.string(from: block.startAt))")
            lines.append("DTEND:\(utcFormatter.string(from: block.endAt))")
            lines.append("SUMMARY:[计划] \(escapeICS(block.title))")
            lines.append("CATEGORIES:\(escapeICS(block.category))")
            if !block.notes.isEmpty {
                lines.append("DESCRIPTION:\(escapeICS(block.notes))")
            }
            lines.append("END:VEVENT")
        }

        for session in sessions where session.durationSeconds >= 60 {
            let tag = session.isManualEntry ? "[补录专注]" : "[实专注]"
            lines.append("BEGIN:VEVENT")
            lines.append("UID:session-\(session.id.uuidString)@flow.anymoice.com")
            lines.append("DTSTAMP:\(stamp)")
            lines.append("DTSTART:\(utcFormatter.string(from: session.startedAt))")
            lines.append("DTEND:\(utcFormatter.string(from: session.endedAt))")
            lines.append("SUMMARY:\(tag) \(escapeICS(session.taskTitleSnapshot))")
            lines.append("CATEGORIES:\(escapeICS(session.categorySnapshot))")
            if !session.reflectionNote.isEmpty {
                lines.append("DESCRIPTION:\(escapeICS(session.reflectionNote))")
            }
            lines.append("END:VEVENT")
        }

        lines.append("END:VCALENDAR")
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    public static func generateCSV(sessions: [FocusSession]) -> String {
        let iso = ISO8601DateFormatter()
        var rows: [String] = [
            "SessionID,TaskTitle,Category,Mode,Status,StartedAt,EndedAt,DurationMinutes,Rating,IsManualEntry,ReflectionNote"
        ]
        for s in sessions {
            let mins = String(format: "%.1f", Double(s.durationSeconds) / 60.0)
            let ratingStr = s.focusRating.map(String.init) ?? ""
            let row = [
                s.id.uuidString,
                escapeCSV(s.taskTitleSnapshot),
                escapeCSV(s.categorySnapshot),
                s.mode.rawValue,
                s.status.rawValue,
                iso.string(from: s.startedAt),
                iso.string(from: s.endedAt),
                mins,
                ratingStr,
                s.isManualEntry ? "true" : "false",
                escapeCSV(s.reflectionNote)
            ].joined(separator: ",")
            rows.append(row)
        }
        return rows.joined(separator: "\n") + "\n"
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
            let doubled = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(doubled)\""
        }
        return value
    }
}
