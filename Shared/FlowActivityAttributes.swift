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

public struct FlowWidgetSummarySnapshot: Codable, Equatable, Sendable {
    public static let storageKey = "com.anymoice.flow.widget.summary.v4"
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
        self.updatedAt = updatedAt
    }

    private static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupSuiteName) ?? .standard
    }

    public static func load() -> FlowWidgetSummarySnapshot {
        let stores: [UserDefaults] = [sharedDefaults, .standard]
        let keys = [storageKey, v3LegacyStorageKey, legacyStorageKey]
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
}
