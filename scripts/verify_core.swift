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
            status: .completed,
            focusRating: 5,
            reflectionNote: "高效率完成核心章节梳理"
        )

        let dayMap = AnalyticsEngine.dailySecondsMap(sessions: [crossSession], calendar: cal)
        let day1Start = cal.startOfDay(for: crossStart)
        let day2Start = cal.date(byAdding: .day, value: 1, to: day1Start)!
        assertEqual(dayMap[day1Start], 20 * 60, "Day 1 split seconds")
        assertEqual(dayMap[day2Start], 30 * 60, "Day 2 split seconds")

        let buckets = AnalyticsEngine.hourlyDistribution(sessions: [crossSession], calendar: cal)
        assertEqual(buckets[23].minutes, 20, "23:00 bucket minutes")
        assertEqual(buckets[0].minutes, 30, "00:00 bucket minutes")

        // 3. Streak & Unified Memoized Analytics Snapshot
        let streaks = AnalyticsEngine.focusStreaks(from: dayMap, referenceDate: day2Start, calendar: cal)
        assertEqual(streaks.current, 2, "2-day consecutive streak across midnight")
        assertEqual(streaks.best, 2, "Best streak 2 days")

        let dashboard = AnalyticsEngine.buildDashboardSnapshot(
            tasks: [],
            allSessions: [crossSession],
            range: .week,
            minimumValidMinutes: 2,
            focusMinutesPerPomodoro: 25,
            referenceDate: day2Start,
            calendar: cal
        )
        assertEqual(dashboard.totalMinutesInRange, 50, "Dashboard total minutes")
        assertEqual(dashboard.averageRatingText, "5.0 / 5", "Dashboard average star rating")

        // 4. Natural Language Task Parser (Chinese relative time + tags + urgency + pomodoros + recurrence)
        let refMorning = cal.date(from: DateComponents(calendar: cal, timeZone: cal.timeZone, year: 2026, month: 12, day: 23, hour: 9, minute: 0))!
        let parsed = NaturalLanguageTaskParser.parse(
            "明天下午3点半 城市总体规划快题演练 #方案设计 !紧急 3番茄 @每周",
            focusMinutesPerPomodoro: 25,
            referenceDate: refMorning,
            calendar: cal
        )
        assertEqual(parsed.cleanTitle, "城市总体规划快题演练", "NLP clean title")
        assertEqual(parsed.category, "方案设计", "NLP #category")
        assertEqual(parsed.priority, .high, "NLP high priority")
        assertTrue(parsed.isUrgent, "NLP urgent flag")
        assertEqual(parsed.estimatedPomodoros, 3, "NLP 3 pomodoros")
        assertEqual(parsed.recurrence, .weekly, "NLP weekly recurrence")
        assertTrue(parsed.hasExplicitTime, "NLP explicit time flag")
        assertEqual(cal.component(.day, from: parsed.detectedDate!), 24, "NLP tomorrow day 24")
        assertEqual(cal.component(.hour, from: parsed.detectedDate!), 15, "NLP 15:30 hour")
        assertEqual(cal.component(.minute, from: parsed.detectedDate!), 30, "NLP 15:30 minute")

        // 5. Recurrence weekday rollover (Friday -> Monday) & Eisenhower Quadrant
        let friday = cal.date(from: DateComponents(calendar: cal, timeZone: cal.timeZone, year: 2026, month: 12, day: 25, hour: 10, minute: 0))! // Friday
        let nextWeekday = TaskRecurrenceRule.weekdays.nextOccurrenceDate(after: friday, calendar: cal)!
        assertEqual(cal.component(.day, from: nextWeekday), 28, "Friday weekday recurrence rolls to Monday 28th")

        let q1Task = TaskItem(title: "核心攻坚", priority: .high, isUrgent: true)
        assertEqual(q1Task.quadrant(reference: refMorning, calendar: cal), .importantUrgent, "Eisenhower Q1")

        // 6. Smart Conflict-Free Auto-Timeblocking around System Calendar Events
        let sysBusy = SystemCalendarEventSummary(
            id: "ev-1",
            title: "导师组会",
            calendarTitle: "工作",
            startAt: cal.date(bySettingHour: 10, minute: 0, second: 0, of: refMorning)!,
            endAt: cal.date(bySettingHour: 11, minute: 30, second: 0, of: refMorning)!,
            isAllDay: false
        )
        let pendingTask = TaskItem(title: "精读文献", category: "专业精读", priority: .high, estimatedPomodoros: 2)
        let scheduled = SmartAutoScheduler.buildSmartSchedule(
            for: [pendingTask],
            on: refMorning,
            existingBlocks: [],
            systemEvents: [sysBusy],
            focusMinutesPerPomodoro: 25,
            preferredPeakHour: 10,
            referenceNow: refMorning,
            calendar: cal
        )
        assertEqual(scheduled.count, 1, "SmartAutoScheduler scheduled 1 conflict-free block")
        assertTrue(scheduled[0].startAt >= sysBusy.endAt, "Scheduled block avoids 10:00-11:30 system meeting")

        // 7. RFC 5545 .ics and .csv exporters (including v0.3 reflection & rating)
        let block = TimeBlock(title: "快题方案演练", category: "方案设计", startAt: crossStart, endAt: crossEnd)
        let ics = FlowExportFormatter.generateICS(blocks: [block], sessions: [crossSession])
        assertTrue(ics.contains("BEGIN:VCALENDAR"), "ICS header")
        assertTrue(ics.contains("DESCRIPTION:高效率完成核心章节梳理"), "ICS session reflection description")

        let csv = FlowExportFormatter.generateCSV(sessions: [crossSession])
        assertTrue(csv.contains("深夜精读,专业精读,pomodoro,completed"), "CSV session row")
        assertTrue(csv.contains(",5,高效率完成核心章节梳理"), "CSV rating & reflection")

        // 8. Semantic version comparison & v1 -> v3 JSON backward-compatible migration
        assertTrue(UpdateCheckerService.isRemoteVersionNewer(remote: "0.4.0", current: "0.3.0"), "0.4.0 > 0.3.0")
        assertTrue(!UpdateCheckerService.isRemoteVersionNewer(remote: "0.3.0", current: "0.3.0"), "0.3.0 == 0.3.0")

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
        assertEqual(migrated.preferences.deskClockKeepAwake, true, "Default deskClockKeepAwake on v3 migration")
        assertEqual(migrated.milestones.count, 0, "Empty milestones default on v1 migration")

        print("All Flow v0.3 core models, NLP parser, smart scheduler, recurrence, streaks, and migration tests passed!")
    }
}
