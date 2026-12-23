import Foundation

public struct HeatmapDayCell: Identifiable, Equatable, Sendable {
    public let date: Date
    public let minutes: Int
    public let intensityLevel: Int

    public var id: Date { date }
}

public struct CategoryFocusStat: Identifiable, Equatable, Sendable {
    public let category: String
    public let minutes: Int
    public let percentage: Double
    public let sessionCount: Int

    public var id: String { category }
}

public struct HourlyFocusBucket: Identifiable, Equatable, Sendable {
    public let hour: Int
    public let minutes: Int

    public var id: Int { hour }

    public var hourLabel: String {
        String(format: "%02d:00", hour)
    }
}

public struct TaskCalibrationRow: Identifiable, Equatable, Sendable {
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

public struct WeeklyComparisonPoint: Identifiable, Equatable, Sendable {
    public let dayIndex: Int
    public let weekdayLabel: String
    public let currentWeekMinutes: Int
    public let previousWeekMinutes: Int

    public var id: Int { dayIndex }
}

public struct AnalyticsDashboardSnapshot: Equatable, Sendable {
    public let totalMinutesInRange: Int
    public let sessionCountInRange: Int
    public let completionRateText: String
    public let peakWindowLabel: String
    public let peakStartHour: Int?
    public let currentStreakDays: Int
    public let bestStreakDays: Int
    public let availableFreezeShields: Int
    public let averageRatingText: String
    public let weeklyComparison: [WeeklyComparisonPoint]
    public let currentWeekTotalMinutes: Int
    public let previousWeekTotalMinutes: Int
    public let heatmapCells: [HeatmapDayCell]
    public let categoryStats: [CategoryFocusStat]
    public let hourlyBuckets: [HourlyFocusBucket]
    public let calibrationRows: [TaskCalibrationRow]

    public static let empty = AnalyticsDashboardSnapshot(
        totalMinutesInRange: 0,
        sessionCountInRange: 0,
        completionRateText: "100%",
        peakWindowLabel: "暂无数据",
        peakStartHour: nil,
        currentStreakDays: 0,
        bestStreakDays: 0,
        availableFreezeShields: 0,
        averageRatingText: "—",
        weeklyComparison: [],
        currentWeekTotalMinutes: 0,
        previousWeekTotalMinutes: 0,
        heatmapCells: [],
        categoryStats: [],
        hourlyBuckets: (0..<24).map { HourlyFocusBucket(hour: $0, minutes: 0) },
        calibrationRows: []
    )
}

public enum AnalyticsRange: String, CaseIterable, Identifiable, Sendable {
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

    /// Generates an 84-day (12-week) heatmap grid ending on today using an optional precomputed dayMap.
    public static func heatmapGrid(
        sessions: [FocusSession],
        precomputedDaySeconds: [Date: Int]? = nil,
        referenceDate: Date = Date(),
        daysCount: Int = 84,
        calendar: Calendar = .current
    ) -> [HeatmapDayCell] {
        let daySeconds = precomputedDaySeconds ?? dailySecondsMap(sessions: sessions, calendar: calendar)
        let today = calendar.startOfDay(for: referenceDate)
        guard let firstDay = calendar.date(byAdding: .day, value: -(max(1, daysCount) - 1), to: today) else {
            return []
        }

        var cells: [HeatmapDayCell] = []
        cells.reserveCapacity(max(1, daysCount))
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

    public static func peakFocusStartHour(from buckets: [HourlyFocusBucket]) -> Int? {
        guard buckets.count == 24 else { return nil }
        var bestStart = 0
        var bestSum = 0
        for start in 0..<23 {
            let twoHourSum = buckets[start].minutes + buckets[start + 1].minutes
            if twoHourSum > bestSum {
                bestSum = twoHourSum
                bestStart = start
            }
        }
        return bestSum > 0 ? bestStart : nil
    }

    public static func peakFocusWindowLabel(from buckets: [HourlyFocusBucket]) -> String {
        guard let bestStart = peakFocusStartHour(from: buckets) else { return "暂无数据" }
        return String(format: "%02d:00–%02d:00", bestStart, (bestStart + 2) % 24)
    }

    public static func focusStreaks(
        from daySeconds: [Date: Int],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> (current: Int, best: Int) {
        let activeDays = daySeconds.compactMap { day, sec in
            sec >= 60 ? calendar.startOfDay(for: day) : nil
        }.sorted()

        guard !activeDays.isEmpty else { return (0, 0) }

        var best = 1
        var running = 1
        for i in 1..<activeDays.count {
            let diff = calendar.dateComponents([.day], from: activeDays[i - 1], to: activeDays[i]).day ?? 0
            if diff == 1 {
                running += 1
                best = max(best, running)
            } else if diff > 1 {
                running = 1
            }
        }

        let activeSet = Set(activeDays)
        let today = calendar.startOfDay(for: referenceDate)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        var cursor: Date?
        if activeSet.contains(today) {
            cursor = today
        } else if activeSet.contains(yesterday) {
            cursor = yesterday
        }

        var current = 0
        while let day = cursor, activeSet.contains(day) {
            current += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: day)
        }

        return (current, max(best, current))
    }

    public static func weekOverWeekComparison(
        from daySeconds: [Date: Int],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [WeeklyComparisonPoint] {
        let today = calendar.startOfDay(for: referenceDate)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "EEE"

        var points: [WeeklyComparisonPoint] = []
        for idx in 0..<7 {
            let offset = idx - 6
            guard let curDate = calendar.date(byAdding: .day, value: offset, to: today),
                  let prevDate = calendar.date(byAdding: .day, value: offset - 7, to: today) else {
                continue
            }
            let curMin = Int(round(Double(daySeconds[curDate, default: 0]) / 60.0))
            let prevMin = Int(round(Double(daySeconds[prevDate, default: 0]) / 60.0))
            let label = idx == 6 ? "今日" : formatter.string(from: curDate)
            points.append(
                WeeklyComparisonPoint(
                    dayIndex: idx,
                    weekdayLabel: label,
                    currentWeekMinutes: curMin,
                    previousWeekMinutes: prevMin
                )
            )
        }
        return points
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

    /// Computes a complete memoizable dashboard snapshot in one unified pass.
    public static func buildDashboardSnapshot(
        tasks: [TaskItem],
        allSessions: [FocusSession],
        range: AnalyticsRange,
        minimumValidMinutes: Int,
        focusMinutesPerPomodoro: Int,
        dailyGoalMinutes: Int = 150,
        streakFreezeEnabled: Bool = false,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> AnalyticsDashboardSnapshot {
        let validAll = validSessions(from: allSessions, minimumValidMinutes: minimumValidMinutes)
        let daySeconds = dailySecondsMap(sessions: validAll, calendar: calendar)
        let rangedValid = filterSessions(validAll, in: range, referenceDate: referenceDate, calendar: calendar)
        let rangedRaw = filterSessions(allSessions, in: range, referenceDate: referenceDate, calendar: calendar)

        let totalMins = Int(round(Double(rangedValid.reduce(0) { $0 + $1.durationSeconds }) / 60.0))
        let completionText: String
        if rangedRaw.isEmpty {
            completionText = "100%"
        } else {
            let doneCount = rangedRaw.filter { $0.status == .completed }.count
            let pct = Int(round(Double(doneCount) / Double(rangedRaw.count) * 100.0))
            completionText = "\(pct)%"
        }

        let buckets = hourlyDistribution(sessions: rangedValid, calendar: calendar)
        let peakHour = peakFocusStartHour(from: buckets)
        let peakLabel = peakFocusWindowLabel(from: buckets)
        let streakSnap = AchievementBadgeService.evaluateStreakWithFreeze(
            daySeconds: daySeconds,
            dailyGoalMinutes: dailyGoalMinutes,
            freezeEnabled: streakFreezeEnabled,
            referenceDate: referenceDate,
            calendar: calendar
        )
        let wow = weekOverWeekComparison(from: daySeconds, referenceDate: referenceDate, calendar: calendar)
        let curWeekMins = wow.reduce(0) { $0 + $1.currentWeekMinutes }
        let prevWeekMins = wow.reduce(0) { $0 + $1.previousWeekMinutes }

        let ratings = rangedValid.compactMap { $0.focusRating }
        let avgRatingText: String
        if ratings.isEmpty {
            avgRatingText = "—"
        } else {
            let avg = Double(ratings.reduce(0, +)) / Double(ratings.count)
            avgRatingText = String(format: "%.1f / 5", avg)
        }

        let heatmap = heatmapGrid(
            sessions: validAll,
            precomputedDaySeconds: daySeconds,
            referenceDate: referenceDate,
            daysCount: 84,
            calendar: calendar
        )
        let cats = categoryBreakdown(sessions: rangedValid)
        let calibrations = taskCalibration(
            tasks: tasks,
            sessions: validAll,
            focusMinutesPerPomodoro: focusMinutesPerPomodoro
        )

        return AnalyticsDashboardSnapshot(
            totalMinutesInRange: totalMins,
            sessionCountInRange: rangedValid.count,
            completionRateText: completionText,
            peakWindowLabel: peakLabel,
            peakStartHour: peakHour,
            currentStreakDays: streakSnap.currentStreakDays,
            bestStreakDays: streakSnap.bestStreakDays,
            availableFreezeShields: streakSnap.availableShields,
            averageRatingText: avgRatingText,
            weeklyComparison: wow,
            currentWeekTotalMinutes: curWeekMins,
            previousWeekTotalMinutes: prevWeekMins,
            heatmapCells: heatmap,
            categoryStats: cats,
            hourlyBuckets: buckets,
            calibrationRows: calibrations
        )
    }
}
