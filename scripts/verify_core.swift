import Foundation

func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) {
    if actual != expected {
        fputs("ASSERTION FAILED [\(message)]: expected \(expected), got \(actual)\n", stderr)
        exit(1)
    }
}

@main
struct VerifyCoreRunner {
    static func main() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!

        // 1. Test anti-drift timestamp timer calculation across background suspension
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let timer = ActiveTimerSnapshot(
            phase: .focusing,
            mode: .pomodoro,
            sessionStartedAt: t0,
            phaseTargetEndAt: t0.addingTimeInterval(25 * 60),
            currentRunStartedAt: t0,
            accumulatedElapsedSeconds: 0,
            plannedDurationSeconds: 25 * 60
        )
        let afterTenMin = t0.addingTimeInterval(10 * 60)
        assertEqual(timer.currentElapsedSeconds(at: afterTenMin), 600, "Elapsed after 10 min")
        assertEqual(timer.remainingSeconds(at: afterTenMin), 900, "Remaining after 10 min")

        // 2. Test cross-midnight session splitting (23:40 -> 00:30 = 20m on Day 1 + 30m on Day 2)
        let day1Components = DateComponents(
            calendar: cal,
            timeZone: cal.timeZone,
            year: 2026,
            month: 12,
            day: 21,
            hour: 23,
            minute: 40
        )
        let crossStart = cal.date(from: day1Components)!
        let crossEnd = crossStart.addingTimeInterval(50 * 60)
        let crossSession = FocusSession(
            taskTitleSnapshot: "深夜精读",
            categorySnapshot: "专业精读",
            startedAt: crossStart,
            endedAt: crossEnd,
            durationSeconds: 50 * 60,
            status: .completed
        )

        let dayMap = AnalyticsEngine.dailySecondsMap(sessions: [crossSession], calendar: cal)
        let day1Start = cal.startOfDay(for: crossStart)
        let day2Start = cal.date(byAdding: .day, value: 1, to: day1Start)!
        assertEqual(dayMap[day1Start], 20 * 60, "Day 1 split seconds")
        assertEqual(dayMap[day2Start], 30 * 60, "Day 2 split seconds")

        // 3. Test 24-hour distribution splitting across hour 23 and hour 0
        let buckets = AnalyticsEngine.hourlyDistribution(sessions: [crossSession], calendar: cal)
        assertEqual(buckets.count, 24, "24 hourly buckets")
        assertEqual(buckets[23].minutes, 20, "23:00 bucket minutes")
        assertEqual(buckets[0].minutes, 30, "00:00 bucket minutes")

        // 4. Test 84-day heatmap & JSON snapshot round-trip
        let grid = AnalyticsEngine.heatmapGrid(
            sessions: [crossSession],
            referenceDate: crossEnd,
            daysCount: 84,
            calendar: cal
        )
        assertEqual(grid.count, 84, "84-day heatmap grid")

        let task = TaskItem(title: "测试任务", category: "核心专注", priority: .high, estimatedPomodoros: 2)
        let snapshot = FlowDatabaseSnapshot(tasks: [task], timeBlocks: [], sessions: [crossSession])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let encoded = try! encoder.encode(snapshot)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try! decoder.decode(FlowDatabaseSnapshot.self, from: encoded)
        assertEqual(decoded.tasks.count, 1, "Decoded task count")
        assertEqual(decoded.sessions.count, 1, "Decoded session count")

        print("All Flow core data model, anti-drift timer, and analytics tests passed!")
    }
}
