import SwiftUI
import UIKit
import TipKit

struct PomodoroView: View {
    @Environment(FlowStore.self) private var store
    @State private var showingTaskPicker = false
    @State private var showingScratchpadSheet = false

    private let liveActivityTip = FocusLiveActivityTip()

    private var boundTask: TaskItem? {
        guard let tid = store.activeTimer.selectedTaskId else { return nil }
        return store.tasks.first { $0.id == tid }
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
            .sheet(isPresented: $showingTaskPicker) {
                FocusTaskPickerSheet()
            }
            .sheet(isPresented: $showingScratchpadSheet) {
                FocusScratchpadSheet()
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

            Section("白噪音音色（AVAudioEngine 原生合成）") {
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
            HStack(spacing: 12) {
                Button {
                    store.pauseTimer()
                } label: {
                    Label("暂停", systemImage: "pause.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .flowFlatSecondaryButton(cornerRadius: 14)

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
            .padding(.horizontal, 28)

        case .paused:
            HStack(spacing: 12) {
                Button {
                    store.resumeTimer()
                } label: {
                    Label("继续", systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .flowFlatPrimaryButton(cornerRadius: 14)

                Button(role: .destructive) {
                    store.finishOrStopActiveTimer(markCompleted: false)
                } label: {
                    Label("结束", systemImage: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .flowFlatSecondaryButton(cornerRadius: 14)
            }
            .padding(.horizontal, 28)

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
        return HStack(spacing: 10) {
            Button {
                showingScratchpadSheet = true
            } label: {
                Label(
                    pendingNotesCount > 0 ? "闪念速记 (\(pendingNotesCount))" : "闪念速记",
                    systemImage: "note.text.badge.plus"
                )
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .flowFlatSecondaryButton(cornerRadius: 10)

            Button {
                store.isDeskClockPresented = true
            } label: {
                Label("常亮桌面钟", systemImage: "deskclock")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }
            .flowFlatSecondaryButton(cornerRadius: 10)
        }
    }

    private var ambientAudioControlStrip: some View {
        VStack(spacing: 10) {
            HStack {
                Label("原生合成白噪音", systemImage: store.preferences.ambientPreset.symbolName)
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
                Text("\(todayList.count) 条")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if todayList.isEmpty {
                Text("暂无今日流水，点击开始专注后将自动同步至灵动岛与 SwiftData 数据库。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .flowFlatCard(cornerRadius: 12)
            } else {
                ForEach(todayList.prefix(5)) { session in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Circle()
                                .fill(Color.primary)
                                .frame(width: 6, height: 6)
                            Text(session.taskTitleSnapshot)
                                .font(.footnote.weight(.medium))
                                .lineLimit(1)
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
                Text(liveActivityEnabled ? "灵动岛与锁屏实时同步" : "零轮询时间戳抗休眠引擎")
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
