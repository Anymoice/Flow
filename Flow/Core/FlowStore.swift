import Foundation
import SwiftUI
import Observation
import UserNotifications
import CoreSpotlight
#if canImport(UIKit)
import UIKit
#endif

public enum AppTab: Int, Hashable, CaseIterable, Identifiable, Sendable {
    case todo = 0
    case calendar = 1
    case timer = 2
    case analytics = 3
    case profile = 4

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .todo: return "待办"
        case .calendar: return "日历"
        case .timer: return "专注"
        case .analytics: return "统计"
        case .profile: return "我的"
        }
    }

    public var symbolName: String {
        switch self {
        case .todo: return "checklist"
        case .calendar: return "calendar.day.timeline.left"
        case .timer: return "timer"
        case .analytics: return "chart.bar.xaxis"
        case .profile: return "person.crop.circle"
        }
    }
}

public struct LocalBackupFileSummary: Identifiable, Equatable, Sendable {
    public let url: URL
    public let fileName: String
    public let createdAt: Date
    public let sizeBytes: Int

    public var id: String { url.path }

    public var formattedSize: String {
        if sizeBytes < 1024 {
            return "\(sizeBytes) B"
        }
        return String(format: "%.1f KB", Double(sizeBytes) / 1024.0)
    }
}

@MainActor
@Observable
public final class FlowStore {
    public var selectedTab: AppTab = .todo
    public var appearanceMode: AppearanceMode = .system {
        didSet {
            UserDefaults.standard.set(appearanceMode.rawValue, forKey: appearanceStorageKey)
        }
    }

    public var profile: UserProfile = UserProfile()
    public var tasks: [TaskItem] = []
    public var timeBlocks: [TimeBlock] = []
    public var sessions: [FocusSession] = []
    public var milestones: [CountdownMilestone] = []
    public var scratchpadEntries: [ScratchpadEntry] = []
    public var microHabits: [MicroHabitItem] = []
    public var taskTemplates: [TaskTemplateItem] = []
    public var systemCalendarEvents: [SystemCalendarEventSummary] = []
    public var preferences: TimerPreferences = TimerPreferences()
    public var activeTimer: ActiveTimerSnapshot = ActiveTimerSnapshot()
    public var categories: [String] = ["核心专注", "专业精读", "方案设计", "日常事务"]

    /// Monotonically increasing revision token for O(1) view & analytics memoization
    public private(set) var dataRevision: Int = 0
    /// O(1) precomputed summary values so list views never scan sessions during typing or scrolling
    public private(set) var cachedTodayFocusMinutes: Int = 0
    public private(set) var cachedTotalFocusMinutes: Int = 0
    public private(set) var cachedPeakStartHour: Int?
    public private(set) var cachedTodayMinutesByCategory: [String: Int] = [:]
    public private(set) var badgeStatuses: [BadgeProgressStatus] = []
    public private(set) var streakFreezeStatus: StreakFreezeSnapshot = .empty
    public private(set) var currentFocusRankTitle: String = "Lv.1 初心起航"
    private var cachedPomodorosByTask: [UUID: Int] = [:]
    private var cachedDaySecondsMap: [Date: Int] = [:]

    public var newlyUnlockedBadgeBanner: AchievementBadgeID?
    public var pendingReflectionSessionId: UUID?
    public var spotlightHighlightedTaskId: UUID?
    public var isDeskClockPresented: Bool = false

    @ObservationIgnored public let swiftDataRepo: SwiftDataRepository?
    @ObservationIgnored private var phaseDeadlineTask: Task<Void, Never>?
    @ObservationIgnored private var debouncedSaveTask: Task<Void, Never>?
    @ObservationIgnored private var badgeBannerDismissTask: Task<Void, Never>?
    @ObservationIgnored private var hasPendingUnsavedChanges: Bool = false
    @ObservationIgnored private var intentObserver: NSObjectProtocol?

    private let legacyStorageFileName = "flow_state_v1.json"
    private let v2MetaStorageFileName = "flow_state_v2_meta.json"
    private let v3MetaStorageFileName = "flow_state_v3_meta.json"
    private let v4MetaStorageFileName = "flow_state_v4_meta.json"
    private let v5MetaStorageFileName = "flow_state_v5_meta.json"
    private let v6MetaStorageFileName = "flow_state_v6_meta.json"
    private let appearanceStorageKey = "com.anymoice.flow.appearanceMode"
    private let notificationIdentifier = "com.anymoice.flow.timer.phaseEnd"
    private let strictPullBackNotificationId = "com.anymoice.flow.timer.strictPullBack"

    public init() {
        self.swiftDataRepo = SwiftDataRepository()
        if let rawMode = UserDefaults.standard.string(forKey: appearanceStorageKey),
           let mode = AppearanceMode(rawValue: rawMode) {
            self.appearanceMode = mode
        }

        loadFromSwiftDataOrMigrate()
        rebuildFastLookupCaches(notifyNewUnlocks: false)
        configureSystemIntegrations()
        reconcileTimerWithWallClock(at: Date())
        scheduleExactPhaseDeadlineWakeup()
        consumePendingShortcutAndWidgetActions()
        ensureDailyRollingBackupSnapshot()
    }

    public var preferredColorScheme: ColorScheme? {
        switch appearanceMode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    public var isUsingSwiftData: Bool {
        swiftDataRepo != nil
    }

    public var unlockedBadgesCount: Int {
        badgeStatuses.filter { $0.isUnlocked }.count
    }

    public var overdueIncompleteTasks: [TaskItem] {
        SmartAutoScheduler.overdueTasks(in: tasks)
    }

    public var primaryPinnedMilestone: CountdownMilestone? {
        let pinned = milestones.filter { $0.isPinned }
        let pool = pinned.isEmpty ? milestones : pinned
        return pool.sorted { $0.targetDate < $1.targetDate }.first
    }

    private var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    private var autoBackupsDirectory: URL {
        documentsDirectory.appendingPathComponent("AutoBackups", isDirectory: true)
    }

    private var legacyStorageURL: URL {
        documentsDirectory.appendingPathComponent(legacyStorageFileName)
    }

    private var v2MetaStorageURL: URL {
        documentsDirectory.appendingPathComponent(v2MetaStorageFileName)
    }

    private var v3MetaStorageURL: URL {
        documentsDirectory.appendingPathComponent(v3MetaStorageFileName)
    }

    private var v4MetaStorageURL: URL {
        documentsDirectory.appendingPathComponent(v4MetaStorageFileName)
    }

    private var v5MetaStorageURL: URL {
        documentsDirectory.appendingPathComponent(v5MetaStorageFileName)
    }

    private var v6MetaStorageURL: URL {
        documentsDirectory.appendingPathComponent(v6MetaStorageFileName)
    }

    // MARK: - Fast O(1) Derived Caches, Micro-Habit Auto Linkage & 16-Badge Evaluation

    private func rebuildFastLookupCaches(notifyNewUnlocks: Bool = true) {
        let cal = Calendar.current
        let now = Date()
        let todayStart = cal.startOfDay(for: now)
        let valid = AnalyticsEngine.validSessions(from: sessions, minimumValidMinutes: preferences.minimumValidMinutes)

        var secondsByTask: [UUID: Int] = [:]
        var todaySecondsByCategory: [String: Int] = [:]
        var todaySeconds = 0

        for session in valid {
            if let tid = session.taskId {
                secondsByTask[tid, default: 0] += session.durationSeconds
            }
            let effectiveEnd = session.startedAt.addingTimeInterval(TimeInterval(session.durationSeconds))
            if effectiveEnd > todayStart {
                let sliceStart = max(session.startedAt, todayStart)
                if effectiveEnd > sliceStart {
                    let delta = Int(round(effectiveEnd.timeIntervalSince(sliceStart)))
                    todaySeconds += delta
                    todaySecondsByCategory[session.categorySnapshot, default: 0] += delta
                }
            }
        }

        let unitSec = max(15 * 60, preferences.focusMinutes * 60)
        var pomoMap: [UUID: Int] = [:]
        for (tid, sec) in secondsByTask {
            pomoMap[tid] = Int(round(Double(sec) / Double(unitSec)))
        }

        var minsByCat: [String: Int] = [:]
        for (cat, sec) in todaySecondsByCategory {
            minsByCat[cat] = Int(round(Double(sec) / 60.0))
        }
        cachedTodayMinutesByCategory = minsByCat
        cachedPomodorosByTask = pomoMap
        cachedTodayFocusMinutes = Int(round(Double(todaySeconds) / 60.0))

        // Auto check-in any MicroHabit linked to a focus category once today's focus meets its target!
        for idx in microHabits.indices {
            if let linkedCat = microHabits[idx].linkedCategory, !linkedCat.isEmpty {
                let earnedMins = minsByCat[linkedCat, default: 0]
                if earnedMins >= microHabits[idx].targetFocusMinutes && !microHabits[idx].isCompleted(on: now, calendar: cal) {
                    microHabits[idx].setCompleted(true, on: now, calendar: cal)
                }
            }
        }

        let buckets = AnalyticsEngine.hourlyDistribution(sessions: valid, calendar: cal)
        cachedPeakStartHour = AnalyticsEngine.peakFocusStartHour(from: buckets)

        let daySeconds = AnalyticsEngine.dailySecondsMap(sessions: valid, calendar: cal)
        cachedDaySecondsMap = daySeconds

        let eval = AchievementBadgeService.evaluateAll(
            tasks: tasks,
            validSessions: valid,
            microHabits: microHabits,
            daySeconds: daySeconds,
            dailyGoalMinutes: preferences.dailyGoalMinutes,
            streakFreezeEnabled: preferences.streakFreezeEnabled,
            existingUnlockTimestamps: profile.unlockedBadgeTimestamps,
            referenceDate: now,
            calendar: cal
        )

        badgeStatuses = eval.statuses
        streakFreezeStatus = eval.streakSnapshot
        currentFocusRankTitle = eval.focusRankTitle
        cachedTotalFocusMinutes = eval.totalValidMinutes

        if eval.updatedUnlockTimestamps != profile.unlockedBadgeTimestamps {
            profile.unlockedBadgeTimestamps = eval.updatedUnlockTimestamps
            if profile.equippedBadgeId == nil, let latestUnlocked = eval.newlyUnlockedIds.last {
                profile.equippedBadgeId = latestUnlocked.rawValue
            }
            if notifyNewUnlocks, let newest = eval.newlyUnlockedIds.last {
                presentUnlockedBadgeBanner(newest)
            }
        }

        dataRevision &+= 1
    }

    private func presentUnlockedBadgeBanner(_ badge: AchievementBadgeID) {
        badgeBannerDismissTask?.cancel()
        withAnimation(.snappy(duration: 0.25)) {
            newlyUnlockedBadgeBanner = badge
        }
        triggerSuccessHaptic()
        badgeBannerDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_400_000_000)
            guard !Task.isCancelled, let self else { return }
            withAnimation(.snappy(duration: 0.22)) {
                if self.newlyUnlockedBadgeBanner == badge {
                    self.newlyUnlockedBadgeBanner = nil
                }
            }
        }
    }

    public func completedPomodorosCount(for taskId: UUID) -> Int {
        cachedPomodorosByTask[taskId, default: 0]
    }

    // MARK: - System Integrations & Widget / Control Center / Interactive Live Activity Bridge

    private func configureSystemIntegrations() {
        SystemIntegrationService.shared.registerInteractiveNotificationCategories()
        SystemIntegrationService.shared.onNotificationAction = { [weak self] actionId in
            Task { @MainActor in
                guard let self else { return }
                if actionId == SystemIntegrationService.actionOneMoreRound {
                    self.selectedTab = .timer
                    self.startTimerPhase()
                } else if actionId == SystemIntegrationService.actionStartBreak {
                    self.transitionToBreak(at: Date())
                }
            }
        }

        AmbientAudioService.shared.onRemoteTogglePauseResume = { [weak self] in
            guard let self else { return }
            if self.activeTimer.phase == .focusing || self.activeTimer.phase.isBreak {
                self.pauseTimer()
            } else if self.activeTimer.phase == .paused {
                self.resumeTimer()
            }
        }

        intentObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("FlowDidReceiveShortcutIntent"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.consumePendingShortcutAndWidgetActions()
            }
        }
    }

    public func consumePendingShortcutAndWidgetActions() {
        let defaults = UserDefaults.standard

        if let quickRaw = defaults.string(forKey: FlowPendingIntentBridge.pendingQuickTaskKey),
           !quickRaw.isEmpty {
            defaults.removeObject(forKey: FlowPendingIntentBridge.pendingQuickTaskKey)
            _ = addQuickParsedTask(quickRaw, fallbackCategory: nil, fallbackHighPriority: false)
            selectedTab = .todo
        }

        let focusMins = defaults.integer(forKey: FlowPendingIntentBridge.pendingFocusMinutesKey)
        if focusMins > 0 {
            defaults.removeObject(forKey: FlowPendingIntentBridge.pendingFocusMinutesKey)
            preferences.focusMinutes = focusMins
            selectedTab = .timer
            if activeTimer.phase == .idle {
                startTimerPhase()
            }
        }

        let completedFromWidget = FlowWidgetActionBridge.consumeCompletedTaskIds()
        if !completedFromWidget.isEmpty {
            for id in completedFromWidget {
                if let idx = tasks.firstIndex(where: { $0.id == id }), !tasks[idx].isCompleted {
                    toggleTaskCompletion(id)
                }
            }
        }

        if let liveCmd = FlowWidgetActionBridge.consumeLiveActivityCommand() {
            switch liveCmd {
            case .togglePauseResume:
                if activeTimer.phase == .focusing || activeTimer.phase.isBreak {
                    pauseTimer()
                } else if activeTimer.phase == .paused {
                    resumeTimer()
                }
            case .completeCurrentPhase:
                if activeTimer.phase.isBreak || (activeTimer.phase == .paused && activeTimer.phaseBeforePause?.isBreak == true) {
                    skipBreak()
                } else if activeTimer.phase == .focusing || activeTimer.phase == .paused {
                    finishOrStopActiveTimer(markCompleted: true)
                }
            }
        }

        if FlowWidgetActionBridge.consumeFocusToggleRequest() {
            selectedTab = .timer
            switch activeTimer.phase {
            case .idle:
                if activeTimer.selectedTaskId == nil {
                    activeTimer.selectedTaskId = tasks.first(where: { !$0.isCompleted })?.id
                }
                startTimerPhase()
            case .focusing, .shortBreak, .longBreak:
                pauseTimer()
            case .paused:
                resumeTimer()
            }
        }
    }

    public func handleSpotlightContinuation(_ userActivity: NSUserActivity) {
        if let idStr = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
           let taskId = SystemIntegrationService.parseTaskUUID(fromSpotlightIdentifier: idStr) {
            selectedTab = .todo
            spotlightHighlightedTaskId = taskId
        }
    }

    public func handleSceneBecameActive() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [strictPullBackNotificationId])
        reconcileTimerWithWallClock(at: Date())
        scheduleExactPhaseDeadlineWakeup()
        consumePendingShortcutAndWidgetActions()
        rebuildFastLookupCaches(notifyNewUnlocks: false)
        if preferences.overlaySystemCalendar {
            refreshSystemCalendarEvents(for: Date())
        }
    }

    public func handleSceneEnteredBackground() {
        if preferences.strictImmersionEnabled && activeTimer.phase == .focusing {
            scheduleStrictImmersionPullBackReminder()
        }
        flushPersistenceImmediately()
    }

    private func scheduleStrictImmersionPullBackReminder() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [strictPullBackNotificationId])
        let content = UNMutableNotificationContent()
        content.title = "严格深潜进行中 · \(currentBoundTaskTitle)"
        content.body = "切回 Flow 继续保持心流，或点击锁屏实时活动直接管理专注。"
        content.sound = nil
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3.0, repeats: false)
        let req = UNNotificationRequest(identifier: strictPullBackNotificationId, content: content, trigger: trigger)
        center.add(req)
    }

    /// Zero-1Hz-polling timer wakeup: sleeps until the exact target timestamp only while a countdown is active.
    private func scheduleExactPhaseDeadlineWakeup() {
        phaseDeadlineTask?.cancel()
        phaseDeadlineTask = nil

        guard activeTimer.phase == .focusing || activeTimer.phase.isBreak,
              let target = activeTimer.phaseTargetEndAt else {
            return
        }

        let delaySeconds = max(0.05, target.timeIntervalSinceNow + 0.05)
        phaseDeadlineTask = Task { @MainActor [weak self] in
            let nanos = UInt64(min(delaySeconds, 86_400) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanos)
            guard !Task.isCancelled, let self else { return }
            self.reconcileTimerWithWallClock(at: Date())
            self.scheduleExactPhaseDeadlineWakeup()
        }
    }

    // MARK: - Non-Blocking Debounced Persistence & SwiftData Migration (v6 -> v5 -> v4 -> v3 -> v2 -> v1)

    private func loadFromSwiftDataOrMigrate() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var loadedSnapshot: FlowDatabaseSnapshot?
        let candidates = [
            v6MetaStorageURL,
            v5MetaStorageURL,
            v4MetaStorageURL,
            v3MetaStorageURL,
            v2MetaStorageURL,
            legacyStorageURL
        ]
        for candidateURL in candidates {
            if FileManager.default.fileExists(atPath: candidateURL.path),
               let data = try? Data(contentsOf: candidateURL),
               let snap = try? decoder.decode(FlowDatabaseSnapshot.self, from: data) {
                loadedSnapshot = snap
                break
            }
        }

        if let snap = loadedSnapshot {
            self.profile = snap.profile
            self.preferences = snap.preferences
            self.activeTimer = snap.activeTimer
            self.milestones = snap.milestones
            self.scratchpadEntries = snap.scratchpadEntries
            self.microHabits = snap.microHabits
            self.taskTemplates = snap.taskTemplates
            self.categories = snap.categories.isEmpty
                ? ["核心专注", "专业精读", "方案设计", "日常事务"]
                : snap.categories

            // One-time v6 starter habits & templates seed when upgrading from v1..v5
            if snap.schemaVersion < 6 {
                if self.microHabits.isEmpty {
                    seedDefaultMicroHabits()
                }
                if self.taskTemplates.isEmpty {
                    seedDefaultTaskTemplates()
                }
            }
        }

        if let repo = swiftDataRepo, repo.hasAnyRecords {
            let records = repo.loadAll()
            self.tasks = records.tasks
            self.timeBlocks = records.blocks
            self.sessions = records.sessions
            if self.milestones.isEmpty {
                seedDefaultMilestone()
            }
            if loadedSnapshot == nil {
                seedDefaultMicroHabits()
                seedDefaultTaskTemplates()
            }
            refreshDerivedIntegrations()
            return
        }

        if let snap = loadedSnapshot, (!snap.tasks.isEmpty || !snap.sessions.isEmpty || !snap.timeBlocks.isEmpty) {
            self.tasks = snap.tasks
            self.timeBlocks = snap.timeBlocks
            self.sessions = snap.sessions
            if self.milestones.isEmpty {
                seedDefaultMilestone()
            }
            flushPersistenceImmediately()
            return
        }

        seedInitialDemoData()
        flushPersistenceImmediately()
    }

    /// Coalesces disk, SwiftData, CoreSpotlight, and Widget reload work off the user's touch frame.
    public func schedulePersistence(rebuildCaches: Bool = true) {
        if rebuildCaches {
            rebuildFastLookupCaches(notifyNewUnlocks: true)
        } else {
            dataRevision &+= 1
        }
        hasPendingUnsavedChanges = true
        debouncedSaveTask?.cancel()
        debouncedSaveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self else { return }
            self.performDiskAndIntegrationSync()
        }
    }

    public func saveToDisk() {
        schedulePersistence(rebuildCaches: true)
    }

    public func flushPersistenceImmediately() {
        debouncedSaveTask?.cancel()
        debouncedSaveTask = nil
        performDiskAndIntegrationSync()
    }

    private func performDiskAndIntegrationSync() {
        hasPendingUnsavedChanges = false
        swiftDataRepo?.syncAll(tasks: tasks, blocks: timeBlocks, sessions: sessions)

        let metaSnapshot = FlowDatabaseSnapshot(
            schemaVersion: 6,
            profile: profile,
            tasks: swiftDataRepo == nil ? tasks : [],
            timeBlocks: swiftDataRepo == nil ? timeBlocks : [],
            sessions: swiftDataRepo == nil ? sessions : [],
            milestones: milestones,
            scratchpadEntries: scratchpadEntries,
            microHabits: microHabits,
            taskTemplates: taskTemplates,
            preferences: preferences,
            activeTimer: activeTimer,
            categories: categories
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(metaSnapshot) {
            let targetURL = v6MetaStorageURL
            Task.detached(priority: .utility) {
                try? data.write(to: targetURL, options: [.atomic])
            }
        }

        refreshDerivedIntegrations()
    }

    private func refreshDerivedIntegrations() {
        let tasksSnapshot = tasks
        Task.detached(priority: .utility) {
            SystemIntegrationService.shared.reindexSpotlightTasks(tasksSnapshot)
        }

        let cal = Calendar.current
        let now = Date()
        let pending = tasks.filter { !$0.isCompleted }
        let completedToday = tasks.filter {
            guard $0.isCompleted, let cAt = $0.completedAt else { return false }
            return cal.isDateInToday(cAt)
        }.count

        let todaySummary = CalendarAlmanacService.summary(for: now, calendar: cal)
        var culturalParts: [String] = []
        if preferences.showChineseAlmanac {
            culturalParts.append("农历\(todaySummary.almanac.lunarMonthDayText)")
        }
        let holidays = todaySummary.visibleHolidays(in: preferences.holidayDisplayMode)
        if let firstHoliday = holidays.first {
            culturalParts.append(firstHoliday)
        }
        let culturalText = culturalParts.isEmpty ? nil : culturalParts.joined(separator: " · ")
        let statBadge = preferences.showChineseStatutoryHolidays ? todaySummary.statutoryStatus?.badgeText : nil

        // Build 15-week (105-day) heatmap intensity array for Home Screen FlowHeatmapGridWidget
        let cells105 = AnalyticsEngine.heatmapGrid(
            sessions: [],
            precomputedDaySeconds: cachedDaySecondsMap,
            referenceDate: now,
            daysCount: 105,
            calendar: cal
        )
        let levels = cells105.map { $0.intensityLevel }
        let activeCount = cells105.filter { $0.minutes > 0 }.count

        LiveActivityManager.shared.publishWidgetSummary(
            todayFocusMinutes: cachedTodayFocusMinutes,
            dailyGoalMinutes: preferences.dailyGoalMinutes,
            pendingTasksCount: pending.count,
            completedTasksToday: completedToday,
            topTaskId: pending.first?.id,
            topTaskTitle: pending.first?.title ?? "今日待办已全部完成",
            nextTaskTitle: pending.dropFirst().first?.title,
            isFocusing: activeTimer.phase == .focusing || activeTimer.phase.isBreak,
            activePhaseTitle: activeTimer.phase.title,
            primaryMilestone: primaryPinnedMilestone,
            todayCulturalSubtitle: culturalText,
            todayStatutoryBadge: statBadge,
            streakDays: streakFreezeStatus.currentStreakDays,
            activeDaysInWindow: activeCount,
            recentHeatmapLevels: levels
        )
    }

    // MARK: - Rolling Local Auto-Backups & Full JSON Export / Import

    public func exportFullBackupData() -> Data {
        let full = FlowDatabaseSnapshot(
            schemaVersion: 6,
            profile: profile,
            tasks: tasks,
            timeBlocks: timeBlocks,
            sessions: sessions,
            milestones: milestones,
            scratchpadEntries: scratchpadEntries,
            microHabits: microHabits,
            taskTemplates: taskTemplates,
            preferences: preferences,
            activeTimer: activeTimer,
            categories: categories
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return (try? encoder.encode(full)) ?? Data()
    }

    public func importFullBackupData(_ data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(FlowDatabaseSnapshot.self, from: data)
        self.profile = decoded.profile
        self.tasks = decoded.tasks
        self.timeBlocks = decoded.timeBlocks
        self.sessions = decoded.sessions
        if !decoded.milestones.isEmpty {
            self.milestones = decoded.milestones
        }
        self.scratchpadEntries = decoded.scratchpadEntries
        self.microHabits = decoded.microHabits
        self.taskTemplates = decoded.taskTemplates
        self.preferences = decoded.preferences
        self.categories = decoded.categories.isEmpty ? categories : decoded.categories
        rebuildFastLookupCaches(notifyNewUnlocks: false)
        flushPersistenceImmediately()
        triggerSuccessHaptic()
    }

    private func ensureDailyRollingBackupSnapshot() {
        let fm = FileManager.default
        try? fm.createDirectory(at: autoBackupsDirectory, withIntermediateDirectories: true)
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let todayName = "Flow-AutoSnapshot-\(fmt.string(from: Date())).json"
        let targetURL = autoBackupsDirectory.appendingPathComponent(todayName)
        guard !fm.fileExists(atPath: targetURL.path) else { return }

        let payload = exportFullBackupData()
        let dirURL = autoBackupsDirectory
        Task.detached(priority: .background) {
            try? payload.write(to: targetURL, options: [.atomic])
            if let urls = try? fm.contentsOfDirectory(at: dirURL, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles]) {
                let sorted = urls.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
                if sorted.count > 5 {
                    for old in sorted.dropFirst(5) {
                        try? fm.removeItem(at: old)
                    }
                }
            }
        }
    }

    @discardableResult
    public func createManualLocalSnapshot() -> LocalBackupFileSummary? {
        let fm = FileManager.default
        try? fm.createDirectory(at: autoBackupsDirectory, withIntermediateDirectories: true)
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd_HHmmss"
        let name = "Flow-Snapshot-\(fmt.string(from: Date())).json"
        let url = autoBackupsDirectory.appendingPathComponent(name)
        let data = exportFullBackupData()
        do {
            try data.write(to: url, options: [.atomic])
            let existing = listLocalBackupSnapshots()
            if existing.count > 8 {
                for extra in existing.dropFirst(8) {
                    try? fm.removeItem(at: extra.url)
                }
            }
            triggerSuccessHaptic()
            return LocalBackupFileSummary(url: url, fileName: name, createdAt: Date(), sizeBytes: data.count)
        } catch {
            return nil
        }
    }

    public func listLocalBackupSnapshots() -> [LocalBackupFileSummary] {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: autoBackupsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return urls
            .filter { $0.pathExtension.lowercased() == "json" }
            .compactMap { url in
                let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                return LocalBackupFileSummary(
                    url: url,
                    fileName: url.lastPathComponent,
                    createdAt: vals?.contentModificationDate ?? Date(),
                    sizeBytes: vals?.fileSize ?? 0
                )
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    public func restoreLocalSnapshot(_ summary: LocalBackupFileSummary) throws {
        let data = try Data(contentsOf: summary.url)
        try importFullBackupData(data)
    }

    public func clearAllData() {
        phaseDeadlineTask?.cancel()
        cancelScheduledTimerNotification()
        AmbientAudioService.shared.stop()
        LiveActivityManager.shared.endAllActivities()
        tasks = []
        timeBlocks = []
        sessions = []
        milestones = []
        scratchpadEntries = []
        microHabits = []
        taskTemplates = []
        profile.unlockedBadgeTimestamps = [:]
        profile.equippedBadgeId = nil
        activeTimer = ActiveTimerSnapshot(
            phase: .idle,
            mode: .pomodoro,
            plannedDurationSeconds: preferences.focusMinutes * 60
        )
        pendingReflectionSessionId = nil
        newlyUnlockedBadgeBanner = nil
        rebuildFastLookupCaches(notifyNewUnlocks: false)
        flushPersistenceImmediately()
    }

    public func resetDemoData() {
        phaseDeadlineTask?.cancel()
        cancelScheduledTimerNotification()
        AmbientAudioService.shared.stop()
        LiveActivityManager.shared.endAllActivities()
        profile.unlockedBadgeTimestamps = [:]
        profile.equippedBadgeId = nil
        seedInitialDemoData()
        rebuildFastLookupCaches(notifyNewUnlocks: false)
        flushPersistenceImmediately()
    }

    private func seedDefaultMilestone() {
        let cal = Calendar.current
        if let target = cal.date(byAdding: .day, value: 45, to: cal.startOfDay(for: Date())) {
            milestones = [
                CountdownMilestone(
                    title: "阶段性核心冲刺节点",
                    targetDate: target,
                    symbolName: "flag.checkered",
                    isPinned: true
                )
            ]
        }
    }

    private func seedDefaultMicroHabits() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let yesterdayKey = MicroHabitItem.dayKey(for: cal.date(byAdding: .day, value: -1, to: today) ?? today, calendar: cal)
        let twoDaysAgoKey = MicroHabitItem.dayKey(for: cal.date(byAdding: .day, value: -2, to: today) ?? today, calendar: cal)

        self.microHabits = [
            MicroHabitItem(
                title: "文献晨读 25m",
                symbolName: "book.closed",
                linkedCategory: "专业精读",
                targetFocusMinutes: 25,
                completedDayKeys: [twoDaysAgoKey, yesterdayKey]
            ),
            MicroHabitItem(
                title: "核心攻坚 50m",
                symbolName: "flame",
                linkedCategory: "核心专注",
                targetFocusMinutes: 50,
                completedDayKeys: [yesterdayKey]
            ),
            MicroHabitItem(
                title: "晚间日清复盘",
                symbolName: "moon.stars",
                linkedCategory: nil,
                targetFocusMinutes: 15,
                completedDayKeys: [twoDaysAgoKey, yesterdayKey]
            )
        ]
    }

    private func seedDefaultTaskTemplates() {
        self.taskTemplates = [
            TaskTemplateItem(
                name: "阶段方案深化与校核",
                category: "方案设计",
                priority: .high,
                isUrgent: false,
                estimatedPomodoros: 3,
                subtaskTitles: [
                    "梳理场地边界与核心指标",
                    "推敲空间结构与流线节点",
                    "核对图纸表达与标注完整性"
                ],
                notes: "按标准三段式推进，单轮保持高专注"
            ),
            TaskTemplateItem(
                name: "周度知识框架复盘",
                category: "专业精读",
                priority: .medium,
                isUrgent: false,
                estimatedPomodoros: 2,
                subtaskTitles: [
                    "汇总本周核心文献笔记",
                    "提炼 3 个典型实践案例",
                    "清理待办积压并排入下周节点"
                ],
                notes: "每周固定复盘闭环"
            )
        ]
    }

    private func seedInitialDemoData() {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())

        func timeToday(_ hour: Int, _ minute: Int) -> Date {
            cal.date(bySettingHour: hour, minute: minute, second: 0, of: todayStart) ?? todayStart
        }

        seedDefaultMilestone()
        seedDefaultMicroHabits()
        seedDefaultTaskTemplates()

        let t1 = TaskItem(
            title: "梳理核心章节知识框架与笔记",
            notes: "对照提纲提炼三层结构与典型案例",
            category: "专业精读",
            priority: .high,
            recurrence: .weekdays,
            isUrgent: true,
            isCompleted: false,
            estimatedPomodoros: 4,
            dueDate: todayStart,
            subtasks: [
                SubtaskItem(title: "整理核心概念演进脉络", isCompleted: true),
                SubtaskItem(title: "归纳 3 个典型实践案例", isCompleted: false),
                SubtaskItem(title: "默写总体结构图", isCompleted: false)
            ],
            sortOrder: 0
        )

        let t2 = TaskItem(
            title: "完成方案草图与空间节点推敲",
            notes: "严格控制总平面与轴测表达时间配比",
            category: "方案设计",
            priority: .high,
            recurrence: .none,
            isUrgent: false,
            isCompleted: false,
            estimatedPomodoros: 3,
            dueDate: cal.date(byAdding: .day, value: 2, to: todayStart),
            subtasks: [
                SubtaskItem(title: "场地分析与功能分区", isCompleted: true),
                SubtaskItem(title: "轴线结构与核心节点深化", isCompleted: false)
            ],
            sortOrder: 1
        )

        let t3 = TaskItem(
            title: "复盘本周重点文献与专题摘录",
            notes: "补充近两年前沿专题论述要点",
            category: "核心专注",
            priority: .medium,
            recurrence: .weekly,
            isUrgent: true,
            isCompleted: false,
            estimatedPomodoros: 2,
            dueDate: todayStart,
            sortOrder: 2
        )

        let t4 = TaskItem(
            title: "整理桌面与规划明日时间块",
            category: "日常事务",
            priority: .low,
            recurrence: .daily,
            isCompleted: true,
            completedAt: timeToday(8, 40),
            estimatedPomodoros: 1,
            dueDate: todayStart,
            sortOrder: 3
        )

        self.tasks = [t1, t2, t3, t4]

        let b1 = TimeBlock(
            title: t1.title,
            taskId: t1.id,
            category: t1.category,
            startAt: timeToday(9, 0),
            endAt: timeToday(10, 45),
            notes: "上午高精力时段集中攻坚"
        )
        let b2 = TimeBlock(
            title: t2.title,
            taskId: t2.id,
            category: t2.category,
            startAt: timeToday(14, 0),
            endAt: timeToday(15, 30),
            notes: "计时模拟训练"
        )
        let b3 = TimeBlock(
            title: t3.title,
            taskId: t3.id,
            category: t3.category,
            startAt: timeToday(19, 30),
            endAt: timeToday(20, 30)
        )

        self.timeBlocks = [b1, b2, b3]

        var seededSessions: [FocusSession] = []
        let sampleSpecs: [(Int, Int, Int, TaskItem, Int, Int, String)] = [
            (0, 9, 5, t1, 25, 5, "知识脉络梳理顺畅，结构图一气呵成"),
            (0, 9, 35, t1, 25, 4, "补充了两个核心案例对比"),
            (-1, 9, 15, t1, 50, 5, "深度心流状态"),
            (-1, 14, 30, t2, 45, 4, "节点比例控制准确"),
            (-1, 20, 0, t3, 25, 4, ""),
            (-2, 10, 0, t1, 50, 5, ""),
            (-2, 15, 0, t2, 50, 4, ""),
            (-3, 9, 0, t3, 25, 4, ""),
            (-4, 10, 0, t1, 75, 5, ""),
            (-4, 16, 0, t2, 35, 4, ""),
            (-5, 9, 30, t1, 50, 5, ""),
            (-6, 14, 0, t2, 50, 4, ""),
            (-8, 9, 0, t1, 60, 5, ""),
            (-10, 19, 30, t3, 45, 4, ""),
            (-12, 10, 0, t2, 50, 4, "")
        ]

        for (dayOffset, hr, min, task, durMin, rating, note) in sampleSpecs {
            guard let baseDay = cal.date(byAdding: .day, value: dayOffset, to: todayStart),
                  let start = cal.date(bySettingHour: hr, minute: min, second: 0, of: baseDay) else {
                continue
            }
            let durSec = durMin * 60
            let end = start.addingTimeInterval(TimeInterval(durSec))
            if end <= Date() {
                seededSessions.append(
                    FocusSession(
                        taskId: task.id,
                        timeBlockId: dayOffset == 0 ? b1.id : nil,
                        taskTitleSnapshot: task.title,
                        categorySnapshot: task.category,
                        mode: .pomodoro,
                        startedAt: start,
                        endedAt: end,
                        durationSeconds: durSec,
                        status: .completed,
                        focusRating: rating,
                        reflectionNote: note
                    )
                )
            }
        }

        self.sessions = seededSessions.sorted { $0.startedAt > $1.startedAt }
        self.scratchpadEntries = [
            ScratchpadEntry(content: "专注结束后记得把最新参考图纸归档到资料夹")
        ]
        self.activeTimer = ActiveTimerSnapshot(
            phase: .idle,
            mode: .pomodoro,
            selectedTaskId: t1.id,
            plannedDurationSeconds: preferences.focusMinutes * 60
        )
    }

    // MARK: - Profile, Badges, Focus Scene Presets & Custom Category Manager

    public func updateProfile(_ updated: UserProfile) {
        self.profile = updated
        schedulePersistence(rebuildCaches: false)
    }

    public func equipBadge(_ badge: AchievementBadgeID?) {
        if let b = badge {
            guard profile.unlockedBadgeTimestamps[b.rawValue] != nil else { return }
            profile.equippedBadgeId = b.rawValue
        } else {
            profile.equippedBadgeId = nil
        }
        triggerSelectionHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func applyFocusScenePreset(_ preset: FocusScenePreset) {
        var p = preferences
        p.focusMinutes = preset.focusMinutes
        p.shortBreakMinutes = preset.shortBreakMinutes
        p.longBreakMinutes = preset.longBreakMinutes
        p.cyclesBeforeLongBreak = preset.cyclesBeforeLongBreak
        triggerSelectionHaptic()
        updatePreferences(p)
    }

    public func addCategory(_ rawName: String) {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !categories.contains(trimmed) else { return }
        categories.append(trimmed)
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func renameCategory(from oldName: String, to rawNewName: String) {
        let trimmed = rawNewName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, oldName != trimmed else { return }

        if let idx = categories.firstIndex(of: oldName) {
            if categories.contains(trimmed) {
                categories.remove(at: idx)
            } else {
                categories[idx] = trimmed
            }
        }
        for i in tasks.indices where tasks[i].category == oldName {
            tasks[i].category = trimmed
        }
        for i in timeBlocks.indices where timeBlocks[i].category == oldName {
            timeBlocks[i].category = trimmed
        }
        for i in sessions.indices where sessions[i].categorySnapshot == oldName {
            sessions[i].categorySnapshot = trimmed
        }
        for i in microHabits.indices where microHabits[i].linkedCategory == oldName {
            microHabits[i].linkedCategory = trimmed
        }
        for i in taskTemplates.indices where taskTemplates[i].category == oldName {
            taskTemplates[i].category = trimmed
        }
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: true)
    }

    public func moveCategories(from source: IndexSet, to destination: Int) {
        categories.move(fromOffsets: source, toOffset: destination)
        schedulePersistence(rebuildCaches: false)
    }

    public func deleteCategory(_ target: String) {
        guard categories.count > 1 else { return }
        categories.removeAll { $0 == target }
        let fallback = categories.first ?? "核心专注"
        for i in tasks.indices where tasks[i].category == target {
            tasks[i].category = fallback
        }
        for i in timeBlocks.indices where timeBlocks[i].category == target {
            timeBlocks[i].category = fallback
        }
        for i in microHabits.indices where microHabits[i].linkedCategory == target {
            microHabits[i].linkedCategory = fallback
        }
        for i in taskTemplates.indices where taskTemplates[i].category == target {
            taskTemplates[i].category = fallback
        }
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func setHolidayDisplayMode(_ mode: HolidayDisplayMode) {
        preferences.holidayDisplayMode = mode
        triggerSelectionHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func setShowChineseStatutoryHolidays(_ enabled: Bool) {
        preferences.showChineseStatutoryHolidays = enabled
        triggerSelectionHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func setShowChineseAlmanac(_ enabled: Bool) {
        preferences.showChineseAlmanac = enabled
        triggerSelectionHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    // MARK: - v0.6.0 Daily Micro-Habits & Subtask Templates Operations

    public func addMicroHabit(_ habit: MicroHabitItem) {
        microHabits.append(habit)
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: true)
    }

    public func toggleMicroHabitToday(_ habitId: UUID) {
        guard let idx = microHabits.firstIndex(where: { $0.id == habitId }) else { return }
        let now = Date()
        let currentlyDone = microHabits[idx].isCompleted(on: now)
        microHabits[idx].setCompleted(!currentlyDone, on: now)
        if !currentlyDone {
            triggerSuccessHaptic()
        } else {
            triggerLightHaptic()
        }
        schedulePersistence(rebuildCaches: true)
    }

    public func deleteMicroHabit(_ habitId: UUID) {
        microHabits.removeAll { $0.id == habitId }
        schedulePersistence(rebuildCaches: true)
    }

    public func addTaskTemplate(_ template: TaskTemplateItem) {
        let trimmed = template.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var clean = template
        clean.name = trimmed
        taskTemplates.insert(clean, at: 0)
        triggerSuccessHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func saveTaskAsTemplate(from task: TaskItem, customName: String? = nil) {
        let resolvedName = (customName ?? task.title).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !resolvedName.isEmpty else { return }
        let tpl = TaskTemplateItem(
            name: resolvedName,
            category: task.category,
            priority: task.priority,
            isUrgent: task.isUrgent,
            estimatedPomodoros: task.estimatedPomodoros,
            subtaskTitles: task.subtasks.map { $0.title },
            notes: task.notes
        )
        addTaskTemplate(tpl)
    }

    @discardableResult
    public func instantiateTaskFromTemplate(_ template: TaskTemplateItem, scheduleToday: Bool = false) -> TaskItem {
        let created = template.instantiateTask(dueDate: Date())
        addTask(created, scheduleToday: scheduleToday)
        triggerSuccessHaptic()
        return created
    }

    public func deleteTaskTemplate(_ templateId: UUID) {
        taskTemplates.removeAll { $0.id == templateId }
        schedulePersistence(rebuildCaches: false)
    }

    // MARK: - v0.6.0 Overdue Smart Rollover & Calendar Overlap Conflict Check

    @discardableResult
    public func rolloverOverdueTasksToToday(autoScheduleIntoFreeSlots: Bool) -> (rolledCount: Int, scheduledCount: Int) {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        var rolledIds: [UUID] = []

        for idx in tasks.indices {
            if tasks[idx].isOverdue(reference: todayStart, calendar: cal) {
                tasks[idx].dueDate = todayStart
                rolledIds.append(tasks[idx].id)
            }
        }

        guard !rolledIds.isEmpty else { return (0, 0) }

        var scheduledBlocksCount = 0
        if autoScheduleIntoFreeSlots {
            let rolledSet = Set(rolledIds)
            let targetTasks = tasks.filter { rolledSet.contains($0.id) }
            let generated = SmartAutoScheduler.buildSmartSchedule(
                for: targetTasks,
                on: todayStart,
                existingBlocks: timeBlocks,
                systemEvents: systemCalendarEvents,
                focusMinutesPerPomodoro: preferences.focusMinutes,
                preferredPeakHour: cachedPeakStartHour
            )
            if !generated.isEmpty {
                timeBlocks.append(contentsOf: generated)
                timeBlocks.sort { $0.startAt < $1.startAt }
                scheduledBlocksCount = generated.count
            }
        }

        triggerSuccessHaptic()
        schedulePersistence(rebuildCaches: true)
        return (rolledIds.count, scheduledBlocksCount)
    }

    public func conflictTitle(startAt: Date, endAt: Date, excludingBlockId: UUID? = nil) -> String? {
        let cal = Calendar.current
        let sameDayBlocks = timeBlocks.filter {
            cal.isDate($0.startAt, inSameDayAs: startAt) || cal.isDate($0.endAt, inSameDayAs: startAt)
        }
        return SmartAutoScheduler.firstConflictTitle(
            startAt: startAt,
            endAt: endAt,
            excludingBlockId: excludingBlockId,
            existingBlocks: sameDayBlocks,
            systemEvents: systemCalendarEvents
        )
    }

    // MARK: - Task, Natural Language Capture, Statutory-Aware Recurrence & Quadrant Operations

    @discardableResult
    public func addQuickParsedTask(
        _ rawInput: String,
        fallbackCategory: String?,
        fallbackHighPriority: Bool
    ) -> (task: TaskItem, scheduledBlock: TimeBlock?)? {
        let draft = NaturalLanguageTaskParser.parse(
            rawInput,
            focusMinutesPerPomodoro: preferences.focusMinutes
        )
        guard !draft.cleanTitle.isEmpty else { return nil }

        let resolvedCategory = draft.category ?? fallbackCategory ?? categories.first ?? "核心专注"
        let resolvedPriority = draft.priority ?? (fallbackHighPriority ? .high : .medium)
        let resolvedPomos = draft.estimatedPomodoros ?? 2
        let resolvedDue = draft.detectedDate ?? Date()

        let task = TaskItem(
            title: draft.cleanTitle,
            category: resolvedCategory,
            priority: resolvedPriority,
            recurrence: draft.recurrence,
            isUrgent: draft.isUrgent,
            estimatedPomodoros: resolvedPomos,
            dueDate: resolvedDue
        )
        addTask(task, scheduleToday: false)

        var createdBlock: TimeBlock?
        if draft.hasExplicitTime, let startAt = draft.detectedDate {
            let durationSec = TimeInterval(max(25, resolvedPomos * preferences.focusMinutes) * 60)
            let block = TimeBlock(
                title: task.title,
                taskId: task.id,
                category: task.category,
                startAt: startAt,
                endAt: startAt.addingTimeInterval(durationSec),
                notes: "自然语言解析自动排期"
            )
            addTimeBlock(block)
            createdBlock = block
        }

        triggerLightHaptic()
        return (task, createdBlock)
    }

    public func addTask(_ task: TaskItem, scheduleToday: Bool = false) {
        var item = task
        item.sortOrder = 0
        for idx in tasks.indices {
            tasks[idx].sortOrder += 1
        }
        tasks.insert(item, at: 0)
        if !categories.contains(item.category) && !item.category.isEmpty {
            categories.append(item.category)
        }
        if scheduleToday {
            scheduleTaskIntoNextAvailableSlot(item, on: Date())
        }
        schedulePersistence(rebuildCaches: false)
    }

    public func updateTask(_ updated: TaskItem) {
        guard let idx = tasks.firstIndex(where: { $0.id == updated.id }) else { return }
        tasks[idx] = updated
        if !categories.contains(updated.category) && !updated.category.isEmpty {
            categories.append(updated.category)
        }
        for i in timeBlocks.indices where timeBlocks[i].taskId == updated.id {
            timeBlocks[i].title = updated.title
            timeBlocks[i].category = updated.category
        }
        schedulePersistence(rebuildCaches: true)
    }

    public func moveTaskToQuadrant(_ taskId: UUID, quadrant: EisenhowerQuadrant) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }) else { return }
        switch quadrant {
        case .importantUrgent:
            tasks[idx].priority = .high
            tasks[idx].isUrgent = true
        case .importantNotUrgent:
            tasks[idx].priority = .high
            tasks[idx].isUrgent = false
            if let due = tasks[idx].dueDate, Calendar.current.startOfDay(for: due) <= Calendar.current.startOfDay(for: Date()) {
                tasks[idx].dueDate = Calendar.current.date(byAdding: .day, value: 2, to: Calendar.current.startOfDay(for: Date()))
            }
        case .notImportantUrgent:
            tasks[idx].priority = .medium
            tasks[idx].isUrgent = true
        case .routine:
            tasks[idx].priority = .low
            tasks[idx].isUrgent = false
            if let due = tasks[idx].dueDate, Calendar.current.startOfDay(for: due) <= Calendar.current.startOfDay(for: Date()) {
                tasks[idx].dueDate = nil
            }
        }
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func moveTasks(in subset: [TaskItem], from source: IndexSet, to destination: Int) {
        var reordered = subset
        reordered.move(fromOffsets: source, toOffset: destination)
        let orderMap = Dictionary(uniqueKeysWithValues: reordered.enumerated().map { ($0.element.id, $0.offset) })
        for idx in tasks.indices {
            if let newOrder = orderMap[tasks[idx].id] {
                tasks[idx].sortOrder = newOrder
            }
        }
        tasks.sort { $0.sortOrder < $1.sortOrder }
        schedulePersistence(rebuildCaches: false)
    }

    public func toggleTaskCompletion(_ taskId: UUID) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }) else { return }
        tasks[idx].isCompleted.toggle()
        let nowCompleted = tasks[idx].isCompleted
        let current = Date()
        tasks[idx].completedAt = nowCompleted ? current : nil

        if let remId = tasks[idx].externalReminderIdentifier {
            EventKitService.shared.markSystemReminderCompleted(identifier: remId, completed: nowCompleted)
        }

        if nowCompleted && tasks[idx].recurrence != .none {
            let base = tasks[idx].dueDate ?? current
            if let nextDate = tasks[idx].recurrence.nextOccurrenceDate(
                after: max(base, current),
                respectChineseStatutory: preferences.showChineseStatutoryHolidays
            ) {
                let resetSubs = tasks[idx].subtasks.map { SubtaskItem(title: $0.title, isCompleted: false) }
                let nextTask = TaskItem(
                    title: tasks[idx].title,
                    notes: tasks[idx].notes,
                    category: tasks[idx].category,
                    priority: tasks[idx].priority,
                    recurrence: tasks[idx].recurrence,
                    isUrgent: tasks[idx].isUrgent,
                    isCompleted: false,
                    estimatedPomodoros: tasks[idx].estimatedPomodoros,
                    dueDate: nextDate,
                    subtasks: resetSubs,
                    sortOrder: 0
                )
                tasks[idx].recurrence = .none
                tasks.insert(nextTask, at: 0)
            }
        }

        if nowCompleted {
            triggerSuccessHaptic()
        } else {
            triggerLightHaptic()
        }
        schedulePersistence(rebuildCaches: true)
    }

    public func toggleSubtask(taskId: UUID, subtaskId: UUID) {
        guard let tIdx = tasks.firstIndex(where: { $0.id == taskId }),
              let sIdx = tasks[tIdx].subtasks.firstIndex(where: { $0.id == subtaskId }) else {
            return
        }
        tasks[tIdx].subtasks[sIdx].isCompleted.toggle()
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func deleteTask(_ taskId: UUID) {
        tasks.removeAll { $0.id == taskId }
        timeBlocks.removeAll { $0.taskId == taskId }
        if activeTimer.selectedTaskId == taskId {
            activeTimer.selectedTaskId = nil
        }
        schedulePersistence(rebuildCaches: true)
    }

    // MARK: - Milestones & In-Focus Scratchpad

    public func addMilestone(_ milestone: CountdownMilestone) {
        milestones.append(milestone)
        milestones.sort { $0.targetDate < $1.targetDate }
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func updateMilestone(_ milestone: CountdownMilestone) {
        guard let idx = milestones.firstIndex(where: { $0.id == milestone.id }) else { return }
        milestones[idx] = milestone
        milestones.sort { $0.targetDate < $1.targetDate }
        schedulePersistence(rebuildCaches: false)
    }

    public func deleteMilestone(_ id: UUID) {
        milestones.removeAll { $0.id == id }
        schedulePersistence(rebuildCaches: false)
    }

    public func addScratchpadNote(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        scratchpadEntries.insert(ScratchpadEntry(content: trimmed), at: 0)
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func convertScratchpadToTask(_ entryId: UUID) {
        guard let idx = scratchpadEntries.firstIndex(where: { $0.id == entryId }) else { return }
        let raw = scratchpadEntries[idx].content
        _ = addQuickParsedTask(raw, fallbackCategory: "日常事务", fallbackHighPriority: false)
        scratchpadEntries[idx].convertedToTask = true
        triggerSuccessHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func deleteScratchpadEntry(_ entryId: UUID) {
        scratchpadEntries.removeAll { $0.id == entryId }
        schedulePersistence(rebuildCaches: false)
    }

    // MARK: - Non-Blocking EventKit & Smart Auto-Timeblocking

    public func refreshSystemCalendarEvents(for date: Date) {
        guard preferences.overlaySystemCalendar else {
            systemCalendarEvents = []
            return
        }
        Task { @MainActor in
            let fetched = await EventKitService.shared.fetchEventsAsync(for: date)
            self.systemCalendarEvents = fetched
        }
    }

    public func requestAndLoadSystemCalendar(for date: Date) async -> Bool {
        let granted = await EventKitService.shared.requestCalendarFullAccess()
        if granted {
            preferences.overlaySystemCalendar = true
            systemCalendarEvents = await EventKitService.shared.fetchEventsAsync(for: date)
            schedulePersistence(rebuildCaches: false)
        }
        return granted
    }

    public func syncBlockToAppleCalendar(_ block: TimeBlock) async throws {
        let eventId = try await EventKitService.shared.syncTimeBlockToSystemCalendar(block)
        if let idx = timeBlocks.firstIndex(where: { $0.id == block.id }), !eventId.isEmpty {
            timeBlocks[idx].syncedCalendarEventIdentifier = eventId
            schedulePersistence(rebuildCaches: false)
        }
        triggerSuccessHaptic()
    }

    public func importIncompleteAppleReminders() async -> Int {
        let items = await EventKitService.shared.fetchIncompleteSystemReminders()
        guard !items.isEmpty else { return 0 }

        let existingExtIds = Set(tasks.compactMap { $0.externalReminderIdentifier })
        var importedCount = 0

        for item in items where !existingExtIds.contains(item.id) {
            let newTask = TaskItem(
                title: item.title,
                notes: item.notes,
                category: "日常事务",
                priority: item.priority,
                estimatedPomodoros: 1,
                dueDate: item.dueDate,
                externalReminderIdentifier: item.id
            )
            tasks.insert(newTask, at: 0)
            importedCount += 1
        }

        if importedCount > 0 {
            schedulePersistence(rebuildCaches: false)
            triggerSuccessHaptic()
        }
        return importedCount
    }

    public func addTimeBlock(_ block: TimeBlock) {
        timeBlocks.append(block)
        timeBlocks.sort { $0.startAt < $1.startAt }
        schedulePersistence(rebuildCaches: false)

        if preferences.autoWriteBlocksToSystemCalendar {
            Task {
                try? await syncBlockToAppleCalendar(block)
            }
        }
    }

    public func updateTimeBlock(_ block: TimeBlock) {
        guard let idx = timeBlocks.firstIndex(where: { $0.id == block.id }) else { return }
        timeBlocks[idx] = block
        timeBlocks.sort { $0.startAt < $1.startAt }
        schedulePersistence(rebuildCaches: false)

        if block.syncedCalendarEventIdentifier != nil || preferences.autoWriteBlocksToSystemCalendar {
            Task {
                try? await syncBlockToAppleCalendar(block)
            }
        }
    }

    public func deleteTimeBlock(_ blockId: UUID) {
        timeBlocks.removeAll { $0.id == blockId }
        if activeTimer.selectedTimeBlockId == blockId {
            activeTimer.selectedTimeBlockId = nil
        }
        schedulePersistence(rebuildCaches: false)
    }

    public func scheduleTaskIntoNextAvailableSlot(_ task: TaskItem, on day: Date) {
        let generated = SmartAutoScheduler.buildSmartSchedule(
            for: [task],
            on: day,
            existingBlocks: timeBlocks,
            systemEvents: systemCalendarEvents,
            focusMinutesPerPomodoro: preferences.focusMinutes,
            preferredPeakHour: cachedPeakStartHour
        )
        if let first = generated.first {
            addTimeBlock(first)
            triggerLightHaptic()
            return
        }

        let start = max(Date().addingTimeInterval(5 * 60), Calendar.current.startOfDay(for: day).addingTimeInterval(9 * 3600))
        let dur = TimeInterval(max(25, task.estimatedPomodoros * preferences.focusMinutes) * 60)
        addTimeBlock(TimeBlock(title: task.title, taskId: task.id, category: task.category, startAt: start, endAt: start.addingTimeInterval(dur)))
        triggerLightHaptic()
    }

    public func smartAutoScheduleDay(_ day: Date) -> Int {
        let generated = SmartAutoScheduler.buildSmartSchedule(
            for: tasks,
            on: day,
            existingBlocks: timeBlocks,
            systemEvents: systemCalendarEvents,
            focusMinutesPerPomodoro: preferences.focusMinutes,
            preferredPeakHour: cachedPeakStartHour
        )
        guard !generated.isEmpty else { return 0 }
        timeBlocks.append(contentsOf: generated)
        timeBlocks.sort { $0.startAt < $1.startAt }
        schedulePersistence(rebuildCaches: false)
        triggerSuccessHaptic()

        if preferences.autoWriteBlocksToSystemCalendar {
            for block in generated {
                Task { try? await syncBlockToAppleCalendar(block) }
            }
        }
        return generated.count
    }

    // MARK: - Anti-Drift Pomodoro, +5m Flow Extend, Manual Session Entry & Historical Session Management

    private var currentBoundTaskTitle: String {
        if let tid = activeTimer.selectedTaskId,
           let task = tasks.first(where: { $0.id == tid }) {
            return task.title
        }
        return "即兴专注"
    }

    private var currentBoundCategory: String {
        if let tid = activeTimer.selectedTaskId,
           let task = tasks.first(where: { $0.id == tid }) {
            return task.category
        }
        return "核心专注"
    }

    public func isStrictImmersionLocked(at now: Date = Date()) -> Bool {
        guard preferences.strictImmersionEnabled else { return false }
        let isFocus = (activeTimer.phase == .focusing) || (activeTimer.phase == .paused && activeTimer.phaseBeforePause == .focusing)
        guard isFocus else { return false }
        return activeTimer.currentElapsedSeconds(at: now) >= 180
    }

    public func launchFocus(for task: TaskItem?, timeBlock: TimeBlock? = nil) {
        if activeTimer.phase == .idle {
            activeTimer.selectedTaskId = task?.id ?? timeBlock?.taskId
            activeTimer.selectedTimeBlockId = timeBlock?.id
            selectedTab = .timer
            startTimerPhase()
        } else {
            activeTimer.selectedTaskId = task?.id ?? timeBlock?.taskId
            activeTimer.selectedTimeBlockId = timeBlock?.id
            selectedTab = .timer
            syncLiveActivityState()
            schedulePersistence(rebuildCaches: false)
        }
    }

    public func setTimerMode(_ mode: FocusMode) {
        guard activeTimer.phase == .idle else { return }
        activeTimer.mode = mode
        activeTimer.plannedDurationSeconds = preferences.focusMinutes * 60
        schedulePersistence(rebuildCaches: false)
    }

    public func updatePreferences(_ updated: TimerPreferences) {
        let needsCacheRebuild = (preferences.focusMinutes != updated.focusMinutes)
            || (preferences.minimumValidMinutes != updated.minimumValidMinutes)
            || (preferences.dailyGoalMinutes != updated.dailyGoalMinutes)
            || (preferences.streakFreezeEnabled != updated.streakFreezeEnabled)
        preferences = updated
        if activeTimer.phase == .idle {
            activeTimer.plannedDurationSeconds = updated.focusMinutes * 60
        } else if activeTimer.phase == .focusing {
            syncAmbientAudio()
            syncLiveActivityState()
        }
        schedulePersistence(rebuildCaches: needsCacheRebuild)
    }

    public func setAmbientPreset(_ preset: AmbientSoundPreset) {
        preferences.ambientPreset = preset
        if activeTimer.phase == .focusing {
            syncAmbientAudio()
        } else {
            AmbientAudioService.shared.fadeOutAndStop()
        }
        schedulePersistence(rebuildCaches: false)
    }

    public func setAmbientVolume(_ volume: Double) {
        preferences.ambientVolume = volume
        AmbientAudioService.shared.updateVolume(volume)
        schedulePersistence(rebuildCaches: false)
    }

    public func startTimerPhase() {
        let current = Date()
        requestNotificationPermissionIfNeeded()

        let durationSec = preferences.focusMinutes * 60
        activeTimer.phase = .focusing
        activeTimer.phaseBeforePause = nil
        activeTimer.sessionStartedAt = current
        activeTimer.currentRunStartedAt = current
        activeTimer.accumulatedElapsedSeconds = 0
        activeTimer.plannedDurationSeconds = durationSec

        if activeTimer.mode == .pomodoro {
            let target = current.addingTimeInterval(TimeInterval(durationSec))
            activeTimer.phaseTargetEndAt = target
            scheduleTimerNotification(
                at: target,
                title: "专注完成 · \(currentBoundTaskTitle)",
                body: "长按通知可直接开启休息或再来一轮专注。",
                includeActions: true
            )
        } else {
            activeTimer.phaseTargetEndAt = nil
            cancelScheduledTimerNotification()
        }

        scheduleExactPhaseDeadlineWakeup()
        syncAmbientAudio(at: current)
        syncLiveActivityState(at: current)
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    /// Extends current active or paused Pomodoro countdown by `+5` minutes seamlessly (updating Live Activity & Notification).
    @discardableResult
    public func extendActiveFocus(byMinutes minutes: Int = 5) -> Bool {
        let current = Date()
        guard activeTimer.extendFocusDuration(byMinutes: minutes) else { return false }

        if activeTimer.phase == .focusing, let target = activeTimer.phaseTargetEndAt {
            scheduleTimerNotification(
                at: target,
                title: "专注完成 · \(currentBoundTaskTitle)",
                body: "已完成加时心流，长按通知可直接开启休息。",
                includeActions: true
            )
            scheduleExactPhaseDeadlineWakeup()
            syncAmbientAudio(at: current)
        }

        syncLiveActivityState(at: current)
        triggerSelectionHaptic()
        schedulePersistence(rebuildCaches: false)
        return true
    }

    public func pauseTimer() {
        let current = Date()
        guard activeTimer.phase == .focusing || activeTimer.phase.isBreak else { return }
        let elapsed = activeTimer.currentElapsedSeconds(at: current)
        activeTimer.phaseBeforePause = activeTimer.phase
        activeTimer.phase = .paused
        activeTimer.accumulatedElapsedSeconds = elapsed
        activeTimer.currentRunStartedAt = nil
        activeTimer.phaseTargetEndAt = nil
        phaseDeadlineTask?.cancel()
        cancelScheduledTimerNotification()

        AmbientAudioService.shared.pauseAudio(
            taskTitle: currentBoundTaskTitle,
            durationSeconds: activeTimer.plannedDurationSeconds,
            elapsedSeconds: elapsed
        )
        syncLiveActivityState(at: current)
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func resumeTimer() {
        let current = Date()
        guard activeTimer.phase == .paused else { return }
        let restoredPhase = activeTimer.phaseBeforePause ?? .focusing
        activeTimer.phase = restoredPhase
        activeTimer.phaseBeforePause = nil
        activeTimer.currentRunStartedAt = current

        if activeTimer.mode == .pomodoro || restoredPhase.isBreak {
            let remaining = max(1, activeTimer.plannedDurationSeconds - activeTimer.accumulatedElapsedSeconds)
            let target = current.addingTimeInterval(TimeInterval(remaining))
            activeTimer.phaseTargetEndAt = target
            let notifTitle = restoredPhase.isBreak ? "休息结束" : "专注完成 · \(currentBoundTaskTitle)"
            let notifBody = restoredPhase.isBreak ? "休息时间到，准备好开启下一轮心流了吗？" : "本轮番茄专注已完成！"
            scheduleTimerNotification(at: target, title: notifTitle, body: notifBody, includeActions: !restoredPhase.isBreak)
        }

        scheduleExactPhaseDeadlineWakeup()
        if restoredPhase == .focusing {
            syncAmbientAudio(at: current)
        }
        syncLiveActivityState(at: current)
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: false)
    }

    public func finishOrStopActiveTimer(markCompleted: Bool) {
        let current = Date()
        phaseDeadlineTask?.cancel()
        cancelScheduledTimerNotification()

        if activeTimer.phase.isBreak || (activeTimer.phase == .paused && (activeTimer.phaseBeforePause?.isBreak == true)) {
            resetToIdle()
            return
        }

        let elapsed = activeTimer.currentElapsedSeconds(at: current)
        let minValidSeconds = max(60, preferences.minimumValidMinutes * 60)

        if markCompleted || elapsed >= minValidSeconds {
            recordFocusSession(
                endedAt: current,
                durationSeconds: max(1, elapsed),
                status: markCompleted ? .completed : .aborted
            )
        }

        if markCompleted && activeTimer.mode == .pomodoro && preferences.autoStartBreak {
            transitionToBreak(at: current)
        } else {
            resetToIdle()
        }
    }

    public func skipBreak() {
        phaseDeadlineTask?.cancel()
        cancelScheduledTimerNotification()
        resetToIdle()
    }

    private func reconcileTimerWithWallClock(at current: Date) {
        guard activeTimer.phase == .focusing || activeTimer.phase.isBreak else { return }
        guard let target = activeTimer.phaseTargetEndAt else { return }

        if current >= target {
            if activeTimer.phase == .focusing {
                recordFocusSession(
                    endedAt: target,
                    durationSeconds: activeTimer.plannedDurationSeconds,
                    status: .completed
                )
                if preferences.autoStartBreak {
                    transitionToBreak(at: current)
                } else {
                    resetToIdle()
                }
            } else {
                resetToIdle()
            }
        }
    }

    private func recordFocusSession(endedAt: Date, durationSeconds: Int, status: SessionStatus) {
        let boundTask = tasks.first { $0.id == activeTimer.selectedTaskId }
        let start = activeTimer.sessionStartedAt ?? endedAt.addingTimeInterval(-TimeInterval(durationSeconds))

        let session = FocusSession(
            taskId: boundTask?.id,
            timeBlockId: activeTimer.selectedTimeBlockId,
            taskTitleSnapshot: boundTask?.title ?? "即兴专注",
            categorySnapshot: boundTask?.category ?? "核心专注",
            mode: activeTimer.mode,
            startedAt: start,
            endedAt: endedAt,
            durationSeconds: durationSeconds,
            status: status,
            isManualEntry: false
        )
        sessions.insert(session, at: 0)
        sessions.sort { $0.startedAt > $1.startedAt }

        if status == .completed && (boundTask == nil || preferences.promptReflectionAfterFocus) {
            pendingReflectionSessionId = session.id
        }

        triggerSuccessHaptic()
        schedulePersistence(rebuildCaches: true)
    }

    /// Manually logs a retroactive focus session (e.g. when the user forgot to press Start), rejecting future timestamps.
    @discardableResult
    public func addManualFocusSession(
        attributedTask: TaskItem?,
        customTitle: String,
        category: String,
        startedAt: Date,
        durationMinutes: Int,
        rating: Int?,
        reflectionNote: String
    ) -> Bool {
        let clampedMinutes = max(1, min(360, durationMinutes))
        let durSec = clampedMinutes * 60
        let now = Date()
        guard startedAt <= now else { return false }

        let effectiveEnd = min(now, startedAt.addingTimeInterval(TimeInterval(durSec)))
        let effectiveSec = max(60, Int(round(effectiveEnd.timeIntervalSince(startedAt))))
        let trimmedTitle = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = attributedTask?.title ?? (trimmedTitle.isEmpty ? "补录心流专注" : trimmedTitle)
        let resolvedCategory = attributedTask?.category ?? (category.isEmpty ? "核心专注" : category)

        let manualSession = FocusSession(
            taskId: attributedTask?.id,
            timeBlockId: nil,
            taskTitleSnapshot: resolvedTitle,
            categorySnapshot: resolvedCategory,
            mode: .pomodoro,
            startedAt: startedAt,
            endedAt: effectiveEnd,
            durationSeconds: effectiveSec,
            status: .completed,
            focusRating: rating,
            reflectionNote: reflectionNote.trimmingCharacters(in: .whitespacesAndNewlines),
            isManualEntry: true
        )
        sessions.append(manualSession)
        sessions.sort { $0.startedAt > $1.startedAt }
        triggerSuccessHaptic()
        schedulePersistence(rebuildCaches: true)
        return true
    }

    public func saveSessionReflection(
        sessionId: UUID,
        rating: Int?,
        note: String,
        attributedTask: TaskItem?
    ) {
        guard let idx = sessions.firstIndex(where: { $0.id == sessionId }) else { return }
        sessions[idx].focusRating = rating
        sessions[idx].reflectionNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if let task = attributedTask {
            sessions[idx].taskId = task.id
            sessions[idx].taskTitleSnapshot = task.title
            sessions[idx].categorySnapshot = task.category
        }
        if pendingReflectionSessionId == sessionId {
            pendingReflectionSessionId = nil
        }
        schedulePersistence(rebuildCaches: true)
    }

    public func updateHistoricalSession(
        sessionId: UUID,
        title: String,
        category: String,
        rating: Int?,
        note: String,
        attributedTask: TaskItem?
    ) {
        guard let idx = sessions.firstIndex(where: { $0.id == sessionId }) else { return }
        if let task = attributedTask {
            sessions[idx].taskId = task.id
            sessions[idx].taskTitleSnapshot = task.title
            sessions[idx].categorySnapshot = task.category
        } else {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                sessions[idx].taskTitleSnapshot = trimmed
            }
            if !category.isEmpty {
                sessions[idx].categorySnapshot = category
            }
        }
        sessions[idx].focusRating = rating
        sessions[idx].reflectionNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: true)
    }

    public func deleteFocusSession(_ sessionId: UUID) {
        sessions.removeAll { $0.id == sessionId }
        if pendingReflectionSessionId == sessionId {
            pendingReflectionSessionId = nil
        }
        triggerLightHaptic()
        schedulePersistence(rebuildCaches: true)
    }

    private func transitionToBreak(at current: Date) {
        // Smooth 0.65s fade-out & auto-mute during break phase
        AmbientAudioService.shared.fadeOutAndStop()

        let nextCycle = activeTimer.completedFocusCycles + 1
        let isLong = (nextCycle % max(2, preferences.cyclesBeforeLongBreak)) == 0
        let breakPhase: TimerPhase = isLong ? .longBreak : .shortBreak
        let breakSeconds = (isLong ? preferences.longBreakMinutes : preferences.shortBreakMinutes) * 60
        let target = current.addingTimeInterval(TimeInterval(breakSeconds))

        activeTimer.completedFocusCycles = nextCycle
        activeTimer.phase = breakPhase
        activeTimer.phaseBeforePause = nil
        activeTimer.sessionStartedAt = current
        activeTimer.currentRunStartedAt = current
        activeTimer.accumulatedElapsedSeconds = 0
        activeTimer.plannedDurationSeconds = breakSeconds
        activeTimer.phaseTargetEndAt = target

        scheduleExactPhaseDeadlineWakeup()
        scheduleTimerNotification(
            at: target,
            title: isLong ? "长休息结束" : "短休息结束",
            body: "休息完成，随时开启下一轮专注。",
            includeActions: false
        )
        syncLiveActivityState(at: current)
        schedulePersistence(rebuildCaches: false)
    }

    private func resetToIdle() {
        phaseDeadlineTask?.cancel()
        AmbientAudioService.shared.fadeOutAndStop()
        LiveActivityManager.shared.endAllActivities()

        let preservedTask = activeTimer.selectedTaskId
        let preservedMode = activeTimer.mode
        let preservedCycles = activeTimer.completedFocusCycles
        activeTimer = ActiveTimerSnapshot(
            phase: .idle,
            mode: preservedMode,
            selectedTaskId: preservedTask,
            plannedDurationSeconds: preferences.focusMinutes * 60,
            completedFocusCycles: preservedCycles
        )
        schedulePersistence(rebuildCaches: false)
    }

    private func syncAmbientAudio(at reference: Date = Date()) {
        guard activeTimer.phase == .focusing else {
            AmbientAudioService.shared.fadeOutAndStop()
            return
        }
        AmbientAudioService.shared.startOrUpdate(
            preset: preferences.ambientPreset,
            volume: preferences.ambientVolume,
            taskTitle: currentBoundTaskTitle,
            durationSeconds: activeTimer.mode == .pomodoro ? activeTimer.plannedDurationSeconds : 0,
            elapsedSeconds: activeTimer.currentElapsedSeconds(at: reference)
        )
    }

    private func syncLiveActivityState(at reference: Date = Date()) {
        LiveActivityManager.shared.syncLiveActivity(
            timer: activeTimer,
            taskTitle: activeTimer.phase.isBreak ? activeTimer.phase.title : currentBoundTaskTitle,
            category: currentBoundCategory,
            totalCycles: preferences.cyclesBeforeLongBreak,
            enabled: preferences.liveActivityEnabled,
            now: reference
        )
    }

    // MARK: - Notifications & Native Haptics

    private func requestNotificationPermissionIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    private func scheduleTimerNotification(at date: Date, title: String, body: String, includeActions: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationIdentifier])

        let interval = date.timeIntervalSinceNow
        guard interval > 1 else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if includeActions {
            content.categoryIdentifier = SystemIntegrationService.timerCategoryIdentifier
        }

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: notificationIdentifier, content: content, trigger: trigger)
        center.add(request)
    }

    private func cancelScheduledTimerNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationIdentifier])
    }

    public func triggerSelectionHaptic() {
        guard preferences.hapticsEnabled else { return }
        #if canImport(UIKit)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }

    private func triggerLightHaptic() {
        guard preferences.hapticsEnabled else { return }
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    private func triggerSuccessHaptic() {
        guard preferences.hapticsEnabled else { return }
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}
