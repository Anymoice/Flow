import Foundation
import AppIntents

public enum FlowPendingIntentBridge {
    public static let pendingFocusMinutesKey = "com.anymoice.flow.intent.pendingFocusMinutes"
    public static let pendingQuickTaskKey = "com.anymoice.flow.intent.pendingQuickTask"
}

public struct StartQuickFocusIntent: AppIntent {
    public static var title: LocalizedStringResource = "开始 Flow 番茄专注"
    public static var description = IntentDescription("打开 Flow 并立即启动一轮番茄专注计时。")
    public static var openAppWhenRun: Bool = true

    @Parameter(title: "专注分钟数")
    public var minutes: Int?

    public init() {}

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let clamped = max(5, min(120, minutes ?? 25))
        UserDefaults.standard.set(clamped, forKey: FlowPendingIntentBridge.pendingFocusMinutesKey)
        NotificationCenter.default.post(name: Notification.Name("FlowDidReceiveShortcutIntent"), object: nil)
        return .result(dialog: "正在为你开启 \(clamped) 分钟的 Flow 专注。")
    }
}

public struct QuickAddFlowTaskIntent: AppIntent {
    public static var title: LocalizedStringResource = "在 Flow 快速新建待办"
    public static var description = IntentDescription("通过快捷指令、Siri 或操作按钮向 Flow 添加一条新待办。")
    public static var openAppWhenRun: Bool = true

    @Parameter(title: "待办标题")
    public var taskTitle: String?

    public init() {}

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let rawTitle: String
        if let provided = taskTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !provided.isEmpty {
            rawTitle = provided
        } else {
            rawTitle = try await $taskTitle.requestValue("请输入要添加的待办事项标题")
        }
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            UserDefaults.standard.set(trimmed, forKey: FlowPendingIntentBridge.pendingQuickTaskKey)
            NotificationCenter.default.post(name: Notification.Name("FlowDidReceiveShortcutIntent"), object: nil)
        }
        return .result(dialog: "已添加待办：\(trimmed)")
    }
}

public struct TodayFocusSummaryIntent: AppIntent {
    public static var title: LocalizedStringResource = "查看今日 Flow 专注进度"
    public static var description = IntentDescription("无需打开应用，直接播报今日累计专注时长与剩余待办数。")
    public static var openAppWhenRun: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let snap = FlowWidgetSummarySnapshot.load()
        let summary = "今日已专注 \(snap.todayFocusMinutes) 分钟（目标 \(snap.dailyGoalMinutes) 分钟），当前还有 \(snap.pendingTasksCount) 项待办事项。"
        return .result(value: summary, dialog: IntentDialog(stringLiteral: summary))
    }
}

public struct FlowShortcutsProvider: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartQuickFocusIntent(),
            phrases: [
                "用 \(.applicationName) 开始专注",
                "在 \(.applicationName) 开启番茄钟"
            ],
            shortTitle: "开始专注",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: QuickAddFlowTaskIntent(),
            phrases: [
                "在 \(.applicationName) 添加待办",
                "用 \(.applicationName) 记录任务"
            ],
            shortTitle: "新建待办",
            systemImageName: "checklist"
        )
        AppShortcut(
            intent: TodayFocusSummaryIntent(),
            phrases: [
                "查看 \(.applicationName) 今日专注",
                "播报 \(.applicationName) 今日进度"
            ],
            shortTitle: "今日专注进度",
            systemImageName: "chart.bar.xaxis"
        )
    }
}
