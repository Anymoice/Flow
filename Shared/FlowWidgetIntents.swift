import Foundation
import AppIntents
#if canImport(WidgetKit)
import WidgetKit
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
    public static var description = IntentDescription("从主屏幕小组件一键进入并启动/暂停当前番茄专注。")
    public static var openAppWhenRun: Bool = true

    public init() {}

    public func perform() async throws -> some IntentResult {
        FlowWidgetActionBridge.requestFocusToggleFromWidget()
        NotificationCenter.default.post(name: Notification.Name("FlowDidReceiveShortcutIntent"), object: nil)
        return .result()
    }
}
