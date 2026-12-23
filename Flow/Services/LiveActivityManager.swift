import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

@MainActor
public final class LiveActivityManager {
    public static let shared = LiveActivityManager()

    #if canImport(ActivityKit)
    private var currentActivity: Activity<FlowFocusAttributes>?
    #endif

    private init() {}

    public func syncLiveActivity(
        timer: ActiveTimerSnapshot,
        taskTitle: String,
        category: String,
        totalCycles: Int,
        enabled: Bool,
        now: Date = Date()
    ) {
        #if canImport(ActivityKit)
        guard enabled, ActivityAuthorizationInfo().areActivitiesEnabled else {
            endAllActivities()
            return
        }

        if timer.phase == .idle {
            endAllActivities()
            return
        }

        let isPaused = (timer.phase == .paused)
        let isBreak = timer.phase.isBreak || (timer.phase == .paused && timer.phaseBeforePause?.isBreak == true)
        let countsDown = (timer.mode == .pomodoro || isBreak)
        let start = timer.currentRunStartedAt ?? timer.sessionStartedAt ?? now
        let end: Date
        if isPaused {
            let rem = timer.remainingSeconds(at: now)
            end = now.addingTimeInterval(TimeInterval(max(1, rem)))
        } else if let target = timer.phaseTargetEndAt {
            end = max(now.addingTimeInterval(1), target)
        } else {
            end = start.addingTimeInterval(3600)
        }

        let state = FlowFocusAttributes.ContentState(
            phaseTitle: timer.phase.title,
            taskTitle: taskTitle,
            category: category,
            startDate: start,
            endDate: end,
            countsDown: countsDown,
            isPaused: isPaused,
            isBreakPhase: isBreak,
            pausedRemainingSeconds: timer.remainingSeconds(at: now),
            cycleIndex: (timer.completedFocusCycles % max(2, totalCycles)) + 1,
            totalCycles: max(2, totalCycles)
        )

        let content = ActivityContent(state: state, staleDate: end.addingTimeInterval(300))

        if let existing = currentActivity ?? Activity<FlowFocusAttributes>.activities.first {
            currentActivity = existing
            Task {
                await existing.update(content)
            }
        } else {
            let attrs = FlowFocusAttributes(modeLabel: timer.mode.label)
            do {
                currentActivity = try Activity.request(
                    attributes: attrs,
                    content: content,
                    pushType: nil
                )
            } catch {
                currentActivity = nil
            }
        }
        #endif
    }

    public func endAllActivities() {
        #if canImport(ActivityKit)
        let activeList = Activity<FlowFocusAttributes>.activities
        currentActivity = nil
        for activity in activeList {
            Task {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }

    public func publishWidgetSummary(
        todayFocusMinutes: Int,
        dailyGoalMinutes: Int,
        pendingTasksCount: Int,
        completedTasksToday: Int,
        topTaskId: UUID?,
        topTaskTitle: String,
        nextTaskTitle: String?,
        isFocusing: Bool,
        activePhaseTitle: String,
        primaryMilestone: CountdownMilestone?,
        todayCulturalSubtitle: String? = nil,
        todayStatutoryBadge: String? = nil,
        streakDays: Int = 0,
        activeDaysInWindow: Int = 0,
        recentHeatmapLevels: [Int] = []
    ) {
        var milestoneDateText: String?
        if let ms = primaryMilestone {
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy.MM.dd"
            milestoneDateText = fmt.string(from: ms.targetDate)
        }

        let snapshot = FlowWidgetSummarySnapshot(
            todayFocusMinutes: todayFocusMinutes,
            dailyGoalMinutes: dailyGoalMinutes,
            pendingTasksCount: pendingTasksCount,
            completedTasksToday: completedTasksToday,
            topTaskId: topTaskId,
            topTaskTitle: topTaskTitle,
            nextTaskTitle: nextTaskTitle,
            isFocusing: isFocusing,
            activePhaseTitle: activePhaseTitle,
            milestoneTitle: primaryMilestone?.title,
            milestoneDaysRemaining: primaryMilestone?.daysRemaining(),
            milestoneTargetDateText: milestoneDateText,
            todayCulturalSubtitle: todayCulturalSubtitle,
            todayStatutoryBadge: todayStatutoryBadge,
            streakDays: streakDays,
            activeDaysInWindow: activeDaysInWindow,
            recentHeatmapLevels: recentHeatmapLevels,
            updatedAt: Date()
        )
        snapshot.save()
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
    }
}
