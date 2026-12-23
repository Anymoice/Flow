import Foundation
import SwiftData

@Model
public final class SDTaskRecord {
    @Attribute(.unique) public var id: UUID
    public var title: String
    public var notes: String
    public var category: String
    public var priorityRaw: String
    public var recurrenceRaw: String = "none"
    public var isUrgent: Bool = false
    public var isCompleted: Bool
    public var completedAt: Date?
    public var estimatedPomodoros: Int
    public var dueDate: Date?
    public var subtasksJSON: Data
    public var externalReminderIdentifier: String?
    public var sortOrder: Int
    public var createdAt: Date

    public init(from item: TaskItem) {
        self.id = item.id
        self.title = item.title
        self.notes = item.notes
        self.category = item.category
        self.priorityRaw = item.priority.rawValue
        self.recurrenceRaw = item.recurrence.rawValue
        self.isUrgent = item.isUrgent
        self.isCompleted = item.isCompleted
        self.completedAt = item.completedAt
        self.estimatedPomodoros = item.estimatedPomodoros
        self.dueDate = item.dueDate
        self.subtasksJSON = (try? JSONEncoder().encode(item.subtasks)) ?? Data()
        self.externalReminderIdentifier = item.externalReminderIdentifier
        self.sortOrder = item.sortOrder
        self.createdAt = item.createdAt
    }

    public func update(from item: TaskItem) {
        self.title = item.title
        self.notes = item.notes
        self.category = item.category
        self.priorityRaw = item.priority.rawValue
        self.recurrenceRaw = item.recurrence.rawValue
        self.isUrgent = item.isUrgent
        self.isCompleted = item.isCompleted
        self.completedAt = item.completedAt
        self.estimatedPomodoros = item.estimatedPomodoros
        self.dueDate = item.dueDate
        self.subtasksJSON = (try? JSONEncoder().encode(item.subtasks)) ?? Data()
        self.externalReminderIdentifier = item.externalReminderIdentifier
        self.sortOrder = item.sortOrder
        self.createdAt = item.createdAt
    }

    public func toValue() -> TaskItem {
        let subs = (try? JSONDecoder().decode([SubtaskItem].self, from: subtasksJSON)) ?? []
        return TaskItem(
            id: id,
            title: title,
            notes: notes,
            category: category,
            priority: TaskPriority(rawValue: priorityRaw) ?? .medium,
            recurrence: TaskRecurrenceRule(rawValue: recurrenceRaw) ?? .none,
            isUrgent: isUrgent,
            isCompleted: isCompleted,
            completedAt: completedAt,
            estimatedPomodoros: estimatedPomodoros,
            dueDate: dueDate,
            subtasks: subs,
            externalReminderIdentifier: externalReminderIdentifier,
            sortOrder: sortOrder,
            createdAt: createdAt
        )
    }
}

@Model
public final class SDTimeBlockRecord {
    @Attribute(.unique) public var id: UUID
    public var title: String
    public var taskId: UUID?
    public var category: String
    public var startAt: Date
    public var endAt: Date
    public var notes: String
    public var syncedCalendarEventIdentifier: String?

    public init(from block: TimeBlock) {
        self.id = block.id
        self.title = block.title
        self.taskId = block.taskId
        self.category = block.category
        self.startAt = block.startAt
        self.endAt = block.endAt
        self.notes = block.notes
        self.syncedCalendarEventIdentifier = block.syncedCalendarEventIdentifier
    }

    public func update(from block: TimeBlock) {
        self.title = block.title
        self.taskId = block.taskId
        self.category = block.category
        self.startAt = block.startAt
        self.endAt = block.endAt
        self.notes = block.notes
        self.syncedCalendarEventIdentifier = block.syncedCalendarEventIdentifier
    }

    public func toValue() -> TimeBlock {
        TimeBlock(
            id: id,
            title: title,
            taskId: taskId,
            category: category,
            startAt: startAt,
            endAt: endAt,
            notes: notes,
            syncedCalendarEventIdentifier: syncedCalendarEventIdentifier
        )
    }
}

@Model
public final class SDFocusSessionRecord {
    @Attribute(.unique) public var id: UUID
    public var taskId: UUID?
    public var timeBlockId: UUID?
    public var taskTitleSnapshot: String
    public var categorySnapshot: String
    public var modeRaw: String
    public var startedAt: Date
    public var endedAt: Date
    public var durationSeconds: Int
    public var statusRaw: String
    public var focusRating: Int?
    public var reflectionNote: String = ""
    public var isManualEntry: Bool = false

    public init(from session: FocusSession) {
        self.id = session.id
        self.taskId = session.taskId
        self.timeBlockId = session.timeBlockId
        self.taskTitleSnapshot = session.taskTitleSnapshot
        self.categorySnapshot = session.categorySnapshot
        self.modeRaw = session.mode.rawValue
        self.startedAt = session.startedAt
        self.endedAt = session.endedAt
        self.durationSeconds = session.durationSeconds
        self.statusRaw = session.status.rawValue
        self.focusRating = session.focusRating
        self.reflectionNote = session.reflectionNote
        self.isManualEntry = session.isManualEntry
    }

    public func update(from session: FocusSession) {
        self.taskId = session.taskId
        self.timeBlockId = session.timeBlockId
        self.taskTitleSnapshot = session.taskTitleSnapshot
        self.categorySnapshot = session.categorySnapshot
        self.modeRaw = session.mode.rawValue
        self.startedAt = session.startedAt
        self.endedAt = session.endedAt
        self.durationSeconds = session.durationSeconds
        self.statusRaw = session.status.rawValue
        self.focusRating = session.focusRating
        self.reflectionNote = session.reflectionNote
        self.isManualEntry = session.isManualEntry
    }

    public func toValue() -> FocusSession {
        FocusSession(
            id: id,
            taskId: taskId,
            timeBlockId: timeBlockId,
            taskTitleSnapshot: taskTitleSnapshot,
            categorySnapshot: categorySnapshot,
            mode: FocusMode(rawValue: modeRaw) ?? .pomodoro,
            startedAt: startedAt,
            endedAt: endedAt,
            durationSeconds: durationSeconds,
            status: SessionStatus(rawValue: statusRaw) ?? .completed,
            focusRating: focusRating,
            reflectionNote: reflectionNote,
            isManualEntry: isManualEntry
        )
    }
}

@MainActor
public final class SwiftDataRepository {
    public let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    public init?() {
        do {
            let schema = Schema([
                SDTaskRecord.self,
                SDTimeBlockRecord.self,
                SDFocusSessionRecord.self
            ])
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            self.container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            return nil
        }
    }

    public var hasAnyRecords: Bool {
        let taskCount = (try? context.fetchCount(FetchDescriptor<SDTaskRecord>())) ?? 0
        let sessionCount = (try? context.fetchCount(FetchDescriptor<SDFocusSessionRecord>())) ?? 0
        let blockCount = (try? context.fetchCount(FetchDescriptor<SDTimeBlockRecord>())) ?? 0
        return (taskCount + sessionCount + blockCount) > 0
    }

    public func loadAll() -> (tasks: [TaskItem], blocks: [TimeBlock], sessions: [FocusSession]) {
        let taskRecords = (try? context.fetch(FetchDescriptor<SDTaskRecord>())) ?? []
        let blockRecords = (try? context.fetch(FetchDescriptor<SDTimeBlockRecord>())) ?? []
        let sessionRecords = (try? context.fetch(FetchDescriptor<SDFocusSessionRecord>())) ?? []

        let tasks = taskRecords
            .map { $0.toValue() }
            .sorted {
                if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                return $0.createdAt > $1.createdAt
            }
        let blocks = blockRecords.map { $0.toValue() }.sorted { $0.startAt < $1.startAt }
        let sessions = sessionRecords.map { $0.toValue() }.sorted { $0.startedAt > $1.startedAt }
        return (tasks, blocks, sessions)
    }

    public func syncAll(tasks: [TaskItem], blocks: [TimeBlock], sessions: [FocusSession]) {
        let existingTasks = (try? context.fetch(FetchDescriptor<SDTaskRecord>())) ?? []
        let incomingTaskIds = Set(tasks.map { $0.id })
        for record in existingTasks where !incomingTaskIds.contains(record.id) {
            context.delete(record)
        }
        let taskMap = Dictionary(uniqueKeysWithValues: existingTasks.map { ($0.id, $0) })
        for item in tasks {
            if let existing = taskMap[item.id] {
                existing.update(from: item)
            } else {
                context.insert(SDTaskRecord(from: item))
            }
        }

        let existingBlocks = (try? context.fetch(FetchDescriptor<SDTimeBlockRecord>())) ?? []
        let incomingBlockIds = Set(blocks.map { $0.id })
        for record in existingBlocks where !incomingBlockIds.contains(record.id) {
            context.delete(record)
        }
        let blockMap = Dictionary(uniqueKeysWithValues: existingBlocks.map { ($0.id, $0) })
        for block in blocks {
            if let existing = blockMap[block.id] {
                existing.update(from: block)
            } else {
                context.insert(SDTimeBlockRecord(from: block))
            }
        }

        let existingSessions = (try? context.fetch(FetchDescriptor<SDFocusSessionRecord>())) ?? []
        let incomingSessionIds = Set(sessions.map { $0.id })
        for record in existingSessions where !incomingSessionIds.contains(record.id) {
            context.delete(record)
        }
        let sessionMap = Dictionary(uniqueKeysWithValues: existingSessions.map { ($0.id, $0) })
        for session in sessions {
            if let existing = sessionMap[session.id] {
                existing.update(from: session)
            } else {
                context.insert(SDFocusSessionRecord(from: session))
            }
        }

        try? context.save()
    }
}
