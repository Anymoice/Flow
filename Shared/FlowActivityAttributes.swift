import Foundation
#if canImport(ActivityKit)
import ActivityKit

public struct FlowFocusAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var phaseTitle: String
        public var taskTitle: String
        public var category: String
        public var startDate: Date
        public var endDate: Date
        public var countsDown: Bool
        public var isPaused: Bool
        public var isBreakPhase: Bool
        public var pausedRemainingSeconds: Int
        public var cycleIndex: Int
        public var totalCycles: Int

        public init(
            phaseTitle: String,
            taskTitle: String,
            category: String,
            startDate: Date,
            endDate: Date,
            countsDown: Bool,
            isPaused: Bool = false,
            isBreakPhase: Bool = false,
            pausedRemainingSeconds: Int = 0,
            cycleIndex: Int = 1,
            totalCycles: Int = 4
        ) {
            self.phaseTitle = phaseTitle
            self.taskTitle = taskTitle
            self.category = category
            self.startDate = startDate
            self.endDate = endDate
            self.countsDown = countsDown
            self.isPaused = isPaused
            self.isBreakPhase = isBreakPhase
            self.pausedRemainingSeconds = pausedRemainingSeconds
            self.cycleIndex = cycleIndex
            self.totalCycles = totalCycles
        }
    }

    public var modeLabel: String

    public init(modeLabel: String) {
        self.modeLabel = modeLabel
    }
}
#endif

public enum LiveActivityRemoteCommand: String, Codable, Sendable {
    case togglePauseResume
    case completeCurrentPhase
}

public struct FlowWidgetSummarySnapshot: Codable, Equatable, Sendable {
    public static let storageKey = "com.anymoice.flow.widget.summary.v5"
    public static let v4LegacyStorageKey = "com.anymoice.flow.widget.summary.v4"
    public static let v3LegacyStorageKey = "com.anymoice.flow.widget.summary.v3"
    public static let legacyStorageKey = "com.anymoice.flow.widget.summary.v2"
    public static let appGroupSuiteName = "group.com.anymoice.flow"

    public var todayFocusMinutes: Int
    public var dailyGoalMinutes: Int
    public var pendingTasksCount: Int
    public var completedTasksToday: Int
    public var topTaskId: UUID?
    public var topTaskTitle: String
    public var nextTaskTitle: String?
    public var isFocusing: Bool
    public var activePhaseTitle: String
    public var milestoneTitle: String?
    public var milestoneDaysRemaining: Int?
    public var milestoneTargetDateText: String?
    public var todayCulturalSubtitle: String?
    public var todayStatutoryBadge: String?
    // v0.6.0 Monochrome Heatmap Widget Data (Up to 105 days = 15 weeks x 7 days, levels 0...4)
    public var streakDays: Int
    public var activeDaysInWindow: Int
    public var recentHeatmapLevels: [Int]
    public var updatedAt: Date

    public init(
        todayFocusMinutes: Int = 0,
        dailyGoalMinutes: Int = 150,
        pendingTasksCount: Int = 0,
        completedTasksToday: Int = 0,
        topTaskId: UUID? = nil,
        topTaskTitle: String = "开启今日第一轮心流",
        nextTaskTitle: String? = nil,
        isFocusing: Bool = false,
        activePhaseTitle: String = "准备专注",
        milestoneTitle: String? = nil,
        milestoneDaysRemaining: Int? = nil,
        milestoneTargetDateText: String? = nil,
        todayCulturalSubtitle: String? = nil,
        todayStatutoryBadge: String? = nil,
        streakDays: Int = 0,
        activeDaysInWindow: Int = 0,
        recentHeatmapLevels: [Int] = Array(repeating: 0, count: 105),
        updatedAt: Date = Date()
    ) {
        self.todayFocusMinutes = todayFocusMinutes
        self.dailyGoalMinutes = max(15, dailyGoalMinutes)
        self.pendingTasksCount = pendingTasksCount
        self.completedTasksToday = completedTasksToday
        self.topTaskId = topTaskId
        self.topTaskTitle = topTaskTitle
        self.nextTaskTitle = nextTaskTitle
        self.isFocusing = isFocusing
        self.activePhaseTitle = activePhaseTitle
        self.milestoneTitle = milestoneTitle
        self.milestoneDaysRemaining = milestoneDaysRemaining
        self.milestoneTargetDateText = milestoneTargetDateText
        self.todayCulturalSubtitle = todayCulturalSubtitle
        self.todayStatutoryBadge = todayStatutoryBadge
        self.streakDays = max(0, streakDays)
        self.activeDaysInWindow = max(0, activeDaysInWindow)
        self.recentHeatmapLevels = recentHeatmapLevels
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case todayFocusMinutes, dailyGoalMinutes, pendingTasksCount, completedTasksToday
        case topTaskId, topTaskTitle, nextTaskTitle, isFocusing, activePhaseTitle
        case milestoneTitle, milestoneDaysRemaining, milestoneTargetDateText
        case todayCulturalSubtitle, todayStatutoryBadge
        case streakDays, activeDaysInWindow, recentHeatmapLevels, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        todayFocusMinutes = try c.decodeIfPresent(Int.self, forKey: .todayFocusMinutes) ?? 0
        dailyGoalMinutes = max(15, try c.decodeIfPresent(Int.self, forKey: .dailyGoalMinutes) ?? 150)
        pendingTasksCount = try c.decodeIfPresent(Int.self, forKey: .pendingTasksCount) ?? 0
        completedTasksToday = try c.decodeIfPresent(Int.self, forKey: .completedTasksToday) ?? 0
        topTaskId = try c.decodeIfPresent(UUID.self, forKey: .topTaskId)
        topTaskTitle = try c.decodeIfPresent(String.self, forKey: .topTaskTitle) ?? "开启今日第一轮心流"
        nextTaskTitle = try c.decodeIfPresent(String.self, forKey: .nextTaskTitle)
        isFocusing = try c.decodeIfPresent(Bool.self, forKey: .isFocusing) ?? false
        activePhaseTitle = try c.decodeIfPresent(String.self, forKey: .activePhaseTitle) ?? "准备专注"
        milestoneTitle = try c.decodeIfPresent(String.self, forKey: .milestoneTitle)
        milestoneDaysRemaining = try c.decodeIfPresent(Int.self, forKey: .milestoneDaysRemaining)
        milestoneTargetDateText = try c.decodeIfPresent(String.self, forKey: .milestoneTargetDateText)
        todayCulturalSubtitle = try c.decodeIfPresent(String.self, forKey: .todayCulturalSubtitle)
        todayStatutoryBadge = try c.decodeIfPresent(String.self, forKey: .todayStatutoryBadge)
        streakDays = try c.decodeIfPresent(Int.self, forKey: .streakDays) ?? 0
        activeDaysInWindow = try c.decodeIfPresent(Int.self, forKey: .activeDaysInWindow) ?? 0
        recentHeatmapLevels = try c.decodeIfPresent([Int].self, forKey: .recentHeatmapLevels) ?? Array(repeating: 0, count: 105)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    private static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupSuiteName) ?? .standard
    }

    public static func load() -> FlowWidgetSummarySnapshot {
        let stores: [UserDefaults] = [sharedDefaults, .standard]
        let keys = [storageKey, v4LegacyStorageKey, v3LegacyStorageKey, legacyStorageKey]
        for store in stores {
            for key in keys {
                if let data = store.data(forKey: key),
                   let decoded = try? JSONDecoder().decode(FlowWidgetSummarySnapshot.self, from: data) {
                    return decoded
                }
            }
        }
        return FlowWidgetSummarySnapshot()
    }

    public func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
        if let groupStore = UserDefaults(suiteName: Self.appGroupSuiteName) {
            groupStore.set(data, forKey: Self.storageKey)
        }
    }
}

public enum FlowWidgetActionBridge {
    public static let completedTaskIdsKey = "com.anymoice.flow.widget.completedTaskIds"
    public static let toggleFocusRequestedKey = "com.anymoice.flow.widget.toggleFocusRequested"
    public static let liveActivityCommandKey = "com.anymoice.flow.widget.liveActivityCommand"

    private static var store: UserDefaults {
        UserDefaults(suiteName: FlowWidgetSummarySnapshot.appGroupSuiteName) ?? .standard
    }

    public static func enqueueCompletedTaskId(_ id: UUID) {
        var existing = store.stringArray(forKey: completedTaskIdsKey) ?? []
        let idStr = id.uuidString
        if !existing.contains(idStr) {
            existing.append(idStr)
        }
        store.set(existing, forKey: completedTaskIdsKey)
        UserDefaults.standard.set(existing, forKey: completedTaskIdsKey)
    }

    public static func consumeCompletedTaskIds() -> [UUID] {
        let groupIds = store.stringArray(forKey: completedTaskIdsKey) ?? []
        let stdIds = UserDefaults.standard.stringArray(forKey: completedTaskIdsKey) ?? []
        let merged = Set(groupIds + stdIds)
        if !merged.isEmpty {
            store.removeObject(forKey: completedTaskIdsKey)
            UserDefaults.standard.removeObject(forKey: completedTaskIdsKey)
        }
        return merged.compactMap { UUID(uuidString: $0) }
    }

    public static func requestFocusToggleFromWidget() {
        store.set(true, forKey: toggleFocusRequestedKey)
        UserDefaults.standard.set(true, forKey: toggleFocusRequestedKey)
    }

    public static func consumeFocusToggleRequest() -> Bool {
        let flag = store.bool(forKey: toggleFocusRequestedKey) || UserDefaults.standard.bool(forKey: toggleFocusRequestedKey)
        if flag {
            store.removeObject(forKey: toggleFocusRequestedKey)
            UserDefaults.standard.removeObject(forKey: toggleFocusRequestedKey)
        }
        return flag
    }

    public static func enqueueLiveActivityCommand(_ command: LiveActivityRemoteCommand) {
        store.set(command.rawValue, forKey: liveActivityCommandKey)
        UserDefaults.standard.set(command.rawValue, forKey: liveActivityCommandKey)
    }

    public static func consumeLiveActivityCommand() -> LiveActivityRemoteCommand? {
        let raw = store.string(forKey: liveActivityCommandKey)
            ?? UserDefaults.standard.string(forKey: liveActivityCommandKey)
        if raw != nil {
            store.removeObject(forKey: liveActivityCommandKey)
            UserDefaults.standard.removeObject(forKey: liveActivityCommandKey)
        }
        guard let raw else { return nil }
        return LiveActivityRemoteCommand(rawValue: raw)
    }
}
