import Foundation

public struct HeatmapDayCell: Identifiable, Equatable {
    public let date: Date
    public let minutes: Int
    public let intensityLevel: Int

    public var id: Date { date }
}

public struct CategoryFocusStat: Identifiable, Equatable {
    public let category: String
    public let minutes: Int
    public let percentage: Double
    public let sessionCount: Int

    public var id: String { category }
}

public struct HourlyFocusBucket: Identifiable, Equatable {
    public let hour: Int
    public let minutes: Int

    public var id: Int { hour }

    public var hourLabel: String {
        String(format: "%02d:00", hour)
    }
}

public struct TaskCalibrationRow: Identifiable, Equatable {
    public let taskId: UUID
    public let title: String
    public let category: String
    public let estimatedMinutes: Int
    public let actualMinutes: Int

    public var id: UUID { taskId }

    public var deltaMinutes: Int {
        actualMinutes - estimatedMinutes
    }
}

public enum AnalyticsRange: String, CaseIterable, Identifiable {
    case week = "近 7 天"
    case month = "近 30 天"
    case all = "全部"

    public var id: String { rawValue }

    public func startDate(from reference: Date, calendar: Calendar = .current) -> Date? {
        let startOfToday = calendar.startOfDay(for: reference)
        switch self {
        case .week:
            return calendar.date(byAdding: .day, value: -6, to: startOfToday)
        case .month:
            return calendar.date(byAdding: .day, value: -29, to: startOfToday)
        case .all:
            return nil
        }
    }
}

public enum AnalyticsEngine {
    /// Filters out accidental short aborts while keeping all completed sessions and valid partial focus sessions.
    public static func validSessions(
        from sessions: [FocusSession],
        minimumValidMinutes: Int
    ) -> [FocusSession] {
        let minSeconds = max(60, minimumValidMinutes * 60)
        return sessions.filter { session in
            if session.status == .completed {
                return session.durationSeconds > 0
            }
            return session.durationSeconds >= minSeconds
        }
    }

    /// Splits cross-midnight sessions accurately across local calendar day boundaries.
    public static func dailySecondsMap(
        sessions: [FocusSession],
        calendar: Calendar = .current
    ) -> [Date: Int] {
        var result: [Date: Int] = [:]
        for session in sessions where session.durationSeconds > 0 {
            let effectiveEnd = session.startedAt.addingTimeInterval(TimeInterval(session.durationSeconds))
            var cursor = session.startedAt
            while cursor < effectiveEnd {
                let dayStart = calendar.startOfDay(for: cursor)
                guard let nextDayStart = calendar.date(byAdding: .day, value: 1, to: dayStart) else {
                    break
                }
                let sliceEnd = min(effectiveEnd, nextDayStart)
                let sliceSeconds = max(0, Int(round(sliceEnd.timeIntervalSince(cursor))))
                if sliceSeconds > 0 {
                    result[dayStart, default: 0] += sliceSeconds
                }
                cursor = sliceEnd
            }
        }
        return result
    }

    /// Generates an 84-day (12-week) heatmap grid ending on today.
    public static func heatmapGrid(
        sessions: [FocusSession],
        referenceDate: Date = Date(),
        daysCount: Int = 84,
        calendar: Calendar = .current
    ) -> [HeatmapDayCell] {
        let daySeconds = dailySecondsMap(sessions: sessions, calendar: calendar)
        let today = calendar.startOfDay(for: referenceDate)
        guard let firstDay = calendar.date(byAdding: .day, value: -(max(1, daysCount) - 1), to: today) else {
            return []
        }

        var cells: [HeatmapDayCell] = []
        for offset in 0..<max(1, daysCount) {
            guard let date = calendar.date(byAdding: .day, value: offset, to: firstDay) else { continue }
            let minutes = Int(round(Double(daySeconds[date, default: 0]) / 60.0))
            let level: Int
            switch minutes {
            case 0: level = 0
            case 1..<30: level = 1
            case 30..<75: level = 2
            case 75..<150: level = 3
            default: level = 4
            }
            cells.append(HeatmapDayCell(date: date, minutes: minutes, intensityLevel: level))
        }
        return cells
    }

    public static func filterSessions(
        _ sessions: [FocusSession],
        in range: AnalyticsRange,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [FocusSession] {
        guard let start = range.startDate(from: referenceDate, calendar: calendar) else {
            return sessions
        }
        return sessions.filter { $0.endedAt >= start }
    }

    public static func categoryBreakdown(
        sessions: [FocusSession]
    ) -> [CategoryFocusStat] {
        var secondsByCategory: [String: Int] = [:]
        var countByCategory: [String: Int] = [:]

        for session in sessions where session.durationSeconds > 0 {
            let key = session.categorySnapshot.isEmpty ? "未分类" : session.categorySnapshot
            secondsByCategory[key, default: 0] += session.durationSeconds
            countByCategory[key, default: 0] += 1
        }

        let totalSeconds = max(1, secondsByCategory.values.reduce(0, +))
        return secondsByCategory
            .map { key, sec in
                CategoryFocusStat(
                    category: key,
                    minutes: max(1, Int(round(Double(sec) / 60.0))),
                    percentage: Double(sec) / Double(totalSeconds) * 100.0,
                    sessionCount: countByCategory[key, default: 0]
                )
            }
            .sorted { $0.minutes > $1.minutes }
    }

    /// Splits focus time across 24 hour-of-day buckets so sessions crossing hour marks are attributed accurately.
    public static func hourlyDistribution(
        sessions: [FocusSession],
        calendar: Calendar = .current
    ) -> [HourlyFocusBucket] {
        var secondsByHour = Array(repeating: 0, count: 24)

        for session in sessions where session.durationSeconds > 0 {
            let effectiveEnd = session.startedAt.addingTimeInterval(TimeInterval(session.durationSeconds))
            var cursor = session.startedAt
            while cursor < effectiveEnd {
                let comps = calendar.dateComponents([.year, .month, .day, .hour], from: cursor)
                let hour = comps.hour ?? 0
                let hourFloor = calendar.date(from: comps) ?? cursor
                let nextHour = calendar.date(byAdding: .hour, value: 1, to: hourFloor) ?? effectiveEnd
                let sliceEnd = min(effectiveEnd, max(cursor.addingTimeInterval(1), nextHour))
                let sliceSeconds = max(0, Int(round(sliceEnd.timeIntervalSince(cursor))))
                if hour >= 0 && hour < 24 {
                    secondsByHour[hour] += sliceSeconds
                }
                cursor = sliceEnd
            }
        }

        return (0..<24).map { hour in
            HourlyFocusBucket(
                hour: hour,
                minutes: Int(round(Double(secondsByHour[hour]) / 60.0))
            )
        }
    }

    public static func peakFocusWindowLabel(from buckets: [HourlyFocusBucket]) -> String {
        guard buckets.count == 24 else { return "暂无数据" }
        var bestStart = 0
        var bestSum = 0
        for start in 0..<23 {
            let twoHourSum = buckets[start].minutes + buckets[start + 1].minutes
            if twoHourSum > bestSum {
                bestSum = twoHourSum
                bestStart = start
            }
        }
        guard bestSum > 0 else { return "暂无数据" }
        return String(format: "%02d:00–%02d:00", bestStart, (bestStart + 2) % 24)
    }

    public static func taskCalibration(
        tasks: [TaskItem],
        sessions: [FocusSession],
        focusMinutesPerPomodoro: Int
    ) -> [TaskCalibrationRow] {
        var secondsByTask: [UUID: Int] = [:]
        for session in sessions {
            if let tid = session.taskId {
                secondsByTask[tid, default: 0] += session.durationSeconds
            }
        }

        return tasks.compactMap { task in
            let actualSec = secondsByTask[task.id, default: 0]
            guard actualSec > 0 || task.isCompleted else { return nil }
            return TaskCalibrationRow(
                taskId: task.id,
                title: task.title,
                category: task.category,
                estimatedMinutes: task.estimatedPomodoros * max(5, focusMinutesPerPomodoro),
                actualMinutes: Int(round(Double(actualSec) / 60.0))
            )
        }
        .sorted { $0.actualMinutes > $1.actualMinutes }
    }
}
