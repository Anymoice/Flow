import SwiftUI
import UIKit
import TipKit

struct PomodoroView: View {
    @Environment(FlowStore.self) private var store
    @State private var showingTaskPicker = false
    @State private var showingScratchpadSheet = false
    @State private var showingManualEntrySheet = false
    @State private var showingStrictAbortConfirm = false
    @State private var bannerMessage: String?

    private let liveActivityTip = FocusLiveActivityTip()

    private var boundTask: TaskItem? {
        guard let tid = store.activeTimer.selectedTaskId else { return nil }
        return store.tasks.first { $0.id == tid }
    }

    private var canExtendPomodoro: Bool {
        guard store.activeTimer.mode == .pomodoro else { return false }
        return store.activeTimer.phase == .focusing
            || (store.activeTimer.phase == .paused && store.activeTimer.phaseBeforePause == .focusing)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    TipView(liveActivityTip)
                        .padding(.horizontal, 20)

                    if store.activeTimer.phase == .idle {
                        VStack(spacing: 10) {
                            Picker("专注模式", selection: Binding(
                                get: { store.activeTimer.mode },
                                set: { store.setTimerMode($0) }
                            )) {
                                ForEach(FocusMode.allCases) { mode in
                                    Text(mode.label).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                            .padding(.horizontal, 24)

                            if store.activeTimer.mode == .pomodoro {
                                flatFocusScenePresetRow
                            }
                        }
                    }

                    taskBindingCapsuleButton

                    // Leaf-scoped TimelineView inside ChronographLiveDialView prevents parent ScrollView redraws!
                    ChronographLiveDialView(
                        activeTimer: store.activeTimer,
                        focusUnitMinutes: store.preferences.focusMinutes,
                        liveActivityEnabled: store.preferences.liveActivityEnabled,
                        strictImmersionEnabled: store.preferences.strictImmersionEnabled,
                        boundTask: boundTask,
                        completedPomodoros: boundTask.map { store.completedPomodorosCount(for: $0.id) } ?? 0
                    )
                    .padding(.vertical, 6)

                    statusAndCycleRow

                    flatFocusControlButtons

                    quickUtilityPillsRow

                    ambientAudioControlStrip

                    recentTodaySessionsList
                }
                .padding(.vertical, 12)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("专注")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        store.isDeskClockPresented = true
                    } label: {
                        Image(systemName: "rectangle.landscape.rotate")
                    }
                    .accessibilityLabel("横屏桌面常亮时钟")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    focusPresetAndSoundMenu
                }
            }
            .overlay(alignment: .top) {
                if let msg = bannerMessage {
                    Text(msg)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .flowFlatCapsule()
                        .padding(.top, 6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .sheet(isPresented: $showingTaskPicker) {
                FocusTaskPickerSheet()
            }
            .sheet(isPresented: $showingScratchpadSheet) {
                FocusScratchpadSheet()
            }
            .sheet(isPresented: $showingManualEntrySheet) {
                ManualFocusSessionEntrySheet { mins in
                    flashNotice("已补录 \(mins) 分钟专注并同步更新统计与徽章")
                }
            }
            .alert("严格深潜保护中", isPresented: $showingStrictAbortConfirm) {
                Button("继续保持心流", role: .cancel) {}
                Button("确认提前结束", role: .destructive) {
                    store.finishOrStopActiveTimer(markCompleted: false)
                }
            } message: {
                Text("当前已专注超过 3 分钟。提前结束将被记为中途停止，确定要中断本轮专注吗？")
            }
        }
    }

    private func flashNotice(_ text: String) {
        withAnimation(.snappy) { bannerMessage = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation(.snappy) {
                if bannerMessage == text { bannerMessage = nil }
            }
        }
    }

    private var flatFocusScenePresetRow: some View {
        let matched = store.preferences.matchedScenePreset
        return HStack(spacing: 8) {
            ForEach(FocusScenePreset.allCases) { preset in
                let isSelected = (matched == preset)
                Button {
                    store.applyFocusScenePreset(preset)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: preset.symbolName)
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(preset.title)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? FlowTheme.invertedForeground : .primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity)
                    .background(
                        isSelected ? Color.primary : Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay {
                        if !isSelected {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24)
    }

    private var focusPresetAndSoundMenu: some View {
        Menu {
            Section("专注场景方案一键速切") {
                ForEach(FocusScenePreset.allCases) { preset in
                    Button {
                        store.applyFocusScenePreset(preset)
                    } label: {
                        HStack {
                            Label(preset.title, systemImage: preset.symbolName)
                            if store.preferences.matchedScenePreset == preset {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .disabled(store.activeTimer.phase != .idle)
                }
            }

            Section("心流护航与补录") {
                Toggle(
                    "严格深潜模式（防误触退出+后台拉回）",
                    isOn: Binding(
                        get: { store.preferences.strictImmersionEnabled },
                        set: {
                            var p = store.preferences
                            p.strictImmersionEnabled = $0
                            store.updatePreferences(p)
                        }
                    )
                )

                Button {
                    showingManualEntrySheet = true
                } label: {
                    Label("手动补录专注流水", systemImage: "clock.badge.checkmark")
                }
            }

            Section("白噪音音色（0.8s 柔和淡入淡出）") {
                Picker("环境音", selection: Binding(
                    get: { store.preferences.ambientPreset },
                    set: { store.setAmbientPreset($0) }
                )) {
                    ForEach(AmbientSoundPreset.allCases) { preset in
                        Label(preset.label, systemImage: preset.symbolName)
                            .tag(preset)
                    }
                }
            }

            Section("自定义单轮时长") {
                ForEach([15, 25, 35, 45, 60, 90], id: \.self) { mins in
                    Button {
                        var prefs = store.preferences
                        prefs.focusMinutes = mins
                        store.updatePreferences(prefs)
                    } label: {
                        HStack {
                            Text("\(mins) 分钟")
                            if store.preferences.focusMinutes == mins {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                    .disabled(store.activeTimer.phase != .idle)
                }
            }

            Divider()

            Button {
                store.isDeskClockPresented = true
            } label: {
                Label("开启全屏常亮桌面时钟", systemImage: "deskclock")
            }
        } label: {
            Image(systemName: store.preferences.ambientPreset == .off ? "waveform.circle" : "waveform.circle.fill")
        }
    }

    private var taskBindingCapsuleButton: some View {
        Button {
            showingTaskPicker = true
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color.primary)
                    .frame(width: 7, height: 7)

                Text(boundTask?.title ?? "即兴专注 · 完成后可评分归属")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .flowFlatCapsule()
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
    }

    private var statusAndCycleRow: some View {
        let total = max(2, store.preferences.cyclesBeforeLongBreak)
        let currentCycleInGroup = store.activeTimer.completedFocusCycles % total
        return HStack(spacing: 8) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index < currentCycleInGroup ? Color.primary : Color.primary.opacity(0.14))
                    .frame(width: index < currentCycleInGroup ? 20 : 8, height: 5)
            }
            Text("循环 \(currentCycleInGroup)/\(total)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            if store.preferences.strictImmersionEnabled {
                Text("· 严格深潜")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.primary)
            }
        }
    }

    @ViewBuilder
    private var flatFocusControlButtons: some View {
        switch store.activeTimer.phase {
        case .idle:
            Button {
                store.startTimerPhase()
            } label: {
                Label("开始专注", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .flowFlatPrimaryButton(cornerRadius: 14)
            .padding(.horizontal, 32)

        case .focusing:
            HStack(spacing: 10) {
                Button {
                    store.pauseTimer()
                } label: {
                    Label("暂停", systemImage: "pause.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .flowFlatSecondaryButton(cornerRadius: 14)

                if canExtendPomodoro {
                    Button {
                        if store.extendActiveFocus(byMinutes: 5) {
                            flashNotice("心流已续杯 +5 分钟（灵动岛已同步）")
                        }
                    } label: {
                        Text("+5m")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                    }
                    .flowFlatSecondaryButton(cornerRadius: 14)
                    .accessibilityLabel("延长本轮专注 5 分钟")
                }

                Button {
                    store.finishOrStopActiveTimer(markCompleted: true)
                } label: {
                    Label("完成本轮", systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .flowFlatPrimaryButton(cornerRadius: 14)
            }
            .padding(.horizontal, 24)

        case .paused:
            HStack(spacing: 10) {
                Button {
                    store.resumeTimer()
                } label: {
                    Label("继续", systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .flowFlatPrimaryButton(cornerRadius: 14)

                if canExtendPomodoro {
                    Button {
                        if store.extendActiveFocus(byMinutes: 5) {
                            flashNotice("已延长本轮目标时长 +5 分钟")
                        }
                    } label: {
                        Text("+5m")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                    }
                    .flowFlatSecondaryButton(cornerRadius: 14)
                }

                Button(role: .destructive) {
                    if store.isStrictImmersionLocked() {
                        showingStrictAbortConfirm = true
                    } else {
                        store.finishOrStopActiveTimer(markCompleted: false)
                    }
                } label: {
                    Label("结束", systemImage: store.isStrictImmersionLocked() ? "lock.fill" : "xmark")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .flowFlatSecondaryButton(cornerRadius: 14)
            }
            .padding(.horizontal, 24)

        case .shortBreak, .longBreak:
            HStack(spacing: 12) {
                Button {
                    store.pauseTimer()
                } label: {
                    Label("暂停休息", systemImage: "pause.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .flowFlatSecondaryButton(cornerRadius: 14)

                Button {
                    store.skipBreak()
                } label: {
                    Label("跳过休息", systemImage: "forward.end.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .flowFlatPrimaryButton(cornerRadius: 14)
            }
            .padding(.horizontal, 28)
        }
    }

    private var quickUtilityPillsRow: some View {
        let pendingNotesCount = store.scratchpadEntries.filter { !$0.convertedToTask }.count
        return HStack(spacing: 8) {
            Button {
                showingScratchpadSheet = true
            } label: {
                Label(
                    pendingNotesCount > 0 ? "闪念速记 (\(pendingNotesCount))" : "闪念速记",
                    systemImage: "note.text.badge.plus"
                )
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .flowFlatSecondaryButton(cornerRadius: 10)

            Button {
                showingManualEntrySheet = true
            } label: {
                Label("补录专注", systemImage: "clock.badge.checkmark")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            .flowFlatSecondaryButton(cornerRadius: 10)

            Button {
                store.isDeskClockPresented = true
            } label: {
                Label("常亮桌面钟", systemImage: "deskclock")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            .flowFlatSecondaryButton(cornerRadius: 10)
        }
        .padding(.horizontal, 16)
    }

    private var ambientAudioControlStrip: some View {
        VStack(spacing: 10) {
            HStack {
                Label("原生合成白噪音 · 休息自动淡出", systemImage: store.preferences.ambientPreset.symbolName)
                    .font(.footnote.weight(.medium))
                Spacer()
                Picker("白噪音", selection: Binding(
                    get: { store.preferences.ambientPreset },
                    set: { store.setAmbientPreset($0) }
                )) {
                    ForEach(AmbientSoundPreset.allCases) { preset in
                        Text(preset.label).tag(preset)
                    }
                }
                .pickerStyle(.menu)
            }

            if store.preferences.ambientPreset != .off {
                HStack(spacing: 10) {
                    Image(systemName: "speaker.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { store.preferences.ambientVolume },
                            set: { store.setAmbientVolume($0) }
                        ),
                        in: 0.05...1.0
                    )
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .flowFlatCard(cornerRadius: 14)
        .padding(.horizontal, 20)
    }

    private var recentTodaySessionsList: some View {
        let cal = Calendar.current
        let todayList = store.sessions.filter { cal.isDateInToday($0.startedAt) }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("今日专注流水")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    showingManualEntrySheet = true
                } label: {
                    Text("+ 补录")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                Text("· \(todayList.count) 条")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if todayList.isEmpty {
                Text("暂无今日流水，点击开始专注（或忘记开计时点击“+ 补录”）将同步写入统计与灵动岛。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .flowFlatCard(cornerRadius: 12)
            } else {
                ForEach(todayList.prefix(6)) { session in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color.primary)
                                .frame(width: 6, height: 6)
                            Text(session.taskTitleSnapshot)
                                .font(.footnote.weight(.medium))
                                .lineLimit(1)
                            if session.isManualEntry {
                                Text("补录")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Color.primary.opacity(0.07), in: Capsule())
                            }
                            Spacer()
                            if let rating = session.focusRating {
                                Text(String(repeating: "★", count: rating))
                                    .font(.caption2)
                            }
                            Text("\(max(1, Int(round(Double(session.durationSeconds) / 60.0)))) 分钟")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        if !session.reflectionNote.isEmpty {
                            Text(session.reflectionNote)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.leading, 14)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .flowFlatCard(cornerRadius: 12)
                    .contextMenu {
                        Button(role: .destructive) {
                            store.deleteFocusSession(session.id)
                        } label: {
                            Label("删除该条流水", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
    }
}

/// Isolated 1Hz dial view: static watch ticks are drawn once in a non-ticking background layer,
/// while TimelineView updates ONLY the trim arc and digits when the timer is actively running!
private struct ChronographLiveDialView: View {
    let activeTimer: ActiveTimerSnapshot
    let focusUnitMinutes: Int
    let liveActivityEnabled: Bool
    let strictImmersionEnabled: Bool
    let boundTask: TaskItem?
    let completedPomodoros: Int

    private var isTicking: Bool {
        activeTimer.phase == .focusing || activeTimer.phase.isBreak
    }

    var body: some View {
        ZStack {
            StaticWatchTicksCanvas()
                .drawingGroup()

            Circle()
                .stroke(Color.primary.opacity(0.08), lineWidth: 11)
                .padding(20)

            if isTicking {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    liveRingAndClock(at: context.date)
                }
            } else {
                liveRingAndClock(at: Date())
            }
        }
        .frame(width: 284, height: 284)
    }

    @ViewBuilder
    private func liveRingAndClock(at referenceDate: Date) -> some View {
        let displaySeconds = activeTimer.remainingSeconds(at: referenceDate)
        let progress = computeProgress(at: referenceDate)

        Circle()
            .trim(from: 0, to: progress)
            .stroke(
                Color.primary,
                style: StrokeStyle(lineWidth: 11, lineCap: .round)
            )
            .rotationEffect(.degrees(-90))
            .padding(20)

        VStack(spacing: 8) {
            Text(activeTimer.phase.title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(.secondary)

            Text(FlowTheme.formatClock(displaySeconds))
                .font(.system(size: 54, weight: .light, design: .default).monospacedDigit())
                .foregroundStyle(.primary)
                .contentTransition(.numericText())

            if let task = boundTask {
                Text("\(task.category) · \(completedPomodoros)/\(task.estimatedPomodoros) 番茄")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(
                    liveActivityEnabled
                        ? (strictImmersionEnabled ? "严格深潜 · 锁屏与灵动岛可直接操控" : "锁屏与灵动岛支持免解锁直控")
                        : "零轮询时间戳抗休眠引擎"
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(28)
    }

    private func computeProgress(at now: Date) -> CGFloat {
        if activeTimer.mode == .stopwatch && !activeTimer.phase.isBreak {
            let elapsed = Double(activeTimer.currentElapsedSeconds(at: now))
            let unit = Double(max(60, focusUnitMinutes * 60))
            return CGFloat((elapsed.truncatingRemainder(dividingBy: unit)) / unit)
        }
        guard activeTimer.plannedDurationSeconds > 0 else { return 0 }
        let rem = Double(activeTimer.remainingSeconds(at: now))
        let total = Double(activeTimer.plannedDurationSeconds)
        return CGFloat(max(0.0, min(1.0, 1.0 - (rem / total))))
    }
}

private struct StaticWatchTicksCanvas: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let outerR = size.width / 2 - 2
            for tick in 0..<60 {
                let isMajor = (tick % 5 == 0)
                let angle = Double(tick) * (2.0 * Double.pi / 60.0)
                let innerR = outerR - (isMajor ? 10 : 5)
                var p = Path()
                p.move(to: CGPoint(x: center.x + CGFloat(cos(angle)) * innerR, y: center.y + CGFloat(sin(angle)) * innerR))
                p.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * outerR, y: center.y + CGFloat(sin(angle)) * outerR))
                context.stroke(
                    p,
                    with: .color(Color.primary.opacity(isMajor ? 0.28 : 0.10)),
                    style: StrokeStyle(lineWidth: isMajor ? 1.6 : 1.0, lineCap: .round)
                )
            }
        }
    }
}

/// Retroactive Focus Session Entry Sheet (when user forgot to press Start Timer)
struct ManualFocusSessionEntrySheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let onSaved: ((Int) -> Void)?

    @State private var selectedTaskId: UUID? = nil
    @State private var customTitle: String = ""
    @State private var selectedCategory: String = "核心专注"
    @State private var durationMinutes: Int = 25
    @State private var startedAt: Date = Date().addingTimeInterval(-25 * 60)
    @State private var rating: Int = 5
    @State private var reflectionNote: String = ""
    @State private var validationMessage: String? = nil

    init(onSaved: ((Int) -> Void)? = nil) {
        self.onSaved = onSaved
    }

    private let quickDurations = [25, 45, 50, 90]

    var body: some View {
        NavigationStack {
            Form {
                Section("归属事项与分类") {
                    Picker("关联已有待办", selection: $selectedTaskId) {
                        Text("独立补录（自定义标题）").tag(UUID?.none)
                        ForEach(store.tasks.filter { !$0.isCompleted }) { task in
                            Text(task.title).tag(UUID?.some(task.id))
                        }
                    }
                    .onChange(of: selectedTaskId) { _, newId in
                        if let tid = newId, let matched = store.tasks.first(where: { $0.id == tid }) {
                            selectedCategory = matched.category
                        }
                    }

                    if selectedTaskId == nil {
                        TextField("专注事项标题（如：专业文献精读）", text: $customTitle)
                        Picker("专注分类", selection: $selectedCategory) {
                            ForEach(store.categories, id: \.self) { cat in
                                Text(cat).tag(cat)
                            }
                        }
                    }
                }

                Section {
                    HStack(spacing: 8) {
                        ForEach(quickDurations, id: \.self) { mins in
                            let selected = (durationMinutes == mins)
                            Button {
                                durationMinutes = mins
                                startedAt = min(startedAt, Date().addingTimeInterval(-TimeInterval(mins * 60)))
                            } label: {
                                Text("\(mins)分")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(selected ? FlowTheme.invertedForeground : .primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(
                                        selected ? Color.primary : Color.primary.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Stepper("专注时长：\(durationMinutes) 分钟", value: $durationMinutes, in: 5...240, step: 5)

                    DatePicker(
                        "开始时间",
                        selection: $startedAt,
                        in: ...Date(),
                        displayedComponents: [.date, .hourAndMinute]
                    )
                } header: {
                    Text("时间与时长（不可超过当前时刻）")
                } footer: {
                    if let msg = validationMessage {
                        Text(msg)
                            .foregroundStyle(FlowTheme.coral)
                    } else {
                        Text("补录记录将带有“补录”标记，自动计入 12 周热力图、微习惯进度与心流徽章。")
                    }
                }

                Section("心流自评与复盘笔记") {
                    HStack(spacing: 12) {
                        ForEach(1...5, id: \.self) { star in
                            Button {
                                rating = star
                                store.triggerSelectionHaptic()
                            } label: {
                                Image(systemName: star <= rating ? "star.fill" : "star")
                                    .font(.title3)
                                    .foregroundStyle(star <= rating ? Color.primary : Color.secondary.opacity(0.4))
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                        Text("\(rating) / 5")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    TextField("补充刚才推进的要点（可选）…", text: $reflectionNote, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .navigationTitle("补录专注流水")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存补录") {
                        commitManualEntry()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                selectedCategory = store.categories.first ?? "核心专注"
                durationMinutes = store.preferences.focusMinutes
                startedAt = Date().addingTimeInterval(-TimeInterval(store.preferences.focusMinutes * 60))
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func commitManualEntry() {
        let now = Date()
        guard startedAt <= now else {
            validationMessage = "开始时间不能晚于当前时刻"
            return
        }
        let task = selectedTaskId.flatMap { id in store.tasks.first(where: { $0.id == id }) }
        let ok = store.addManualFocusSession(
            attributedTask: task,
            customTitle: customTitle,
            category: selectedCategory,
            startedAt: startedAt,
            durationMinutes: durationMinutes,
            rating: rating,
            reflectionNote: reflectionNote
        )
        if ok {
            onSaved?(durationMinutes)
            dismiss()
        } else {
            validationMessage = "请检查补录起止时间是否有效"
        }
    }
}

private struct FocusScratchpadSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var noteInput: String = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        TextField("随手记下突然想到的杂事，专注后再处理…", text: $noteInput)
                            .submitLabel(.done)
                            .onSubmit(submitNote)
                        if !noteInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button("记录", action: submitNote)
                                .fontWeight(.semibold)
                        }
                    }
                } header: {
                    Text("心流防打断暂存箱")
                } footer: {
                    Text("专注途中冒出的临时念头先丢进这里，不打断当前番茄钟；结束后可一键解析转为正式待办。")
                }

                Section("暂存灵感与杂事") {
                    if store.scratchpadEntries.isEmpty {
                        Text("暂存箱为空，保持纯粹心流。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.scratchpadEntries) { item in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.content)
                                        .font(.subheadline)
                                        .strikethrough(item.convertedToTask)
                                        .foregroundStyle(item.convertedToTask ? .secondary : .primary)
                                    Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                Spacer()
                                if item.convertedToTask {
                                    Text("已转待办")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Button("转待办") {
                                        store.convertScratchpadToTask(item.id)
                                    }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .flowFlatSecondaryButton(cornerRadius: 8)
                                }
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    store.deleteScratchpadEntry(item.id)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("闪念速记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func submitNote() {
        let trimmed = noteInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.addScratchpadNote(trimmed)
        noteInput = ""
    }
}

private struct FocusTaskPickerSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        store.activeTimer.selectedTaskId = nil
                        store.activeTimer.selectedTimeBlockId = nil
                        store.saveToDisk()
                        dismiss()
                    } label: {
                        HStack {
                            Text("即兴专注（暂不绑定任务）")
                                .foregroundStyle(.primary)
                            Spacer()
                            if store.activeTimer.selectedTaskId == nil {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }

                Section("绑定待完成事项") {
                    ForEach(store.tasks.filter { !$0.isCompleted }) { task in
                        Button {
                            store.activeTimer.selectedTaskId = task.id
                            store.saveToDisk()
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(task.title)
                                        .foregroundStyle(.primary)
                                    Text("\(task.category) · 已完成 \(store.completedPomodorosCount(for: task.id))/\(task.estimatedPomodoros) 番茄")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if store.activeTimer.selectedTaskId == task.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("选择专注目标")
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
