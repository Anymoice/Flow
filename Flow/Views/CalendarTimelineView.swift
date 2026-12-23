import SwiftUI
import UIKit
import TipKit

private enum CalendarDisplayStyle: String, CaseIterable, Identifiable {
    case timeline24h = "24h 时间轴"
    case planVsActual = "计划 vs 实际"

    var id: String { rawValue }
}

private struct PrefilledSlotRequest: Identifiable {
    let id = UUID()
    let startAt: Date
}

struct CalendarTimelineView: View {
    @Environment(FlowStore.self) private var store

    @State private var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var displayedMonthAnchor: Date = Calendar.current.startOfDay(for: Date())
    @State private var displayStyle: CalendarDisplayStyle = .timeline24h
    @State private var showFullMonthGrid: Bool = false
    @State private var isAlmanacExpanded: Bool = false
    @State private var showingNewBlockSheet = false
    @State private var prefilledSlotRequest: PrefilledSlotRequest?
    @State private var showingPickTaskSheet = false
    @State private var editingBlock: TimeBlock?
    @State private var statusBanner: String?

    /// Pinch-to-zoom timeline hour density (46pt ... 116pt per hour)
    @State private var hourHeight: CGFloat = 64
    @State private var pinchBaseHourHeight: CGFloat?

    private let syncTip = CalendarNativeSyncTip()
    private let eventKit = EventKitService.shared

    /// O(1) lookup set of YYYYMMDD keys that have scheduled TimeBlocks or active due tasks
    private var scheduledDayKeys: Set<Int> {
        let cal = Calendar.current
        var keys = Set<Int>()
        for block in store.timeBlocks {
            keys.insert(Self.dayKey(for: block.startAt, calendar: cal))
        }
        for task in store.tasks where !task.isCompleted {
            if let due = task.dueDate {
                keys.insert(Self.dayKey(for: due, calendar: cal))
            }
        }
        return keys
    }

    fileprivate static func dayKey(for date: Date, calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 2026) * 10_000 + (c.month ?? 1) * 100 + (c.day ?? 1)
    }

    private var blocksForSelectedDay: [TimeBlock] {
        let cal = Calendar.current
        return store.timeBlocks
            .filter { cal.isDate($0.startAt, inSameDayAs: selectedDate) }
            .sorted { $0.startAt < $1.startAt }
    }

    private var sessionsForSelectedDay: [FocusSession] {
        let cal = Calendar.current
        return AnalyticsEngine.validSessions(
            from: store.sessions,
            minimumValidMinutes: store.preferences.minimumValidMinutes
        )
        .filter { cal.isDate($0.startedAt, inSameDayAs: selectedDate) }
        .sorted { $0.startedAt < $1.startedAt }
    }

    private var selectedDayCulturalSummary: DayCulturalSummary {
        CalendarAlmanacService.summary(for: selectedDate)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                FlatCulturalCalendarGridView(
                    selectedDate: $selectedDate,
                    displayedMonthAnchor: $displayedMonthAnchor,
                    showFullMonthGrid: showFullMonthGrid,
                    holidayMode: store.preferences.holidayDisplayMode,
                    showStatutory: store.preferences.showChineseStatutoryHolidays,
                    showAlmanacLunar: store.preferences.showChineseAlmanac,
                    scheduledDayKeys: scheduledDayKeys,
                    onSelectDay: { chosen in
                        withAnimation(.snappy(duration: 0.2)) {
                            selectedDate = chosen
                        }
                        store.triggerSelectionHaptic()
                    }
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)

                FlatCulturalAlmanacCardView(
                    summary: selectedDayCulturalSummary,
                    holidayMode: store.preferences.holidayDisplayMode,
                    showStatutory: store.preferences.showChineseStatutoryHolidays,
                    showAlmanac: store.preferences.showChineseAlmanac,
                    isExpanded: $isAlmanacExpanded
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Picker("日历布局", selection: $displayStyle) {
                    ForEach(CalendarDisplayStyle.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                if displayStyle == .timeline24h {
                    native24HourTimeline
                } else {
                    planVsActualSplitView
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(navigationDateTitle(for: selectedDate))
            .navigationBarTitleDisplayMode(.inline)
            .modifier(
                CalendarModernToolbarModifier(
                    showFullMonthGrid: $showFullMonthGrid,
                    holidayDisplayMode: Binding(
                        get: { store.preferences.holidayDisplayMode },
                        set: { store.setHolidayDisplayMode($0) }
                    ),
                    showChineseStatutoryHolidays: Binding(
                        get: { store.preferences.showChineseStatutoryHolidays },
                        set: { store.setShowChineseStatutoryHolidays($0) }
                    ),
                    showChineseAlmanac: Binding(
                        get: { store.preferences.showChineseAlmanac },
                        set: { store.setShowChineseAlmanac($0) }
                    ),
                    calendarAuthorized: eventKit.calendarAuthorized,
                    onJumpToday: {
                        let today = Calendar.current.startOfDay(for: Date())
                        withAnimation(.snappy) {
                            selectedDate = today
                            displayedMonthAnchor = today
                        }
                    },
                    onSmartSchedule: runSmartAutoSchedule,
                    onPickFromTodo: { showingPickTaskSheet = true },
                    onSyncSystemCalendar: {
                        Task {
                            let ok = await store.requestAndLoadSystemCalendar(for: selectedDate)
                            flashBanner(ok ? "已后台读取系统原生日历日程" : "请在系统设置中开启日历权限")
                        }
                    },
                    onNewBlock: { showingNewBlockSheet = true }
                )
            )
            .overlay(alignment: .top) {
                if let text = statusBanner {
                    Text(text)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .flowFlatCapsule()
                        .padding(.top, 6)
                }
            }
            .onAppear {
                displayedMonthAnchor = selectedDate
                store.refreshSystemCalendarEvents(for: selectedDate)
            }
            .onChange(of: selectedDate) { _, newDay in
                let cal = Calendar.current
                if !cal.isDate(newDay, equalTo: displayedMonthAnchor, toGranularity: .month) {
                    displayedMonthAnchor = newDay
                }
                store.refreshSystemCalendarEvents(for: newDay)
            }
            .sheet(isPresented: $showingNewBlockSheet) {
                TimeBlockEditorSheet(defaultDate: selectedDate, initialStartAt: nil, existingBlock: nil)
            }
            .sheet(item: $prefilledSlotRequest) { req in
                TimeBlockEditorSheet(defaultDate: selectedDate, initialStartAt: req.startAt, existingBlock: nil)
            }
            .sheet(item: $editingBlock) { block in
                TimeBlockEditorSheet(defaultDate: selectedDate, initialStartAt: nil, existingBlock: block)
            }
            .sheet(isPresented: $showingPickTaskSheet) {
                ScheduleFromTodoSheet(targetDate: selectedDate)
            }
        }
    }

    private func runSmartAutoSchedule() {
        let count = store.smartAutoScheduleDay(selectedDate)
        if count > 0 {
            flashBanner("已避开冲突日程，智能排入 \(count) 个黄金时间块")
        } else {
            flashBanner("当日暂无未排期的待完成事项或可用时段")
        }
    }

    // MARK: - Gesture-Interactive 24h Day Timeline (Tap Empty Hour to Create + Real-Time Conflict Outline)

    private var native24HourTimeline: some View {
        let overdueCount = store.overdueIncompleteTasks.count
        let isTodaySelected = Calendar.current.isDateInToday(selectedDate)

        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if isTodaySelected && overdueCount > 0 {
                        overdueCalendarRolloverStrip(count: overdueCount)
                            .padding(.horizontal, 16)
                    }

                    TipView(syncTip)
                        .padding(.horizontal, 16)

                    allDaySystemEventsStrip

                    HStack {
                        Text("轻点空白整点可直接新建排期 · 长按拖拽时间块调整")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                        Spacer()
                    }
                    .padding(.horizontal, 18)

                    ZStack(alignment: .topLeading) {
                        hourGridBackground

                        timedSystemEventsOverlay

                        ForEach(blocksForSelectedDay) { block in
                            DraggableTimelineBlockView(
                                block: block,
                                hourHeight: hourHeight,
                                conflictChecker: { candidateStart, candidateEnd in
                                    store.conflictTitle(
                                        startAt: candidateStart,
                                        endAt: candidateEnd,
                                        excludingBlockId: block.id
                                    )
                                },
                                onCommitUpdatedBlock: { updated in
                                    store.updateTimeBlock(updated)
                                    if let cTitle = store.conflictTitle(
                                        startAt: updated.startAt,
                                        endAt: updated.endAt,
                                        excludingBlockId: updated.id
                                    ) {
                                        flashBanner("提醒：与「\(cTitle)」存在时段重叠")
                                    }
                                },
                                onHapticSnap: {
                                    store.triggerSelectionHaptic()
                                },
                                onEdit: { editingBlock = block },
                                onStartFocus: {
                                    let linkedTask = store.tasks.first { $0.id == block.taskId }
                                    store.launchFocus(for: linkedTask, timeBlock: block)
                                },
                                onSyncAppleCalendar: {
                                    Task {
                                        do {
                                            try await store.syncBlockToAppleCalendar(block)
                                            flashBanner("已写入 iPhone 原生日历")
                                        } catch {
                                            flashBanner(error.localizedDescription)
                                        }
                                    }
                                },
                                onDelete: { store.deleteTimeBlock(block.id) }
                            )
                        }

                        // Leaf-only 60s TimelineView for current-time red indicator
                        if isTodaySelected {
                            TimelineView(.periodic(from: .now, by: 60.0)) { context in
                                let nowY = yPosition(for: context.date)
                                HStack(spacing: 0) {
                                    Spacer().frame(width: 48)
                                    Circle()
                                        .fill(FlowTheme.coral)
                                        .frame(width: 8, height: 8)
                                    Rectangle()
                                        .fill(FlowTheme.coral)
                                        .frame(height: 1.5)
                                }
                                .offset(y: nowY - 4)
                                .allowsHitTesting(false)
                            }
                        }
                    }
                    .padding(.top, 6)
                    .padding(.bottom, 40)
                }
                .padding(.top, 6)
            }
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in
                        let base = pinchBaseHourHeight ?? hourHeight
                        if pinchBaseHourHeight == nil {
                            pinchBaseHourHeight = hourHeight
                        }
                        hourHeight = min(116, max(46, base * value.magnification))
                    }
                    .onEnded { _ in
                        pinchBaseHourHeight = nil
                    }
            )
            .onAppear {
                let targetHour = Calendar.current.isDateInToday(selectedDate)
                    ? max(0, Calendar.current.component(.hour, from: Date()) - 1)
                    : 8
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    proxy.scrollTo("hour-\(targetHour)", anchor: .top)
                }
            }
        }
    }

    private func overdueCalendarRolloverStrip(count: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.uturn.forward.circle.fill")
                .font(.subheadline)
                .foregroundStyle(.primary)
            Text("有 \(count) 项逾期未完待办")
                .font(.caption.weight(.semibold))
            Spacer()
            Button {
                let res = store.rolloverOverdueTasksToToday(autoScheduleIntoFreeSlots: true)
                flashBanner("已顺延 \(res.rolledCount) 项待办并智能排入 \(res.scheduledCount) 个空闲时段")
            } label: {
                Text("顺延并排入今日")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
            }
            .flowFlatPrimaryButton(cornerRadius: 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .flowFlatCard(cornerRadius: 12)
    }

    @ViewBuilder
    private var allDaySystemEventsStrip: some View {
        let allDayEvents = store.systemCalendarEvents.filter { $0.isAllDay }
        if !allDayEvents.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(allDayEvents) { ev in
                        Label("\(ev.title)（全天 · \(ev.calendarTitle)）", systemImage: "calendar")
                            .font(.caption)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .flowFlatCapsule()
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var hourGridBackground: some View {
        let cal = Calendar.current
        return VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                HStack(alignment: .top, spacing: 10) {
                    Text(String(format: "%02d:00", hour))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 42, alignment: .trailing)
                        .offset(y: -6)

                    VStack(spacing: 0) {
                        Divider()
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if let slotStart = cal.date(bySettingHour: hour, minute: 0, second: 0, of: selectedDate) {
                            store.triggerSelectionHaptic()
                            prefilledSlotRequest = PrefilledSlotRequest(startAt: slotStart)
                        }
                    }
                }
                .frame(height: hourHeight)
                .id("hour-\(hour)")
            }
        }
    }

    private var timedSystemEventsOverlay: some View {
        let timedEvents = store.systemCalendarEvents.filter { !$0.isAllDay }
        return ForEach(timedEvents) { sysEv in
            let yOffset = yPosition(for: sysEv.startAt)
            let blockH = max(24, durationHeight(from: sysEv.startAt, to: sysEv.endAt))
            HStack(spacing: 6) {
                Image(systemName: "apple.logo")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(sysEv.title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(sysEv.calendarTitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .frame(height: blockH, alignment: .center)
            .background(Color.secondary.opacity(0.11), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(.leading, 58)
            .padding(.trailing, 16)
            .offset(y: yOffset)
        }
    }

    private func yPosition(for date: Date) -> CGFloat {
        let cal = Calendar.current
        let hr = CGFloat(cal.component(.hour, from: date))
        let min = CGFloat(cal.component(.minute, from: date))
        return (hr + min / 60.0) * hourHeight
    }

    private func durationHeight(from start: Date, to end: Date) -> CGFloat {
        let mins = max(15.0, end.timeIntervalSince(start) / 60.0)
        return CGFloat(mins / 60.0) * hourHeight
    }

    // MARK: - Plan vs Actual Dual Column View (Pure Flat Cards)

    private var planVsActualSplitView: some View {
        let blocks = blocksForSelectedDay
        let sessions = sessionsForSelectedDay
        let plannedMinutes = blocks.reduce(0) { $0 + $1.durationMinutes }
        let actualMinutes = Int(round(Double(sessions.reduce(0) { $0 + $1.durationSeconds }) / 60.0))

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    ComparisonStatBox(
                        label: "计划排期",
                        value: FlowTheme.formatDurationMinutes(plannedMinutes),
                        sublabel: "\(blocks.count) 个时间块"
                    )
                    ComparisonStatBox(
                        label: "实际专注",
                        value: FlowTheme.formatDurationMinutes(actualMinutes),
                        sublabel: "\(sessions.count) 条会话记录"
                    )
                }

                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("计划与日程", systemImage: "calendar")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        if blocks.isEmpty && store.systemCalendarEvents.isEmpty {
                            EmptyColumnPlaceholder(text: "当日暂无排期\n可切回 24h 时间轴轻点整点排入")
                        } else {
                            ForEach(store.systemCalendarEvents) { ev in
                                VStack(alignment: .leading, spacing: 3) {
                                    Label(ev.calendarTitle, systemImage: "apple.logo")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text(ev.title)
                                        .font(.footnote.weight(.medium))
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .flowFlatCard(cornerRadius: 10)
                            }

                            ForEach(blocks) { block in
                                PlannedBlockCompactCard(
                                    block: block,
                                    onTapEdit: { editingBlock = block },
                                    onStartFocus: {
                                        let linkedTask = store.tasks.first { $0.id == block.taskId }
                                        store.launchFocus(for: linkedTask, timeBlock: block)
                                    }
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    VStack(alignment: .leading, spacing: 8) {
                        Label("实际专注轨迹", systemImage: "timer")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        if sessions.isEmpty {
                            EmptyColumnPlaceholder(text: "暂无专注流水\n完成番茄钟或补录后自动记录")
                        } else {
                            ForEach(sessions) { session in
                                ActualSessionCompactCard(session: session)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .padding(16)
        }
    }

    private func navigationDateTitle(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: date)
    }

    private func flashBanner(_ text: String) {
        withAnimation(.snappy) { statusBanner = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation(.snappy) {
                if statusBanner == text { statusBanner = nil }
            }
        }
    }
}

// MARK: - Custom Pure Flat Week & Expandable Month Calendar Grid (With Holidays, Lunar & Statutory Badges)

private struct FlatCulturalCalendarGridView: View {
    @Binding var selectedDate: Date
    @Binding var displayedMonthAnchor: Date
    let showFullMonthGrid: Bool
    let holidayMode: HolidayDisplayMode
    let showStatutory: Bool
    let showAlmanacLunar: Bool
    let scheduledDayKeys: Set<Int>
    let onSelectDay: (Date) -> Void

    private let weekdayHeaders = ["一", "二", "三", "四", "五", "六", "日"]
    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private var weekStripDays: [Date] {
        let cal = Calendar.current
        let anchor = cal.startOfDay(for: selectedDate)
        let wd = cal.component(.weekday, from: anchor)
        let offsetFromMonday = (wd + 5) % 7
        let monday = cal.date(byAdding: .day, value: -offsetFromMonday, to: anchor) ?? anchor
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
    }

    private var monthGridDays: [Date] {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: displayedMonthAnchor)
        let firstOfMonth = cal.date(from: DateComponents(year: comps.year, month: comps.month, day: 1)) ?? displayedMonthAnchor
        let wd = cal.component(.weekday, from: firstOfMonth)
        let leadingOffset = (wd + 5) % 7
        let start = cal.date(byAdding: .day, value: -leadingOffset, to: firstOfMonth) ?? firstOfMonth
        let all42 = (0..<42).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
        if all42.count == 42, !cal.isDate(all42[35], equalTo: firstOfMonth, toGranularity: .month) {
            return Array(all42.prefix(35))
        }
        return all42
    }

    var body: some View {
        VStack(spacing: 8) {
            calendarTopControlRow

            weekdayHeaderRow

            let days = showFullMonthGrid ? monthGridDays : weekStripDays
            let cal = Calendar.current
            LazyVGrid(columns: gridColumns, spacing: 5) {
                ForEach(days, id: \.self) { day in
                    let isSelected = cal.isDate(day, inSameDayAs: selectedDate)
                    let isToday = cal.isDateInToday(day)
                    let inCurrentMonth = !showFullMonthGrid || cal.isDate(day, equalTo: displayedMonthAnchor, toGranularity: .month)
                    let summary = CalendarAlmanacService.summary(for: day, calendar: cal)
                    let hasItems = scheduledDayKeys.contains(CalendarTimelineView.dayKey(for: day, calendar: cal))

                    FlatCalendarDayCellView(
                        dayNumber: summary.day,
                        subtitle: summary.cellSubtitle(mode: holidayMode, showAlmanacLunarFallback: showAlmanacLunar),
                        isPrimaryHoliday: summary.hasPrimaryHoliday(in: holidayMode),
                        statutoryStatus: showStatutory ? summary.statutoryStatus : nil,
                        isSelected: isSelected,
                        isToday: isToday,
                        isInDisplayedMonth: inCurrentMonth,
                        hasScheduledItems: hasItems,
                        onTap: { onSelectDay(day) }
                    )
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .flowFlatCard(cornerRadius: 14)
    }

    private var calendarTopControlRow: some View {
        HStack(spacing: 10) {
            Button {
                stepPeriod(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.06), in: Circle())
            }
            .buttonStyle(.plain)

            Text(headerPeriodTitle)
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(.primary)

            Button {
                stepPeriod(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.06), in: Circle())
            }
            .buttonStyle(.plain)

            Spacer()

            HStack(spacing: 4) {
                if holidayMode != .off {
                    statusMicroTag(holidayMode.shortLabel)
                }
                if showStatutory {
                    statusMicroTag("法定休班")
                }
                if showAlmanacLunar {
                    statusMicroTag("黄历")
                }
            }
        }
        .padding(.horizontal, 4)
    }

    private func statusMicroTag(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.06), in: Capsule())
    }

    private var weekdayHeaderRow: some View {
        HStack(spacing: 4) {
            ForEach(Array(weekdayHeaders.enumerated()), id: \.offset) { idx, label in
                Text(label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(idx >= 5 ? .tertiary : .secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var headerPeriodTitle: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f.string(from: showFullMonthGrid ? displayedMonthAnchor : selectedDate)
    }

    private func stepPeriod(by delta: Int) {
        let cal = Calendar.current
        withAnimation(.snappy(duration: 0.2)) {
            if showFullMonthGrid {
                if let shifted = cal.date(byAdding: .month, value: delta, to: displayedMonthAnchor) {
                    displayedMonthAnchor = shifted
                }
            } else {
                if let shifted = cal.date(byAdding: .day, value: delta * 7, to: selectedDate) {
                    selectedDate = shifted
                    displayedMonthAnchor = shifted
                }
            }
        }
    }
}

private struct FlatCalendarDayCellView: View {
    let dayNumber: Int
    let subtitle: String?
    let isPrimaryHoliday: Bool
    let statutoryStatus: StatutoryDayStatus?
    let isSelected: Bool
    let isToday: Bool
    let isInDisplayedMonth: Bool
    let hasScheduledItems: Bool
    let onTap: () -> Void

    private var numberColor: Color {
        if isSelected {
            return FlowTheme.invertedForeground
        }
        if isToday {
            return FlowTheme.coral
        }
        return .primary
    }

    private var subtitleColor: Color {
        if isSelected {
            return FlowTheme.invertedForeground.opacity(0.88)
        }
        if isPrimaryHoliday {
            return FlowTheme.inkBlue
        }
        return .secondary
    }

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 2) {
                    Text("\(dayNumber)")
                        .font(.system(size: 15, weight: (isSelected || isToday) ? .bold : .medium).monospacedDigit())
                        .foregroundStyle(numberColor)

                    Text(subtitle ?? " ")
                        .font(.system(size: 9.5, weight: isPrimaryHoliday ? .semibold : .regular))
                        .foregroundStyle(subtitleColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)

                    Circle()
                        .fill(dotColor)
                        .frame(width: 3.5, height: 3.5)
                        .padding(.top, 1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .padding(.horizontal, 2)

                if let stat = statutoryStatus {
                    Text(stat.badgeText)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(statutoryBadgeColor(stat))
                        .padding(.horizontal, 3.5)
                        .padding(.vertical, 1)
                        .background(
                            statutoryBadgeBackground(stat),
                            in: RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        )
                        .padding(.top, 2)
                        .padding(.trailing, 2)
                }
            }
            .background(
                isSelected ? Color.primary : Color.clear,
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay {
                if isToday && !isSelected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(FlowTheme.coral.opacity(0.45), lineWidth: 1)
                }
            }
            .opacity(isInDisplayedMonth ? 1.0 : 0.34)
        }
        .buttonStyle(.plain)
    }

    private var dotColor: Color {
        guard hasScheduledItems else { return .clear }
        return isSelected ? FlowTheme.invertedForeground : Color.primary.opacity(0.65)
    }

    private func statutoryBadgeColor(_ stat: StatutoryDayStatus) -> Color {
        if isSelected {
            return FlowTheme.invertedForeground
        }
        return stat == .rest ? FlowTheme.emerald : FlowTheme.coral
    }

    private func statutoryBadgeBackground(_ stat: StatutoryDayStatus) -> Color {
        if isSelected {
            return FlowTheme.invertedForeground.opacity(0.18)
        }
        return stat == .rest ? FlowTheme.emerald.opacity(0.14) : FlowTheme.coral.opacity(0.14)
    }
}

// MARK: - Pure Flat Cultural Holiday & Collapsible Traditional Chinese Almanac Card

private struct FlatCulturalAlmanacCardView: View {
    let summary: DayCulturalSummary
    let holidayMode: HolidayDisplayMode
    let showStatutory: Bool
    let showAlmanac: Bool
    @Binding var isExpanded: Bool

    private var visibleHolidays: [String] {
        summary.visibleHolidays(in: holidayMode)
    }

    private var activeStatutory: StatutoryDayStatus? {
        showStatutory ? summary.statutoryStatus : nil
    }

    var body: some View {
        if showAlmanac {
            fullAlmanacFlatCard
        } else if !visibleHolidays.isEmpty || activeStatutory != nil {
            compactHolidayOnlyFlatStrip
        }
    }

    private var compactHolidayOnlyFlatStrip: some View {
        HStack(spacing: 8) {
            if let stat = activeStatutory {
                statutoryTagPill(stat)
            }

            ForEach(visibleHolidays, id: \.self) { name in
                Text(name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FlowTheme.inkBlue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(FlowTheme.inkBlue.opacity(0.11), in: Capsule())
            }

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .flowFlatCard(cornerRadius: 12)
    }

    private var fullAlmanacFlatCard: some View {
        let alm = summary.almanac
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Text("农历\(alm.lunarMonthDayText)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)

                    Text("\(alm.yearGanzhiAndZodiac) · \(alm.monthGanzhi) · \(alm.dayGanzhi)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if let stat = activeStatutory {
                        statutoryTagPill(stat)
                    }

                    Text(alm.dutyTwelveOfficer)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Color.primary.opacity(0.08), in: Capsule())

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !visibleHolidays.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(visibleHolidays, id: \.self) { h in
                            Text(h)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(FlowTheme.inkBlue)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(FlowTheme.inkBlue.opacity(0.11), in: Capsule())
                        }
                    }
                }
            }

            HStack(spacing: 12) {
                HStack(spacing: 5) {
                    Text("宜")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(FlowTheme.emerald)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(FlowTheme.emerald.opacity(0.14), in: RoundedRectangle(cornerRadius: 4, style: .continuous))

                    Text(alm.auspiciousItems.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    Text("忌")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(FlowTheme.coral)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(FlowTheme.coral.opacity(0.14), in: RoundedRectangle(cornerRadius: 4, style: .continuous))

                    Text(alm.inauspiciousItems.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if isExpanded {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 12) {
                        Text("冲煞：\(alm.clashAndShaText)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("吉神：\(alm.luckyDirectionsText)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Text("彭祖百忌：\(alm.pengzuTabooText)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .flowFlatCard(cornerRadius: 14)
    }

    private func statutoryTagPill(_ stat: StatutoryDayStatus) -> some View {
        let isRest = (stat == .rest)
        let color = isRest ? FlowTheme.emerald : FlowTheme.coral
        return Text(isRest ? "法定休假" : "调休上班")
            .font(.caption2.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(color.opacity(0.14), in: Capsule())
    }
}

// MARK: - Top NavigationStack Toolbar (Native iOS 26 / iOS 27 Liquid Glass Toolbar Controls)

private struct CalendarModernToolbarModifier: ViewModifier {
    @Binding var showFullMonthGrid: Bool
    @Binding var holidayDisplayMode: HolidayDisplayMode
    @Binding var showChineseStatutoryHolidays: Bool
    @Binding var showChineseAlmanac: Bool
    let calendarAuthorized: Bool
    let onJumpToday: () -> Void
    let onSmartSchedule: () -> Void
    let onPickFromTodo: () -> Void
    let onSyncSystemCalendar: () -> Void
    let onNewBlock: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button("今天", action: onJumpToday)
                    Button {
                        withAnimation(.snappy(duration: 0.22)) {
                            showFullMonthGrid.toggle()
                        }
                    } label: {
                        Image(systemName: showFullMonthGrid ? "calendar.circle.fill" : "calendar.circle")
                    }
                    .accessibilityLabel("切换周视图与全月网格")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    culturalSwitchMenu
                    Button(action: onSmartSchedule) {
                        Image(systemName: "wand.and.stars")
                    }
                    .accessibilityLabel("智能排期")
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItemGroup(placement: .topBarTrailing) {
                    actionsMenu
                    Button(action: onNewBlock) {
                        Image(systemName: "plus")
                    }
                }
            }
        } else {
            content.toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button("今天", action: onJumpToday)
                    Button {
                        withAnimation(.snappy(duration: 0.22)) {
                            showFullMonthGrid.toggle()
                        }
                    } label: {
                        Image(systemName: showFullMonthGrid ? "calendar.circle.fill" : "calendar.circle")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    culturalSwitchMenu
                    Button(action: onSmartSchedule) {
                        Image(systemName: "wand.and.stars")
                    }
                    actionsMenu
                    Button(action: onNewBlock) {
                        Image(systemName: "plus")
                    }
                }
            }
        }
    }

    private var culturalSwitchMenu: some View {
        Menu {
            Picker("节日显示切换", selection: $holidayDisplayMode) {
                ForEach(HolidayDisplayMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }

            Divider()

            Toggle("中国法定节假日（休 / 班）", isOn: $showChineseStatutoryHolidays)
            Toggle("传统黄历（农历 / 宜忌 / 节气）", isOn: $showChineseAlmanac)
        } label: {
            Image(systemName: "globe.asia.australia")
        }
        .accessibilityLabel("节日、法定调休与黄历显示设置")
    }

    private var actionsMenu: some View {
        Menu {
            Button(action: onSmartSchedule) {
                Label("一键智能排期（避开系统日程）", systemImage: "wand.and.stars")
            }
            Button(action: onPickFromTodo) {
                Label("从待办手动挑选排入", systemImage: "checklist")
            }
            Divider()
            Button(action: onSyncSystemCalendar) {
                Label(
                    calendarAuthorized ? "刷新系统原生日历日程" : "连接 iPhone 原生日历",
                    systemImage: "apple.logo"
                )
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }
}

private func timeRangeString(start: Date, end: Date) -> String {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return "\(f.string(from: start))–\(f.string(from: end))"
}

/// High-performance 120fps draggable & resizable timeline card using pure flat surface styling + real-time overlap outline.
private struct DraggableTimelineBlockView: View {
    let block: TimeBlock
    let hourHeight: CGFloat
    let conflictChecker: (Date, Date) -> String?
    let onCommitUpdatedBlock: (TimeBlock) -> Void
    let onHapticSnap: () -> Void
    let onEdit: () -> Void
    let onStartFocus: () -> Void
    let onSyncAppleCalendar: () -> Void
    let onDelete: () -> Void

    @State private var moveDeltaMinutes: Int = 0
    @State private var resizeDeltaMinutes: Int = 0
    @State private var isInteracting: Bool = false

    private var previewStart: Date {
        block.startAt.addingTimeInterval(TimeInterval(moveDeltaMinutes * 60))
    }

    private var previewEnd: Date {
        let rawEnd = block.endAt.addingTimeInterval(TimeInterval((moveDeltaMinutes + resizeDeltaMinutes) * 60))
        return max(previewStart.addingTimeInterval(15 * 60), rawEnd)
    }

    private var activeConflictTitle: String? {
        conflictChecker(previewStart, previewEnd)
    }

    private var yOffset: CGFloat {
        let cal = Calendar.current
        let hr = CGFloat(cal.component(.hour, from: previewStart))
        let min = CGFloat(cal.component(.minute, from: previewStart))
        return (hr + min / 60.0) * hourHeight
    }

    private var cardHeight: CGFloat {
        let mins = max(15.0, previewEnd.timeIntervalSince(previewStart) / 60.0)
        return max(34, CGFloat(mins / 60.0) * hourHeight)
    }

    var body: some View {
        let conflict = activeConflictTitle
        let hasConflict = (conflict != nil)

        ZStack(alignment: .bottom) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(hasConflict ? FlowTheme.coral : Color.primary)
                    .frame(width: 3.5)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(block.title)
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                        if hasConflict {
                            Text("冲突")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(FlowTheme.coral)
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 1)
                                .background(FlowTheme.coral.opacity(0.14), in: Capsule())
                        } else if block.syncedCalendarEventIdentifier != nil {
                            Image(systemName: "checkmark.icloud")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if cardHeight >= 44 || isInteracting {
                        if let cTitle = conflict, isInteracting {
                            Text("\(timeRangeString(start: previewStart, end: previewEnd)) · 与「\(cTitle)」重叠")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundStyle(FlowTheme.coral)
                                .lineLimit(1)
                        } else {
                            Text("\(timeRangeString(start: previewStart, end: previewEnd)) · \(block.category)")
                                .font(.caption2.monospacedDigit().weight(isInteracting ? .bold : .regular))
                                .foregroundStyle(isInteracting ? .primary : .secondary)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 4)

                Button(action: onStartFocus) {
                    Image(systemName: "play.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(height: cardHeight)
            .flowFlatCard(cornerRadius: 11, hasBorder: false)
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        hasConflict
                            ? FlowTheme.coral.opacity(0.85)
                            : Color.primary.opacity(isInteracting ? 0.36 : 0.08),
                        style: StrokeStyle(
                            lineWidth: (hasConflict || isInteracting) ? 1.3 : 0.6,
                            dash: hasConflict ? [5, 3] : []
                        )
                    )
            )
            .onTapGesture(perform: onEdit)
            .gesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { value in
                        isInteracting = true
                        let rawMinutes = Int(round((value.translation.height / max(30, hourHeight)) * 60.0))
                        let snapped = (rawMinutes / 15) * 15
                        if snapped != moveDeltaMinutes {
                            moveDeltaMinutes = snapped
                            onHapticSnap()
                        }
                    }
                    .onEnded { _ in
                        commitGestureIfNeeded()
                    }
            )

            // Bottom Resize Handle (15-min duration snap)
            Capsule()
                .fill((hasConflict ? FlowTheme.coral : Color.primary).opacity(0.24))
                .frame(width: 28, height: 4)
                .padding(.bottom, 3)
                .contentShape(Rectangle().inset(by: -10))
                .highPriorityGesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { value in
                            isInteracting = true
                            let rawMinutes = Int(round((value.translation.height / max(30, hourHeight)) * 60.0))
                            let snapped = (rawMinutes / 15) * 15
                            if snapped != resizeDeltaMinutes {
                                resizeDeltaMinutes = snapped
                                onHapticSnap()
                            }
                        }
                        .onEnded { _ in
                            commitGestureIfNeeded()
                        }
                )
        }
        .scaleEffect(isInteracting ? 1.012 : 1.0)
        .zIndex(isInteracting ? 5 : 1)
        .padding(.leading, 58)
        .padding(.trailing, 16)
        .offset(y: max(0, yOffset))
        .contextMenu {
            Button(action: onStartFocus) {
                Label("以此时间块开始专注", systemImage: "timer")
            }
            Button(action: onSyncAppleCalendar) {
                Label("同步写入 iPhone 原生日历", systemImage: "calendar.badge.plus")
            }
            Button(action: onEdit) {
                Label("编辑时间块", systemImage: "pencil")
            }
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label("删除时间块", systemImage: "trash")
            }
        }
    }

    private func commitGestureIfNeeded() {
        defer {
            moveDeltaMinutes = 0
            resizeDeltaMinutes = 0
            isInteracting = false
        }
        guard moveDeltaMinutes != 0 || resizeDeltaMinutes != 0 else { return }
        var updated = block
        updated.startAt = previewStart
        updated.endAt = previewEnd
        onCommitUpdatedBlock(updated)
    }
}

private struct ComparisonStatBox: View {
    let label: String
    let value: String
    let sublabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(.primary)
            Text(sublabel)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .flowFlatCard(cornerRadius: 12)
    }
}

private struct EmptyColumnPlaceholder: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 28)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .foregroundStyle(Color.secondary.opacity(0.28))
            )
    }
}

private struct PlannedBlockCompactCard: View {
    let block: TimeBlock
    let onTapEdit: () -> Void
    let onStartFocus: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(timeRangeString(start: block.startAt, end: block.endAt))
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(action: onStartFocus) {
                    Image(systemName: "play.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }

            Text(block.title)
                .font(.footnote.weight(.medium))
                .lineLimit(2)

            Text("\(block.category) · \(block.durationMinutes)分")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .flowFlatCard(cornerRadius: 11)
        .onTapGesture(perform: onTapEdit)
    }
}

private struct ActualSessionCompactCard: View {
    let session: FocusSession

    var body: some View {
        let mins = max(1, Int(round(Double(session.durationSeconds) / 60.0)))
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(timeRangeString(start: session.startedAt, end: session.endedAt))
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                if let rating = session.focusRating {
                    Text(String(repeating: "★", count: rating))
                        .font(.caption2)
                        .foregroundStyle(.primary)
                } else {
                    Text(session.isManualEntry ? "补录" : (session.status == .completed ? "完成" : "中断"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Text(session.taskTitleSnapshot)
                .font(.footnote.weight(.medium))
                .lineLimit(2)

            Text("\(session.categorySnapshot) · 实专注 \(mins)分")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .flowFlatCard(cornerRadius: 11)
    }
}

struct ScheduleFromTodoSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let targetDate: Date

    private var availableTasks: [TaskItem] {
        store.tasks.filter { !$0.isCompleted }
    }

    var body: some View {
        NavigationStack {
            List {
                if availableTasks.isEmpty {
                    Text("当前没有待排期的未完成任务")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(availableTasks) { task in
                        Button {
                            store.scheduleTaskIntoNextAvailableSlot(task, on: targetDate)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(task.title)
                                        .foregroundStyle(.primary)
                                    Text("\(task.category) · 预估 \(task.estimatedPomodoros * store.preferences.focusMinutes) 分钟")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "plus.circle")
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("从待办排入日程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct TimeBlockEditorSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let defaultDate: Date
    let initialStartAt: Date?
    let existingBlock: TimeBlock?

    @State private var title: String = ""
    @State private var selectedTaskId: UUID? = nil
    @State private var category: String = "核心专注"
    @State private var startAt: Date = Date()
    @State private var endAt: Date = Date().addingTimeInterval(50 * 60)
    @State private var notes: String = ""
    @State private var writeToAppleCalendar: Bool = false

    init(defaultDate: Date, initialStartAt: Date? = nil, existingBlock: TimeBlock?) {
        self.defaultDate = defaultDate
        self.initialStartAt = initialStartAt
        self.existingBlock = existingBlock
    }

    private var previewConflict: String? {
        store.conflictTitle(startAt: startAt, endAt: endAt, excludingBlockId: existingBlock?.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("绑定待办（可选）") {
                    Picker("关联任务", selection: $selectedTaskId) {
                        Text("独立日程（不绑定待办）").tag(UUID?.none)
                        ForEach(store.tasks.filter { !$0.isCompleted || $0.id == selectedTaskId }) { task in
                            Text(task.title).tag(UUID?.some(task.id))
                        }
                    }
                    .onChange(of: selectedTaskId) { _, newId in
                        if let id = newId, let matched = store.tasks.first(where: { $0.id == id }) {
                            title = matched.title
                            category = matched.category
                            let estMins = max(25, matched.estimatedPomodoros * store.preferences.focusMinutes)
                            endAt = startAt.addingTimeInterval(TimeInterval(min(150, estMins) * 60))
                        }
                    }
                }

                Section {
                    TextField("标题", text: $title)
                    Picker("分类", selection: $category) {
                        ForEach(store.categories, id: \.self) { cat in
                            Text(cat).tag(cat)
                        }
                    }
                    DatePicker("开始", selection: $startAt, displayedComponents: [.date, .hourAndMinute])
                        .onChange(of: startAt) { oldVal, newVal in
                            let prevDur = max(15 * 60, endAt.timeIntervalSince(oldVal))
                            endAt = newVal.addingTimeInterval(prevDur)
                        }
                    DatePicker("结束", selection: $endAt, in: startAt.addingTimeInterval(15 * 60)..., displayedComponents: [.date, .hourAndMinute])
                    TextField("备注", text: $notes)
                } header: {
                    Text("时间块内容")
                } footer: {
                    if let cTitle = previewConflict {
                        Text("提示：当前时段与「\(cTitle)」重叠，保存后将在时间轴以虚线红框提示。")
                            .foregroundStyle(FlowTheme.coral)
                    }
                }

                Section("苹果系统日历同步") {
                    Toggle("同时写入 iPhone 原生“日历”App", isOn: $writeToAppleCalendar)
                }

                if let block = existingBlock {
                    Section {
                        Button(role: .destructive) {
                            store.deleteTimeBlock(block.id)
                            dismiss()
                        } label: {
                            Text("删除此时间块")
                        }
                    }
                }
            }
            .navigationTitle(existingBlock == nil ? "新建时间块" : "编辑时间块")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saveBlock()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let b = existingBlock {
                    title = b.title
                    selectedTaskId = b.taskId
                    category = b.category
                    startAt = b.startAt
                    endAt = b.endAt
                    notes = b.notes
                    writeToAppleCalendar = (b.syncedCalendarEventIdentifier != nil)
                } else if let prefilled = initialStartAt {
                    startAt = prefilled
                    endAt = prefilled.addingTimeInterval(TimeInterval(max(25, store.preferences.focusMinutes) * 60))
                    category = store.categories.first ?? "核心专注"
                    writeToAppleCalendar = store.preferences.autoWriteBlocksToSystemCalendar
                } else {
                    let cal = Calendar.current
                    let start = cal.date(bySettingHour: 9, minute: 0, second: 0, of: defaultDate) ?? defaultDate
                    startAt = start
                    endAt = start.addingTimeInterval(50 * 60)
                    category = store.categories.first ?? "核心专注"
                    writeToAppleCalendar = store.preferences.autoWriteBlocksToSystemCalendar
                }
            }
        }
    }

    private func saveBlock() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if var existing = existingBlock {
            existing.title = trimmed
            existing.taskId = selectedTaskId
            existing.category = category
            existing.startAt = startAt
            existing.endAt = max(endAt, startAt.addingTimeInterval(15 * 60))
            existing.notes = notes
            store.updateTimeBlock(existing)
            if writeToAppleCalendar {
                Task { try? await store.syncBlockToAppleCalendar(existing) }
            }
        } else {
            let block = TimeBlock(
                title: trimmed,
                taskId: selectedTaskId,
                category: category,
                startAt: startAt,
                endAt: max(endAt, startAt.addingTimeInterval(15 * 60)),
                notes: notes
            )
            store.addTimeBlock(block)
            if writeToAppleCalendar {
                Task { try? await store.syncBlockToAppleCalendar(block) }
            }
        }
    }
}
