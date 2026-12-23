import Foundation

public enum BadgeCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case milestone = "时长里程碑"
    case streak = "自律连击"
    case moment = "极客时刻"
    case mastery = "规划掌控"

    public var id: String { rawValue }

    public var subtitle: String {
        switch self {
        case .milestone: return "见证从第一次专注、百轮番茄到百小时沉淀的长期主义"
        case .streak: return "保持稳定日更节律与日常微习惯，让深度工作成为本能"
        case .moment: return "记录清晨破晓、深夜静思、长时深潜与满分心流时刻"
        case .mastery: return "待办日清、零逾期顺延、时间块排期与每日目标超额达成"
        }
    }
}

public enum AchievementBadgeID: String, Codable, CaseIterable, Identifiable, Sendable {
    // 1. Milestone (4)
    case firstSpark
    case tenHourDeepDive
    case hundredPomodoros
    case hundredHourMastery
    // 2. Streak (4)
    case threeDayRhythm
    case sevenDayStreak
    case habitEvergreen
    case twentyOneDayHabit
    // 3. Moment (4)
    case earlyBird
    case nightOwl
    case deepImmersionMaster
    case peakFlow
    // 4. Mastery (4)
    case inboxZero
    case timeblockArchitect
    case rolloverZeroClear
    case goalCrusher

    public var id: String { rawValue }

    public var category: BadgeCategory {
        switch self {
        case .firstSpark, .tenHourDeepDive, .hundredPomodoros, .hundredHourMastery:
            return .milestone
        case .threeDayRhythm, .sevenDayStreak, .habitEvergreen, .twentyOneDayHabit:
            return .streak
        case .earlyBird, .nightOwl, .deepImmersionMaster, .peakFlow:
            return .moment
        case .inboxZero, .timeblockArchitect, .rolloverZeroClear, .goalCrusher:
            return .mastery
        }
    }

    public var title: String {
        switch self {
        case .firstSpark: return "破冰心流"
        case .tenHourDeepDive: return "十时深潜"
        case .hundredPomodoros: return "百番达成"
        case .hundredHourMastery: return "百炼成钢"
        case .threeDayRhythm: return "三日成习"
        case .sevenDayStreak: return "七日心流周"
        case .habitEvergreen: return "习惯长青"
        case .twentyOneDayHabit: return "廿一破壁"
        case .earlyBird: return "晨曦破晓"
        case .nightOwl: return "夜航静思"
        case .deepImmersionMaster: return "深潜定力"
        case .peakFlow: return "满分心流"
        case .inboxZero: return "日清月结"
        case .timeblockArchitect: return "知行合一"
        case .rolloverZeroClear: return "日清无拖"
        case .goalCrusher: return "超额达成"
        }
    }

    public var requirementDescription: String {
        switch self {
        case .firstSpark: return "完成第 1 次有效专注会话"
        case .tenHourDeepDive: return "累计有效专注达到 10 小时（600 分钟）"
        case .hundredPomodoros: return "累计完成 100 轮有效专注会话"
        case .hundredHourMastery: return "累计有效专注达到 100 小时（6000 分钟）"
        case .threeDayRhythm: return "连续专注打卡达到 3 天"
        case .sevenDayStreak: return "连续专注打卡达到 7 天"
        case .habitEvergreen: return "任意日常微习惯累计打卡达到 14 天"
        case .twentyOneDayHabit: return "连续专注打卡达到 21 天"
        case .earlyBird: return "清晨 05:00–08:30 完成 3 次专注"
        case .nightOwl: return "夜间 22:00–01:00 完成 3 次专注"
        case .deepImmersionMaster: return "单次连续专注满 50 分钟达到 5 次"
        case .peakFlow: return "累计获得 10 次 5 星专注复盘自评"
        case .inboxZero: return "累计勾选完成 30 项待办事项"
        case .timeblockArchitect: return "基于日历时间块启动并完成 10 次专注"
        case .rolloverZeroClear: return "累计完成 10 项高优待办且当前零逾期事项"
        case .goalCrusher: return "累计 5 天达到或超过每日专注目标"
        }
    }

    public var symbolName: String {
        switch self {
        case .firstSpark: return "sparkles"
        case .tenHourDeepDive: return "hourglass"
        case .hundredPomodoros: return "100.circle.fill"
        case .hundredHourMastery: return "crown.fill"
        case .threeDayRhythm: return "flame"
        case .sevenDayStreak: return "flame.circle.fill"
        case .habitEvergreen: return "leaf.circle.fill"
        case .twentyOneDayHabit: return "seal.fill"
        case .earlyBird: return "sunrise.fill"
        case .nightOwl: return "moon.stars.fill"
        case .deepImmersionMaster: return "scope"
        case .peakFlow: return "star.circle.fill"
        case .inboxZero: return "checkmark.seal.fill"
        case .timeblockArchitect: return "calendar.badge.checkmark"
        case .rolloverZeroClear: return "sparkles.rectangle.stack.fill"
        case .goalCrusher: return "target"
        }
    }

    public var targetValue: Int {
        switch self {
        case .firstSpark: return 1
        case .tenHourDeepDive: return 600
        case .hundredPomodoros: return 100
        case .hundredHourMastery: return 6000
        case .threeDayRhythm: return 3
        case .sevenDayStreak: return 7
        case .habitEvergreen: return 14
        case .twentyOneDayHabit: return 21
        case .earlyBird: return 3
        case .nightOwl: return 3
        case .deepImmersionMaster: return 5
        case .peakFlow: return 10
        case .inboxZero: return 30
        case .timeblockArchitect: return 10
        case .rolloverZeroClear: return 10
        case .goalCrusher: return 5
        }
    }

    public var unitLabel: String {
        switch self {
        case .tenHourDeepDive, .hundredHourMastery: return "分钟"
        case .threeDayRhythm, .sevenDayStreak, .habitEvergreen, .twentyOneDayHabit, .goalCrusher: return "天"
        case .inboxZero, .rolloverZeroClear: return "项"
        case .firstSpark, .hundredPomodoros, .earlyBird, .nightOwl, .deepImmersionMaster, .peakFlow, .timeblockArchitect: return "次"
        }
    }
}

public struct BadgeProgressStatus: Identifiable, Equatable, Sendable {
    public let badge: AchievementBadgeID
    public let currentValue: Int
    public let targetValue: Int
    public let isUnlocked: Bool
    public let unlockedAt: Date?

    public var id: String { badge.rawValue }

    public var clampedCurrent: Int {
        min(targetValue, max(0, currentValue))
    }

    public var progressFraction: Double {
        guard targetValue > 0 else { return 0 }
        return min(1.0, max(0.0, Double(currentValue) / Double(targetValue)))
    }

    public var progressText: String {
        "\(min(targetValue, currentValue)) / \(targetValue) \(badge.unitLabel)"
    }
}

public struct StreakFreezeSnapshot: Equatable, Sendable {
    public let currentStreakDays: Int
    public let bestStreakDays: Int
    public let availableShields: Int
    public let maxReserveShields: Int
    public let goalMetDaysTotal: Int
    public let daysUntilNextShield: Int
    public let protectedGapDaysInCurrentStreak: Int

    public static let empty = StreakFreezeSnapshot(
        currentStreakDays: 0,
        bestStreakDays: 0,
        availableShields: 0,
        maxReserveShields: 2,
        goalMetDaysTotal: 0,
        daysUntilNextShield: 7,
        protectedGapDaysInCurrentStreak: 0
    )
}

public struct AchievementEvaluationResult: Equatable, Sendable {
    public let statuses: [BadgeProgressStatus]
    public let newlyUnlockedIds: [AchievementBadgeID]
    public let updatedUnlockTimestamps: [String: Date]
    public let streakSnapshot: StreakFreezeSnapshot
    public let focusRankTitle: String
    public let totalValidMinutes: Int
}

public enum AchievementBadgeService {
    /// Computes focus level rank title based on cumulative valid focus minutes and unlocked badge count.
    public static func focusRankTitle(totalMinutes: Int, unlockedCount: Int) -> String {
        if totalMinutes >= 6000 || unlockedCount >= 13 {
            return "Lv.5 宗师专注者"
        } else if totalMinutes >= 1800 || unlockedCount >= 9 {
            return "Lv.4 心流筑造师"
        } else if totalMinutes >= 600 || unlockedCount >= 5 {
            return "Lv.3 深度潜行者"
        } else if totalMinutes >= 60 || unlockedCount >= 1 {
            return "Lv.2 节律行者"
        } else {
            return "Lv.1 初心起航"
        }
    }

    /// Evaluates continuous streaks with optional Streak Freeze shields (1 shield earned per 7 goal-met days, max 2 stored).
    public static func evaluateStreakWithFreeze(
        daySeconds: [Date: Int],
        dailyGoalMinutes: Int,
        freezeEnabled: Bool,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> StreakFreezeSnapshot {
        let safeGoalSec = max(15, dailyGoalMinutes) * 60
        var activeSet = Set<Date>()
        var goalMetCount = 0

        for (rawDay, sec) in daySeconds {
            let day = calendar.startOfDay(for: rawDay)
            if sec >= 60 {
                activeSet.insert(day)
            }
            if sec >= safeGoalSec {
                goalMetCount += 1
            }
        }

        let untilNext = 7 - (goalMetCount % 7)
        let rawStreaks = AnalyticsEngine.focusStreaks(from: daySeconds, referenceDate: referenceDate, calendar: calendar)
        let earnedTotal = (goalMetCount / 7) + (rawStreaks.best >= 3 ? 1 : 0)
        let initialReserve = min(2, earnedTotal)

        guard !activeSet.isEmpty else {
            return StreakFreezeSnapshot(
                currentStreakDays: 0,
                bestStreakDays: 0,
                availableShields: freezeEnabled ? initialReserve : 0,
                maxReserveShields: 2,
                goalMetDaysTotal: goalMetCount,
                daysUntilNextShield: untilNext,
                protectedGapDaysInCurrentStreak: 0
            )
        }

        guard freezeEnabled, initialReserve > 0 else {
            return StreakFreezeSnapshot(
                currentStreakDays: rawStreaks.current,
                bestStreakDays: rawStreaks.best,
                availableShields: freezeEnabled ? initialReserve : 0,
                maxReserveShields: 2,
                goalMetDaysTotal: goalMetCount,
                daysUntilNextShield: untilNext,
                protectedGapDaysInCurrentStreak: 0
            )
        }

        let today = calendar.startOfDay(for: referenceDate)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today

        var remainingShields = initialReserve
        var protectedGaps = 0
        var currentStreak = 0

        var cursor: Date?
        if activeSet.contains(today) {
            cursor = today
        } else if activeSet.contains(yesterday) {
            cursor = yesterday
        } else if remainingShields > 0,
                  let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: today),
                  activeSet.contains(twoDaysAgo) {
            remainingShields -= 1
            protectedGaps += 1
            cursor = twoDaysAgo
        }

        while let day = cursor {
            if activeSet.contains(day) {
                currentStreak += 1
                cursor = calendar.date(byAdding: .day, value: -1, to: day)
            } else if remainingShields > 0,
                      let prevDay = calendar.date(byAdding: .day, value: -1, to: day),
                      activeSet.contains(prevDay) {
                remainingShields -= 1
                protectedGaps += 1
                cursor = prevDay
            } else {
                break
            }
        }

        let sortedDays = activeSet.sorted()
        var bestWithFreeze = max(rawStreaks.best, currentStreak)
        for startIdx in sortedDays.indices {
            var shields = initialReserve
            var spanActiveCount = 1
            for nextIdx in (startIdx + 1)..<sortedDays.count {
                let diff = calendar.dateComponents([.day], from: sortedDays[nextIdx - 1], to: sortedDays[nextIdx]).day ?? 0
                if diff == 1 {
                    spanActiveCount += 1
                } else if diff == 2 && shields > 0 {
                    shields -= 1
                    spanActiveCount += 1
                } else {
                    break
                }
            }
            if spanActiveCount > bestWithFreeze {
                bestWithFreeze = spanActiveCount
            }
        }

        return StreakFreezeSnapshot(
            currentStreakDays: currentStreak,
            bestStreakDays: bestWithFreeze,
            availableShields: remainingShields,
            maxReserveShields: 2,
            goalMetDaysTotal: goalMetCount,
            daysUntilNextShield: untilNext,
            protectedGapDaysInCurrentStreak: protectedGaps
        )
    }

    /// Evaluates all 16 Flow badges in a single O(N) linear pass over valid sessions, tasks, and micro-habits.
    public static func evaluateAll(
        tasks: [TaskItem],
        validSessions: [FocusSession],
        microHabits: [MicroHabitItem] = [],
        daySeconds: [Date: Int],
        dailyGoalMinutes: Int,
        streakFreezeEnabled: Bool,
        existingUnlockTimestamps: [String: Date],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> AchievementEvaluationResult {
        let streakSnap = evaluateStreakWithFreeze(
            daySeconds: daySeconds,
            dailyGoalMinutes: dailyGoalMinutes,
            freezeEnabled: streakFreezeEnabled,
            referenceDate: referenceDate,
            calendar: calendar
        )

        var totalSeconds = 0
        var earlyBirdCount = 0
        var nightOwlCount = 0
        var deepFiftyMinSessionCount = 0
        var fiveStarCount = 0
        var timeblockLinkedSessionCount = 0

        for session in validSessions {
            totalSeconds += session.durationSeconds
            let comps = calendar.dateComponents([.hour, .minute], from: session.startedAt)
            let hr = comps.hour ?? 12
            let min = comps.minute ?? 0
            let minsOfDay = hr * 60 + min

            if minsOfDay >= 300 && minsOfDay <= 510 {
                earlyBirdCount += 1
            }
            if minsOfDay >= 1320 || minsOfDay <= 60 {
                nightOwlCount += 1
            }
            if session.durationSeconds >= 50 * 60 {
                deepFiftyMinSessionCount += 1
            }
            if session.focusRating == 5 {
                fiveStarCount += 1
            }
            if session.timeBlockId != nil {
                timeblockLinkedSessionCount += 1
            }
        }

        let totalMinutes = Int(round(Double(totalSeconds) / 60.0))
        var completedTasksCount = 0
        var completedHighPriorityCount = 0
        var hasActiveOverdueTask = false

        for task in tasks {
            if task.isCompleted {
                completedTasksCount += 1
                if task.priority == .high {
                    completedHighPriorityCount += 1
                }
            } else if task.isOverdue(reference: referenceDate, calendar: calendar) {
                hasActiveOverdueTask = true
            }
        }

        let maxHabitDays = microHabits.map { $0.totalCompletedDaysCount() }.max() ?? 0
        let maxStreakEver = max(streakSnap.currentStreakDays, streakSnap.bestStreakDays)

        var updatedTimestamps = existingUnlockTimestamps
        var newlyUnlocked: [AchievementBadgeID] = []
        var statuses: [BadgeProgressStatus] = []
        statuses.reserveCapacity(AchievementBadgeID.allCases.count)

        for badge in AchievementBadgeID.allCases {
            let currentVal: Int
            switch badge {
            case .firstSpark, .hundredPomodoros:
                currentVal = validSessions.count
            case .tenHourDeepDive, .hundredHourMastery:
                currentVal = totalMinutes
            case .threeDayRhythm, .sevenDayStreak, .twentyOneDayHabit:
                currentVal = maxStreakEver
            case .habitEvergreen:
                currentVal = maxHabitDays
            case .earlyBird:
                currentVal = earlyBirdCount
            case .nightOwl:
                currentVal = nightOwlCount
            case .deepImmersionMaster:
                currentVal = deepFiftyMinSessionCount
            case .peakFlow:
                currentVal = fiveStarCount
            case .inboxZero:
                currentVal = completedTasksCount
            case .timeblockArchitect:
                currentVal = timeblockLinkedSessionCount
            case .rolloverZeroClear:
                currentVal = hasActiveOverdueTask
                    ? min(badge.targetValue - 1, completedHighPriorityCount)
                    : completedHighPriorityCount
            case .goalCrusher:
                currentVal = streakSnap.goalMetDaysTotal
            }

            let target = badge.targetValue
            let previouslyUnlockedAt = updatedTimestamps[badge.rawValue]
            let unlockedNow = (previouslyUnlockedAt != nil) || (currentVal >= target)
            let effectiveDate: Date?

            if let prev = previouslyUnlockedAt {
                effectiveDate = prev
            } else if unlockedNow {
                effectiveDate = referenceDate
                updatedTimestamps[badge.rawValue] = referenceDate
                newlyUnlocked.append(badge)
            } else {
                effectiveDate = nil
            }

            statuses.append(
                BadgeProgressStatus(
                    badge: badge,
                    currentValue: unlockedNow ? max(currentVal, target) : currentVal,
                    targetValue: target,
                    isUnlocked: unlockedNow,
                    unlockedAt: effectiveDate
                )
            )
        }

        let unlockedCount = statuses.filter { $0.isUnlocked }.count
        let rankTitle = focusRankTitle(totalMinutes: totalMinutes, unlockedCount: unlockedCount)

        return AchievementEvaluationResult(
            statuses: statuses,
            newlyUnlockedIds: newlyUnlocked,
            updatedUnlockTimestamps: updatedTimestamps,
            streakSnapshot: streakSnap,
            focusRankTitle: rankTitle,
            totalValidMinutes: totalMinutes
        )
    }
}
