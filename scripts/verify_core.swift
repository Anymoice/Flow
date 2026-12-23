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

        func makeDate(_ y: Int, _ m: Int, _ d: Int, _ hr: Int = 12, _ min: Int = 0) -> Date {
            cal.date(from: DateComponents(calendar: cal, timeZone: cal.timeZone, year: y, month: m, day: d, hour: hr, minute: min))!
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
        let crossStart = makeDate(2026, 12, 21, 23, 40)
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
        let refMorning = makeDate(2026, 12, 23, 9, 0)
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

        // 5. Standard Recurrence weekday rollover & Eisenhower Quadrant
        let friday = makeDate(2026, 12, 25)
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

        // 8. Official State Council Statutory Holidays (2026 & 2027) & Statutory-Aware Weekday Recurrence
        assertEqual(CalendarAlmanacService.statutoryStatus(year: 2026, month: 2, day: 14), .makeupWork, "2026-02-14 Saturday makeup workday")
        assertEqual(CalendarAlmanacService.statutoryStatus(year: 2026, month: 2, day: 17), .rest, "2026-02-17 Spring Festival rest")
        assertEqual(CalendarAlmanacService.statutoryStatus(year: 2027, month: 1, day: 31), .makeupWork, "2027-01-31 Sunday makeup workday")
        assertEqual(CalendarAlmanacService.statutoryStatus(year: 2027, month: 2, day: 5), .rest, "2027-02-05 Lunar New Year's Eve rest")

        let friBeforeSpring2026 = makeDate(2026, 2, 13)
        let nextStatutoryWorkday = TaskRecurrenceRule.weekdays.nextOccurrenceDate(
            after: friBeforeSpring2026,
            respectChineseStatutory: true,
            calendar: cal
        )!
        assertEqual(cal.component(.day, from: nextStatutoryWorkday), 14, "Statutory rollover catches Saturday 2026-02-14 makeup workday")

        // 9. Chinese & Western Holiday Switcher + Traditional Almanac Engine
        let spring2026 = CalendarAlmanacService.summary(for: makeDate(2026, 2, 17), calendar: cal)
        assertTrue(spring2026.chineseHolidays.contains("春节"), "2026-02-17 is Chinese New Year")
        assertEqual(spring2026.almanac.lunarMonthDayText, "正月初一", "2026-02-17 lunar 正月初一")
        assertEqual(spring2026.almanac.yearGanzhiAndZodiac, "丙午马年", "2026 after Lichun is 丙午马年")

        let apr5_2026 = CalendarAlmanacService.summary(for: makeDate(2026, 4, 5), calendar: cal)
        assertTrue(apr5_2026.chineseHolidays.contains("清明节"), "2026-04-05 Chinese Qingming")
        assertTrue(apr5_2026.westernHolidays.contains("复活节"), "2026-04-05 Western Easter")

        // 10. v0.5.0 Achievement Badge System (12 Badges across 4 Categories) & Streak Freeze Shield
        assertEqual(AchievementBadgeID.allCases.count, 12, "Exactly 12 Achievement Badges")
        for cat in BadgeCategory.allCases {
            let catCount = AchievementBadgeID.allCases.filter { $0.category == cat }.count
            assertEqual(catCount, 3, "3 badges in \(cat.rawValue)")
        }

        // Build 5 focus days with a 1-day gap on Dec 21: Dec 18, 19, 20 (3-day streak -> earns 1 starter shield), [gap Dec 21], Dec 22, 23
        var badgeSessions: [FocusSession] = []
        for (dayNum, hr) in [(18, 6), (19, 7), (20, 6), (22, 19), (23, 20)] {
            let s = makeDate(2026, 12, dayNum, hr, 15)
            badgeSessions.append(
                FocusSession(
                    timeBlockId: UUID(),
                    taskTitleSnapshot: "冲刺专注 \(dayNum)",
                    categorySnapshot: "核心专注",
                    startedAt: s,
                    endedAt: s.addingTimeInterval(150 * 60),
                    durationSeconds: 150 * 60,
                    status: .completed,
                    focusRating: 5
                )
            )
        }
        // Add 3 late-night 25-min sessions at 22:30 (staying within calendar day) to verify Night Owl badge
        for dayNum in [18, 19, 20] {
            let ns = makeDate(2026, 12, dayNum, 22, 30)
            badgeSessions.append(
                FocusSession(
                    taskTitleSnapshot: "夜航复盘 \(dayNum)",
                    categorySnapshot: "专业精读",
                    startedAt: ns,
                    endedAt: ns.addingTimeInterval(25 * 60),
                    durationSeconds: 25 * 60,
                    status: .completed,
                    focusRating: 5
                )
            )
        }

        let freezeDaySeconds = AnalyticsEngine.dailySecondsMap(sessions: badgeSessions, calendar: cal)
        let refDec23 = makeDate(2026, 12, 23, 23, 50)

        let rawNoFreeze = AchievementBadgeService.evaluateStreakWithFreeze(
            daySeconds: freezeDaySeconds,
            dailyGoalMinutes: 150,
            freezeEnabled: false,
            referenceDate: refDec23,
            calendar: cal
        )
        assertEqual(rawNoFreeze.currentStreakDays, 2, "Without Streak Freeze, gap on Dec 21 resets streak to 2 days")

        let protectedFreeze = AchievementBadgeService.evaluateStreakWithFreeze(
            daySeconds: freezeDaySeconds,
            dailyGoalMinutes: 150,
            freezeEnabled: true,
            referenceDate: refDec23,
            calendar: cal
        )
        assertEqual(protectedFreeze.currentStreakDays, 5, "With Streak Freeze, starter shield bridges Dec 21 gap -> 5 active streak days")
        assertEqual(protectedFreeze.protectedGapDaysInCurrentStreak, 1, "1 gap day protected by shield")

        let eval = AchievementBadgeService.evaluateAll(
            tasks: [TaskItem(title: "已完成任务", isCompleted: true)],
            validSessions: badgeSessions,
            daySeconds: freezeDaySeconds,
            dailyGoalMinutes: 150,
            streakFreezeEnabled: true,
            existingUnlockTimestamps: [:],
            referenceDate: refDec23,
            calendar: cal
        )
        assertEqual(eval.totalValidMinutes, 825, "5 * 150 + 3 * 25 = 825 total focus minutes")
        assertTrue(eval.newlyUnlockedIds.contains(.firstSpark), "Unlocked 破冰心流")
        assertTrue(eval.newlyUnlockedIds.contains(.tenHourDeepDive), "Unlocked 十时深潜 (825 >= 600)")
        assertTrue(eval.newlyUnlockedIds.contains(.threeDayRhythm), "Unlocked 三日成习")
        assertTrue(eval.newlyUnlockedIds.contains(.earlyBird), "Unlocked 晨曦破晓 (3 morning sessions)")
        assertTrue(eval.newlyUnlockedIds.contains(.nightOwl), "Unlocked 夜航静思 (3 night sessions)")
        assertTrue(eval.newlyUnlockedIds.contains(.goalCrusher), "Unlocked 超额达成 (5 days >= 150m)")
        assertEqual(eval.focusRankTitle, "Lv.3 深度潜行者", "825 mins & 6 badges -> Lv.3 深度潜行者")

        // 11. Focus Scene Presets, Semantic Version & v1 -> v5 Migration
        assertEqual(FocusScenePreset.deepStudy50.focusMinutes, 50, "Deep study preset 50m")
        assertEqual(FocusScenePreset.examSprint90.focusMinutes, 90, "Exam sprint preset 90m")
        assertTrue(UpdateCheckerService.isRemoteVersionNewer(remote: "0.6.0", current: "0.5.0"), "0.6.0 > 0.5.0")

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
        assertEqual(migrated.preferences.streakFreezeEnabled, true, "Default streakFreezeEnabled true on v5 migration")
        assertEqual(migrated.profile.unlockedBadgeTimestamps.count, 0, "Empty unlockedBadgeTimestamps on v1 migration")

        print("All Flow v0.5 core models, 12 achievement badges, streak freeze shield, cultural almanac, NLP, scheduler & v5 migration tests passed!")
    }
}
