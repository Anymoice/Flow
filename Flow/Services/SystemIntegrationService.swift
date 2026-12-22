import Foundation
import SwiftUI
import CoreSpotlight
import UniformTypeIdentifiers
import UserNotifications
import TipKit

// MARK: - Native TipKit Tips

public struct CalendarNativeSyncTip: Tip {
    public init() {}

    public var title: Text {
        Text("与 iPhone 原生日历双向联动")
    }

    public var message: Text? {
        Text("开启系统日历叠加后，这里会实时显示你的系统日程；长按任意时间块即可一键写入 iOS 日历。")
    }

    public var image: Image? {
        Image(systemName: "calendar.badge.clock")
    }
}

public struct FocusLiveActivityTip: Tip {
    public init() {}

    public var title: Text {
        Text("支持灵动岛与原生合成白噪音")
    }

    public var message: Text? {
        Text("开启专注后退回桌面或锁屏，倒计时会自动登上灵动岛，并可通过控制中心调节环境白噪音。")
    }

    public var image: Image? {
        Image(systemName: "waveform")
    }
}

// MARK: - Native Files / iCloud Drive Backup Document

public struct FlowBackupDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.json] }

    public var data: Data

    public init(data: Data) {
        self.data = data
    }

    public init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = contents
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - CoreSpotlight & Interactive Notification Delegate

public final class SystemIntegrationService: NSObject, UNUserNotificationCenterDelegate {
    public static let shared = SystemIntegrationService()

    public static let timerCategoryIdentifier = "FLOW_TIMER_PHASE_COMPLETE"
    public static let actionStartBreak = "FLOW_ACTION_START_BREAK"
    public static let actionOneMoreRound = "FLOW_ACTION_ONE_MORE_ROUND"

    public var onNotificationAction: ((String) -> Void)?

    private override init() {
        super.init()
    }

    public func registerInteractiveNotificationCategories() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let breakAction = UNNotificationAction(
            identifier: Self.actionStartBreak,
            title: "开始短休息",
            options: []
        )
        let nextRoundAction = UNNotificationAction(
            identifier: Self.actionOneMoreRound,
            title: "再来一轮专注",
            options: [.foreground]
        )

        let category = UNNotificationCategory(
            identifier: Self.timerCategoryIdentifier,
            actions: [breakAction, nextRoundAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let actionId = response.actionIdentifier
        if actionId == Self.actionStartBreak || actionId == Self.actionOneMoreRound {
            DispatchQueue.main.async { [weak self] in
                self?.onNotificationAction?(actionId)
            }
        }
        completionHandler()
    }

    // MARK: - CoreSpotlight Indexing

    public func reindexSpotlightTasks(_ tasks: [TaskItem]) {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        let items: [CSSearchableItem] = tasks.filter { !$0.isCompleted }.map { task in
            let attr = CSSearchableItemAttributeSet(contentType: .text)
            attr.title = task.title
            attr.contentDescription = "\(task.category) · \(task.priority.label) · 预估 \(task.estimatedPomodoros) 番茄"
            attr.keywords = [task.category, "Flow", "番茄钟", "待办", task.priority.label]
            return CSSearchableItem(
                uniqueIdentifier: "flow-task:\(task.id.uuidString)",
                domainIdentifier: "com.anymoice.flow.tasks",
                attributeSet: attr
            )
        }

        let index = CSSearchableIndex.default()
        index.deleteSearchableItems(withDomainIdentifiers: ["com.anymoice.flow.tasks"]) { _ in
            guard !items.isEmpty else { return }
            index.indexSearchableItems(items) { _ in }
        }
    }

    public static func parseTaskUUID(fromSpotlightIdentifier identifier: String) -> UUID? {
        guard identifier.hasPrefix("flow-task:") else { return nil }
        let raw = String(identifier.dropFirst("flow-task:".count))
        return UUID(uuidString: raw)
    }
}
