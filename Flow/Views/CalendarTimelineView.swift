import SwiftUI
import UIKit
import TipKit

private enum CalendarDisplayStyle: String, CaseIterable, Identifiable {
    case timeline24h = "24h 时间轴"
    case planVsActual = "计划 vs 实际"

    var id: String { rawValue }
}

struct CalendarTimelineView: View {
    @Environment(FlowStore.self) private var store

    @State private var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var displayStyle: CalendarDisplayStyle = .timeline24h
    @State private var showGraphicalMonthPicker: Bool = false
    @State private var showingNewBlockSheet = false
    @State private var showingPickTaskSheet = false
    @State private var editingBlock: TimeBlock?
    @State private var statusBanner: String?

    /// Pinch-to-zoom timeline hour density (46pt ... 116pt per hour)
    @State private var hourHeight: CGFloat = 64
    @State private var pinchBaseHourHeight: CGFloat?

    private let syncTip = CalendarNativeSyncTip()
    private let eventKit = EventKitService.shared

    private var weekDays: [Date] {
        let cal = Calendar.current
        let center = cal.startOfDay(for: selectedDate)
        return (-3...3).compactMap { cal.date(byAdding: .day, value: $0, to: center) }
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

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if showGraphicalMonthPicker {
                    DatePicker(
                        "选择日期",
                        selection: $selectedDate,
                        displayedComponents: [.date]
                    )
                    .datePickerStyle(.graphical)
                    .padding(.horizontal, 12)
                    .background(Color(uiColor: .secondarySystemGroupedBackground))
                    .transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    compactWeekHeader
                }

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
            .navigationTitle(monthTitle(for: selectedDate))
            .navigationBarTitleDisplayMode(.inline)
            .modifier(
                CalendarModernToolbarModifier(
                    showGraphicalMonthPicker: $showGraphicalMonthPicker,
                    calendarAuthorized: eventKit.calendarAuthorized,
                    onJumpToday: {
                        withAnimation(.snappy) {
                            selectedDate = Calendar.current.startOfDay(for: Date())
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
                        .flowGlassCapsule()
                        .padding(.top, 6)
                }
            }
            .onAppear {
                store.refreshSystemCalendarEvents(for: selectedDate)
            }
            .onChange(of: selectedDate) { _, newDay in
                store.refreshSystemCalendarEvents(for: newDay)
            }
            .sheet(isPresented: $showingNewBlockSheet) {
                TimeBlockEditorSheet(defaultDate: selectedDate, existingBlock: nil)
            }
            .sheet(item: $editingBlock) { block in
                TimeBlockEditorSheet(defaultDate: selectedDate, existingBlock: block)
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

    private var compactWeekHeader: some View {
        let cal = Calendar.current
        return HStack(spacing: 6) {
            ForEach(weekDays, id: \.self) { day in
                let isSelected = cal.isDate(day, inSameDayAs: selectedDate)
                let isToday = cal.isDateInToday(day)
                let hasBlock = store.timeBlocks.contains { cal.isDate($0.startAt, inSameDayAs: day) }

                Button {
                    selectedDate = day
                } label: {
                    VStack(spacing: 5) {
                        Text(shortWeekday(for: day))
                            .font(.caption2)
                            .foregroundStyle(isSelected ? FlowTheme.invertedForeground.opacity(0.8) : .secondary)

                        Text("\(cal.component(.day, from: day))")
                            .font(.subheadline.monospacedDigit().weight(isSelected || isToday ? .bold : .regular))
                            .foregroundStyle(
                                isSelected
                                    ? FlowTheme.invertedForeground
                                    : (isToday ? FlowTheme.coral : .primary)
                            )

                        Circle()
                            .fill(isSelected ? FlowTheme.invertedForeground : (hasBlock ? Color.primary : Color.clear))
                            .frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        isSelected
                            ? Color.primary
                            : Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: - Gesture-Interactive 24h Day Timeline (Drag, Resize & Pinch-to-Zoom)

    private var native24HourTimeline: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    TipView(syncTip)
                        .padding(.horizontal, 16)

                    allDaySystemEventsStrip

                    ZStack(alignment: .topLeading) {
                        hourGridBackground

                        timedSystemEventsOverlay

                        ForEach(blocksForSelectedDay) { block in
                            DraggableTimelineBlockView(
                                block: block,
                                hourHeight: hourHeight,
                                onCommitUpdatedBlock: { updated in
                                    store.updateTimeBlock(updated)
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
                        if Calendar.current.isDateInToday(selectedDate) {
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
                    .padding(.top, 10)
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
                            .flowGlassCapsule()
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var hourGridBackground: some View {
        VStack(spacing: 0) {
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
            .background(Color.secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: 8))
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

    // MARK: - Plan vs Actual Dual Column View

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
                            EmptyColumnPlaceholder(text: "当日暂无排期\n可点击右上角✨一键智能排期")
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
                                .flowGlassCard(cornerRadius: 10)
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
                            EmptyColumnPlaceholder(text: "暂无专注流水\n完成番茄钟后自动记录")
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

    private func monthTitle(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: date)
    }

    private func shortWeekday(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "EEE"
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

// MARK: - iOS 26 / iOS 27 Toolbar with Smart Auto-Schedule & ToolbarSpacer

private struct CalendarModernToolbarModifier: ViewModifier {
    @Binding var showGraphicalMonthPicker: Bool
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
                        withAnimation(.snappy) { showGraphicalMonthPicker.toggle() }
                    } label: {
                        Image(systemName: showGraphicalMonthPicker ? "calendar.circle.fill" : "calendar.circle")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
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
                        withAnimation(.snappy) { showGraphicalMonthPicker.toggle() }
                    } label: {
                        Image(systemName: showGraphicalMonthPicker ? "calendar.circle.fill" : "calendar.circle")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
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

/// High-performance 120fps draggable & resizable timeline card: mutates local @State during gesture and commits once onEnded.
private struct DraggableTimelineBlockView: View {
    let block: TimeBlock
    let hourHeight: CGFloat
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
        ZStack(alignment: .bottom) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.primary)
                    .frame(width: 3.5)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(block.title)
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                        if block.syncedCalendarEventIdentifier != nil {
                            Image(systemName: "checkmark.icloud")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if cardHeight >= 44 || isInteracting {
                        Text("\(timeRangeString(start: previewStart, end: previewEnd)) · \(block.category)")
                            .font(.caption2.monospacedDigit().weight(isInteracting ? .bold : .regular))
                            .foregroundStyle(isInteracting ? .primary : .secondary)
                            .lineLimit(1)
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
            .flowGlassCard(cornerRadius: 11, interactive: true)
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.primary.opacity(isInteracting ? 0.38 : 0.10), lineWidth: isInteracting ? 1.4 : 0.8)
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
                .fill(Color.primary.opacity(0.24))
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
        .scaleEffect(isInteracting ? 1.015 : 1.0)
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
        .flowGlassCard(cornerRadius: 12)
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
                RoundedRectangle(cornerRadius: 12)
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
        .flowGlassCard(cornerRadius: 11)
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
                    Text(session.status == .completed ? "完成" : "中断")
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
        .flowGlassCard(cornerRadius: 11)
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
    let existingBlock: TimeBlock?

    @State private var title: String = ""
    @State private var selectedTaskId: UUID?
    @State private var category: String = "核心专注"
    @State private var startAt: Date = Date()
    @State private var endAt: Date = Date().addingTimeInterval(50 * 60)
    @State private var notes: String = ""
    @State private var writeToAppleCalendar: Bool = false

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
                        }
                    }
                }

                Section("时间块内容") {
                    TextField("标题", text: $title)
                    Picker("分类", selection: $category) {
                        ForEach(store.categories, id: \.self) { cat in
                            Text(cat).tag(cat)
                        }
                    }
                    DatePicker("开始", selection: $startAt, displayedComponents: [.date, .hourAndMinute])
                    DatePicker("结束", selection: $endAt, in: startAt.addingTimeInterval(15 * 60)..., displayedComponents: [.date, .hourAndMinute])
                    TextField("备注", text: $notes)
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
                } else {
                    let cal = Calendar.current
                    let start = cal.date(bySettingHour: 9, minute: 0, second: 0, of: defaultDate) ?? defaultDate
                    startAt = start
                    endAt = start.addingTimeInterval(50 * 60)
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
