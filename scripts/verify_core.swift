import Foundation

func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) {
    if actual != expected {
        fputs("ASSERTION FAILED [\(message)]: expected \(expected), got \(actual)\n", stderr)
        exit(1)
    }
}

func assertTrue(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("ASSERTION FAILED [\(message)]\n", stderr)
        exit(1)
    }
}

@main
struct VerifyCoreRunner {
    static func main() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!

        // 1. Anti-drift timestamp timer calculation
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

        // 2. Cross-midnight session splitting & 24h distribution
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

        let buckets = AnalyticsEngine.hourlyDistribution(sessions: [crossSession], calendar: cal)
        assertEqual(buckets[23].minutes, 20, "23:00 bucket minutes")
        assertEqual(buckets[0].minutes, 30, "00:00 bucket minutes")

        // 3. RFC 5545 .ics and .csv exporters
        let block = TimeBlock(title: "快题方案演练", category: "方案设计", startAt: crossStart, endAt: crossEnd)
        let ics = FlowExportFormatter.generateICS(blocks: [block], sessions: [crossSession])
        assertTrue(ics.contains("BEGIN:VCALENDAR"), "ICS header")
        assertTrue(ics.contains("SUMMARY:快题方案演练"), "ICS block summary")
        assertTrue(ics.contains("SUMMARY:[专注记录] 深夜精读"), "ICS session summary")

        let csv = FlowExportFormatter.generateCSV(sessions: [crossSession])
        assertTrue(csv.contains("深夜精读,专业精读,pomodoro,completed"), "CSV session row")

        // 4. Semantic version comparison for GitHub Update Checker
        assertTrue(UpdateCheckerService.isRemoteVersionNewer(remote: "0.3.0", current: "0.2.0"), "0.3.0 > 0.2.0")
        assertTrue(!UpdateCheckerService.isRemoteVersionNewer(remote: "0.2.0", current: "0.2.0"), "0.2.0 == 0.2.0")
        assertTrue(!UpdateCheckerService.isRemoteVersionNewer(remote: "0.1.0", current: "0.2.0"), "0.1.0 < 0.2.0")

        // 5. v1 JSON backward-compatible migration into v2 FlowDatabaseSnapshot
        let legacyV1JSON = """
        {
          "tasks": [],
          "timeBlocks": [],
          "sessions": [],
          "preferences": {
            "focusMinutes": 30,
            "shortBreakMinutes": 5,
            "longBreakMinutes": 15,
            "cyclesBeforeLongBreak": 4,
            "minimumValidMinutes": 2
          },
          "activeTimer": {
            "phase": "idle",
            "mode": "pomodoro",
            "accumulatedElapsedSeconds": 0,
            "plannedDurationSeconds": 1800,
            "completedFocusCycles": 0
          },
          "categories": ["核心专注"]
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let migrated = try! decoder.decode(FlowDatabaseSnapshot.self, from: legacyV1JSON)
        assertEqual(migrated.preferences.focusMinutes, 30, "Migrated focusMinutes")
        assertEqual(migrated.preferences.dailyGoalMinutes, 150, "Default dailyGoalMinutes on migration")
        assertEqual(migrated.profile.accountStatus, .localPass, "Default localPass profile on migration")

        print("All Flow v0.2 core models, exporters, version checker, and migration tests passed!")
    }
}
