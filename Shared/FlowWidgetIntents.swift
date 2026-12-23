import Foundation
import AppIntents
#if canImport(WidgetKit)
import WidgetKit
#endif
#if canImport(ActivityKit)
import ActivityKit
#endif

public struct CompleteTopTaskWidgetIntent: AppIntent {
    public static var title: LocalizedStringResource = "完成当前首要待办"
    public static var description = IntentDescription("直接在桌面小组件勾选完成当前首要待办事项。")
    public static var openAppWhenRun: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        var snapshot = FlowWidgetSummarySnapshot.load()
        if let taskId = snapshot.topTaskId {
            FlowWidgetActionBridge.enqueueCompletedTaskId(taskId)
        }
        if snapshot.pendingTasksCount > 0 {
            snapshot.pendingTasksCount = max(0, snapshot.pendingTasksCount - 1)
            snapshot.completedTasksToday += 1
        }
        if let nextTitle = snapshot.nextTaskTitle, !nextTitle.isEmpty {
            snapshot.topTaskTitle = nextTitle
            snapshot.nextTaskTitle = nil
            snapshot.topTaskId = nil
        } else {
            snapshot.topTaskTitle = "今日待办已全部完成"
            snapshot.topTaskId = nil
        }
        snapshot.updatedAt = Date()
        snapshot.save()

        NotificationCenter.default.post(name: Notification.Name("FlowDidReceiveShortcutIntent"), object: nil)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        return .result()
    }
}

public struct ToggleFocusWidgetIntent: AppIntent {
    public static var title: LocalizedStringResource = "启动或切换专注计时"
    public static var description = IntentDescription("从主屏幕小组件或控制中心一键启动/暂停当前番茄专注。")
    public static var openAppWhenRun: Bool = true

    public init() {}

    public func perform() async throws -> some IntentResult {
        FlowWidgetActionBridge.requestFocusToggleFromWidget()
        NotificationCenter.default.post(name: Notification.Name("FlowDidReceiveShortcutIntent"), object: nil)
        return .result()
    }
}

// MARK: - v0.6.0 Lock Screen & Dynamic Island Interactive LiveActivityIntents (Zero-Unlock Control)

public struct PauseResumeLiveActivityIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "暂停或继续当前专注"
    public static var description = IntentDescription("无需解锁进入主程序，直接在锁屏实时活动或灵动岛暂停与继续专注。")
    public static var openAppWhenRun: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        FlowWidgetActionBridge.enqueueLiveActivityCommand(.togglePauseResume)
        NotificationCenter.default.post(name: Notification.Name("FlowDidReceiveShortcutIntent"), object: nil)

        // Fallback optimistic ActivityKit update if main store hasn't woken yet
        #if canImport(ActivityKit)
        try? await Task.sleep(nanoseconds: 90_000_000)
        if let pending = FlowWidgetActionBridge.consumeLiveActivityCommand(), pending == .togglePauseResume {
            // Re-enqueue for next app wake while immediately updating the Lock Screen / Dynamic Island display!
            FlowWidgetActionBridge.enqueueLiveActivityCommand(.togglePauseResume)
            if let activity = Activity<FlowFocusAttributes>.activities.first {
                let now = Date()
                var st = activity.content.state
                if st.isPaused {
                    st.isPaused = false
                    st.phaseTitle = st.isBreakPhase ? "休息中" : "专注进行中"
                    st.startDate = now
                    st.endDate = now.addingTimeInterval(TimeInterval(max(1, st.pausedRemainingSeconds)))
                } else {
                    let rem = st.countsDown
                        ? max(0, Int(ceil(st.endDate.timeIntervalSince(now))))
                        : max(0, Int(now.timeIntervalSince(st.startDate)))
                    st.isPaused = true
                    st.phaseTitle = "已暂停"
                    st.pausedRemainingSeconds = rem
                }
                let updatedContent = ActivityContent(state: st, staleDate: st.endDate.addingTimeInterval(300))
                await activity.update(updatedContent)
            }
        }
        #endif
        return .result()
    }
}

public struct CompleteLiveActivityPhaseIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "完成本轮专注或跳过休息"
    public static var description = IntentDescription("直接在锁屏实时活动或灵动岛完成当前专注轮次或跳过休息。")
    public static var openAppWhenRun: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        FlowWidgetActionBridge.enqueueLiveActivityCommand(.completeCurrentPhase)
        NotificationCenter.default.post(name: Notification.Name("FlowDidReceiveShortcutIntent"), object: nil)

        #if canImport(ActivityKit)
        try? await Task.sleep(nanoseconds: 90_000_000)
        if let pending = FlowWidgetActionBridge.consumeLiveActivityCommand(), pending == .completeCurrentPhase {
            FlowWidgetActionBridge.enqueueLiveActivityCommand(.completeCurrentPhase)
            for activity in Activity<FlowFocusAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
        return .result()
    }
}
