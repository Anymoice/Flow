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

public struct FlowWidgetSummarySnapshot: Codable, Equatable {
    public static let storageKey = "com.anymoice.flow.widget.summary.v2"

    public var todayFocusMinutes: Int
    public var dailyGoalMinutes: Int
    public var pendingTasksCount: Int
    public var completedTasksToday: Int
    public var topTaskTitle: String
    public var updatedAt: Date

    public init(
        todayFocusMinutes: Int = 0,
        dailyGoalMinutes: Int = 150,
        pendingTasksCount: Int = 0,
        completedTasksToday: Int = 0,
        topTaskTitle: String = "开启今日第一轮心流",
        updatedAt: Date = Date()
    ) {
        self.todayFocusMinutes = todayFocusMinutes
        self.dailyGoalMinutes = max(15, dailyGoalMinutes)
        self.pendingTasksCount = pendingTasksCount
        self.completedTasksToday = completedTasksToday
        self.topTaskTitle = topTaskTitle
        self.updatedAt = updatedAt
    }

    public static func load() -> FlowWidgetSummarySnapshot {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(FlowWidgetSummarySnapshot.self, from: data) {
            return decoded
        }
        return FlowWidgetSummarySnapshot()
    }

    public func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
