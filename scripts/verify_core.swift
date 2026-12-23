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

        func makeNoon(_ y: Int, _ m: Int, _ d: Int) -> Date {
            cal.date(from: DateComponents(calendar: cal, timeZone: cal.timeZone, year: y, month: m, day: d, hour: 12, minute: 0))!
        }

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

        // 4. Natural Language Task Parser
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

        // 5. Standard Recurrence weekday rollover (Friday -> Monday) & Eisenhower Quadrant
        let friday = makeNoon(2026, 12, 25)
        let nextWeekday = TaskRecurrenceRule.weekdays.nextOccurrenceDate(after: friday, respectChineseStatutory: false, calendar: cal)!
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

        // 7. RFC 5545 .ics and .csv exporters
        let block = TimeBlock(title: "快题方案演练", category: "方案设计", startAt: crossStart, endAt: crossEnd)
        let ics = FlowExportFormatter.generateICS(blocks: [block], sessions: [crossSession])
        assertTrue(ics.contains("BEGIN:VCALENDAR"), "ICS header")
        assertTrue(ics.contains("DESCRIPTION:高效率完成核心章节梳理"), "ICS session reflection description")

        let csv = FlowExportFormatter.generateCSV(sessions: [crossSession])
        assertTrue(csv.contains("深夜精读,专业精读,pomodoro,completed"), "CSV session row")
        assertTrue(csv.contains(",5,高效率完成核心章节梳理"), "CSV rating & reflection")

        // 8. v0.4.0 Official State Council Statutory Holidays (2026 & 2027) & Statutory-Aware Weekday Recurrence
        assertEqual(CalendarAlmanacService.statutoryStatus(year: 2026, month: 2, day: 14), .makeupWork, "2026-02-14 Saturday makeup workday")
        assertEqual(CalendarAlmanacService.statutoryStatus(year: 2026, month: 2, day: 17), .rest, "2026-02-17 Spring Festival rest")
        assertEqual(CalendarAlmanacService.statutoryStatus(year: 2026, month: 10, day: 10), .makeupWork, "2026-10-10 National Day makeup workday")
        assertEqual(CalendarAlmanacService.statutoryStatus(year: 2027, month: 1, day: 31), .makeupWork, "2027-01-31 Sunday makeup workday")
        assertEqual(CalendarAlmanacService.statutoryStatus(year: 2027, month: 2, day: 5), .rest, "2027-02-05 Lunar New Year's Eve rest")

        let friBeforeSpring2026 = makeNoon(2026, 2, 13)
        let nextStatutoryWorkday = TaskRecurrenceRule.weekdays.nextOccurrenceDate(
            after: friBeforeSpring2026,
            respectChineseStatutory: true,
            calendar: cal
        )!
        assertEqual(cal.component(.month, from: nextStatutoryWorkday), 2, "Statutory rollover month Feb")
        assertEqual(cal.component(.day, from: nextStatutoryWorkday), 14, "Statutory rollover catches Saturday 2026-02-14 makeup workday")

        let wedBeforeNationalDay = makeNoon(2026, 9, 30)
        let afterNationalDayWorkday = TaskRecurrenceRule.weekdays.nextOccurrenceDate(
            after: wedBeforeNationalDay,
            respectChineseStatutory: true,
            calendar: cal
        )!
        assertEqual(cal.component(.month, from: afterNationalDayWorkday), 10, "Rolls across Oct 1-7 holiday into October")
        assertEqual(cal.component(.day, from: afterNationalDayWorkday), 8, "Lands on Thursday Oct 8 first workday after National Day")

        // 9. v0.4.0 Chinese & Western Holiday Switcher + Traditional Almanac Engine
        let spring2026 = CalendarAlmanacService.summary(for: makeNoon(2026, 2, 17), calendar: cal)
        assertTrue(spring2026.chineseHolidays.contains("春节"), "2026-02-17 is Chinese New Year")
        assertEqual(spring2026.almanac.lunarMonthDayText, "正月初一", "2026-02-17 lunar 正月初一")
        assertEqual(spring2026.almanac.yearGanzhiAndZodiac, "丙午马年", "2026 after Lichun is 丙午马年")
        assertTrue(!spring2026.almanac.auspiciousItems.isEmpty, "Almanac Yi items populated")
        assertTrue(!spring2026.almanac.inauspiciousItems.isEmpty, "Almanac Ji items populated")

        // 2026-04-05 is BOTH Qingming Festival and Western Easter Sunday!
        let apr5_2026 = CalendarAlmanacService.summary(for: makeNoon(2026, 4, 5), calendar: cal)
        assertEqual(apr5_2026.solarTerm, "清明", "2026-04-05 solar term Qingming")
        assertTrue(apr5_2026.chineseHolidays.contains("清明节"), "2026-04-05 Chinese Qingming")
        assertTrue(apr5_2026.westernHolidays.contains("复活节"), "2026-04-05 Western Easter")
        assertEqual(apr5_2026.cellSubtitle(mode: .chineseOnly, showAlmanacLunarFallback: true), "清明节", "Chinese-only mode shows 清明节")
        assertEqual(apr5_2026.cellSubtitle(mode: .westernOnly, showAlmanacLunarFallback: true), "复活节", "Western-only mode shows 复活节")
        assertEqual(apr5_2026.cellSubtitle(mode: .off, showAlmanacLunarFallback: false), nil, "Both holidays & almanac OFF yields nil subtitle")

        let thanksgiving2026 = CalendarAlmanacService.summary(for: makeNoon(2026, 11, 26), calendar: cal)
        assertTrue(thanksgiving2026.westernHolidays.contains("感恩节"), "2026-11-26 is 4th Thursday Thanksgiving")

        // 10. Semantic version comparison & v1 -> v4 JSON backward-compatible migration
        assertTrue(UpdateCheckerService.isRemoteVersionNewer(remote: "0.5.0", current: "0.4.0"), "0.5.0 > 0.4.0")
        assertTrue(!UpdateCheckerService.isRemoteVersionNewer(remote: "0.4.0", current: "0.4.0"), "0.4.0 == 0.4.0")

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
        assertEqual(migrated.preferences.holidayDisplayMode, .both, "Default holidayDisplayMode .both on v4 migration")
        assertEqual(migrated.preferences.showChineseStatutoryHolidays, true, "Default showChineseStatutoryHolidays true")
        assertEqual(migrated.preferences.showChineseAlmanac, true, "Default showChineseAlmanac true")

        print("All Flow v0.4 core models, Chinese/Western holidays, statutory schedule, offline almanac, NLP, scheduler & migration tests passed!")
    }
}
