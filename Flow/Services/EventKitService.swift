import Foundation
import EventKit
import Observation

public struct ImportedReminderPayload: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let notes: String
    public let dueDate: Date?
    public let priority: TaskPriority
}

@MainActor
@Observable
public final class EventKitService {
    public static let shared = EventKitService()

    private let store = EKEventStore()
    public private(set) var calendarAuthorized: Bool = false
    public private(set) var remindersAuthorized: Bool = false

    private init() {
        refreshAuthorizationStatuses()
    }

    public func refreshAuthorizationStatuses() {
        let calStatus = EKEventStore.authorizationStatus(for: .event)
        calendarAuthorized = (calStatus == .fullAccess)

        let remStatus = EKEventStore.authorizationStatus(for: .reminder)
        remindersAuthorized = (remStatus == .fullAccess)
    }

    public func requestCalendarFullAccess() async -> Bool {
        do {
            let granted = try await store.requestFullAccessToEvents()
            refreshAuthorizationStatuses()
            return granted
        } catch {
            refreshAuthorizationStatuses()
            return false
        }
    }

    public func requestRemindersFullAccess() async -> Bool {
        do {
            let granted = try await store.requestFullAccessToReminders()
            refreshAuthorizationStatuses()
            return granted
        } catch {
            refreshAuthorizationStatuses()
            return false
        }
    }

    /// Off-main-thread non-blocking EventKit query so switching dates on the 24h timeline never drops frames.
    public func fetchEventsAsync(for date: Date) async -> [SystemCalendarEventSummary] {
        refreshAuthorizationStatuses()
        guard calendarAuthorized else { return [] }

        let targetDate = date
        return await Task.detached(priority: .userInitiated) {
            let workerStore = EKEventStore()
            let cal = Calendar.current
            let dayStart = cal.startOfDay(for: targetDate)
            guard let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) else { return [] }

            let predicate = workerStore.predicateForEvents(withStart: dayStart, end: dayEnd, calendars: nil)
            let ekEvents = workerStore.events(matching: predicate)

            return ekEvents
                .filter { !($0.notes?.contains("[Flow-Synced]") ?? false) }
                .map { ev in
                    SystemCalendarEventSummary(
                        id: ev.eventIdentifier ?? UUID().uuidString,
                        title: ev.title ?? "系统日程",
                        calendarTitle: ev.calendar?.title ?? "日历",
                        startAt: ev.startDate,
                        endAt: ev.endDate,
                        isAllDay: ev.isAllDay,
                        location: ev.location ?? ""
                    )
                }
                .sorted { $0.startAt < $1.startAt }
        }.value
    }

    public func syncTimeBlockToSystemCalendar(_ block: TimeBlock) async throws -> String {
        if !calendarAuthorized {
            let granted = await requestCalendarFullAccess()
            if !granted {
                throw NSError(domain: "FlowEventKit", code: 401, userInfo: [NSLocalizedDescriptionKey: "未授予系统日历访问权限"])
            }
        }

        let event: EKEvent
        if let existingId = block.syncedCalendarEventIdentifier,
           let fetched = store.event(withIdentifier: existingId) {
            event = fetched
        } else {
            event = EKEvent(eventStore: store)
            event.calendar = store.defaultCalendarForNewEvents
        }

        event.title = block.title
        event.startDate = block.startAt
        event.endDate = block.endAt
        let cleanNotes = block.notes.isEmpty ? "[Flow-Synced] 分类：\(block.category)" : "\(block.notes)\n[Flow-Synced] 分类：\(block.category)"
        event.notes = cleanNotes

        try store.save(event, span: .thisEvent, commit: true)
        return event.eventIdentifier ?? ""
    }

    public func fetchIncompleteSystemReminders() async -> [ImportedReminderPayload] {
        if !remindersAuthorized {
            let granted = await requestRemindersFullAccess()
            if !granted { return [] }
        }

        let predicate = store.predicateForIncompleteReminders(
            withDueDateStarting: nil,
            ending: nil,
            calendars: nil
        )

        return await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                let items: [ImportedReminderPayload] = (reminders ?? []).compactMap { rem in
                    let title = (rem.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !title.isEmpty else { return nil }
                    let due = rem.dueDateComponents.flatMap { Calendar.current.date(from: $0) }
                    let mappedPriority: TaskPriority
                    switch rem.priority {
                    case 1...4: mappedPriority = .high
                    case 6...9: mappedPriority = .low
                    default: mappedPriority = .medium
                    }
                    return ImportedReminderPayload(
                        id: rem.calendarItemIdentifier,
                        title: title,
                        notes: rem.notes ?? "",
                        dueDate: due,
                        priority: mappedPriority
                    )
                }
                continuation.resume(returning: items)
            }
        }
    }

    public func markSystemReminderCompleted(identifier: String, completed: Bool) {
        guard remindersAuthorized,
              let item = store.calendarItem(withIdentifier: identifier) as? EKReminder else {
            return
        }
        item.isCompleted = completed
        item.completionDate = completed ? Date() : nil
        try? store.save(item, commit: true)
    }
}
